import '../models/board_status.dart';
import '../models/notice.dart';

class RegionMeta {
  const RegionMeta({
    required this.id,
    required this.name,
    required this.subtitle,
  });

  final String id;
  final String name;
  final String subtitle;
}

class BoardMeta {
  const BoardMeta({
    required this.id,
    required this.shortName,
    required this.fullName,
    required this.regionId,
  });

  final String id;
  final String shortName;
  final String fullName;
  final String regionId;
}

class RegionBoardsGroup {
  const RegionBoardsGroup({
    required this.region,
    required this.boards,
  });

  final RegionMeta region;
  final List<BoardMeta> boards;
}

class FilterOptionMeta {
  const FilterOptionMeta({
    required this.id,
    required this.label,
    required this.shortLabel,
    required this.description,
  });

  final String id;
  final String label;
  final String shortLabel;
  final String description;
}

/// Canonical board, region, qualification, and category registry aligned with
/// `scraper/classifier.py` and `scraper/notifier.py`.
class BoardCatalog {
  BoardCatalog._();

  static const List<RegionMeta> defaultRegions = [
    RegionMeta(
      id: 'central',
      name: 'Central Government',
      subtitle: 'National recruitment commissions & central exams',
    ),
    RegionMeta(
      id: 'odisha',
      name: 'Odisha',
      subtitle: 'State PSC, Staff Selection & Sub-ordinate boards',
    ),
  ];

  static const List<BoardMeta> defaultBoards = [
    BoardMeta(
      id: 'ssc',
      shortName: 'SSC',
      fullName: 'Staff Selection Commission (SSC)',
      regionId: 'central',
    ),
    BoardMeta(
      id: 'opsc',
      shortName: 'OPSC',
      fullName: 'Odisha Public Service Commission (OPSC)',
      regionId: 'odisha',
    ),
    BoardMeta(
      id: 'ossc',
      shortName: 'OSSC',
      fullName: 'Odisha Staff Selection Commission (OSSC)',
      regionId: 'odisha',
    ),
    BoardMeta(
      id: 'osssc',
      shortName: 'OSSSC',
      fullName: 'Odisha Sub-ordinate Staff Selection Commission (OSSSC)',
      regionId: 'odisha',
    ),
  ];

  static const List<FilterOptionMeta> qualifications = [
    FilterOptionMeta(
      id: '10th',
      label: '10th / Matric',
      shortLabel: '10th',
      description: 'MTS, Constable (GD), Group-D & matriculation posts',
    ),
    FilterOptionMeta(
      id: '12th',
      label: '12th / +2',
      shortLabel: '12th',
      description: 'CHSL, LDC, Junior Assistant & higher secondary posts',
    ),
    FilterOptionMeta(
      id: 'grad',
      label: 'Graduate',
      shortLabel: 'Graduate',
      description: 'CGL, ASO, Civil Services, RI & degree-level exams',
    ),
    FilterOptionMeta(
      id: 'pg',
      label: 'Post Graduate',
      shortLabel: 'PG',
      description: 'PGT, Lecturer, Assistant Professor & Master’s posts',
    ),
    FilterOptionMeta(
      id: 'tech',
      label: 'Technical / Medical',
      shortLabel: 'Technical',
      description: 'JE/AE, B.Tech, Diploma, Nursing, Pharmacist & ITI',
    ),
    FilterOptionMeta(
      id: 'general',
      label: 'General / All',
      shortLabel: 'General',
      description: 'General circulars & notices without stream tags',
    ),
  ];

  static const List<FilterOptionMeta> categories = [
    FilterOptionMeta(
      id: 'vacancy',
      label: 'Vacancy',
      shortLabel: 'Vacancy',
      description: 'New recruitment advertisements & apply deadlines',
    ),
    FilterOptionMeta(
      id: 'admit',
      label: 'Admit Card',
      shortLabel: 'Admit Card',
      description: 'Hall tickets, city intimations & call letters',
    ),
    FilterOptionMeta(
      id: 'result',
      label: 'Result',
      shortLabel: 'Result',
      description: 'Merit lists, select lists, marks & cut-offs',
    ),
    FilterOptionMeta(
      id: 'key',
      label: 'Answer Key',
      shortLabel: 'Answer Key',
      description: 'Provisional/final keys & objection notices',
    ),
    FilterOptionMeta(
      id: 'exam_date',
      label: 'Exam Date',
      shortLabel: 'Exam Date',
      description: 'Exam calendars, DV/interview & skill test schedules',
    ),
    FilterOptionMeta(
      id: 'other',
      label: 'Other',
      shortLabel: 'Other',
      description: 'Corrigenda, scribe notices & general announcements',
    ),
  ];

  static final Map<String, RegionMeta> _defaultRegionsById = {
    for (final r in defaultRegions) r.id: r,
  };

  static final Map<String, BoardMeta> _defaultBoardsById = {
    for (final b in defaultBoards) b.id: b,
  };

  static final Map<String, FilterOptionMeta> _qualById = {
    for (final q in qualifications) q.id: q,
  };

  static final Map<String, FilterOptionMeta> _catById = {
    for (final c in categories) c.id: c,
  };

  /// Matches `scraper/notifier.py` `_sanitize_topic_token`.
  static String sanitizeTopicToken(String value) {
    final cleaned = value
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-zA-Z0-9_.-]'), '_');
    return cleaned.isEmpty ? 'unknown' : cleaned;
  }

  static String boardTopic(String boardId) =>
      'board_${sanitizeTopicToken(boardId)}';

  static String qualTopic(String qualId) =>
      'qual_${sanitizeTopicToken(qualId)}';

  static String catTopic(String catId) => 'cat_${sanitizeTopicToken(catId)}';

  static String boardShortLabel(String boardId) {
    final known = _defaultBoardsById[boardId.toLowerCase()];
    if (known != null) return known.shortName;
    return boardId.toUpperCase();
  }

  static String qualificationLabel(String qualId, {bool short = false}) {
    final meta = _qualById[qualId.toLowerCase()];
    if (meta == null) return qualId.toUpperCase();
    return short ? meta.shortLabel : meta.label;
  }

  static String categoryLabel(String catId, {bool short = false}) {
    final meta = _catById[catId.toLowerCase()];
    if (meta == null) return _titleCase(catId);
    return short ? meta.shortLabel : meta.label;
  }

  /// Combines the built-in catalog with any newly added boards/regions seen
  /// in `status.json` or `notices.json`, allowing seamless future expansion.
  static List<RegionBoardsGroup> buildMergedCatalog({
    Iterable<Notice> notices = const [],
    PortalHealthSummary? health,
  }) {
    final regionsById = Map<String, RegionMeta>.from(_defaultRegionsById);
    final boardsById = Map<String, BoardMeta>.from(_defaultBoardsById);

    void registerBoard({
      required String boardId,
      required String boardName,
      required String regionId,
    }) {
      final normBoard = boardId.trim().toLowerCase();
      if (normBoard.isEmpty) return;
      final normRegion =
          regionId.trim().isEmpty ? 'other' : regionId.trim().toLowerCase();

      regionsById.putIfAbsent(
        normRegion,
        () => RegionMeta(
          id: normRegion,
          name: _titleCase(normRegion),
          subtitle: 'Regional recruitment boards & portals',
        ),
      );

      final existing = boardsById[normBoard];
      if (existing == null) {
        boardsById[normBoard] = BoardMeta(
          id: normBoard,
          shortName: normBoard.toUpperCase(),
          fullName: boardName.trim().isNotEmpty
              ? boardName.trim()
              : normBoard.toUpperCase(),
          regionId: normRegion,
        );
      } else if (boardName.trim().isNotEmpty &&
          existing.fullName == existing.shortName) {
        boardsById[normBoard] = BoardMeta(
          id: existing.id,
          shortName: existing.shortName,
          fullName: boardName.trim(),
          regionId: existing.regionId,
        );
      }
    }

    if (health != null) {
      for (final entry in health.boards.values) {
        registerBoard(
          boardId: entry.board,
          boardName: entry.boardName,
          regionId: entry.region,
        );
      }
    }

    for (final notice in notices) {
      registerBoard(
        boardId: notice.board,
        boardName: notice.boardName,
        regionId: notice.region,
      );
    }

    final grouped = <String, List<BoardMeta>>{};
    for (final board in boardsById.values) {
      grouped.putIfAbsent(board.regionId, () => []).add(board);
    }

    final orderedRegionIds = <String>[
      ...defaultRegions.map((r) => r.id).where(grouped.containsKey),
      ...grouped.keys
          .where((id) => !_defaultRegionsById.containsKey(id))
          .toList()
        ..sort(),
    ];

    return orderedRegionIds
        .map(
          (regionId) => RegionBoardsGroup(
            region: regionsById[regionId]!,
            boards: grouped[regionId]!,
          ),
        )
        .toList(growable: false);
  }

  static String _titleCase(String raw) {
    final parts = raw.trim().split(RegExp(r'[\s_-]+')).where((p) => p.isNotEmpty);
    return parts
        .map((p) => '${p[0].toUpperCase()}${p.substring(1).toLowerCase()}')
        .join(' ');
  }
}
