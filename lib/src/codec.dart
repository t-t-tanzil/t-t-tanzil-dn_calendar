// Turns a CalendarEvent into the JSON the native side reads, and the native
// answers back into results. Pure Dart, no FFI, so it is unit-tested on any
// machine.
import 'dart:convert';

import 'models.dart';

/// Checks [e] and throws [ArgumentError] when it can't be added.
void validateEvent(CalendarEvent e) {
  if (e.title.trim().isEmpty) {
    throw ArgumentError.value(e.title, 'title', 'must not be empty');
  }
  if (e.allDay) {
    if (_dateOnly(e.end).isBefore(_dateOnly(e.start))) {
      throw ArgumentError('end (${e.end}) is before start (${e.start})');
    }
  } else if (e.end.isBefore(e.start)) {
    throw ArgumentError('end (${e.end}) is before start (${e.start})');
  }
  for (final a in e.alerts) {
    if (a.isNegative) {
      throw ArgumentError.value(a, 'alerts', 'must be zero or positive');
    }
  }
  final until = e.recurrenceEnd;
  if (e.recurrence != CalendarRecurrence.none &&
      until != null &&
      _dateOnly(until).isBefore(_dateOnly(e.start))) {
    throw ArgumentError('recurrenceEnd ($until) is before start (${e.start})');
  }
}

/// The y/m/d of [d] as written, at UTC midnight. The native side reads it
/// back as a plain date, so an all-day event lands on that date whatever the
/// phone's time zone.
DateTime _dateOnly(DateTime d) => DateTime.utc(d.year, d.month, d.day);

/// The JSON payload of DNCalAddEvent. See specs/plugin-api.md.
String encodeEvent(CalendarEvent e) {
  validateEvent(e);
  final int startMs;
  final int endMs;
  if (e.allDay) {
    startMs = _dateOnly(e.start).millisecondsSinceEpoch;
    endMs = _dateOnly(e.end).millisecondsSinceEpoch;
  } else {
    startMs = e.start.millisecondsSinceEpoch;
    endMs = e.end.millisecondsSinceEpoch;
  }
  final until = e.recurrenceEnd;
  return jsonEncode(<String, Object?>{
    'title': e.title.trim(),
    'startMs': startMs,
    'endMs': endMs,
    'allDay': e.allDay,
    'notes': e.notes,
    'location': e.location,
    'url': e.url?.toString(),
    'recurrence': e.recurrence.name,
    // The last day the event may occur on, as a plain date at UTC midnight.
    'recurrenceEndMs': e.recurrence == CalendarRecurrence.none || until == null
        ? null
        : _dateOnly(until).millisecondsSinceEpoch,
    'alertsSec': [for (final a in e.alerts) a.inSeconds],
  });
}

/// The immediate answers of DNCalAddEvent.
abstract final class AddEventCode {
  static const int pending = 0;
  static const int launched = 1;
  static const int unavailable = 2;
  static const int busy = 3;
  static const int invalid = 4;
}

/// The result for an immediate code, or null for [AddEventCode.pending].
AddEventResult? resultForCode(int code) => switch (code) {
      AddEventCode.pending => null,
      AddEventCode.launched => const AddEventResult(AddEventStatus.launched),
      AddEventCode.busy => const AddEventResult(AddEventStatus.busy),
      _ => const AddEventResult(AddEventStatus.unavailable),
    };

/// The iOS result payload: `{"status":"saved","eventId":"..."}`.
AddEventResult decodeResult(String payload) {
  try {
    final map = jsonDecode(payload) as Map<String, Object?>;
    final status = AddEventStatus.values.firstWhere(
      (s) => s.name == map['status'],
      orElse: () => AddEventStatus.unavailable,
    );
    return AddEventResult(status, eventId: map['eventId'] as String?);
  } on Object {
    return const AddEventResult(AddEventStatus.unavailable);
  }
}
