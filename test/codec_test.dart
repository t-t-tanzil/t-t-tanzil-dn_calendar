import 'dart:convert';

import 'package:dn_calendar/src/codec.dart';
import 'package:dn_calendar/src/models.dart';
import 'package:test/test.dart';

Map<String, Object?> enc(CalendarEvent e) =>
    jsonDecode(encodeEvent(e)) as Map<String, Object?>;

void main() {
  final t0 = DateTime(2027, 3, 10, 9, 30);

  group('validation', () {
    test('empty or blank title throws', () {
      for (final title in ['', '   ', '\n']) {
        expect(
          () => encodeEvent(CalendarEvent(title: title, start: t0, end: t0)),
          throwsArgumentError,
        );
      }
    });

    test('end before start throws', () {
      expect(
        () => encodeEvent(CalendarEvent(
            title: 'x', start: t0, end: t0.subtract(const Duration(minutes: 1)))),
        throwsArgumentError,
      );
    });

    test('zero-length event is allowed', () {
      expect(enc(CalendarEvent(title: 'x', start: t0, end: t0))['endMs'],
          t0.millisecondsSinceEpoch);
    });

    test('all-day: same day with end time earlier than start time is fine', () {
      final e = CalendarEvent(
          title: 'x',
          start: DateTime(2027, 3, 10, 23),
          end: DateTime(2027, 3, 10, 1),
          allDay: true);
      expect(() => encodeEvent(e), returnsNormally);
    });

    test('negative alert throws', () {
      expect(
        () => encodeEvent(CalendarEvent(
            title: 'x', start: t0, end: t0, alerts: [const Duration(minutes: -5)])),
        throwsArgumentError,
      );
    });

    test('recurrence end before start throws', () {
      expect(
        () => encodeEvent(CalendarEvent(
            title: 'x',
            start: t0,
            end: t0,
            recurrence: CalendarRecurrence.monthly,
            recurrenceEnd: DateTime(2027, 1, 1))),
        throwsArgumentError,
      );
    });
  });

  group('encoding', () {
    test('timed event keeps exact instants', () {
      final end = t0.add(const Duration(hours: 1));
      final m = enc(CalendarEvent(title: ' Netflix renews ', start: t0, end: end));
      expect(m['title'], 'Netflix renews');
      expect(m['startMs'], t0.millisecondsSinceEpoch);
      expect(m['endMs'], end.millisecondsSinceEpoch);
      expect(m['allDay'], false);
      expect(m['recurrence'], 'none');
      expect(m['recurrenceEndMs'], isNull);
      expect(m['alertsSec'], isEmpty);
    });

    test('all-day uses the written date at UTC midnight, local or UTC input', () {
      for (final start in [
        DateTime(2027, 3, 10, 23, 59), // local, late evening
        DateTime(2027, 3, 10, 0, 1), // local, just after midnight
        DateTime.utc(2027, 3, 10, 22), // UTC input
      ]) {
        final m = enc(CalendarEvent(title: 'x', start: start, end: start, allDay: true));
        expect(m['startMs'], DateTime.utc(2027, 3, 10).millisecondsSinceEpoch,
            reason: '$start');
        expect(m['endMs'], DateTime.utc(2027, 3, 10).millisecondsSinceEpoch);
      }
    });

    test('all-day multi-day keeps the inclusive last day', () {
      final m = enc(CalendarEvent(
          title: 'x',
          start: DateTime(2027, 12, 30),
          end: DateTime(2028, 1, 1),
          allDay: true));
      expect(m['endMs'], DateTime.utc(2028, 1, 1).millisecondsSinceEpoch);
    });

    test('recurrence and its end date', () {
      final m = enc(CalendarEvent(
          title: 'x',
          start: DateTime(2027, 1, 31),
          end: DateTime(2027, 1, 31),
          allDay: true,
          recurrence: CalendarRecurrence.monthly,
          recurrenceEnd: DateTime(2027, 12, 31, 18)));
      expect(m['recurrence'], 'monthly');
      expect(m['recurrenceEndMs'], DateTime.utc(2027, 12, 31).millisecondsSinceEpoch);
    });

    test('recurrence end is dropped without recurrence', () {
      final m = enc(CalendarEvent(
          title: 'x', start: t0, end: t0, recurrenceEnd: DateTime(2028)));
      expect(m['recurrenceEndMs'], isNull);
    });

    test('alerts in seconds', () {
      final m = enc(CalendarEvent(
          title: 'x',
          start: t0,
          end: t0,
          alerts: const [Duration(days: 1), Duration(minutes: 15), Duration.zero]));
      expect(m['alertsSec'], [86400, 900, 0]);
    });

    test('emoji, RTL, quotes and newlines survive', () {
      const title = '🎬 Netflix · نتفليكس "Premium"';
      const notes = 'line 1\nline "2"\t\\ end';
      final m = enc(CalendarEvent(
          title: title,
          start: t0,
          end: t0,
          notes: notes,
          location: 'Dhaka',
          url: Uri.parse('https://example.com/a?b=c&d=e')));
      expect(m['title'], title);
      expect(m['notes'], notes);
      expect(m['location'], 'Dhaka');
      expect(m['url'], 'https://example.com/a?b=c&d=e');
    });

    test('500-character title is kept whole', () {
      final title = 'a' * 500;
      expect(enc(CalendarEvent(title: title, start: t0, end: t0))['title'], title);
    });
  });

  group('results', () {
    test('immediate codes', () {
      expect(resultForCode(AddEventCode.pending), isNull);
      expect(resultForCode(AddEventCode.launched)!.status, AddEventStatus.launched);
      expect(resultForCode(AddEventCode.busy)!.status, AddEventStatus.busy);
      expect(resultForCode(AddEventCode.unavailable)!.status, AddEventStatus.unavailable);
      expect(resultForCode(AddEventCode.invalid)!.status, AddEventStatus.unavailable);
      expect(resultForCode(99)!.status, AddEventStatus.unavailable);
    });

    test('iOS payloads', () {
      final saved = decodeResult('{"status":"saved","eventId":"ABC:123"}');
      expect(saved.status, AddEventStatus.saved);
      expect(saved.eventId, 'ABC:123');
      expect(decodeResult('{"status":"canceled"}').status, AddEventStatus.canceled);
      expect(decodeResult('{"status":"weird"}').status, AddEventStatus.unavailable);
      expect(decodeResult('not json').status, AddEventStatus.unavailable);
    });
  });
}
