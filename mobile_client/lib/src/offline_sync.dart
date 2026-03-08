import 'dart:convert';
import 'dart:math';

class QueueEnvelope {
  const QueueEnvelope({
    required this.id,
    required this.kind,
    required this.encryptedPayload,
    required this.attempt,
    required this.nextAttemptAtEpochMs,
    required this.createdAtEpochMs,
  });

  final String id;
  final String kind;
  final String encryptedPayload;
  final int attempt;
  final int nextAttemptAtEpochMs;
  final int createdAtEpochMs;

  QueueEnvelope copyWith({
    int? attempt,
    int? nextAttemptAtEpochMs,
  }) {
    return QueueEnvelope(
      id: id,
      kind: kind,
      encryptedPayload: encryptedPayload,
      attempt: attempt ?? this.attempt,
      nextAttemptAtEpochMs: nextAttemptAtEpochMs ?? this.nextAttemptAtEpochMs,
      createdAtEpochMs: createdAtEpochMs,
    );
  }
}

class PayloadCipher {
  const PayloadCipher(this.secret);

  final String secret;

  String encrypt(Map<String, dynamic> payload) {
    final String source = jsonEncode(payload);
    final List<int> data = utf8.encode(source);
    final List<int> key = utf8.encode(secret);

    final List<int> encoded = List<int>.generate(data.length, (int index) {
      return data[index] ^ key[index % key.length];
    });

    return base64Encode(encoded);
  }

  Map<String, dynamic> decrypt(String encodedPayload) {
    final List<int> encoded = base64Decode(encodedPayload);
    final List<int> key = utf8.encode(secret);

    final List<int> decoded = List<int>.generate(encoded.length, (int index) {
      return encoded[index] ^ key[index % key.length];
    });

    return Map<String, dynamic>.from(jsonDecode(utf8.decode(decoded)) as Map<String, dynamic>);
  }
}

class SyncQueue {
  SyncQueue({
    required this.cipher,
    this.maxRetries = 5,
    this.baseBackoffMs = 500,
    Random? random,
  }) : _random = random ?? Random(7);

  final PayloadCipher cipher;
  final int maxRetries;
  final int baseBackoffMs;
  final Random _random;

  final List<QueueEnvelope> _queue = <QueueEnvelope>[];
  final List<QueueEnvelope> _deadLetter = <QueueEnvelope>[];

  List<QueueEnvelope> get deadLetter => List<QueueEnvelope>.unmodifiable(_deadLetter);
  int get length => _queue.length;

  void enqueue({
    required String id,
    required String kind,
    required Map<String, dynamic> payload,
    required int nowEpochMs,
  }) {
    _queue.add(
      QueueEnvelope(
        id: id,
        kind: kind,
        encryptedPayload: cipher.encrypt(payload),
        attempt: 0,
        nextAttemptAtEpochMs: nowEpochMs,
        createdAtEpochMs: nowEpochMs,
      ),
    );
  }

  List<QueueEnvelope> dueBatch({required int nowEpochMs, required int maxItems}) {
    final List<QueueEnvelope> due = _queue
        .where((QueueEnvelope item) => item.nextAttemptAtEpochMs <= nowEpochMs)
        .take(maxItems)
        .toList(growable: false);
    due.sort((QueueEnvelope a, QueueEnvelope b) => a.createdAtEpochMs.compareTo(b.createdAtEpochMs));
    return due;
  }

  void acknowledge(List<String> ids) {
    _queue.removeWhere((QueueEnvelope item) => ids.contains(item.id));
  }

  void fail(String id, int nowEpochMs) {
    final int index = _queue.indexWhere((QueueEnvelope item) => item.id == id);
    if (index < 0) {
      return;
    }

    final QueueEnvelope current = _queue[index];
    final int nextAttempt = current.attempt + 1;
    if (nextAttempt >= maxRetries) {
      _deadLetter.add(current.copyWith(attempt: nextAttempt));
      _queue.removeAt(index);
      return;
    }

    final int jitterMs = _random.nextInt(250);
    final int backoff = baseBackoffMs * nextAttempt;
    _queue[index] = current.copyWith(
      attempt: nextAttempt,
      nextAttemptAtEpochMs: nowEpochMs + backoff + jitterMs,
    );
  }

  Map<String, dynamic> decryptPayload(QueueEnvelope envelope) => cipher.decrypt(envelope.encryptedPayload);
}

class CachedLevel {
  const CachedLevel({
    required this.cacheKey,
    required this.schemaVersion,
    required this.createdAtEpochMs,
    required this.payload,
  });

  final String cacheKey;
  final String schemaVersion;
  final int createdAtEpochMs;
  final Map<String, dynamic> payload;
}

class OfflineLevelCache {
  OfflineLevelCache({
    required this.schemaVersion,
    required this.ttlMs,
  });

  final String schemaVersion;
  final int ttlMs;
  final Map<String, CachedLevel> _cache = <String, CachedLevel>{};

  void put(CachedLevel entry) {
    _cache[entry.cacheKey] = entry;
  }

  CachedLevel? get(String key, {required int nowEpochMs}) {
    final CachedLevel? hit = _cache[key];
    if (hit == null) {
      return null;
    }

    final bool staleByTtl = nowEpochMs - hit.createdAtEpochMs > ttlMs;
    final bool staleByVersion = hit.schemaVersion != schemaVersion;
    if (staleByTtl || staleByVersion) {
      _cache.remove(key);
      return null;
    }

    return hit;
  }

  CachedLevel resolveConflict({
    required CachedLevel local,
    required CachedLevel remote,
  }) {
    if (remote.schemaVersion == schemaVersion && remote.createdAtEpochMs >= local.createdAtEpochMs) {
      _cache[remote.cacheKey] = remote;
      return remote;
    }

    _cache[local.cacheKey] = local;
    return local;
  }
}
