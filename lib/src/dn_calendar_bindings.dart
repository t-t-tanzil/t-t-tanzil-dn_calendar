// The native functions this plugin calls, looked up once at startup.
//
// iOS: the Swift under ios/Classes is compiled into the app, so
// DynamicLibrary.process() finds every @_cdecl function by name. The editor's
// answer comes back later, through ONE dispatcher pointer whose address the
// Swift side keeps in the slot the framework clears on hot restart
// (docs/plugin_async_callbacks.md, "the standard pattern").
//
// Android: android/CMakeLists.txt builds libdn_calendar.so and
// DnCalendarPlugin.kt loads it when the engine starts. Android answers at
// once, so there is no dispatcher there.
library;

import 'dart:async';
import 'dart:ffi';
import 'dart:io' show Platform;

import 'package:ffi/ffi.dart';

import 'codec.dart';
import 'models.dart';

typedef _IsAvailableNative = Int32 Function();
typedef _IsAvailableDart = int Function();
typedef _AddEventNative = Int32 Function(Int64 token, Pointer<Utf8> json);
typedef _AddEventDart = int Function(int token, Pointer<Utf8> json);
typedef _SetDispatcherNative = Void Function(Int64 address);
typedef _SetDispatcherDart = void Function(int address);
typedef _DispatchNative = Void Function(Int64 token, Int32 type, Pointer<Utf8> payload);

/// The one event type the iOS side sends: the editor closed.
const int _eventResult = 1;

/// Open requests on iOS, by token. A token from before a hot restart finds
/// nothing here and is dropped.
final Map<int, Completer<AddEventResult>> _pending = {};

/// The plugin's single dispatcher. Static, as Pointer.fromFunction requires.
void _dispatch(int token, int type, Pointer<Utf8> payload) {
  try {
    if (type != _eventResult) return;
    final completer = _pending.remove(token);
    if (completer == null) return;
    // The native side owns the string for the length of this call only.
    completer.complete(decodeResult(payload.toDartString()));
  } catch (e, s) {
    // An exception escaping a native callback is swallowed by the VM.
    // ignore: avoid_print
    print('[DnCalendar] dispatch failed: $e\n$s');
  }
}

final class DnCalendarBindings {
  DnCalendarBindings._();

  static final DnCalendarBindings instance = DnCalendarBindings._();

  /// Called by the app's generated registrant on startup. Safe to call more
  /// than once, and does nothing on a platform without native code.
  static void loadSymbols() => instance.load();

  bool get isLoaded => _loaded;
  bool _loaded = false;
  int _nextToken = 1;

  late final _IsAvailableDart _isAvailable;
  late final _AddEventDart _addEvent;

  void load() {
    if (_loaded) return;
    final DynamicLibrary library;
    if (Platform.isAndroid) {
      library = DynamicLibrary.open('libdn_calendar.so');
    } else if (Platform.isIOS) {
      library = DynamicLibrary.process();
    } else {
      return;
    }
    _isAvailable = library.lookupFunction<_IsAvailableNative, _IsAvailableDart>(
      'DNCalIsAvailable',
    );
    _addEvent = library.lookupFunction<_AddEventNative, _AddEventDart>(
      'DNCalAddEvent',
    );
    if (Platform.isIOS) {
      final setDispatcher = library
          .lookupFunction<_SetDispatcherNative, _SetDispatcherDart>('DNCalSetDispatcher');
      final dispatcher = Pointer.fromFunction<_DispatchNative>(_dispatch);
      // Handed over once per Dart session; the slot refills after a hot restart.
      setDispatcher(dispatcher.address);
    }
    _loaded = true;
  }

  void _ensureLoaded() {
    if (_loaded) return;
    if (!Platform.isIOS && !Platform.isAndroid) {
      throw UnsupportedError('dn_calendar has native code for iOS and Android only.');
    }
    throw StateError(
      'dn_calendar is not loaded. Call DartNativePluginRegistrant.registerAll() '
      'first in main(), and run `dn pub get` after adding the plugin.',
    );
  }

  bool isAvailable() {
    _ensureLoaded();
    return _isAvailable() != 0;
  }

  Future<AddEventResult> addEvent(String json) {
    _ensureLoaded();
    final token = _nextToken++;
    final completer = Completer<AddEventResult>();
    // Registered before the call: nothing native can answer earlier than this.
    _pending[token] = completer;
    final ptr = json.toNativeUtf8();
    final int code;
    try {
      code = _addEvent(token, ptr);
    } finally {
      calloc.free(ptr);
    }
    final immediate = resultForCode(code);
    if (immediate != null) {
      _pending.remove(token);
      return Future.value(immediate);
    }
    return completer.future;
  }
}
