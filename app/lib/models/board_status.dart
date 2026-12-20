class BoardHealth {
  const BoardHealth({
    required this.board,
    required this.boardName,
    required this.region,
    required this.url,
    required this.status,
    required this.healthy,
    required this.lastChecked,
    required this.lastSuccess,
    this.lastErrorAt,
    required this.noticesFetched,
    required this.newNotices,
    required this.durationMs,
    required this.sslFallback,
    required this.error,
  });

  final String board;
  final String boardName;
  final String region;
  final String url;
  final String status;
  final bool healthy;
  final String lastChecked;
  final String? lastSuccess;
  final String? lastErrorAt;
  final int noticesFetched;
  final int newNotices;
  final int durationMs;
  final bool sslFallback;
  final String? error;

  String get shortError {
    final raw = error?.trim() ?? '';
    if (raw.isEmpty) return 'Portal temporarily unreachable';
    if (raw.contains('ConnectTimeout') || raw.contains('timed out')) {
      return 'Connection timed out';
    }
    if (raw.contains('SSLError')) {
      return 'SSL handshake error';
    }
    final colonIdx = raw.indexOf(':');
    if (colonIdx > 0 && colonIdx < 32) {
      return raw.substring(0, colonIdx);
    }
    return raw.length > 72 ? '${raw.substring(0, 69)}...' : raw;
  }

  factory BoardHealth.fromJson(String key, Map<String, dynamic> json) {
    return BoardHealth(
      board: (json['board'] ?? key).toString().trim().toLowerCase(),
      boardName: (json['board_name'] ?? key.toUpperCase()).toString().trim(),
      region: (json['region'] ?? 'central').toString().trim().toLowerCase(),
      url: (json['url'] ?? '').toString().trim(),
      status: (json['status'] ?? 'unknown').toString().trim().toLowerCase(),
      healthy: json['healthy'] == true,
      lastChecked: (json['last_checked'] ?? '').toString().trim(),
      lastSuccess: json['last_success']?.toString().trim(),
      lastErrorAt: json['last_error_at']?.toString().trim(),
      noticesFetched: (json['notices_fetched'] as num?)?.toInt() ?? 0,
      newNotices: (json['new_notices'] as num?)?.toInt() ?? 0,
      durationMs: (json['duration_ms'] as num?)?.toInt() ?? 0,
      sslFallback: json['ssl_fallback'] == true,
      error: json['error']?.toString(),
    );
  }
}

class PortalHealthSummary {
  const PortalHealthSummary({
    required this.version,
    required this.lastChecked,
    required this.overallStatus,
    required this.healthyBoards,
    required this.totalBoards,
    required this.totalNoticesStored,
    required this.newNoticesFound,
    required this.boards,
  });

  final int version;
  final String lastChecked;
  final String overallStatus;
  final int healthyBoards;
  final int totalBoards;
  final int totalNoticesStored;
  final int newNoticesFound;
  final Map<String, BoardHealth> boards;

  List<BoardHealth> get unhealthyBoards =>
      boards.values.where((b) => !b.healthy).toList(growable: false);

  bool get hasUnreachableBoards => unhealthyBoards.isNotEmpty;

  factory PortalHealthSummary.fromJson(Map<String, dynamic> json) {
    final parsedBoards = <String, BoardHealth>{};
    final rawBoards = json['boards'];
    if (rawBoards is Map) {
      for (final entry in rawBoards.entries) {
        final key = entry.key.toString().trim().toLowerCase();
        if (entry.value is Map<String, dynamic>) {
          parsedBoards[key] =
              BoardHealth.fromJson(key, entry.value as Map<String, dynamic>);
        } else if (entry.value is Map) {
          parsedBoards[key] = BoardHealth.fromJson(
            key,
            Map<String, dynamic>.from(entry.value as Map),
          );
        }
      }
    }

    return PortalHealthSummary(
      version: (json['version'] as num?)?.toInt() ?? 1,
      lastChecked: (json['last_checked'] ?? '').toString().trim(),
      overallStatus:
          (json['overall_status'] ?? 'ok').toString().trim().toLowerCase(),
      healthyBoards: (json['healthy_boards'] as num?)?.toInt() ??
          parsedBoards.values.where((b) => b.healthy).length,
      totalBoards:
          (json['total_boards'] as num?)?.toInt() ?? parsedBoards.length,
      totalNoticesStored:
          (json['total_notices_stored'] as num?)?.toInt() ?? 0,
      newNoticesFound: (json['new_notices_found'] as num?)?.toInt() ?? 0,
      boards: Map.unmodifiable(parsedBoards),
    );
  }
}
