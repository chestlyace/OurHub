import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ourhub/features/spiritual_life/data/spiritual_life_repository.dart';
import 'package:ourhub/features/spiritual_life/domain/prayer_schedule.dart';

/// Minimal HttpClientAdapter stub that returns canned JSON keyed by request
/// path. Sufficient to assert the repository's JSON mapping logic.
class _MockAdapter implements HttpClientAdapter {
  _MockAdapter(this._responses);
  final Map<String, dynamic> _responses;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final body = _responses[options.path];
    if (body == null) {
      return ResponseBody.fromString('{"detail":"not found"}', 404);
    }
    return ResponseBody.fromBytes(
      utf8.encode(json.encode(body)),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  Dio _client(Map<String, dynamic> responses) =>
      Dio()..httpClientAdapter = _MockAdapter(responses);

  group('SpiritualLifeRepository', () {
    test('listPoints parses wrapped response', () async {
      final repo = SpiritualLifeRepository(_client({
        '/prayer/points': {
          'points': [
            {
              'id': 1,
              'couple_id': 1,
              'author_id': 1,
              'title': 'Peace',
              'note': null,
              'done': false,
              'a_done': false,
              'b_done': false,
              'my_slot': 'a',
              'done_at': null,
              'created_at': '2026-01-01T00:00:00'
            }
          ]
        }
      }));
      final points = await repo.listPoints();
      expect(points.length, 1);
      expect(points.first.title, 'Peace');
      expect(points.first.done, isFalse);
    });

    test('listSchedules parses weekdays and time', () async {
      final repo = SpiritualLifeRepository(_client({
        '/prayer/schedules': {
          'schedules': [
            {
              'id': 2,
              'couple_id': 1,
              'created_by': 1,
              'title': 'Morning',
              'weekdays': [0, 2, 4],
              'time': '08:00',
              'grace_minutes': 60,
              'reminder_enabled': true
            }
          ]
        }
      }));
      final schedules = await repo.listSchedules();
      expect(schedules.length, 1);
      expect(schedules.first.weekdays, [0, 2, 4]);
      expect(schedules.first.time, '08:00');
      expect(schedules.first.reminderEnabled, isTrue);
    });

    test('listPlans parses progress fields', () async {
      final repo = SpiritualLifeRepository(_client({
        '/reading/plans': {
          'plans': [
            {
              'id': 3,
              'couple_id': 1,
              'created_by': 1,
              'title': 'Psalms',
              'source_type': 'bible',
              'total_chapters': 5,
              'start_date': '2026-09-01',
              'end_date': '2026-09-05',
              'reminder_enabled': false,
              'done_chapters': 2,
              'progress_pct': 40
            }
          ]
        }
      }));
      final plans = await repo.listPlans();
      expect(plans.length, 1);
      expect(plans.first.doneChapters, 2);
      expect(plans.first.progressPct, 40);
    });

    test('listOccurrences maps status enum', () async {
      final repo = SpiritualLifeRepository(_client({
        '/prayer/schedules/2/occurrences': {
          'occurrences': [
            {
              'occurrence_date': '2026-09-02',
              'due_at': '2026-09-02T08:00:00+00:00',
              'effective_due_at': '2026-09-02T08:00:00+00:00',
              'status': 'pending',
              'a_done': false,
              'b_done': false,
              'my_slot': 'a',
              'rescheduled': false
            }
          ]
        }
      }));
      final occ = await repo.listOccurrences(
          2, DateTime(2026, 9, 1), DateTime(2026, 9, 7));
      expect(occ.length, 1);
      expect(occ.first.status, OccurrenceStatus.pending);
      expect(occ.first.aDone, isFalse);
    });
  });
}
