import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:niyukti/app.dart';
import 'package:niyukti/constants/app_constants.dart';
import 'package:niyukti/services/fcm_service.dart';
import 'package:niyukti/services/local_storage_service.dart';
import 'package:niyukti/services/notice_repository.dart';
import 'package:niyukti/services/update_checker_service.dart';
import 'package:niyukti/state/niyukti_controller.dart';
import 'package:niyukti/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

String _isoToday(int offsetDays) {
  final d = DateTime.now().add(Duration(days: offsetDays));
  return '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';
}

Map<String, dynamic> _seedNotices() => {
      'version': 1,
      'updated_at': '2026-12-20T16:42:49Z',
      'total': 2,
      'max_notices': 300,
      'notices': [
        {
          'id': 'ossc_1',
          'title':
              'Corrigendum No. 5751/OSSC dated - 20.12.2026 - OSSC CGLRE Admit Card Released',
          'clean_title': 'OSSC CGLRE Admit Card Released',
          'ref_number': '5751/OSSC',
          'notice_type': 'Corrigendum',
          'is_corrigendum': true,
          'deadline_date': _isoToday(5),
          'url': 'https://www.ossc.gov.in/Public/OSSC/admit.pdf',
          'region': 'odisha',
          'board': 'ossc',
          'board_name': 'Odisha Staff Selection Commission (OSSC)',
          'qualification': 'grad',
          'qualifications': ['grad'],
          'category': 'admit',
          'published_date': _isoToday(0),
          'published_at': '',
          'scraped_at': '2026-12-20T16:39:57Z',
          'source_section': 'whats_new',
          'extra': '',
        },
        {
          'id': 'ssc_1',
          'title': 'SSC MTS Result Declared',
          'clean_title': 'SSC MTS Result Declared',
          'ref_number': null,
          'notice_type': 'Result',
          'is_corrigendum': false,
          'deadline_date': null,
          'url': 'https://ssc.gov.in/api/attachment/mts.pdf',
          'region': 'central',
          'board': 'ssc',
          'board_name': 'Staff Selection Commission (SSC)',
          'qualification': '10th',
          'qualifications': ['10th'],
          'category': 'result',
          'published_date': _isoToday(-10),
          'published_at': '',
          'scraped_at': '2026-12-10T16:39:57Z',
          'source_section': 'results',
          'extra': '',
        },
      ],
    };

Map<String, dynamic> _seedStatus() => {
      'version': 1,
      'last_checked': '2026-12-20T16:42:49Z',
      'overall_status': 'degraded',
      'healthy_boards': 1,
      'total_boards': 2,
      'total_notices_stored': 2,
      'new_notices_found': 0,
      'boards': {
        'ssc': {
          'board': 'ssc',
          'board_name': 'Staff Selection Commission (SSC)',
          'region': 'central',
          'url': 'https://ssc.gov.in/home/notice-board',
          'status': 'error',
          'healthy': false,
          'last_checked': '2026-12-20T16:42:49Z',
          'last_success': '2026-12-20T15:00:00Z',
          'last_error_at': '2026-12-20T16:42:49Z',
          'notices_fetched': 0,
          'new_notices': 0,
          'duration_ms': 10000,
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
          'last_checked': '2026-12-20T16:42:49Z',
          'last_success': '2026-12-20T16:42:49Z',
          'last_error_at': null,
          'notices_fetched': 1,
          'new_notices': 0,
          'duration_ms': 1000,
          'ssl_fallback': true,
          'error': null,
        },
      },
    };

Future<NiyuktiController> _createSeededController() async {
  final storage = await LocalStorageService.create();
  await storage.saveCachedNoticesJson(jsonEncode(_seedNotices()));
  await storage.saveCachedStatusJson(jsonEncode(_seedStatus()));

  final mockClient = MockClient((_) async => http.Response('{}', 404));
  final controller = NiyuktiController(
    storage: storage,
    repository: NoticeRepository(storage: storage, client: mockClient),
    notifications: NoopNotificationClient(),
    updateChecker: UpdateCheckerService(
      client: mockClient,
      versionReader: () async => '2.0.0',
    ),
  );
  await controller.initialize(triggerBackgroundSync: false);
  return controller;
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets(
      'v2.0.0 onboarding, grouped For You, detail sheet, portal health pill, all filters, saved & settings diagnostics',
      (tester) async {
    final controller = await _createSeededController();

    await tester.pumpWidget(NiyuktiApp(controller: controller));
    await tester.pumpAndSettle();

    // Pitch-black AMOLED dark theme is active by default
    final element = tester.element(find.byType(Scaffold).first);
    expect(Theme.of(element).scaffoldBackgroundColor, AppTheme.amoledBlack);

    // Onboarding flow
    expect(find.text('Choose Regions & Boards'), findsOneWidget);
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Enable Alerts & Finish'));
    await tester.pumpAndSettle();

    // For You tab: legacy big amber banner is GONE
    expect(find.textContaining('portal unreachable'), findsNothing);
    // Sticky date section header appears
    expect(find.text('TODAY'), findsOneWidget);
    // Clean title, Corrigendum badge, urgency pill, and ref number appear
    expect(find.text('OSSC CGLRE Admit Card Released'), findsOneWidget);
    expect(find.text('Corrigendum'), findsOneWidget);
    expect(find.text('Ends in 5d'), findsOneWidget);
    expect(find.text('5751/OSSC'), findsOneWidget);
    // SSC MTS (10th level) is filtered out from default Graduate For You feed
    expect(find.text('SSC MTS Result Declared'), findsNothing);

    // Tapping notice card marks it read and opens Notice Detail Bottom Sheet
    await tester.tap(find.text('OSSC CGLRE Admit Card Released'));
    await tester.pumpAndSettle();
    expect(controller.isRead('ossc_1'), isTrue);
    expect(find.text('Original Official Text'), findsOneWidget);
    expect(find.text('Remind'), findsOneWidget);
    expect(find.textContaining('Open Official Notice'), findsOneWidget);

    // Expand Original Official Text inside detail sheet
    await tester.tap(find.text('Original Official Text'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Corrigendum No. 5751/OSSC'), findsOneWidget);

    // Save from detail sheet, then dismiss sheet
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(controller.isSaved('ossc_1'), isTrue);
    Navigator.of(tester.element(find.text('Original Official Text'))).pop();
    await tester.pumpAndSettle();

    // Compact Portal Health pill opens Portal Status sheet
    await tester.tap(find.byTooltip('1 portal degraded — tap for details').first);
    await tester.pumpAndSettle();
    expect(find.text('Government Portal Status'), findsOneWidget);
    Navigator.of(tester.element(find.text('Government Portal Status'))).pop();
    await tester.pumpAndSettle();

    // Switch to "All Notices" tab -> both notices appear + qualification filter works
    await tester.tap(find.text('All Notices').last);
    await tester.pumpAndSettle();
    expect(find.text('SSC MTS Result Declared'), findsOneWidget);
    expect(find.text('10th'), findsWidgets);

    // Switch to "Saved" tab -> OSSC notice is bookmarked
    await tester.tap(find.text('Saved').last);
    await tester.pumpAndSettle();
    expect(find.text('OSSC CGLRE Admit Card Released'), findsOneWidget);

    // Switch to "Settings" tab -> collapsible Sync & Diagnostics + disclaimer + theme toggle
    await tester.tap(find.text('Settings').last);
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(find.text('Sync & Diagnostics'), 300);
    await tester.ensureVisible(find.text('Sync & Diagnostics'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sync & Diagnostics'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('FCM Topic Channels'), 200);
    expect(find.text('FCM Topic Channels'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text(AppConstants.governmentDisclaimer),
      300,
    );
    expect(find.text(AppConstants.governmentDisclaimer), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Pitch-Black AMOLED Dark Theme'),
      -400,
    );
    await tester.tap(find.text('Pitch-Black AMOLED Dark Theme'));
    await tester.pumpAndSettle();
    expect(controller.preferences.themeMode, ThemeMode.light);
  });
}
