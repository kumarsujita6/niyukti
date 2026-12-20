import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/board_status.dart';
import '../models/notice.dart';
import '../models/user_preferences.dart';

class LocalStorageService {
  LocalStorageService(this._prefs);

  final SharedPreferences _prefs;

  static const _kCachedNotices = 'niyukti.cached_notices_json';
  static const _kCachedStatus = 'niyukti.cached_status_json';
  static const _kLastSyncedAt = 'niyukti.last_synced_at';
  static const _kUserPreferences = 'niyukti.user_preferences';
  static const _kSavedNotices = 'niyukti.saved_notices_v1';
  static const _kReadIds = 'niyukti.read_notice_ids_v1';
  static const _kLastUpdateCheck = 'niyukti.last_update_check_at';
  static const _kDismissedUpdateTag = 'niyukti.dismissed_update_tag';

  static Future<LocalStorageService> create() async {
    final prefs = await SharedPreferences.getInstance();
    return LocalStorageService(prefs);
  }

  NoticesFeed? readCachedNotices() {
    final raw = _prefs.getString(_kCachedNotices);
    if (raw == null || raw.trim().isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return NoticesFeed.fromJson(decoded);
      }
      if (decoded is Map) {
        return NoticesFeed.fromJson(Map<String, dynamic>.from(decoded));
      }
    } catch (_) {
      return null;
    }
    return null;
  }

  Future<void> saveCachedNoticesJson(String rawJson) async {
    await _prefs.setString(_kCachedNotices, rawJson);
  }

  PortalHealthSummary? readCachedStatus() {
    final raw = _prefs.getString(_kCachedStatus);
    if (raw == null || raw.trim().isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return PortalHealthSummary.fromJson(decoded);
      }
      if (decoded is Map) {
        return PortalHealthSummary.fromJson(Map<String, dynamic>.from(decoded));
      }
    } catch (_) {
      return null;
    }
    return null;
  }

  Future<void> saveCachedStatusJson(String rawJson) async {
    await _prefs.setString(_kCachedStatus, rawJson);
  }

  String? readLastSyncedAt() => _prefs.getString(_kLastSyncedAt);

  Future<void> saveLastSyncedAt(String isoTimestamp) async {
    await _prefs.setString(_kLastSyncedAt, isoTimestamp);
  }

  UserPreferences readPreferences() {
    final raw = _prefs.getString(_kUserPreferences);
    if (raw == null || raw.trim().isEmpty) {
      return UserPreferences.defaults();
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return UserPreferences.fromJson(decoded);
      }
      if (decoded is Map) {
        return UserPreferences.fromJson(Map<String, dynamic>.from(decoded));
      }
    } catch (_) {
      return UserPreferences.defaults();
    }
    return UserPreferences.defaults();
  }

  Future<void> savePreferences(UserPreferences preferences) async {
    await _prefs.setString(_kUserPreferences, jsonEncode(preferences.toJson()));
  }

  List<Notice> readSavedNotices() {
    final raw = _prefs.getString(_kSavedNotices);
    if (raw == null || raw.trim().isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      final result = <Notice>[];
      for (final item in decoded) {
        if (item is Map<String, dynamic>) {
          final notice = Notice.fromJson(item);
          if (notice.id.isNotEmpty) result.add(notice);
        } else if (item is Map) {
          final notice = Notice.fromJson(Map<String, dynamic>.from(item));
          if (notice.id.isNotEmpty) result.add(notice);
        }
      }
      return result;
    } catch (_) {
      return const [];
    }
  }

  Future<void> saveBookmarkedNotices(List<Notice> notices) async {
    final encoded = jsonEncode(notices.map((n) => n.toJson()).toList());
    await _prefs.setString(_kSavedNotices, encoded);
  }

  Set<String> readReadIds() {
    final list = _prefs.getStringList(_kReadIds);
    if (list == null || list.isEmpty) return <String>{};
    return list.where((id) => id.trim().isNotEmpty).toSet();
  }

  Future<void> saveReadIds(Set<String> readIds) async {
    final list = readIds.where((id) => id.trim().isNotEmpty).toList();
    // Keep the most recent 1000 read IDs so preferences stay lightweight.
    final trimmed = list.length > 1000 ? list.sublist(list.length - 1000) : list;
    await _prefs.setStringList(_kReadIds, trimmed);
  }

  DateTime? readLastUpdateCheckAt() {
    final raw = _prefs.getString(_kLastUpdateCheck);
    if (raw == null || raw.isEmpty) return null;
    return DateTime.tryParse(raw);
  }

  Future<void> saveLastUpdateCheckAt(DateTime time) async {
    await _prefs.setString(_kLastUpdateCheck, time.toUtc().toIso8601String());
  }

  String? readDismissedUpdateTag() => _prefs.getString(_kDismissedUpdateTag);

  Future<void> saveDismissedUpdateTag(String tagName) async {
    await _prefs.setString(_kDismissedUpdateTag, tagName);
  }
}
