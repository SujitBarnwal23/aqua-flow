import 'package:aquaflow_mobile_core/aquaflow_mobile_core.dart';
import 'package:test/test.dart';

void main() {
  group('TASK-007 offline sync', () {
    test('queue encrypts payload and supports retry with dead-letter fallback', () {
      final SyncQueue queue = SyncQueue(
        cipher: const PayloadCipher('secret'),
        maxRetries: 3,
        baseBackoffMs: 100,
      );

      queue.enqueue(
        id: 'evt-1',
        kind: 'telemetry',
        payload: <String, dynamic>{'event_name': 'move.applied', 'value': 1},
        nowEpochMs: 1000,
      );

      expect(queue.length, 1);
      final QueueEnvelope first = queue.dueBatch(nowEpochMs: 1000, maxItems: 10).single;
      expect(first.encryptedPayload, isNot(contains('move.applied')));
      expect(queue.decryptPayload(first)['event_name'], 'move.applied');

      queue.fail('evt-1', 1100);
      expect(queue.dueBatch(nowEpochMs: 1100, maxItems: 10), isEmpty);

      queue.fail('evt-1', 1500);
      queue.fail('evt-1', 1900);
      expect(queue.length, 0);
      expect(queue.deadLetter.single.id, 'evt-1');
    });

    test('cache evicts stale/version-mismatched entries and resolves conflicts', () {
      final OfflineLevelCache cache = OfflineLevelCache(schemaVersion: '1.0', ttlMs: 1000);

      cache.put(
        const CachedLevel(
          cacheKey: 'seed-1',
          schemaVersion: '1.0',
          createdAtEpochMs: 100,
          payload: <String, dynamic>{'seed': 1},
        ),
      );

      expect(cache.get('seed-1', nowEpochMs: 900), isNotNull);
      expect(cache.get('seed-1', nowEpochMs: 1400), isNull);

      const CachedLevel local = CachedLevel(
        cacheKey: 'seed-2',
        schemaVersion: '1.0',
        createdAtEpochMs: 1000,
        payload: <String, dynamic>{'seed': 2, 'source': 'local'},
      );
      const CachedLevel remote = CachedLevel(
        cacheKey: 'seed-2',
        schemaVersion: '1.0',
        createdAtEpochMs: 1100,
        payload: <String, dynamic>{'seed': 2, 'source': 'remote'},
      );

      final CachedLevel resolved = cache.resolveConflict(local: local, remote: remote);
      expect(resolved.payload['source'], 'remote');
    });
  });
}
