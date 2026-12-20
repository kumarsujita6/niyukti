enum NoticeDateBucket {
  today,
  thisWeek,
  earlier,
}

class DateFormatter {
  DateFormatter._();

  static const List<String> _months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  static DateTime? tryParseIsoOrDate(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    try {
      return DateTime.parse(trimmed).toLocal();
    } catch (_) {
      final dateMatch = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(trimmed);
      if (dateMatch != null) {
        return DateTime(
          int.parse(dateMatch.group(1)!),
          int.parse(dateMatch.group(2)!),
          int.parse(dateMatch.group(3)!),
        );
      }
      return null;
    }
  }

  static DateTime? parseNoticeDate({
    required String publishedAt,
    required String publishedDate,
    required String scrapedAt,
  }) {
    return tryParseIsoOrDate(publishedAt) ??
        tryParseIsoOrDate(publishedDate) ??
        tryParseIsoOrDate(scrapedAt);
  }

  static NoticeDateBucket bucketForNotice({
    required String publishedAt,
    required String publishedDate,
    required String scrapedAt,
    DateTime? now,
  }) {
    final refNow = now ?? DateTime.now();
    final dt = parseNoticeDate(
      publishedAt: publishedAt,
      publishedDate: publishedDate,
      scrapedAt: scrapedAt,
    );
    if (dt == null) return NoticeDateBucket.earlier;

    final today = DateTime(refNow.year, refNow.month, refNow.day);
    final noticeDay = DateTime(dt.year, dt.month, dt.day);
    final diffDays = today.difference(noticeDay).inDays;

    if (diffDays <= 0) return NoticeDateBucket.today;
    if (diffDays <= 6) return NoticeDateBucket.thisWeek;
    return NoticeDateBucket.earlier;
  }

  static String bucketLabel(NoticeDateBucket bucket) {
    return switch (bucket) {
      NoticeDateBucket.today => 'Today',
      NoticeDateBucket.thisWeek => 'This Week',
      NoticeDateBucket.earlier => 'Earlier',
    };
  }

  /// Format a notice's date cleanly (e.g., "2h ago", "Yesterday", "6d ago", or "16 Dec 2026").
  static String formatNoticeDate({
    required String publishedAt,
    required String publishedDate,
    required String scrapedAt,
    DateTime? now,
  }) {
    final refNow = now ?? DateTime.now();
    final dt = parseNoticeDate(
      publishedAt: publishedAt,
      publishedDate: publishedDate,
      scrapedAt: scrapedAt,
    );
    if (dt == null) return publishedDate.isNotEmpty ? publishedDate : 'Recent';

    final today = DateTime(refNow.year, refNow.month, refNow.day);
    final noticeDay = DateTime(dt.year, dt.month, dt.day);
    final diffDays = today.difference(noticeDay).inDays;

    if (diffDays == 0) {
      if (publishedAt.isNotEmpty) {
        final diff = refNow.difference(dt);
        if (diff.inMinutes >= 0 && diff.inMinutes < 60) {
          return diff.inMinutes <= 1 ? 'Just now' : '${diff.inMinutes}m ago';
        }
        if (diff.inHours >= 1 && diff.inHours < 24) {
          return '${diff.inHours}h ago';
        }
      }
      return 'Today';
    }
    if (diffDays == 1) return 'Yesterday';
    if (diffDays > 1 && diffDays <= 6) return '${diffDays}d ago';

    return '${dt.day.toString().padLeft(2, '0')} ${_months[dt.month - 1]} ${dt.year}';
  }

  static String formatIsoDateReadable(String raw) {
    final dt = tryParseIsoOrDate(raw);
    if (dt == null) return raw;
    return '${dt.day.toString().padLeft(2, '0')} ${_months[dt.month - 1]} ${dt.year}';
  }

  static String? formatDeadlinePill(int? daysRemaining) {
    if (daysRemaining == null || daysRemaining < 0) return null;
    if (daysRemaining == 0) return 'Ends today';
    return 'Ends in ${daysRemaining}d';
  }

  static String formatSyncTimestamp(String raw, {DateTime? now}) {
    final dt = tryParseIsoOrDate(raw);
    if (dt == null) return 'Not synced yet';
    final refNow = now ?? DateTime.now();
    final diff = refNow.difference(dt);
    if (diff.inSeconds >= 0 && diff.inMinutes < 1) return 'Just now';
    if (diff.inMinutes >= 1 && diff.inMinutes < 60) {
      return '${diff.inMinutes}m ago';
    }
    if (diff.inHours >= 1 && diff.inHours < 24) {
      return '${diff.inHours}h ago';
    }
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    return '${dt.day.toString().padLeft(2, '0')} ${_months[dt.month - 1]} $hh:$mm';
  }
}
