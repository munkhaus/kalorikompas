import 'dart:math' as math;

/// A personally learned visual signature stored strictly on-device with an
/// L2-normalized embedding (compatible with DINOv2/DINOv3 or spatial descriptors).
class PersonalVisualSignature<T> {
  const PersonalVisualSignature({
    required this.id,
    required this.label,
    required this.payload,
    required this.embedding,
    required this.timesObserved,
    required this.lastObservedUtc,
  });

  final String id;
  final String label;
  final T payload;
  final List<double> embedding;
  final int timesObserved;
  final DateTime lastObservedUtc;
}

/// Ranked candidate returned by [PersonalVisualMemoryIndex.match].
class PersonalVisualMatch<T> {
  const PersonalVisualMatch({
    required this.signature,
    required this.similarity,
  });

  final PersonalVisualSignature<T> signature;
  final double similarity;

  int get confidencePercent => (similarity.clamp(0.0, 1.0) * 100).round();
}

/// Pure-Dart on-device Personal Visual Memory index with exponential moving
/// average (EMA) prototype sharpening (zero cloud calls, 100% offline).
///
/// Works for personal meal memory (BiteCanvas), rare unlisted collectibles
/// (MintStax/Vinyl/LEGO), or household inventory items (Home Vault).
class PersonalVisualMemoryIndex<T> {
  PersonalVisualMemoryIndex([List<PersonalVisualSignature<T>>? initial])
      : _signatures = List<PersonalVisualSignature<T>>.from(initial ?? const []);

  final List<PersonalVisualSignature<T>> _signatures;

  List<PersonalVisualSignature<T>> get signatures =>
      List<PersonalVisualSignature<T>>.unmodifiable(_signatures);

  static List<double> normalize(List<double> raw) {
    if (raw.isEmpty) return const <double>[];
    var sumSq = 0.0;
    for (final v in raw) {
      if (!v.isFinite) continue;
      sumSq += v * v;
    }
    if (sumSq <= 1e-12) {
      return List<double>.filled(raw.length, 0.0);
    }
    final norm = math.sqrt(sumSq);
    return [for (final v in raw) v.isFinite ? v / norm : 0.0];
  }

  static double cosineSimilarity(List<double> a, List<double> b) {
    if (a.isEmpty || a.length != b.length) return 0.0;
    var dot = 0.0;
    var magA = 0.0;
    var magB = 0.0;
    for (var i = 0; i < a.length; i++) {
      dot += a[i] * b[i];
      magA += a[i] * a[i];
      magB += b[i] * b[i];
    }
    if (magA <= 1e-12 || magB <= 1e-12) return 0.0;
    return (dot / (math.sqrt(magA) * math.sqrt(magB))).clamp(-1.0, 1.0);
  }

  /// Learns or updates a signature by ID using EMA blending (`existingWeight` vs `1 - existingWeight`).
  void remember({
    required String id,
    required String label,
    required T payload,
    required List<double> rawEmbedding,
    double existingWeight = 0.65,
    DateTime? nowUtc,
  }) {
    final normalized = normalize(rawEmbedding);
    if (normalized.isEmpty) return;
    final ts = (nowUtc ?? DateTime.now()).toUtc();
    final safeWeight = existingWeight.clamp(0.0, 1.0);
    final idx = _signatures.indexWhere((s) => s.id == id);

    if (idx >= 0) {
      final existing = _signatures[idx];
      final blended = existing.embedding.length == normalized.length
          ? normalize([
              for (var i = 0; i < normalized.length; i++)
                (existing.embedding[i] * safeWeight) +
                    (normalized[i] * (1.0 - safeWeight)),
            ])
          : normalized;
      _signatures[idx] = PersonalVisualSignature<T>(
        id: existing.id,
        label: label.trim(),
        payload: payload,
        embedding: blended,
        timesObserved: existing.timesObserved + 1,
        lastObservedUtc: ts,
      );
      return;
    }

    _signatures.add(
      PersonalVisualSignature<T>(
        id: id,
        label: label.trim(),
        payload: payload,
        embedding: normalized,
        timesObserved: 1,
        lastObservedUtc: ts,
      ),
    );
  }

  /// Returns top [limit] matches scoring at least [minSimilarity].
  List<PersonalVisualMatch<T>> match(
    List<double> rawQuery, {
    int limit = 3,
    double minSimilarity = 0.72,
  }) {
    final query = normalize(rawQuery);
    if (query.isEmpty || limit <= 0) return const [];
    final hits = <PersonalVisualMatch<T>>[];
    for (final sig in _signatures) {
      final sim = cosineSimilarity(query, sig.embedding);
      if (sim >= minSimilarity) {
        hits.add(PersonalVisualMatch<T>(signature: sig, similarity: sim));
      }
    }
    hits.sort((a, b) => b.similarity.compareTo(a.similarity));
    return hits.length > limit ? hits.sublist(0, limit) : hits;
  }

  void clear() => _signatures.clear();
}
