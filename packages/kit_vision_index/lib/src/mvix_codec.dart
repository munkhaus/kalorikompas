import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

/// Generic catalog entry stored inside an on-device binary MVIX vector index.
///
/// Domain-agnostic mapping:
/// - Trading cards: `code` = collector number, `groupCode` = set code/total, `groupName` = set name
/// - Vinyl / CDs: `code` = catalog/matrix number, `groupCode` = label/year, `groupName` = artist/label
/// - LEGO / Minifigs: `code` = part/fig ID, `groupCode` = theme code, `groupName` = theme name
/// - Retro games / Comics: `code` = SKU/issue number, `groupCode` = platform/series, `groupName` = publisher
class VisualIndexItem {
  const VisualIndexItem({
    required this.id,
    required this.name,
    this.code = '',
    this.groupCode = '',
    this.groupName = '',
  });

  final String id;
  final String name;
  final String code;
  final String groupCode;
  final String groupName;

  /// Normalized uppercase group key used for group-locked fast filtering.
  String get normalizedGroupKey {
    final trimmedGroup = groupCode.trim();
    if (trimmedGroup.isNotEmpty) {
      return trimmedGroup.toUpperCase();
    }
    return id.split('-').first.trim().toUpperCase();
  }

  List<String> toCompactRow() => [id, name, code, groupCode, groupName];

  factory VisualIndexItem.fromCompactRow(List<dynamic> row) {
    if (row.length < 5) {
      return VisualIndexItem(
        id: row.isNotEmpty ? row[0].toString() : '',
        name: row.length > 1 ? row[1].toString() : '',
        code: row.length > 2 ? row[2].toString() : '',
        groupCode: row.length > 3 ? row[3].toString() : '',
      );
    }
    return VisualIndexItem(
      id: row[0].toString(),
      name: row[1].toString(),
      code: row[2].toString(),
      groupCode: row[3].toString(),
      groupName: row[4].toString(),
    );
  }
}

/// Configurable instant-lock decision thresholds for visual search results.
class MatchThresholdProfile {
  const MatchThresholdProfile({
    required this.v2Score,
    required this.v2Margin,
    required this.v2HighMarginScore,
    required this.v2HighMargin,
    required this.v1Score,
    required this.v1Margin,
    required this.v1HighMarginScore,
    required this.v1HighMargin,
    this.v2StrongCandidateScore = 0.52,
    this.v1StrongCandidateScore = 0.64,
  });

  final double v2Score;
  final double v2Margin;
  final double v2HighMarginScore;
  final double v2HighMargin;
  final double v1Score;
  final double v1Margin;
  final double v1HighMarginScore;
  final double v1HighMargin;
  final double v2StrongCandidateScore;
  final double v1StrongCandidateScore;

  /// Balanced default calibrated for DINOv3 PCA-160 embeddings.
  static const standard = MatchThresholdProfile(
    v2Score: 0.72,
    v2Margin: 0.08,
    v2HighMarginScore: 0.60,
    v2HighMargin: 0.16,
    v1Score: 0.78,
    v1Margin: 0.05,
    v1HighMarginScore: 0.72,
    v1HighMargin: 0.09,
  );

  /// Stricter profile for dense/dark catalogs with many similar artworks.
  static const strict = MatchThresholdProfile(
    v2Score: 0.74,
    v2Margin: 0.10,
    v2HighMarginScore: 0.64,
    v2HighMargin: 0.18,
    v1Score: 0.82,
    v1Margin: 0.06,
    v1HighMarginScore: 0.77,
    v1HighMargin: 0.10,
  );

  /// Relaxed profile when the user has pre-locked a specific set/series/shelf.
  static const groupLocked = MatchThresholdProfile(
    v2Score: 0.68,
    v2Margin: 0.06,
    v2HighMarginScore: 0.58,
    v2HighMargin: 0.14,
    v1Score: 0.74,
    v1Margin: 0.05,
    v1HighMarginScore: 0.80,
    v1HighMargin: 0.03,
  );
}

/// Ranked candidate from an on-device visual vector search.
class VisualIndexMatch {
  const VisualIndexMatch({
    required this.item,
    required this.score,
    this.marginOverSecond = 0.0,
    this.hasSameNameCompetitor = false,
    this.isNeuralV2 = false,
  });

  final VisualIndexItem item;
  final double score;

  /// Score lead over the best candidate with a **different** item name so
  /// identical-artwork reprints/pressings never block instant-lock detection.
  final double marginOverSecond;

  /// True when another catalog entry sharing the exact same name sits within
  /// `0.06` score (e.g. vinyl reissues, comic reprints, TCG reprints), signaling
  /// that secondary OCR/barcode confirmation should disambiguate edition.
  final bool hasSameNameCompetitor;

  /// True when matched in a PCA-centered MVIX v2 neural embedding space.
  final bool isNeuralV2;

  bool isInstantLock([MatchThresholdProfile profile = MatchThresholdProfile.standard]) {
    if (isNeuralV2) {
      return (score >= profile.v2Score && marginOverSecond >= profile.v2Margin) ||
          (score >= profile.v2HighMarginScore &&
              marginOverSecond >= profile.v2HighMargin);
    }
    return (score >= profile.v1Score && marginOverSecond >= profile.v1Margin) ||
        (score >= profile.v1HighMarginScore &&
            marginOverSecond >= profile.v1HighMargin);
  }

  bool isStrongCandidate([
    MatchThresholdProfile profile = MatchThresholdProfile.standard,
  ]) {
    return isNeuralV2
        ? score >= profile.v2StrongCandidateScore
        : score >= profile.v1StrongCandidateScore;
  }

  bool shouldConfirmSecondaryId({double? minSkipScoreOverride}) {
    final minSkip = minSkipScoreOverride ?? (isNeuralV2 ? 0.78 : 0.85);
    return hasSameNameCompetitor || score < minSkip;
  }
}

/// Decoded header metadata from a 16-byte MVIX binary preamble.
class MvixHeader {
  const MvixHeader({
    required this.version,
    required this.dim,
    required this.count,
    required this.metaLen,
  });

  final int version;
  final int dim;
  final int count;
  final int metaLen;
}

/// Decoded binary MVIX v1/v2/v3 vector index payload.
class ParsedMvixIndex {
  const ParsedMvixIndex({
    required this.version,
    required this.dim,
    required this.backboneEpoch,
    required this.rawDim,
    required this.fullFrame,
    required this.pcaMean,
    required this.pcaProj,
    required this.items,
    required this.embeddings,
  });

  final int version;
  final int dim;
  final int backboneEpoch;
  final int rawDim;
  final bool fullFrame;
  final Float32List? pcaMean;
  final Float32List? pcaProj;
  final List<VisualIndexItem> items;
  final Int8List embeddings;

  bool get isNeuralV2 => version == 2 && pcaMean != null && pcaProj != null;
}

/// Binary MVIX v1/v2/v3 codec, PCA projection/quantization, cosine similarity,
/// calibrated scoring, duplicate-aware margin ranking, and shard merging.
abstract final class MvixCodec {
  static const int defaultDim = 160;
  static const int _magicM = 0x4D;
  static const int _magicV = 0x56;
  static const int _magicI = 0x49;
  static const int _magicX = 0x58;

  /// Fast O(1) 16-byte MVIX header validation without decoding JSON or floats.
  static MvixHeader? readHeader(Uint8List bytes, {int? expectedDim}) {
    if (bytes.length < 16) return null;
    if (bytes[0] != _magicM ||
        bytes[1] != _magicV ||
        bytes[2] != _magicI ||
        bytes[3] != _magicX) {
      return null;
    }
    final bd = ByteData.sublistView(bytes);
    final version = bd.getUint16(4, Endian.little);
    final fileDim = bd.getUint16(6, Endian.little);
    final count = bd.getUint32(8, Endian.little);
    final metaLen = bd.getUint32(12, Endian.little);
    if ((version != 1 && version != 2 && version != 3) ||
        fileDim <= 0 ||
        (expectedDim != null && fileDim != expectedDim) ||
        count <= 0 ||
        bytes.length < 16 + metaLen) {
      return null;
    }
    return MvixHeader(
      version: version,
      dim: fileDim,
      count: count,
      metaLen: metaLen,
    );
  }

  /// Fast O(1) reader for `backboneEpoch` (bits `1..15` of MVIX v2 flags).
  static int? readV2BackboneEpoch(Uint8List bytes) {
    final header = readHeader(bytes);
    if (header == null || header.version != 2) return null;
    final flagsOffset = 16 + header.metaLen + 2;
    if (bytes.length < flagsOffset + 2) return null;
    final bd = ByteData.sublistView(bytes);
    final flags = bd.getUint16(flagsOffset, Endian.little);
    final rawEpoch = flags >> 1;
    return rawEpoch == 0 ? 1 : rawEpoch;
  }

  /// Decodes a binary MVIX v1, v2, or v3 payload into items + Int8 embeddings.
  static ParsedMvixIndex? parseBytes(Uint8List bytes, {int? expectedDim}) {
    final header = readHeader(bytes, expectedDim: expectedDim);
    if (header == null) return null;

    final bd = ByteData.sublistView(bytes);
    const metaStart = 16;
    final metaEnd = metaStart + header.metaLen;

    var rawDim = 0;
    var backboneEpoch = 1;
    var fullFrame = false;
    Float32List? pcaMean;
    Float32List? pcaProj;
    var embStart = metaEnd;

    if (header.version == 2) {
      if (bytes.length < metaEnd + 4) return null;
      rawDim = bd.getUint16(metaEnd, Endian.little);
      final flags = bd.getUint16(metaEnd + 2, Endian.little);
      fullFrame = (flags & 1) != 0;
      final encodedEpoch = flags >> 1;
      backboneEpoch = encodedEpoch == 0 ? 1 : encodedEpoch;
      if (rawDim <= 0) return null;

      final meanBytes = rawDim * 4;
      final projBytes = header.dim * rawDim * 4;
      final pcaStart = metaEnd + 4;
      embStart = pcaStart + meanBytes + projBytes;
      if (bytes.length < embStart) return null;

      pcaMean = Float32List(rawDim);
      for (var i = 0; i < rawDim; i++) {
        pcaMean[i] = bd.getFloat32(pcaStart + i * 4, Endian.little);
      }
      final projCount = header.dim * rawDim;
      pcaProj = Float32List(projCount);
      final projOff = pcaStart + meanBytes;
      for (var i = 0; i < projCount; i++) {
        pcaProj[i] = bd.getFloat32(projOff + i * 4, Endian.little);
      }
    }

    final embBytesLen = header.count * header.dim;
    if (bytes.length < embStart + embBytesLen) return null;

    final List<dynamic> rawMeta;
    try {
      final decoded = json.decode(utf8.decode(bytes.sublist(metaStart, metaEnd)));
      if (decoded is! List<dynamic> || decoded.length < header.count) return null;
      rawMeta = decoded;
    } on FormatException {
      return null;
    }

    final items = List<VisualIndexItem>.generate(header.count, (i) {
      final row = rawMeta[i];
      if (row is! List<dynamic>) {
        return const VisualIndexItem(id: '', name: '');
      }
      return VisualIndexItem.fromCompactRow(row);
    }, growable: false);

    final embCopy = Int8List(embBytesLen);
    final rawEmb =
        bytes.buffer.asInt8List(bytes.offsetInBytes + embStart, embBytesLen);
    embCopy.setAll(0, rawEmb);

    return ParsedMvixIndex(
      version: header.version,
      dim: header.dim,
      backboneEpoch: backboneEpoch,
      rawDim: rawDim,
      fullFrame: fullFrame,
      pcaMean: pcaMean,
      pcaProj: pcaProj,
      items: items,
      embeddings: embCopy,
    );
  }

  /// Encodes items, PCA parameters, and Int8 embeddings into binary MVIX v2.
  static Uint8List encodeV2Bytes({
    required List<VisualIndexItem> items,
    required List<Int8List> embeddings,
    required Float32List pcaMean,
    required Float32List pcaProj,
    int dim = defaultDim,
    bool fullFrame = true,
    int backboneEpoch = 1,
  }) {
    if (items.length != embeddings.length) {
      throw ArgumentError('items and embeddings must have identical length');
    }
    final rawDim = pcaMean.length;
    if (pcaProj.length != dim * rawDim) {
      throw ArgumentError(
        'pcaProj length (${pcaProj.length}) must equal dim * rawDim (${dim * rawDim})',
      );
    }
    final metas = [for (final item in items) item.toCompactRow()];
    final metaBytes = utf8.encode(json.encode(metas));
    final meanBytes = rawDim * 4;
    final projBytes = dim * rawDim * 4;
    final totalLen =
        16 + metaBytes.length + 4 + meanBytes + projBytes + items.length * dim;
    final out = Uint8List(totalLen);
    out[0] = _magicM;
    out[1] = _magicV;
    out[2] = _magicI;
    out[3] = _magicX;
    final bd = ByteData.sublistView(out);
    bd.setUint16(4, 2, Endian.little);
    bd.setUint16(6, dim, Endian.little);
    bd.setUint32(8, items.length, Endian.little);
    bd.setUint32(12, metaBytes.length, Endian.little);
    out.setRange(16, 16 + metaBytes.length, metaBytes);

    final v2Start = 16 + metaBytes.length;
    final safeEpoch = backboneEpoch.clamp(1, 32767);
    final flags = (fullFrame ? 1 : 0) | (safeEpoch << 1);
    bd.setUint16(v2Start, rawDim, Endian.little);
    bd.setUint16(v2Start + 2, flags, Endian.little);

    var off = v2Start + 4;
    for (var i = 0; i < rawDim; i++) {
      bd.setFloat32(off, pcaMean[i], Endian.little);
      off += 4;
    }
    for (var i = 0; i < dim * rawDim; i++) {
      bd.setFloat32(off, pcaProj[i], Endian.little);
      off += 4;
    }
    for (final emb in embeddings) {
      if (emb.length != dim) {
        throw ArgumentError('Each embedding must have length $dim');
      }
      out.setRange(
        off,
        off + dim,
        emb.buffer.asUint8List(emb.offsetInBytes, dim),
      );
      off += dim;
    }
    return out;
  }

  /// Encodes items + descriptors to MVIX v1 (raw) or v3 (dynamic learned v2 vectors).
  static Uint8List encodeBytes(
    List<VisualIndexItem> items,
    List<Int8List> embeddings, {
    int version = 1,
    int dim = defaultDim,
  }) {
    if (version != 1 && version != 3) {
      throw ArgumentError('encodeBytes supports version 1 or 3; use encodeV2Bytes for v2');
    }
    if (items.length != embeddings.length) {
      throw ArgumentError('items and embeddings must have identical length');
    }
    final metas = [for (final item in items) item.toCompactRow()];
    final metaBytes = utf8.encode(json.encode(metas));
    final totalLen = 16 + metaBytes.length + items.length * dim;
    final out = Uint8List(totalLen);
    out[0] = _magicM;
    out[1] = _magicV;
    out[2] = _magicI;
    out[3] = _magicX;
    final bd = ByteData.sublistView(out);
    bd.setUint16(4, version, Endian.little);
    bd.setUint16(6, dim, Endian.little);
    bd.setUint32(8, items.length, Endian.little);
    bd.setUint32(12, metaBytes.length, Endian.little);
    out.setRange(16, 16 + metaBytes.length, metaBytes);

    var offset = 16 + metaBytes.length;
    for (final emb in embeddings) {
      if (emb.length != dim) {
        throw ArgumentError('Each embedding must have length $dim');
      }
      for (var j = 0; j < dim; j++) {
        out[offset + j] = emb[j] & 0xFF;
      }
      offset += dim;
    }
    return out;
  }

  /// Projects a raw neural embedding (`rawDim`) into PCA-centered, L2-normalized
  /// Int8 space (`targetDim`, scaled to `[-127 .. 127]`).
  static Int8List projectAndQuantize({
    required Float32List rawEmbedding,
    required Float32List pcaMean,
    required Float32List pcaProj,
    int targetDim = defaultDim,
  }) {
    final rawDim = pcaMean.length;
    if (rawEmbedding.length != rawDim || pcaProj.length != targetDim * rawDim) {
      throw ArgumentError('Dimension mismatch in PCA projection');
    }
    final centered = Float32List(rawDim);
    for (var i = 0; i < rawDim; i++) {
      final v = rawEmbedding[i];
      centered[i] = (v.isFinite ? v : 0.0) - pcaMean[i];
    }

    final projected = Float32List(targetDim);
    var normSq = 0.0;
    for (var r = 0; r < targetDim; r++) {
      final rowOff = r * rawDim;
      var sum = 0.0;
      for (var c = 0; c < rawDim; c++) {
        sum += pcaProj[rowOff + c] * centered[c];
      }
      projected[r] = sum;
      normSq += sum * sum;
    }

    final out = Int8List(targetDim);
    if (normSq <= 1e-12 || !normSq.isFinite) return out;
    final invNorm = 127.0 / sqrt(normSq);
    for (var r = 0; r < targetDim; r++) {
      out[r] = (projected[r] * invNorm).round().clamp(-127, 127);
    }
    return out;
  }

  /// Exact Int8 cosine similarity in `[-1.0 .. 1.0]`.
  static double int8CosineSimilarity(Int8List a, Int8List b) {
    final n = min(a.length, b.length);
    if (n == 0) return 0.0;
    var dot = 0.0;
    var normA = 0.0;
    var normB = 0.0;
    for (var i = 0; i < n; i++) {
      final av = a[i].toDouble();
      final bv = b[i].toDouble();
      dot += av * bv;
      normA += av * av;
      normB += bv * bv;
    }
    final denom = sqrt(normA * normB);
    if (denom <= 1e-9 || !denom.isFinite) return 0.0;
    return (dot / denom).clamp(-1.0, 1.0);
  }

  /// Monotonic calibration of PCA-centered neural cosine similarity into `[0.0 .. 1.0]`.
  static double calibrateNeuralSimilarity(double rawCosine) {
    if (!rawCosine.isFinite || rawCosine <= 0.0) return 0.0;
    if (rawCosine <= 0.45) {
      return (rawCosine / 0.45) * 0.50;
    }
    if (rawCosine <= 0.65) {
      return 0.50 + ((rawCosine - 0.45) / 0.20) * 0.28;
    }
    if (rawCosine <= 0.88) {
      return 0.78 + ((rawCosine - 0.65) / 0.23) * 0.18;
    }
    return (0.96 + ((rawCosine - 0.88) / 0.12) * 0.04).clamp(0.0, 1.0);
  }

  /// Deterministic 64-bit FNV-1a fingerprint over backbone epoch and PCA matrices
  /// so locally learned vectors auto-invalidate whenever the embedding space shifts.
  static String computePcaSpaceSignature({
    required int backboneEpoch,
    required int rawDim,
    required bool fullFrame,
    required Float32List? pcaMean,
    required Float32List? pcaProj,
  }) {
    if (pcaMean == null || pcaProj == null || rawDim <= 0) return '';
    var hash = 0xcbf29ce484222325;
    const prime = 0x100000001b3;
    void mixInt(int v) {
      for (var shift = 0; shift < 32; shift += 8) {
        hash ^= (v >> shift) & 0xFF;
        hash = (hash * prime) & 0x7fffffffffffffff;
      }
    }

    mixInt(backboneEpoch);
    mixInt(rawDim);
    mixInt(fullFrame ? 1 : 0);

    final meanBytes = pcaMean.buffer.asUint8List(
      pcaMean.offsetInBytes,
      pcaMean.lengthInBytes,
    );
    final meanStep = max(1, meanBytes.length ~/ 256);
    for (var i = 0; i < meanBytes.length; i += meanStep) {
      hash ^= meanBytes[i];
      hash = (hash * prime) & 0x7fffffffffffffff;
    }
    final projBytes = pcaProj.buffer.asUint8List(
      pcaProj.offsetInBytes,
      pcaProj.lengthInBytes,
    );
    final projStep = max(1, projBytes.length ~/ 1024);
    for (var i = 0; i < projBytes.length; i += projStep) {
      hash ^= projBytes[i];
      hash = (hash * prime) & 0x7fffffffffffffff;
    }
    return 'mvix-pca-e$backboneEpoch-${hash.toRadixString(16).padLeft(16, '0')}';
  }

  /// Ranks matches where top-1 `marginOverSecond` is measured against the best
  /// candidate with a **different** item name, while flagging same-name competitors.
  static List<VisualIndexMatch> buildMatchListWithDuplicateMargin(
    List<({VisualIndexItem item, double score})> sorted, {
    bool isNeuralV2 = false,
    double sameNameGapThreshold = 0.06,
  }) {
    if (sorted.isEmpty) return const [];
    final top = sorted.first;
    final topName = top.item.name.toLowerCase().trim();
    double? bestDifferentScore;
    var hasSameName = false;
    for (var i = 1; i < sorted.length; i++) {
      final candidate = sorted[i];
      if (candidate.item.name.toLowerCase().trim() == topName) {
        if ((top.score - candidate.score) < sameNameGapThreshold) {
          hasSameName = true;
        }
      } else {
        bestDifferentScore ??= candidate.score;
      }
    }
    final fallbackSecond = sorted.length >= 2 ? sorted[1].score : 0.0;
    final diffMargin = top.score - (bestDifferentScore ?? fallbackSecond);
    return List<VisualIndexMatch>.generate(sorted.length, (i) {
      final r = sorted[i];
      return VisualIndexMatch(
        item: r.item,
        score: r.score,
        marginOverSecond: i == 0 ? diffMargin : 0.0,
        hasSameNameCompetitor: i == 0 ? hasSameName : false,
        isNeuralV2: isNeuralV2,
      );
    }, growable: false);
  }

  /// Performs exact linear Int8 search across a parsed index (and optional
  /// dynamically learned items), returning the top [topK] calibrated matches.
  static List<VisualIndexMatch> searchTopK({
    required ParsedMvixIndex index,
    required Int8List queryEmbedding,
    int topK = 5,
    String? groupFilter,
    List<VisualIndexItem> dynamicItems = const [],
    List<Int8List> dynamicEmbeddings = const [],
  }) {
    if (queryEmbedding.length != index.dim || topK <= 0) return const [];
    final normalizedGroup = groupFilter?.trim().toUpperCase();
    final filterActive = normalizedGroup != null && normalizedGroup.isNotEmpty;
    final scored = <({VisualIndexItem item, double score})>[];

    double scoreVector(Int8List target) {
      final raw = int8CosineSimilarity(queryEmbedding, target);
      return index.isNeuralV2
          ? calibrateNeuralSimilarity(raw)
          : ((raw + 1.0) * 0.5).clamp(0.0, 1.0);
    }

    for (var i = 0; i < index.items.length; i++) {
      final item = index.items[i];
      if (filterActive && item.normalizedGroupKey != normalizedGroup) continue;
      final start = i * index.dim;
      final view = Int8List.sublistView(index.embeddings, start, start + index.dim);
      scored.add((item: item, score: scoreVector(view)));
    }

    final dynLen = min(dynamicItems.length, dynamicEmbeddings.length);
    for (var i = 0; i < dynLen; i++) {
      final item = dynamicItems[i];
      if (filterActive && item.normalizedGroupKey != normalizedGroup) continue;
      if (dynamicEmbeddings[i].length != index.dim) continue;
      scored.add((item: item, score: scoreVector(dynamicEmbeddings[i])));
    }

    scored.sort((a, b) => b.score.compareTo(a.score));
    final trimmed = scored.length > topK ? scored.sublist(0, topK) : scored;
    return buildMatchListWithDuplicateMargin(
      trimmed,
      isNeuralV2: index.isNeuralV2,
    );
  }

  static bool floatListsClose(Float32List? a, Float32List? b, {double eps = 1e-4}) {
    if (a == null && b == null) return true;
    if (a == null || b == null || a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if ((a[i] - b[i]).abs() > eps) return false;
    }
    return true;
  }

  /// Merges a compatible extra MVIX shard into a base [ParsedMvixIndex] with ID deduplication.
  static ({ParsedMvixIndex merged, int addedCount})? mergeShard({
    required ParsedMvixIndex base,
    required Uint8List shardBytes,
  }) {
    final shard = parseBytes(shardBytes, expectedDim: base.dim);
    if (shard == null) return null;
    if (shard.version != base.version ||
        shard.backboneEpoch != base.backboneEpoch ||
        shard.rawDim != base.rawDim ||
        shard.fullFrame != base.fullFrame ||
        !floatListsClose(base.pcaMean, shard.pcaMean) ||
        !floatListsClose(base.pcaProj, shard.pcaProj)) {
      return null;
    }

    final existingIds = <String>{for (final item in base.items) item.id};
    final newIndices = <int>[];
    for (var i = 0; i < shard.items.length; i++) {
      final id = shard.items[i].id;
      if (id.isEmpty || existingIds.contains(id)) continue;
      existingIds.add(id);
      newIndices.add(i);
    }
    if (newIndices.isEmpty) return null;

    final oldCount = base.items.length;
    final totalCount = oldCount + newIndices.length;
    final mergedItems = List<VisualIndexItem>.of(base.items, growable: true);
    final mergedEmb = Int8List(totalCount * base.dim);
    mergedEmb.setRange(0, base.embeddings.length, base.embeddings);

    for (var k = 0; k < newIndices.length; k++) {
      final srcIdx = newIndices[k];
      mergedItems.add(shard.items[srcIdx]);
      final dstOff = (oldCount + k) * base.dim;
      final srcOff = srcIdx * base.dim;
      mergedEmb.setRange(dstOff, dstOff + base.dim, shard.embeddings, srcOff);
    }

    return (
      merged: ParsedMvixIndex(
        version: base.version,
        dim: base.dim,
        backboneEpoch: base.backboneEpoch,
        rawDim: base.rawDim,
        fullFrame: base.fullFrame,
        pcaMean: base.pcaMean,
        pcaProj: base.pcaProj,
        items: List<VisualIndexItem>.unmodifiable(mergedItems),
        embeddings: mergedEmb,
      ),
      addedCount: newIndices.length,
    );
  }
}
