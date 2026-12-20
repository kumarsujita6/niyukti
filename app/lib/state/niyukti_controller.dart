import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../constants/app_constants.dart';
import '../constants/board_catalog.dart';
import '../models/app_release.dart';
import '../models/board_status.dart';
import '../models/notice.dart';
import '../models/user_preferences.dart';
import '../services/fcm_service.dart';
import '../services/local_storage_service.dart';
import '../services/notice_repository.dart';
import '../services/update_checker_service.dart';

class NiyuktiController extends ChangeNotifier {
  NiyuktiController({
    required this.storage,
    required this.repository,
    required this.notifications,
    required this.updateChecker,
  });

  final LocalStorageService storage;
  final NoticeRepository repository;
  final NotificationSyncClient notifications;
  final UpdateCheckerService updateChecker;

  StreamSubscription<IncomingPushNotice>? _fgSub;
  StreamSubscription<IncomingPushNotice>? _openSub;
  bool _disposed = false;

  UserPreferences _preferences = UserPreferences.defaults();
  List<Notice> _notices = const [];
  PortalHealthSummary? _health;
  String? _lastSyncedAt;
  List<Notice> _savedNotices = const [];
  Set<String> _readIds = <String>{};

  bool _isRefreshing = false;
  bool _isSyncingTopics = false;
  bool _isCheckingUpdates = false;
  String? _syncError;
  String? _topicSyncWarning;
  String _appVersion = '2.0.0';

  AppRelease? _availableUpdate;
  String? _dismissedUpdateTag;
  UpdateCheckResult? _lastUpdateResult;

  // Quick filters for "All Notices" tab
  String? _allBoardFilter;
  String? _allCategoryFilter;
  String? _allQualificationFilter;
  String _allSearchQuery = '';

  // Push notification callbacks for UI snackbars / deep links
  final StreamController<IncomingPushNotice> _foregroundBannerController =
      StreamController<IncomingPushNotice>.broadcast();
  final StreamController<IncomingPushNotice> _openedNoticeController =
      StreamController<IncomingPushNotice>.broadcast();

  UserPreferences get preferences => _preferences;
  List<Notice> get allNotices => _notices;
  PortalHealthSummary? get health => _health;
  String? get lastSyncedAt => _lastSyncedAt;
  List<Notice> get savedNotices => _savedNotices;
  Set<String> get readIds => Set.unmodifiable(_readIds);

  bool isRead(String noticeId) => _readIds.contains(noticeId);

  int get forYouUnreadCount =>
      forYouBaseNotices.where((n) => !_readIds.contains(n.id)).length;

  bool get isRefreshing => _isRefreshing;
  bool get isSyncingTopics => _isSyncingTopics;
  bool get isCheckingUpdates => _isCheckingUpdates;
  String? get syncError => _syncError;
  String? get topicSyncWarning => _topicSyncWarning;
  String get appVersion => _appVersion;

  bool get isFirebaseAvailable => notifications.isAvailable;
  String? get firebaseUnavailableReason => notifications.unavailableReason;
  NotificationPermissionState get notificationPermission =>
      notifications.permissionState;

  AppRelease? get availableUpdate {
    if (_availableUpdate == null) return null;
    if (_dismissedUpdateTag == _availableUpdate!.tagName) return null;
    return _availableUpdate;
  }

  UpdateCheckResult? get lastUpdateResult => _lastUpdateResult;

  String? get allBoardFilter => _allBoardFilter;
  String? get allCategoryFilter => _allCategoryFilter;
  String? get allQualificationFilter => _allQualificationFilter;
  String get allSearchQuery => _allSearchQuery;

  Stream<IncomingPushNotice> get foregroundBannerStream =>
      _foregroundBannerController.stream;
  Stream<IncomingPushNotice> get openedNoticeStream =>
      _openedNoticeController.stream;

  List<RegionBoardsGroup> get boardCatalog =>
      BoardCatalog.buildMergedCatalog(notices: _notices, health: _health);

  Set<String> get _savedIds => _savedNotices.map((n) => n.id).toSet();

  bool isSaved(String noticeId) => _savedIds.contains(noticeId);

  List<Notice> get forYouBaseNotices {
    final boards = _preferences.selectedBoards;
    final quals = _preferences.selectedQualifications;
    final cats = _preferences.selectedCategories;

    return _notices.where((notice) {
      if (boards.isNotEmpty && !boards.contains(notice.board)) return false;
      if (quals.isNotEmpty &&
          !notice.allQualifications.any((q) => quals.contains(q))) {
        return false;
      }
      if (cats.isNotEmpty && !cats.contains(notice.category)) return false;
      return true;
    }).toList(growable: false);
  }

  List<Notice> get forYouFilteredNotices => forYouBaseNotices;

  List<Notice> get allFilteredNotices {
    return _applyFeedFilters(
      source: _notices,
      boardFilter: _allBoardFilter,
      categoryFilter: _allCategoryFilter,
      qualificationFilter: _allQualificationFilter,
      searchQuery: _allSearchQuery,
    );
  }

  List<Notice> _applyFeedFilters({
    required List<Notice> source,
    required String? boardFilter,
    required String? categoryFilter,
    required String? qualificationFilter,
    required String searchQuery,
  }) {
    return source.where((notice) {
      if (boardFilter != null && notice.board != boardFilter) return false;
      if (categoryFilter != null && notice.category != categoryFilter) {
        return false;
      }
      if (qualificationFilter != null &&
          !notice.allQualifications.contains(qualificationFilter)) {
        return false;
      }
      if (searchQuery.trim().isNotEmpty && !notice.matchesSearch(searchQuery)) {
        return false;
      }
      return true;
    }).toList(growable: false);
  }

  Future<void> initialize({bool triggerBackgroundSync = true}) async {
    _preferences = storage.readPreferences();
    _savedNotices = storage.readSavedNotices();
    _readIds = storage.readReadIds();
    _dismissedUpdateTag = storage.readDismissedUpdateTag();

    final cached = repository.loadCachedSnapshot();
    _notices = cached.feed?.notices ?? const [];
    _health = cached.status;
    _lastSyncedAt = cached.lastSyncedAt;

    try {
      _appVersion = await updateChecker.getCurrentVersion();
    } catch (_) {
      _appVersion = '2.0.0';
    }

    await notifications.initialize();
    _fgSub = notifications.onForegroundNotice.listen((event) {
      if (!_disposed) _foregroundBannerController.add(event);
    });
    _openSub = notifications.onNoticeOpened.listen((event) {
      if (!_disposed) _openedNoticeController.add(event);
    });

    _safeNotify();

    if (_preferences.onboardingCompleted && notifications.isAvailable) {
      unawaited(_syncFcmTopics());
    }

    if (triggerBackgroundSync) {
      unawaited(refreshNotices(silent: true));
      unawaited(checkForUpdates(manual: false));
    }
  }

  Future<bool> refreshNotices({bool silent = false}) async {
    if (_isRefreshing) return false;
    _isRefreshing = true;
    if (!silent) {
      _syncError = null;
    }
    _safeNotify();

    final snapshot = await repository.refreshFromNetwork();
    _isRefreshing = false;

    if (snapshot.feed != null) {
      _notices = snapshot.feed!.notices;
      await _refreshSavedSnapshots();
    }
    if (snapshot.status != null) {
      _health = snapshot.status;
    }
    _lastSyncedAt = snapshot.lastSyncedAt;
    _syncError = snapshot.fromNetwork ? null : snapshot.errorMessage;
    _safeNotify();
    return snapshot.fromNetwork;
  }

  Future<void> _refreshSavedSnapshots() async {
    if (_savedNotices.isEmpty || _notices.isEmpty) return;
    final byId = {for (final n in _notices) n.id: n};
    var changed = false;
    final updated = _savedNotices.map((saved) {
      final latest = byId[saved.id];
      if (latest != null) {
        if (latest.url != saved.url ||
            latest.title != saved.title ||
            latest.displayTitle != saved.displayTitle ||
            latest.refNumber != saved.refNumber ||
            latest.deadlineDate != saved.deadlineDate) {
          changed = true;
        }
        return latest;
      }
      return saved;
    }).toList(growable: false);

    if (changed) {
      _savedNotices = updated;
      await storage.saveBookmarkedNotices(_savedNotices);
    }
  }

  Future<void> markAsRead(String noticeId) async {
    if (noticeId.isEmpty || _readIds.contains(noticeId)) return;
    _readIds = {..._readIds, noticeId};
    await storage.saveReadIds(_readIds);
    _safeNotify();
  }

  Future<void> markAllAsRead(Iterable<String> noticeIds) async {
    final next = Set<String>.from(_readIds);
    var changed = false;
    for (final id in noticeIds) {
      if (id.isNotEmpty && next.add(id)) {
        changed = true;
      }
    }
    if (!changed) return;
    _readIds = next;
    await storage.saveReadIds(_readIds);
    _safeNotify();
  }

  Future<void> markForYouAllRead() =>
      markAllAsRead(forYouBaseNotices.map((n) => n.id));

  Future<void> toggleSaved(Notice notice) async {
    final next = List<Notice>.from(_savedNotices);
    final idx = next.indexWhere((n) => n.id == notice.id);
    if (idx >= 0) {
      next.removeAt(idx);
    } else {
      next.insert(0, notice);
    }
    _savedNotices = List.unmodifiable(next);
    await storage.saveBookmarkedNotices(_savedNotices);
    _safeNotify();
  }

  Future<void> clearAllSaved() async {
    _savedNotices = const [];
    await storage.saveBookmarkedNotices(_savedNotices);
    _safeNotify();
  }

  Future<NotificationPermissionState> requestNotificationPermission() async {
    final state = await notifications.requestPermission();
    _safeNotify();
    return state;
  }

  Future<void> refreshNotificationPermission() async {
    await notifications.refreshPermissionState();
    _safeNotify();
  }

  Future<void> completeOnboarding({
    required Set<String> boards,
    required Set<String> qualifications,
    required Set<String> categories,
    bool requestPermission = true,
  }) async {
    _preferences = _preferences.copyWith(
      selectedBoards: boards.isEmpty ? {'ssc', 'opsc', 'ossc', 'osssc'} : boards,
      selectedQualifications:
          qualifications.isEmpty ? {'general'} : qualifications,
      selectedCategories: categories.isEmpty
          ? {'vacancy', 'admit', 'result', 'key', 'exam_date'}
          : categories,
      onboardingCompleted: true,
    );
    await storage.savePreferences(_preferences);
    _safeNotify();

    if (requestPermission) {
      await notifications.requestPermission();
      _safeNotify();
    }
    await _syncFcmTopics();
  }

  Future<void> updateAlertPreferences({
    Set<String>? boards,
    Set<String>? qualifications,
    Set<String>? categories,
  }) async {
    _preferences = _preferences.copyWith(
      selectedBoards: boards ?? _preferences.selectedBoards,
      selectedQualifications:
          qualifications ?? _preferences.selectedQualifications,
      selectedCategories: categories ?? _preferences.selectedCategories,
    );

    await storage.savePreferences(_preferences);
    _safeNotify();
    await _syncFcmTopics();
  }

  Future<void> resyncTopics() async {
    await _syncFcmTopics(forceAll: true);
  }

  Future<void> _syncFcmTopics({bool forceAll = false}) async {
    if (_isSyncingTopics) return;
    _isSyncingTopics = true;
    _topicSyncWarning = null;
    _safeNotify();

    final result = await notifications.syncTopics(
      currentSubscribed: forceAll ? const {} : _preferences.subscribedTopics,
      desiredTopics: _preferences.desiredFcmTopics,
    );

    _isSyncingTopics = false;
    if (result.firebaseAvailable) {
      _preferences = _preferences.copyWith(
        subscribedTopics: result.syncedTopics,
      );
      await storage.savePreferences(_preferences);
      if (result.hasFailures) {
        _topicSyncWarning =
            'Some push alert topics could not sync while offline. Will retry automatically.';
      }
    }
    _safeNotify();
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    if (_preferences.themeMode == mode) return;
    _preferences = _preferences.copyWith(themeMode: mode);
    await storage.savePreferences(_preferences);
    _safeNotify();
  }

  Future<void> toggleDarkLightTheme() async {
    final nextMode =
        _preferences.themeMode == ThemeMode.light ? ThemeMode.dark : ThemeMode.light;
    await setThemeMode(nextMode);
  }

  Future<void> setOpenInExternalBrowser(bool value) async {
    if (_preferences.openInExternalBrowser == value) return;
    _preferences = _preferences.copyWith(openInExternalBrowser: value);
    await storage.savePreferences(_preferences);
    _safeNotify();
  }

  void setAllNoticesFilters({
    String? boardFilter,
    bool updateBoard = false,
    String? categoryFilter,
    bool updateCategory = false,
    String? qualificationFilter,
    bool updateQualification = false,
    String? searchQuery,
  }) {
    if (updateBoard) _allBoardFilter = boardFilter;
    if (updateCategory) _allCategoryFilter = categoryFilter;
    if (updateQualification) _allQualificationFilter = qualificationFilter;
    if (searchQuery != null) _allSearchQuery = searchQuery;
    _safeNotify();
  }

  void clearAllNoticesFilters() {
    _allBoardFilter = null;
    _allCategoryFilter = null;
    _allQualificationFilter = null;
    _allSearchQuery = '';
    _safeNotify();
  }

  Future<UpdateCheckResult> checkForUpdates({bool manual = false}) async {
    if (!manual) {
      final lastChecked = storage.readLastUpdateCheckAt();
      if (lastChecked != null &&
          DateTime.now().toUtc().difference(lastChecked) <
              AppConstants.updateCheckCooldown) {
        return UpdateCheckResult(
          status: UpdateStatus.upToDate,
          currentVersion: _appVersion,
        );
      }
    }

    _isCheckingUpdates = true;
    _safeNotify();

    final result = await updateChecker.checkForUpdate();
    _isCheckingUpdates = false;
    _lastUpdateResult = result;
    _appVersion = result.currentVersion;

    if (result.status != UpdateStatus.error) {
      await storage.saveLastUpdateCheckAt(DateTime.now().toUtc());
    }

    if (result.status == UpdateStatus.updateAvailable &&
        result.latestRelease != null) {
      _availableUpdate = result.latestRelease;
      if (manual) {
        _dismissedUpdateTag = null;
      }
    } else if (result.status == UpdateStatus.upToDate) {
      _availableUpdate = null;
    }

    _safeNotify();
    return result;
  }

  Future<void> dismissUpdateBanner() async {
    final tag = _availableUpdate?.tagName;
    if (tag == null) return;
    _dismissedUpdateTag = tag;
    await storage.saveDismissedUpdateTag(tag);
    _safeNotify();
  }

  void _safeNotify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _fgSub?.cancel();
    _openSub?.cancel();
    _foregroundBannerController.close();
    _openedNoticeController.close();
    super.dispose();
  }
}
