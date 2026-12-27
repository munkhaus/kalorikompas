/// OWASP MASVS-NETWORK host allowlist & anti-downgrade policy for serverless
/// OTA visual vector index updates (Apple App Store Guideline 2.5.2 compliant:
/// strictly pure binary data vectors, never executable code).
class OtaHostPolicy {
  const OtaHostPolicy({
    required this.allowedHosts,
    this.hostPathPrefixes = const {},
    this.maxIndexBytes = 25 * 1024 * 1024,
    this.maxRedirects = 5,
  });

  /// Lowercase hostnames permitted to serve manifests, binaries, and redirect hops.
  final Set<String> allowedHosts;

  /// Optional per-host required lowercase path prefix (e.g. `{'github.com': '/org/repo/'}`).
  final Map<String, String> hostPathPrefixes;

  final int maxIndexBytes;
  final int maxRedirects;

  /// Validates that [uri] uses HTTPS on standard port 443 with no embedded
  /// credentials and matches [allowedHosts] (plus any required path prefix).
  bool isAllowedDownloadUri(Uri uri) {
    if (uri.scheme.toLowerCase() != 'https') return false;
    if (uri.userInfo.isNotEmpty) return false;
    if (uri.hasPort && uri.port != 443) return false;
    final host = uri.host.trim().toLowerCase();
    if (!allowedHosts.contains(host)) return false;
    final requiredPrefix = hostPathPrefixes[host];
    if (requiredPrefix != null && requiredPrefix.isNotEmpty) {
      if (!uri.path.toLowerCase().startsWith(requiredPrefix.toLowerCase())) {
        return false;
      }
    }
    return true;
  }
}

/// Validated metadata for one visual index catalog in an OTA manifest.
class VisualIndexOtaManifestEntry {
  const VisualIndexOtaManifestEntry({
    required this.version,
    required this.mvixVersion,
    required this.backboneEpoch,
    required this.itemCount,
    required this.sizeBytes,
    required this.sha256,
    required this.url,
  });

  final int version;
  final int mvixVersion;
  final int backboneEpoch;
  final int itemCount;
  final int sizeBytes;
  final String sha256;
  final Uri url;

  static final RegExp _sha256Re = RegExp(r'^[0-9a-f]{64}$');

  /// Defensively parses and validates a manifest entry against [policy].
  /// Accepts either `item_count` or legacy `card_count` keys.
  static VisualIndexOtaManifestEntry? tryParse(
    Object? raw, {
    required OtaHostPolicy policy,
  }) {
    if (raw is! Map) return null;
    final version = (raw['version'] as num?)?.toInt() ?? 0;
    final mvixVersion = (raw['mvix_version'] as num?)?.toInt() ?? 0;
    final backboneEpoch = (raw['backbone_epoch'] as num?)?.toInt() ?? 1;
    final itemCount =
        (raw['item_count'] as num?)?.toInt() ?? (raw['card_count'] as num?)?.toInt() ?? 0;
    final sizeBytes = (raw['size_bytes'] as num?)?.toInt() ?? 0;
    final sha256 = raw['sha256']?.toString().trim().toLowerCase() ?? '';
    final urlStr = raw['url']?.toString().trim() ?? '';
    final uri = Uri.tryParse(urlStr);

    if (version <= 0 ||
        mvixVersion != 2 ||
        backboneEpoch <= 0 ||
        itemCount <= 0 ||
        sizeBytes <= 0 ||
        sizeBytes > policy.maxIndexBytes ||
        !_sha256Re.hasMatch(sha256) ||
        uri == null ||
        !policy.isAllowedDownloadUri(uri)) {
      return null;
    }

    return VisualIndexOtaManifestEntry(
      version: version,
      mvixVersion: mvixVersion,
      backboneEpoch: backboneEpoch,
      itemCount: itemCount,
      sizeBytes: sizeBytes,
      sha256: sha256,
      url: uri,
    );
  }
}

/// Decision returned by [OtaUpdatePolicy.evaluateUpdate].
enum OtaUpdateVerdict {
  accept,
  rejectIncompatibleEpoch,
  rejectDowngrade,
  alreadyUpToDate,
}

/// Pure-Dart anti-downgrade & backbone-compatibility gate for OTA vector updates.
abstract final class OtaUpdatePolicy {
  static OtaUpdateVerdict evaluateUpdate({
    required VisualIndexOtaManifestEntry candidate,
    required int activeBackboneEpoch,
    required int bundledItemCount,
    int? installedOtaVersion,
    int installedOtaItemCount = 0,
  }) {
    if (candidate.backboneEpoch != activeBackboneEpoch) {
      return OtaUpdateVerdict.rejectIncompatibleEpoch;
    }
    final currentBestItems =
        bundledItemCount > installedOtaItemCount ? bundledItemCount : installedOtaItemCount;
    if (candidate.itemCount < currentBestItems) {
      return OtaUpdateVerdict.rejectDowngrade;
    }
    if (installedOtaVersion != null &&
        candidate.version <= installedOtaVersion &&
        candidate.itemCount <= installedOtaItemCount) {
      return OtaUpdateVerdict.alreadyUpToDate;
    }
    return OtaUpdateVerdict.accept;
  }
}
