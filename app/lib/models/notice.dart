import '../utils/date_formatter.dart';

class Notice {
  const Notice({
    required this.id,
    required this.title,
    this.cleanTitle = '',
    this.refNumber,
    this.noticeType = '',
    this.isCorrigendum = false,
    this.deadlineDate,
    required this.url,
    required this.region,
    required this.board,
    required this.boardName,
    required this.qualification,
    required this.qualifications,
    required this.category,
    required this.publishedDate,
    required this.publishedAt,
    required this.scrapedAt,
    required this.sourceSection,
    required this.extra,
  });

  final String id;
  final String title;
  final String cleanTitle;
  final String? refNumber;
  final String noticeType;
  final bool isCorrigendum;
  final String? deadlineDate;
  final String url;
  final String region;
  final String board;
  final String boardName;
  final String qualification;
  final List<String> qualifications;
  final String category;
  final String publishedDate;
  final String publishedAt;
  final String scrapedAt;
  final String sourceSection;
  final String extra;

  /// Human-readable headline with safe fallback to raw [title].
  String get displayTitle => cleanTitle.trim().isNotEmpty ? cleanTitle.trim() : title;

  /// Effective notice type badge label with safe fallback from [category].
  String get displayNoticeType {
    if (noticeType.trim().isNotEmpty) return noticeType.trim();
    if (isCorrigendum) return 'Corrigendum';
    return _fallbackNoticeType(category);
  }

  bool get hasDistinctRawTitle {
    final cleanNorm = displayTitle.trim();
    final rawNorm = title.trim();
    return rawNorm.isNotEmpty && rawNorm != cleanNorm;
  }

  List<String> get allQualifications {
    if (qualifications.isNotEmpty) return qualifications;
    if (qualification.isNotEmpty) return [qualification];
    return const ['general'];
  }

  bool get isPdf {
    final path = url.toLowerCase().split('?').first.split('#').first;
    return path.endsWith('.pdf');
  }

  String get sourceDomain {
    final uri = Uri.tryParse(url);
    if (uri == null || uri.host.isEmpty) return '';
    return uri.host.replaceFirst(RegExp(r'^www\.'), '');
  }

  DateTime? get effectiveDate => DateFormatter.parseNoticeDate(
        publishedAt: publishedAt,
        publishedDate: publishedDate,
        scrapedAt: scrapedAt,
      );

  DateTime? get parsedDeadlineDate {
    final raw = deadlineDate?.trim() ?? '';
    if (raw.isEmpty) return null;
    return DateFormatter.tryParseIsoOrDate(raw);
  }

  /// Returns non-negative days remaining until [deadlineDate], or null if unset/past.
  int? daysUntilDeadline({DateTime? now}) {
    final dl = parsedDeadlineDate;
    if (dl == null) return null;
    final refNow = now ?? DateTime.now();
    final today = DateTime(refNow.year, refNow.month, refNow.day);
    final targetDay = DateTime(dl.year, dl.month, dl.day);
    final diff = targetDay.difference(today).inDays;
    if (diff < 0) return null;
    return diff;
  }

  bool matchesSearch(String query) {
    final needle = query.trim().toLowerCase();
    if (needle.isEmpty) return true;
    return displayTitle.toLowerCase().contains(needle) ||
        title.toLowerCase().contains(needle) ||
        (refNumber?.toLowerCase().contains(needle) ?? false) ||
        displayNoticeType.toLowerCase().contains(needle) ||
        board.toLowerCase().contains(needle) ||
        boardName.toLowerCase().contains(needle) ||
        region.toLowerCase().contains(needle) ||
        extra.toLowerCase().contains(needle) ||
        category.toLowerCase().contains(needle) ||
        allQualifications.any((q) => q.toLowerCase().contains(needle));
  }

  static String _fallbackNoticeType(String category) {
    return switch (category.toLowerCase()) {
      'admit' => 'Admit Card',
      'result' => 'Result',
      'key' => 'Answer Key',
      'exam_date' => 'Exam Date',
      'vacancy' => 'Vacancy',
      _ => 'Notice',
    };
  }

  factory Notice.fromJson(Map<String, dynamic> json) {
    final rawQuals = json['qualifications'];
    final parsedQuals = <String>[];
    if (rawQuals is List) {
      for (final item in rawQuals) {
        final token = item.toString().trim().toLowerCase();
        if (token.isNotEmpty && !parsedQuals.contains(token)) {
          parsedQuals.add(token);
        }
      }
    }

    final primaryQual =
        (json['qualification'] ?? 'general').toString().trim().toLowerCase();
    if (parsedQuals.isEmpty) {
      parsedQuals.add(primaryQual.isEmpty ? 'general' : primaryQual);
    }

    final rawTitle = (json['title'] ?? '').toString().trim();
    final rawClean = (json['clean_title'] ?? '').toString().trim();
    final rawRef = json['ref_number']?.toString().trim();
    final category = (json['category'] ?? 'other').toString().trim().toLowerCase();
    final isCorrigendum = json['is_corrigendum'] == true;
    final rawNoticeType = (json['notice_type'] ?? '').toString().trim();
    final rawDeadline = json['deadline_date']?.toString().trim();

    return Notice(
      id: (json['id'] ?? '').toString(),
      title: rawTitle,
      cleanTitle: rawClean.isNotEmpty ? rawClean : rawTitle,
      refNumber: (rawRef != null && rawRef.isNotEmpty) ? rawRef : null,
      noticeType: rawNoticeType.isNotEmpty
          ? rawNoticeType
          : (isCorrigendum ? 'Corrigendum' : _fallbackNoticeType(category)),
      isCorrigendum: isCorrigendum,
      deadlineDate:
          (rawDeadline != null && rawDeadline.isNotEmpty) ? rawDeadline : null,
      url: (json['url'] ?? '').toString().trim(),
      region: (json['region'] ?? 'central').toString().trim().toLowerCase(),
      board: (json['board'] ?? '').toString().trim().toLowerCase(),
      boardName: (json['board_name'] ?? '').toString().trim(),
      qualification: primaryQual.isEmpty ? parsedQuals.first : primaryQual,
      qualifications: List.unmodifiable(parsedQuals),
      category: category,
      publishedDate: (json['published_date'] ?? '').toString().trim(),
      publishedAt: (json['published_at'] ?? '').toString().trim(),
      scrapedAt: (json['scraped_at'] ?? '').toString().trim(),
      sourceSection: (json['source_section'] ?? '').toString().trim(),
      extra: (json['extra'] ?? '').toString().trim(),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'clean_title': displayTitle,
        'ref_number': refNumber,
        'notice_type': displayNoticeType,
        'is_corrigendum': isCorrigendum,
        'deadline_date': deadlineDate,
        'url': url,
        'region': region,
        'board': board,
        'board_name': boardName,
        'qualification': qualification,
        'qualifications': qualifications,
        'category': category,
        'published_date': publishedDate,
        'published_at': publishedAt,
        'scraped_at': scrapedAt,
        'source_section': sourceSection,
        'extra': extra,
      };
}

class NoticesFeed {
  const NoticesFeed({
    required this.version,
    required this.updatedAt,
    required this.total,
    required this.maxNotices,
    required this.notices,
  });

  final int version;
  final String updatedAt;
  final int total;
  final int maxNotices;
  final List<Notice> notices;

  factory NoticesFeed.fromJson(Map<String, dynamic> json) {
    final rawList = json['notices'];
    final notices = <Notice>[];
    if (rawList is List) {
      for (final item in rawList) {
        if (item is Map<String, dynamic>) {
          final notice = Notice.fromJson(item);
          if (notice.id.isNotEmpty && notice.title.isNotEmpty) {
            notices.add(notice);
          }
        } else if (item is Map) {
          final notice = Notice.fromJson(Map<String, dynamic>.from(item));
          if (notice.id.isNotEmpty && notice.title.isNotEmpty) {
            notices.add(notice);
          }
        }
      }
    }

    return NoticesFeed(
      version: (json['version'] as num?)?.toInt() ?? 1,
      updatedAt: (json['updated_at'] ?? '').toString(),
      total: (json['total'] as num?)?.toInt() ?? notices.length,
      maxNotices: (json['max_notices'] as num?)?.toInt() ?? 300,
      notices: List.unmodifiable(notices),
    );
  }
}
