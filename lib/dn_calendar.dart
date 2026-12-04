/// Add events to the system calendar from DartNative apps, through the
/// platform's own editor: EventKitUI on iOS, the calendar app on Android.
library;

export 'src/api.dart' show DnCalendar;
export 'src/models.dart';
// The native symbol loader. The app's generated
// lib/dartnative_plugin_registrant.dart calls it before runApp, because
// pubspec.yaml names it under `dartnative: registrant:`.
export 'src/dn_calendar_bindings.dart' show DnCalendarBindings;
