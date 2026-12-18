import '../utils/date_formatter.dart';

class Notice {
  const Notice({
    required this.id,
    required this.title,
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

  List<String> get allQualifications {
    if (qualifications.isNotEmpty) return qualifications;
    if (qualification.isNotEmpty) return [qualification];
    return const ['general'];
  }

  bool get isPdf {
    final path = url.toLowerCase().split('?').first.split('#').first;
    return path.endsWith('.pdf');
  }

  DateTime? get effectiveDate =>
      DateFormatter.parseNoticeDate(
        publishedAt: publishedAt,
        publishedDate: publishedDate,
        scrapedAt: scrapedAt,
      );

  bool matchesSearch(String query) {
    final needle = query.trim().toLowerCase();
    if (needle.isEmpty) return true;
    return title.toLowerCase().contains(needle) ||
        board.toLowerCase().contains(needle) ||
        boardName.toLowerCase().contains(needle) ||
        region.toLowerCase().contains(needle) ||
        extra.toLowerCase().contains(needle) ||
        category.toLowerCase().contains(needle) ||
        allQualifications.any((q) => q.toLowerCase().contains(needle));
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

    return Notice(
      id: (json['id'] ?? '').toString(),
      title: (json['title'] ?? '').toString().trim(),
      url: (json['url'] ?? '').toString().trim(),
      region: (json['region'] ?? 'central').toString().trim().toLowerCase(),
      board: (json['board'] ?? '').toString().trim().toLowerCase(),
      boardName: (json['board_name'] ?? '').toString().trim(),
      qualification: primaryQual.isEmpty ? parsedQuals.first : primaryQual,
      qualifications: List.unmodifiable(parsedQuals),
      category: (json['category'] ?? 'other').toString().trim().toLowerCase(),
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
