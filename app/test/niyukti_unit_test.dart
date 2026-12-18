import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:niyukti/constants/app_constants.dart';
import 'package:niyukti/constants/board_catalog.dart';
import 'package:niyukti/models/app_release.dart';
import 'package:niyukti/models/board_status.dart';
import 'package:niyukti/models/notice.dart';
import 'package:niyukti/services/fcm_service.dart';
import 'package:niyukti/services/local_storage_service.dart';
import 'package:niyukti/services/notice_repository.dart';
import 'package:niyukti/services/update_checker_service.dart';
import 'package:niyukti/state/niyukti_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

class RecordingNotificationClient implements NotificationSyncClient {
  @override
  bool isAvailable = true;

  @override
  String? unavailableReason;

  @override
  NotificationPermissionState permissionState =
      NotificationPermissionState.unknown;

  final List<Set<String>> syncedDesiredCalls = [];
  bool permissionRequested = false;

  @override
  Stream<IncomingPushNotice> get onForegroundNotice => const Stream.empty();

  @override
  Stream<IncomingPushNotice> get onNoticeOpened => const Stream.empty();

  @override
  Future<void> initialize() async {}

  @override
  Future<NotificationPermissionState> refreshPermissionState() async =>
      permissionState;

  @override
  Future<NotificationPermissionState> requestPermission() async {
    permissionRequested = true;
    permissionState = NotificationPermissionState.granted;
    return permissionState;
  }

  @override
  Future<TopicSyncResult> syncTopics({
    required Set<String> currentSubscribed,
    required Set<String> desiredTopics,
  }) async {
    syncedDesiredCalls.add(Set<String>.from(desiredTopics));
    return TopicSyncResult(
      syncedTopics: Set<String>.from(desiredTopics),
      failedTopics: const {},
      firebaseAvailable: isAvailable,
    );
  }
}

Map<String, dynamic> _sampleNoticesPayload({bool includeExtraBoard = false}) => {
      'version': 1,
      'updated_at': '2026-12-18T16:42:49Z',
      'total': includeExtraBoard ? 4 : 3,
      'max_notices': 300,
      'notices': [
        {
          'id': 'n1',
          'title': 'OSSC Combined Graduate Level Admit Card Notice',
          'url': 'https://www.ossc.gov.in/Public/OSSC/admit.pdf',
          'region': 'odisha',
          'board': 'ossc',
          'board_name': 'Odisha Staff Selection Commission (OSSC)',
          'qualification': 'grad',
          'qualifications': ['grad'],
          'category': 'admit',
          'published_date': '2026-12-18',
          'published_at': '',
          'scraped_at': '2026-12-18T16:39:57Z',
          'source_section': 'whats_new',
          'extra': 'Advt. No.5751/OSSC',
        },
        {
          'id': 'n2',
          'title': 'SSC Multi Tasking (Non-Technical) Staff Result',
          'url': 'https://ssc.gov.in/api/attachment/mts_result.pdf',
          'region': 'central',
          'board': 'ssc',
          'board_name': 'Staff Selection Commission (SSC)',
          'qualification': '10th',
          'qualifications': ['10th'],
          'category': 'result',
          'published_date': '2026-12-18',
          'published_at': '2026-12-18T13:33:03Z',
          'scraped_at': '2026-12-18T16:39:57Z',
          'source_section': 'results',
          'extra': '',
        },
        {
          'id': 'n3',
          'title': 'OSSSC Nursing Officer Revised Exam Date',
          'url': 'https://www.osssc.gov.in/Public/OSSSC/Default.aspx',
          'region': 'odisha',
          'board': 'osssc',
          'board_name': 'Odisha Sub-ordinate Staff Selection Commission (OSSSC)',
          'qualification': 'tech',
          'qualifications': ['tech'],
          'category': 'exam_date',
          'published_date': '2026-12-17',
          'published_at': '',
          'scraped_at': '2026-12-18T16:39:57Z',
          'source_section': 'recruitment_news',
          'extra': '',
        },
        if (includeExtraBoard)
          {
            'id': 'n4',
            'title': 'BPSC Assistant Engineer Notification',
            'url': 'https://bpsc.bih.nic.in/notice.pdf',
            'region': 'bihar',
            'board': 'bpsc',
            'board_name': 'Bihar Public Service Commission (BPSC)',
            'qualification': 'tech',
            'qualifications': ['tech'],
            'category': 'vacancy',
            'published_date': '2026-12-18',
            'published_at': '',
            'scraped_at': '2026-12-18T16:39:57Z',
            'source_section': 'notices',
            'extra': '',
          },
      ],
    };

Map<String, dynamic> _sampleStatusPayload() => {
      'version': 1,
      'last_checked': '2026-12-18T16:42:49Z',
      'overall_status': 'degraded',
      'healthy_boards': 3,
      'total_boards': 4,
      'total_notices_stored': 72,
      'new_notices_found': 0,
      'boards': {
        'ssc': {
          'board': 'ssc',
          'board_name': 'Staff Selection Commission (SSC)',
          'region': 'central',
          'url': 'https://ssc.gov.in/home/notice-board',
          'status': 'error',
          'healthy': false,
          'last_checked': '2026-12-18T16:42:49Z',
          'last_success': '2026-12-18T15:40:00Z',
          'notices_fetched': 0,
          'new_notices': 0,
          'duration_ms': 30000,
          'ssl_fallback': false,
          'error': 'ConnectTimeout: timed out',
        },
        'ossc': {
          'board': 'ossc',
          'board_name': 'Odisha Staff Selection Commission (OSSC)',
          'region': 'odisha',
          'url': 'https://www.ossc.gov.in/Public/OSSC/Default.aspx',
          'status': 'ok',
          'healthy': true,
          'last_checked': '2026-12-18T16:42:49Z',
          'last_success': '2026-12-18T16:42:49Z',
          'notices_fetched': 10,
          'new_notices': 0,
          'duration_ms': 1200,
          'ssl_fallback': true,
          'error': null,
        },
      },
    };

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('BoardCatalog & FCM topic compatibility', () {
    test('parses PortalHealthSummary and shortError cleanly', () {
      final summary = PortalHealthSummary.fromJson(_sampleStatusPayload());
      expect(summary.hasUnreachableBoards, isTrue);
      expect(summary.healthyBoards, 3);
      expect(summary.unhealthyBoards.single.board, 'ssc');
      expect(summary.unhealthyBoards.single.shortError, 'Connection timed out');
    });

    test('generates exact FCM topics matching scraper/notifier.py', () {
      expect(BoardCatalog.boardTopic('ssc'), 'board_ssc');
      expect(BoardCatalog.boardTopic('OSSC'), 'board_ossc');
      expect(BoardCatalog.qualTopic('10th'), 'qual_10th');
      expect(BoardCatalog.qualTopic('12th'), 'qual_12th');
      expect(BoardCatalog.qualTopic('grad'), 'qual_grad');
      expect(BoardCatalog.qualTopic('pg'), 'qual_pg');
      expect(BoardCatalog.qualTopic('tech'), 'qual_tech');
      expect(BoardCatalog.qualTopic('general'), 'qual_general');
      expect(BoardCatalog.catTopic('vacancy'), 'cat_vacancy');
      expect(BoardCatalog.catTopic('admit'), 'cat_admit');
      expect(BoardCatalog.catTopic('result'), 'cat_result');
      expect(BoardCatalog.catTopic('key'), 'cat_key');
      expect(BoardCatalog.catTopic('exam_date'), 'cat_exam_date');
      expect(BoardCatalog.catTopic('other'), 'cat_other');
    });

    test('dynamically discovers new regions and boards from notices', () {
      final feed = NoticesFeed.fromJson(_sampleNoticesPayload(includeExtraBoard: true));
      final catalog = BoardCatalog.buildMergedCatalog(notices: feed.notices);

      expect(catalog.map((g) => g.region.id), containsAll(['central', 'odisha', 'bihar']));
      final bihar = catalog.firstWhere((g) => g.region.id == 'bihar');
      expect(bihar.boards.single.id, 'bpsc');
      expect(bihar.boards.single.shortName, 'BPSC');
    });
  });

  group('SemanticVersion & UpdateCheckerService', () {
    test('compares semantic versions accurately', () {
      expect(SemanticVersion.isNewer(latest: 'v1.0.1', current: '1.0.0'), isTrue);
      expect(SemanticVersion.isNewer(latest: 'v1.10.0', current: '1.2.0'), isTrue);
      expect(SemanticVersion.isNewer(latest: 'v1.0.0', current: '1.0.0'), isFalse);
      expect(SemanticVersion.isNewer(latest: 'v0.9.9', current: '1.0.0'), isFalse);
      expect(SemanticVersion.isNewer(latest: 'v1.0.0-beta.1', current: '1.0.0'), isFalse);
      expect(SemanticVersion.isNewer(latest: 'v1.0.0', current: '1.0.0-beta.1'), isTrue);
    });

    test('detects APK asset from GitHub Releases API', () async {
      final client = MockClient((request) async {
        expect(request.url.toString(), AppConstants.latestReleaseApiUrl);
        return http.Response(
          jsonEncode({
            'tag_name': 'v1.2.0',
            'name': 'Niyukti v1.2.0',
            'body': 'Added new board filters.',
            'html_url': 'https://github.com/kumarsujita6/niyukti/releases/tag/v1.2.0',
            'published_at': '2026-12-19T10:00:00Z',
            'assets': [
              {
                'name': 'niyukti-v1.2.0.apk',
                'size': 22000000,
                'browser_download_url':
                    'https://github.com/kumarsujita6/niyukti/releases/download/v1.2.0/niyukti-v1.2.0.apk',
              }
            ],
          }),
          200,
        );
      });

      final checker = UpdateCheckerService(
        client: client,
        versionReader: () async => '1.0.0',
      );
      final result = await checker.checkForUpdate();
      expect(result.status, UpdateStatus.updateAvailable);
      expect(result.latestRelease?.apkName, 'niyukti-v1.2.0.apk');
      expect(
        result.latestRelease?.downloadTargetUrl,
        endsWith('niyukti-v1.2.0.apk'),
      );
    });

    test('handles 404 when no releases exist yet', () async {
      final client = MockClient((_) async => http.Response('Not Found', 404));
      final checker = UpdateCheckerService(
        client: client,
        versionReader: () async => '1.0.0',
      );
      final result = await checker.checkForUpdate();
      expect(result.status, UpdateStatus.noReleasesYet);
    });
  });

  group('NoticeRepository offline-first caching & fallback', () {
    test('falls back to jsDelivr CDN when raw URL fails and caches locally', () async {
      final storage = await LocalStorageService.create();
      final client = MockClient((request) async {
        final url = request.url.toString();
        if (url == AppConstants.noticesRawUrl || url == AppConstants.statusRawUrl) {
          return http.Response('Upstream error', 503);
        }
        if (url == AppConstants.noticesCdnUrl) {
          return http.Response(jsonEncode(_sampleNoticesPayload()), 200);
        }
        if (url == AppConstants.statusCdnUrl) {
          return http.Response(jsonEncode(_sampleStatusPayload()), 200);
        }
        return http.Response('Not Found', 404);
      });

      final repo = NoticeRepository(storage: storage, client: client);
      final snapshot = await repo.refreshFromNetwork();
      expect(snapshot.fromNetwork, isTrue);
      expect(snapshot.feed?.notices.length, 3);
      expect(snapshot.status?.hasUnreachableBoards, isTrue);
      expect(snapshot.status?.unhealthyBoards.single.board, 'ssc');

      // Subsequent offline load reads directly from cache
      final cached = repo.loadCachedSnapshot();
      expect(cached.feed?.notices.length, 3);
      expect(cached.status?.healthyBoards, 3);
    });

    test('retains cached data when all network URLs fail', () async {
      final storage = await LocalStorageService.create();
      await storage.saveCachedNoticesJson(jsonEncode(_sampleNoticesPayload()));
      await storage.saveCachedStatusJson(jsonEncode(_sampleStatusPayload()));

      final offlineClient = MockClient(
        (_) async => throw http.ClientException('No internet'),
      );
      final repo = NoticeRepository(storage: storage, client: offlineClient);
      final snapshot = await repo.refreshFromNetwork();

      expect(snapshot.fromNetwork, isFalse);
      expect(snapshot.feed?.notices.length, 3);
      expect(snapshot.errorMessage, isNotNull);
    });
  });

  group('NiyuktiController onboarding, filtering, bookmarks & topic sync', () {
    test('syncs exact topics, filters For You vs All, and preserves bookmarks', () async {
      final storage = await LocalStorageService.create();
      final client = MockClient((request) async {
        final url = request.url.toString();
        if (url.contains('notices.json')) {
          return http.Response(jsonEncode(_sampleNoticesPayload()), 200);
        }
        return http.Response(jsonEncode(_sampleStatusPayload()), 200);
      });

      final notifClient = RecordingNotificationClient();
      final controller = NiyuktiController(
        storage: storage,
        repository: NoticeRepository(storage: storage, client: client),
        notifications: notifClient,
        updateChecker: UpdateCheckerService(
          client: client,
          versionReader: () async => '1.0.0',
        ),
      );

      await controller.initialize(triggerBackgroundSync: false);
      await controller.refreshNotices();

      await controller.completeOnboarding(
        boards: {'ossc', 'ssc'},
        qualifications: {'grad'},
        categories: {'admit', 'result'},
      );

      expect(notifClient.permissionRequested, isTrue);
      expect(
        notifClient.syncedDesiredCalls.last,
        {'board_ossc', 'board_ssc', 'qual_grad', 'cat_admit', 'cat_result'},
      );

      // For You matches only OSSC + grad + admit (n1), while All Notices has all 3
      expect(controller.forYouFilteredNotices.map((n) => n.id).toList(), ['n1']);
      expect(controller.allFilteredNotices.length, 3);

      // Bookmark n3 and verify it persists even across refresh
      final n3 = controller.allNotices.firstWhere((n) => n.id == 'n3');
      await controller.toggleSaved(n3);
      expect(controller.isSaved('n3'), isTrue);
      expect(storage.readSavedNotices().single.id, 'n3');
    });
  });
}
