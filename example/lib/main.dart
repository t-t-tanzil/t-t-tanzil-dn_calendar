import 'package:dartnative/dartnative.dart';
import 'package:dn_calendar/dn_calendar.dart';

import 'dartnative_plugin_registrant.dart';

void main() {
  DartNativePluginRegistrant.registerAll();
  runApp(const App(home: DemoScreen()));
}

/// One button per scenario of the device test checklist, and a log of what
/// each call returned.
class DemoScreen extends StatefulWidget {
  const DemoScreen({super.key});

  @override
  State<DemoScreen> createState() => _DemoScreenState();
}

class _DemoScreenState extends State<DemoScreen> {
  final List<String> _log = [];
  bool? _available;

  @override
  void initState() {
    super.initState();
    DnCalendar.isAvailable().then((v) {
      if (mounted) setState(() => _available = v);
    });
  }

  DateTime get _today {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day);
  }

  Future<void> _run(String label, CalendarEvent Function() make) async {
    try {
      final result = await DnCalendar.addEvent(make());
      _add('$label → ${result.status.name}'
          '${result.eventId == null ? '' : ' (${result.eventId})'}');
    } on ArgumentError catch (e) {
      _add('$label → ArgumentError: ${e.message}');
    }
  }

  void _add(String line) {
    if (!mounted) return;
    setState(() => _log.insert(0, line));
  }

  late final List<(String, CalendarEvent Function())> _scenarios = [
    (
      'Timed, tomorrow 10:00–11:00',
      () {
        final start = _today.add(const Duration(days: 1, hours: 10));
        return CalendarEvent(
          title: 'dn_calendar timed event',
          start: start,
          end: start.add(const Duration(hours: 1)),
          notes: 'Created by the dn_calendar example',
          location: 'Dhaka',
          url: Uri.parse('https://github.com/t-t-tanzil/t-t-tanzil-dn_calendar'),
          alerts: const [Duration(minutes: 15)],
        );
      },
    ),
    (
      'All-day, in 3 days',
      () {
        final day = _today.add(const Duration(days: 3));
        return CalendarEvent(title: 'All-day check', start: day, end: day, allDay: true);
      },
    ),
    (
      'All-day, 3 days long',
      () {
        final day = _today.add(const Duration(days: 7));
        return CalendarEvent(
          title: 'Three-day event',
          start: day,
          end: day.add(const Duration(days: 2)),
          allDay: true,
        );
      },
    ),
    (
      'Monthly on the 31st, until year end',
      () {
        final day = DateTime(_today.year, 1, 31);
        return CalendarEvent(
          title: 'Netflix renews',
          start: day,
          end: day,
          allDay: true,
          notes: '€12.99 / month · Savecount',
          recurrence: CalendarRecurrence.monthly,
          recurrenceEnd: DateTime(_today.year, 12, 31),
          alerts: const [Duration(days: 1)],
        );
      },
    ),
    (
      'Emoji, Arabic and quotes',
      () {
        final start = _today.add(const Duration(days: 2, hours: 18));
        return CalendarEvent(
          title: '🎬 Netflix · نتفليكس "Premium"',
          start: start,
          end: start.add(const Duration(minutes: 30)),
          notes: 'line 1\nline "2"',
        );
      },
    ),
    (
      'Empty title (should be rejected)',
      () => CalendarEvent(title: '  ', start: _today, end: _today),
    ),
  ];

  /// Two calls in a row: the second must come back busy (iOS).
  void _doubleTap() {
    final start = _today.add(const Duration(days: 1, hours: 12));
    final e = CalendarEvent(title: 'Double tap', start: start, end: start);
    _run('Double tap #1', () => e);
    _run('Double tap #2', () => e);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('dn_calendar')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            _available == null
                ? 'Checking for a calendar app…'
                : _available!
                    ? 'A calendar editor is available.'
                    : 'No calendar app on this device.',
          ),
          const SizedBox(height: 12),
          for (final (label, make) in _scenarios)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: ElevatedButton(
                onPressed: () => _run(label, make),
                child: Text(label),
              ),
            ),
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: ElevatedButton(
              onPressed: _doubleTap,
              child: const Text('Double tap (second is busy)'),
            ),
          ),
          const Divider(),
          const Text('Results', style: TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          for (final line in _log)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(line, style: const TextStyle(fontFamily: 'monospace', fontSize: 13)),
            ),
        ],
      ),
    );
  }
}
