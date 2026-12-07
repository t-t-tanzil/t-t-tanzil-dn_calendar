# dn_calendar

Add events to the phone's calendar from [DartNative](https://dartnative.com)
apps, through the platform's own "new event" editor: EventKitUI on iOS, the
calendar app's insert screen on Android. The user sees the event filled in,
picks the calendar and saves it.

<p align="center">
  <img src="https://raw.githubusercontent.com/t-t-tanzil/t-t-tanzil-dn_calendar/main/doc/demo_ios.gif" width="300" alt="The example app on iOS: a timed event is saved, then a monthly all-day event is opened and canceled">
</p>

> Status: 0.1.0. Built against DartNative 1.10.1. Dart side unit-tested;
> iOS tested on a real iPhone; Android compiled, device testing to come (see
> [Tested on](#tested-on)).

## Why you'll like it

- **No calendar permission on Android, and none on iOS 17 and later.** The
  system editor writes the event, not your app.
- **The user stays in control.** They see what is added, choose the calendar
  (iCloud, Google, Exchange…) and can edit before saving.
- **All-day events land on the right day** in every time zone.
- **Pure FFI**, no method channels. The iOS result comes back through one
  hot-restart-safe dispatcher, as DartNative's plugin guide prescribes.

`device_calendar_kit` reads calendars; this plugin adds to them. They work
side by side.

## Highlights

- **`DnCalendar.addEvent(CalendarEvent)`** → `Future<AddEventResult>`:
  `saved` (with the iOS event id) or `canceled` on iOS, `launched` on
  Android, `unavailable`, or `busy` when an editor from this plugin is
  already open.
- **`DnCalendar.isAvailable()`**: is there a calendar app to take the event?
- **`CalendarEvent`**: `title`, `start`, `end`, `allDay`, `notes`,
  `location`, `url`, `recurrence` (daily, weekly, monthly, yearly) with
  `recurrenceEnd`, and `alerts`.

## Install

```yaml
dependencies:
  dn_calendar:
    git:
      url: https://github.com/t-t-tanzil/t-t-tanzil-dn_calendar
```

```bash
dn pub get
```

```dart
void main() {
  DartNativePluginRegistrant.registerAll(); // loads dn_calendar too
  runApp(const MyApp());
}
```

## Quick look

```dart
import 'package:dn_calendar/dn_calendar.dart';

final renewal = DateTime(2027, 1, 31);
final result = await DnCalendar.addEvent(CalendarEvent(
  title: 'Netflix renews',
  start: renewal,
  end: renewal,
  allDay: true,
  notes: '€12.99 / month',
  recurrence: CalendarRecurrence.monthly,
  alerts: const [Duration(days: 1)],
));

switch (result.status) {
  case AddEventStatus.saved:    print('Saved'); // eventId: null on iOS 17+
  case AddEventStatus.launched: print('Calendar app opened');
  case AddEventStatus.canceled: break;
  case AddEventStatus.unavailable: print('No calendar on this phone');
  case AddEventStatus.busy: break;
}
```

`addEvent` throws `ArgumentError` for an empty title, an end before the start
or a negative alert. It never throws for what the user does in the editor.

## Behaviour by platform

| | iOS | Android |
|---|---|---|
| Editor | `EKEventEditViewController`, presented over your screen | The calendar app's new-event screen (`ACTION_INSERT`) |
| Result | `saved` or `canceled` (Cancel or swipe down). `eventId` is null on iOS 17+: the editor runs without calendar access, so iOS does not return the new event's id | `launched`: Android does not report whether the user saved |
| Permission | None on iOS 17+. iOS 15–16: asks for calendar access first | None |
| `alerts` | Set on the event | Ignored: the insert screen takes no reminders |
| `url` | The event's URL field | Appended to the notes |
| All-day `end` | The last day, inclusive | Converted to Android's exclusive end for you |

### All-day events

For an all-day event only the **date as written** of `start` and `end` is
used, and `end` is the last day (a one-day event has `end == start`). The
plugin sends the plain date and each platform places it on that date in the
phone's time zone. A `DateTime` at 23:30 or in UTC still means its own
calendar date.

### Recurrence edge cases

A monthly event on the 31st follows the platform's rule for short months
(iOS and Android both skip months without that day). The plugin does not
change that.

## Platform setup

### iOS

Nothing for iOS 17 and later. To support iOS 15 and 16, add to
`ios/Runner/Info.plist`:

```xml
<key>NSCalendarsUsageDescription</key>
<string>Add renewals to your calendar.</string>
```

Without it, on iOS 15 and 16 `addEvent` returns `unavailable` (the plugin
never triggers the system crash for a missing key, because it only asks
when the status is "not determined"; still, add the key).

### Android

Nothing. The plugin's manifest adds a `<queries>` entry so `isAvailable()`
can see calendar apps on Android 11 and later.

## Tested on

| Device | OS | Calendar app | Result |
|---|---|---|---|
| iPhone 14 Pro | iOS 27.2.1 | Apple Calendar | All example scenarios pass; `eventId` is null after a save (iOS 17+) |
| iPhone 17 Pro simulator | iOS 26.2 | Apple Calendar | All example scenarios pass, also in a UTC-5 time zone |
| Android 16 emulator | Android 16 | — | Builds and runs; not yet tested with a signed-in calendar app |

## How it works

- `lib/src/codec.dart` turns the event into JSON (pure Dart, unit-tested).
- iOS: `ios/Classes/DNCalExports.swift` (`DNCalAddEvent`, `DNCalIsAvailable`),
  `DNCalEditor.swift` (builds the `EKEvent`, presents the editor, keeps the
  delegate alive), `DNCalDispatcher.swift` (the dispatcher slot the
  framework clears on hot restart).
- Android: `android/src/main/cpp/dn_calendar_bridge.cpp` crosses into
  `DnCalendarBridge.kt` over JNI, passing the JSON as a UTF-8 `byte[]`
  (JNI's `NewStringUTF` takes modified UTF-8 and rejects emoji). The answer
  is immediate, so Android needs no callback into Dart.

## Credits & license

MIT. By Taqi Tahmid. Not affiliated with DartNative or Presence Network Inc.
