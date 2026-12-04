/// How often an event repeats.
enum CalendarRecurrence { none, daily, weekly, monthly, yearly }

/// What happened after [DnCalendar.addEvent].
enum AddEventStatus {
  /// iOS: the user tapped Add. [AddEventResult.eventId] is set.
  saved,

  /// iOS: the user tapped Cancel or swiped the editor away.
  canceled,

  /// Android: the calendar app opened with the event filled in. Android does
  /// not report whether the user then saved it.
  launched,

  /// No calendar app or editor on this device, or calendar access is
  /// denied (iOS 15 and 16 only).
  unavailable,

  /// An editor opened by this plugin is already on screen.
  busy,
}

/// The outcome of [DnCalendar.addEvent].
final class AddEventResult {
  const AddEventResult(this.status, {this.eventId});

  final AddEventStatus status;

  /// iOS `EKEvent.eventIdentifier` when [status] is [AddEventStatus.saved].
  final String? eventId;

  @override
  String toString() =>
      'AddEventResult(${status.name}${eventId == null ? '' : ', $eventId'})';
}

/// An event to pre-fill the system editor with.
///
/// For an all-day event only the date part (year, month, day) of [start]
/// and [end] is used, exactly as written, and [end] is the last day of the
/// event (inclusive). A one-day event has `end == start`.
final class CalendarEvent {
  const CalendarEvent({
    required this.title,
    required this.start,
    required this.end,
    this.allDay = false,
    this.notes,
    this.location,
    this.url,
    this.recurrence = CalendarRecurrence.none,
    this.recurrenceEnd,
    this.alerts = const [],
  });

  /// Shown as the event title. Must not be empty.
  final String title;
  final DateTime start;
  final DateTime end;
  final bool allDay;
  final String? notes;
  final String? location;

  /// iOS shows it as the event's URL. Android appends it to [notes].
  final Uri? url;
  final CalendarRecurrence recurrence;

  /// The last day the event may repeat on. Ignored without [recurrence].
  final DateTime? recurrenceEnd;

  /// Reminders before [start], e.g. `[Duration(days: 1)]`.
  /// iOS only: Android's calendar editor can't be given reminders.
  final List<Duration> alerts;
}
