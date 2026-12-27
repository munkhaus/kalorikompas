import 'dart:typed_data';

/// Pure-Dart 2D point (avoids `dart:ui` so vision math runs in pure Dart tests & isolates).
class Point2D {
  const Point2D(this.x, this.y);

  final double x;
  final double y;
}

/// 3x3 projective homography solver (`src -> dst`, 8 DoF with `h[8] = 1`) via
/// Gaussian elimination with partial pivoting for rectangular perspective unwarping
/// (trading cards, vinyl sleeves, comic covers, game boxes, receipts).
abstract final class HomographyMath {
  static List<double>? compute(List<Point2D> src, List<Point2D> dst) {
    if (src.length != 4 || dst.length != 4) return null;

    final m = List.generate(8, (_) => List<double>.filled(9, 0.0));
    for (var i = 0; i < 4; i++) {
      final x = src[i].x;
      final y = src[i].y;
      final u = dst[i].x;
      final v = dst[i].y;

      final r1 = i * 2;
      m[r1][0] = x;
      m[r1][1] = y;
      m[r1][2] = 1.0;
      m[r1][6] = -u * x;
      m[r1][7] = -u * y;
      m[r1][8] = u;

      final r2 = i * 2 + 1;
      m[r2][3] = x;
      m[r2][4] = y;
      m[r2][5] = 1.0;
      m[r2][6] = -v * x;
      m[r2][7] = -v * y;
      m[r2][8] = v;
    }

    for (var col = 0; col < 8; col++) {
      var pivot = col;
      for (var r = col + 1; r < 8; r++) {
        if (m[r][col].abs() > m[pivot][col].abs()) pivot = r;
      }
      if (m[pivot][col].abs() < 1e-9) return null;
      if (pivot != col) {
        final tmp = m[col];
        m[col] = m[pivot];
        m[pivot] = tmp;
      }
      final div = m[col][col];
      for (var c = col; c < 9; c++) {
        m[col][c] /= div;
      }
      for (var r = 0; r < 8; r++) {
        if (r == col) continue;
        final f = m[r][col];
        for (var c = col; c < 9; c++) {
          m[r][c] -= f * m[col][c];
        }
      }
    }
    return List<double>.generate(8, (i) => m[i][8], growable: false);
  }

  /// Applies an 8-element homography (`h[8] = 1`) to a point [p].
  static Point2D? transformPoint(List<double> h, Point2D p) {
    if (h.length < 8) return null;
    final denom = h[6] * p.x + h[7] * p.y + 1.0;
    if (denom.abs() < 1e-9 || !denom.isFinite) return null;
    final u = (h[0] * p.x + h[1] * p.y + h[2]) / denom;
    final v = (h[3] * p.x + h[4] * p.y + h[5]) / denom;
    return Point2D(u, v);
  }
}

/// Zero-dependency byte-level JPEG privacy sanitizer.
///
/// Losslessly strips APP1–APP15 (EXIF/GPS/XMP/IPTC/MakerNote) and COM comment
/// segments from JPEG byte streams so home GPS coordinates, camera serials,
/// and timestamps never leak into local vaults, PDF exports, or marketplace listings.
abstract final class JpegExifSanitizer {
  /// Returns `true` if [bytes] is a JPEG containing APP1–APP15 or COM metadata.
  static bool containsMetadata(Uint8List bytes) {
    if (bytes.length < 4 || bytes[0] != 0xFF || bytes[1] != 0xD8) {
      return false;
    }
    var i = 2;
    while (i + 1 < bytes.length) {
      if (bytes[i] != 0xFF) return false;
      while (i < bytes.length && bytes[i] == 0xFF) {
        i++;
      }
      if (i >= bytes.length) return false;
      final marker = bytes[i++];
      if (marker == 0xD9 || marker == 0xDA) return false;
      if (marker == 0x01 || (marker >= 0xD0 && marker <= 0xD8)) continue;
      if (i + 1 >= bytes.length) return false;
      final segLen = (bytes[i] << 8) | bytes[i + 1];
      if (segLen < 2 || i + segLen > bytes.length) return false;
      if ((marker >= 0xE1 && marker <= 0xEF) || marker == 0xFE) {
        return true;
      }
      i += segLen;
    }
    return false;
  }

  /// Losslessly removes APP1–APP15 and COM metadata segments while preserving
  /// JFIF (APP0), quantization/Huffman tables, frame headers, and entropy scan data.
  /// Non-JPEG inputs are returned unchanged.
  static Uint8List stripMetadataBytes(Uint8List bytes) {
    if (!containsMetadata(bytes)) return bytes;
    final out = BytesBuilder(copy: false);
    out.add(const [0xFF, 0xD8]);
    var i = 2;
    while (i < bytes.length) {
      if (bytes[i] != 0xFF) {
        out.add(bytes.sublist(i));
        break;
      }
      final markerStart = i;
      while (i < bytes.length && bytes[i] == 0xFF) {
        i++;
      }
      if (i >= bytes.length) {
        out.add(bytes.sublist(markerStart));
        break;
      }
      final marker = bytes[i++];
      if (marker == 0xDA) {
        out.add(bytes.sublist(markerStart));
        break;
      }
      if (marker == 0xD9) {
        out.add(const [0xFF, 0xD9]);
        break;
      }
      if (marker == 0x01 || (marker >= 0xD0 && marker <= 0xD8)) {
        out.add([0xFF, marker]);
        continue;
      }
      if (i + 1 >= bytes.length) {
        out.add(bytes.sublist(markerStart));
        break;
      }
      final segLen = (bytes[i] << 8) | bytes[i + 1];
      if (segLen < 2 || i + segLen > bytes.length) {
        out.add(bytes.sublist(markerStart));
        break;
      }
      final shouldDrop = (marker >= 0xE1 && marker <= 0xEF) || marker == 0xFE;
      if (!shouldDrop) {
        out.add([0xFF, marker]);
        out.add(bytes.sublist(i, i + segLen));
      }
      i += segLen;
    }
    return out.takeBytes();
  }
}
