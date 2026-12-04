import 'codec.dart';
import 'dn_calendar_bindings.dart';
import 'models.dart';

/// Adds events to the system calendar through the platform's own editor.
abstract final class DnCalendar {
  /// iOS: always true. Android: whether an app on the phone can take a new
  /// calendar event.
  static Future<bool> isAvailable() async => DnCalendarBindings.instance.isAvailable();

  /// Opens the system "new event" editor filled in with [event]. The user
  /// picks the calendar and confirms.
  ///
  /// Throws [ArgumentError] for an empty title, an end before the start or a
  /// negative alert. Never throws for what the user does in the editor: see
  /// [AddEventStatus].
  static Future<AddEventResult> addEvent(CalendarEvent event) =>
      DnCalendarBindings.instance.addEvent(encodeEvent(event));
}
