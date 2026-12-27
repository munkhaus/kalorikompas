import 'dart:typed_data';
import 'package:kit_vision_index/kit_vision_index.dart';
import 'package:test/test.dart';

void main() {
  group('MvixCodec v2 round-trip, PCA projection & search', () {
    test('encodes, parses, projects, searches, and merges MVIX v2 shards', () {
      const dim = 4;
      const rawDim = 4;
      final pcaMean = Float32List.fromList([0.0, 0.0, 0.0, 0.0]);
      // Identity 4x4 projection matrix
      final pcaProj = Float32List.fromList([
        1, 0, 0, 0,
        0, 1, 0, 0,
        0, 0, 1, 0,
        0, 0, 0, 1,
      ]);

      const items = [
        VisualIndexItem(
          id: 'vinyl-001',
          name: 'Kind of Blue',
          code: 'CS 8163',
          groupCode: 'COLUMBIA',
          groupName: 'Columbia Records',
        ),
        VisualIndexItem(
          id: 'vinyl-002',
          name: 'Kind of Blue',
          code: 'CL 1355',
          groupCode: 'COLUMBIA',
          groupName: 'Columbia Records (Mono)',
        ),
        VisualIndexItem(
          id: 'vinyl-003',
          name: 'Dark Side of the Moon',
          code: 'SHVL 804',
          groupCode: 'HARVEST',
          groupName: 'Harvest Records',
        ),
      ];

      final emb1 = MvixCodec.projectAndQuantize(
        rawEmbedding: Float32List.fromList([1.0, 0.0, 0.0, 0.0]),
        pcaMean: pcaMean,
        pcaProj: pcaProj,
        targetDim: dim,
      );
      final emb2 = MvixCodec.projectAndQuantize(
        rawEmbedding: Float32List.fromList([0.99, 0.14, 0.0, 0.0]),
        pcaMean: pcaMean,
        pcaProj: pcaProj,
        targetDim: dim,
      );
      final emb3 = MvixCodec.projectAndQuantize(
        rawEmbedding: Float32List.fromList([0.0, 0.0, 1.0, 0.0]),
        pcaMean: pcaMean,
        pcaProj: pcaProj,
        targetDim: dim,
      );

      final bytes = MvixCodec.encodeV2Bytes(
        items: items,
        embeddings: [emb1, emb2, emb3],
        pcaMean: pcaMean,
        pcaProj: pcaProj,
        dim: dim,
        backboneEpoch: 3,
      );

      expect(MvixCodec.readV2BackboneEpoch(bytes), 3);
      final parsed = MvixCodec.parseBytes(bytes, expectedDim: dim);
      expect(parsed, isNotNull);
      expect(parsed!.isNeuralV2, isTrue);
      expect(parsed.backboneEpoch, 3);
      expect(parsed.items.length, 3);

      // Duplicate-name margin: vinyl-002 shares name "Kind of Blue", so margin
      // must be measured against vinyl-003 while flagging hasSameNameCompetitor.
      final matches = MvixCodec.searchTopK(
        index: parsed,
        queryEmbedding: emb1,
        topK: 3,
      );
      expect(matches.first.item.id, 'vinyl-001');
      expect(matches.first.hasSameNameCompetitor, isTrue);
      expect(matches.first.marginOverSecond, greaterThan(0.5));
      expect(matches.first.isInstantLock(), isTrue);
      expect(matches.first.shouldConfirmSecondaryId(), isTrue);

      // Group filter isolates Harvest Records
      final harvestOnly = MvixCodec.searchTopK(
        index: parsed,
        queryEmbedding: emb3,
        groupFilter: 'HARVEST',
      );
      expect(harvestOnly.length, 1);
      expect(harvestOnly.first.item.id, 'vinyl-003');

      // Shard merge deduplicates existing IDs and adds new entries
      final shardBytes = MvixCodec.encodeV2Bytes(
        items: const [
          VisualIndexItem(id: 'vinyl-001', name: 'Kind of Blue'),
          VisualIndexItem(
            id: 'vinyl-004',
            name: 'Rumours',
            code: 'BSK 3010',
            groupCode: 'WB',
          ),
        ],
        embeddings: [emb1, emb3],
        pcaMean: pcaMean,
        pcaProj: pcaProj,
        dim: dim,
        backboneEpoch: 3,
      );
      final merged = MvixCodec.mergeShard(base: parsed, shardBytes: shardBytes);
      expect(merged, isNotNull);
      expect(merged!.addedCount, 1);
      expect(merged.merged.items.length, 4);

      // PCA signature changes deterministically if backbone epoch changes
      final sigA = MvixCodec.computePcaSpaceSignature(
        backboneEpoch: 3,
        rawDim: rawDim,
        fullFrame: true,
        pcaMean: pcaMean,
        pcaProj: pcaProj,
      );
      final sigB = MvixCodec.computePcaSpaceSignature(
        backboneEpoch: 4,
        rawDim: rawDim,
        fullFrame: true,
        pcaMean: pcaMean,
        pcaProj: pcaProj,
      );
      expect(sigA, isNotEmpty);
      expect(sigA, isNot(equals(sigB)));
    });
  });

  group('OtaHostPolicy & OtaUpdatePolicy', () {
    const policy = OtaHostPolicy(
      allowedHosts: {'example.com', 'github.com'},
      hostPathPrefixes: {'github.com': '/munkhaus/app/'},
    );

    test('enforces HTTPS allowlist, path prefixes, and anti-downgrade', () {
      expect(
        policy.isAllowedDownloadUri(Uri.parse('https://example.com/idx.bin')),
        isTrue,
      );
      expect(
        policy.isAllowedDownloadUri(
          Uri.parse('https://github.com/munkhaus/app/releases/download/v1/idx.bin'),
        ),
        isTrue,
      );
      expect(
        policy.isAllowedDownloadUri(Uri.parse('https://evil.com/idx.bin')),
        isFalse,
      );
      expect(
        policy.isAllowedDownloadUri(Uri.parse('https://github.com/other/repo/idx.bin')),
        isFalse,
      );
      expect(
        policy.isAllowedDownloadUri(Uri.parse('https://user:pass@example.com/idx.bin')),
        isFalse,
      );

      final entry = VisualIndexOtaManifestEntry.tryParse(
        {
          'version': 5,
          'mvix_version': 2,
          'backbone_epoch': 2,
          'item_count': 12000,
          'size_bytes': 2000000,
          'sha256': 'a' * 64,
          'url': 'https://example.com/v5.bin',
        },
        policy: policy,
      );
      expect(entry, isNotNull);

      expect(
        OtaUpdatePolicy.evaluateUpdate(
          candidate: entry!,
          activeBackboneEpoch: 2,
          bundledItemCount: 10000,
        ),
        OtaUpdateVerdict.accept,
      );
      expect(
        OtaUpdatePolicy.evaluateUpdate(
          candidate: entry,
          activeBackboneEpoch: 3,
          bundledItemCount: 10000,
        ),
        OtaUpdateVerdict.rejectIncompatibleEpoch,
      );
      expect(
        OtaUpdatePolicy.evaluateUpdate(
          candidate: entry,
          activeBackboneEpoch: 2,
          bundledItemCount: 15000,
        ),
        OtaUpdateVerdict.rejectDowngrade,
      );
    });
  });

  group('HomographyMath & JpegExifSanitizer', () {
    test('solves exact projective transform and strips JPEG EXIF/COM segments', () {
      final h = HomographyMath.compute(
        const [Point2D(0, 0), Point2D(10, 0), Point2D(10, 20), Point2D(0, 20)],
        const [Point2D(0, 0), Point2D(20, 0), Point2D(20, 40), Point2D(0, 40)],
      );
      expect(h, isNotNull);
      final mapped = HomographyMath.transformPoint(h!, const Point2D(5, 10));
      expect(mapped!.x, closeTo(10.0, 1e-6));
      expect(mapped.y, closeTo(20.0, 1e-6));

      // Minimal synthetic JPEG: SOI + APP0 (keep) + APP1 EXIF (strip) + COM (strip) + SOS + EOI
      final jpegWithExif = Uint8List.fromList([
        0xFF, 0xD8, // SOI
        0xFF, 0xE0, 0x00, 0x04, 0x01, 0x02, // APP0 (JFIF)
        0xFF, 0xE1, 0x00, 0x06, 0x45, 0x78, 0x69, 0x66, // APP1 (Exif)
        0xFF, 0xFE, 0x00, 0x04, 0x48, 0x69, // COM
        0xFF, 0xDA, 0x00, 0x02, 0xAA, 0xBB, // SOS + entropy bytes
        0xFF, 0xD9, // EOI
      ]);
      expect(JpegExifSanitizer.containsMetadata(jpegWithExif), isTrue);
      final cleaned = JpegExifSanitizer.stripMetadataBytes(jpegWithExif);
      expect(JpegExifSanitizer.containsMetadata(cleaned), isFalse);
      // APP0 and SOS bytes remain intact
      expect(cleaned.length, lessThan(jpegWithExif.length));
      expect(cleaned[2], 0xFF);
      expect(cleaned[3], 0xE0);
    });
  });

  group('PersonalVisualMemoryIndex', () {
    test('learns, sharpens via EMA, and matches personal items offline', () {
      final index = PersonalVisualMemoryIndex<String>();
      index.remember(
        id: 'oatmeal',
        label: 'Morning Oatmeal',
        payload: '350 kcal',
        rawEmbedding: [1.0, 0.0, 0.0, 0.0],
      );
      index.remember(
        id: 'oatmeal',
        label: 'Morning Oatmeal',
        payload: '360 kcal',
        rawEmbedding: [0.9, 0.1, 0.0, 0.0],
      );
      expect(index.signatures.single.timesObserved, 2);
      final hits = index.match([0.95, 0.05, 0.0, 0.0], minSimilarity: 0.9);
      expect(hits.length, 1);
      expect(hits.first.signature.payload, '360 kcal');
    });
  });
}
