class AppRelease {
  const AppRelease({
    required this.tagName,
    required this.version,
    required this.name,
    required this.body,
    required this.htmlUrl,
    required this.apkDownloadUrl,
    required this.apkName,
    required this.apkSizeBytes,
    required this.publishedAt,
  });

  final String tagName;
  final String version;
  final String name;
  final String body;
  final String htmlUrl;
  final String? apkDownloadUrl;
  final String? apkName;
  final int? apkSizeBytes;
  final String publishedAt;

  String get downloadTargetUrl => apkDownloadUrl ?? htmlUrl;

  bool isNewerThan(String currentVersion) =>
      SemanticVersion.isNewer(latest: version, current: currentVersion);

  factory AppRelease.fromGitHubJson(Map<String, dynamic> json) {
    final tagName = (json['tag_name'] ?? '').toString().trim();
    final normalizedVersion = SemanticVersion.normalize(tagName);
    final rawAssets = json['assets'];

    String? apkUrl;
    String? apkName;
    int? apkSize;

    if (rawAssets is List) {
      for (final item in rawAssets) {
        if (item is! Map) continue;
        final name = (item['name'] ?? '').toString().trim();
        final url = (item['browser_download_url'] ?? '').toString().trim();
        if (name.toLowerCase().endsWith('.apk') && url.isNotEmpty) {
          apkUrl = url;
          apkName = name;
          apkSize = (item['size'] as num?)?.toInt();
          break;
        }
      }
    }

    return AppRelease(
      tagName: tagName,
      version: normalizedVersion,
      name: (json['name'] ?? tagName).toString().trim(),
      body: (json['body'] ?? '').toString().trim(),
      htmlUrl: (json['html_url'] ?? '').toString().trim(),
      apkDownloadUrl: apkUrl,
      apkName: apkName,
      apkSizeBytes: apkSize,
      publishedAt: (json['published_at'] ?? '').toString().trim(),
    );
  }
}

class SemanticVersion implements Comparable<SemanticVersion> {
  const SemanticVersion({
    required this.major,
    required this.minor,
    required this.patch,
    this.preRelease = '',
  });

  final int major;
  final int minor;
  final int patch;
  final String preRelease;

  static String normalize(String raw) {
    var cleaned = raw.trim();
    if (cleaned.startsWith('v') || cleaned.startsWith('V')) {
      cleaned = cleaned.substring(1);
    }
    final plusIdx = cleaned.indexOf('+');
    if (plusIdx >= 0) {
      cleaned = cleaned.substring(0, plusIdx);
    }
    return cleaned.trim();
  }

  static SemanticVersion? tryParse(String raw) {
    final cleaned = normalize(raw);
    if (cleaned.isEmpty) return null;
    final match = RegExp(
      r'^(\d+)(?:\.(\d+))?(?:\.(\d+))?(?:-([0-9A-Za-z.-]+))?$',
    ).firstMatch(cleaned);
    if (match == null) return null;

    return SemanticVersion(
      major: int.parse(match.group(1)!),
      minor: int.tryParse(match.group(2) ?? '0') ?? 0,
      patch: int.tryParse(match.group(3) ?? '0') ?? 0,
      preRelease: match.group(4) ?? '',
    );
  }

  static bool isNewer({required String latest, required String current}) {
    final latestParsed = tryParse(latest);
    final currentParsed = tryParse(current);
    if (latestParsed == null || currentParsed == null) {
      return normalize(latest) != normalize(current) &&
          normalize(latest).isNotEmpty;
    }
    return latestParsed.compareTo(currentParsed) > 0;
  }

  @override
  int compareTo(SemanticVersion other) {
    if (major != other.major) return major.compareTo(other.major);
    if (minor != other.minor) return minor.compareTo(other.minor);
    if (patch != other.patch) return patch.compareTo(other.patch);

    if (preRelease.isEmpty && other.preRelease.isNotEmpty) return 1;
    if (preRelease.isNotEmpty && other.preRelease.isEmpty) return -1;
    if (preRelease == other.preRelease) return 0;
    return preRelease.compareTo(other.preRelease);
  }
}
