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

Map<String, dynamic> _seedNotices() => {
      'version': 1,
      'updated_at': '2026-12-18T16:42:49Z',
      'total': 2,
      'max_notices': 300,
      'notices': [
        {
          'id': 'ossc_1',
          'title': 'OSSC CGLRE Admit Card Released',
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
          'extra': '',
        },
        {
          'id': 'ssc_1',
          'title': 'SSC MTS Result Declared',
          'url': 'https://ssc.gov.in/api/attachment/mts.pdf',
          'region': 'central',
          'board': 'ssc',
          'board_name': 'Staff Selection Commission (SSC)',
          'qualification': '10th',
          'qualifications': ['10th'],
          'category': 'result',
          'published_date': '2026-12-18',
          'published_at': '',
          'scraped_at': '2026-12-18T16:39:57Z',
          'source_section': 'results',
          'extra': '',
        },
      ],
    };

Map<String, dynamic> _seedStatus() => {
      'version': 1,
      'last_checked': '2026-12-18T16:42:49Z',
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
          'last_checked': '2026-12-18T16:42:49Z',
          'last_success': '2026-12-18T15:00:00Z',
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
          'last_checked': '2026-12-18T16:42:49Z',
          'last_success': '2026-12-18T16:42:49Z',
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
      versionReader: () async => '1.0.0',
    ),
  );
  await controller.initialize(triggerBackgroundSync: false);
  return controller;
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('complete onboarding, browse tabs, save notice, toggle AMOLED theme & see disclaimer',
      (tester) async {
    final controller = await _createSeededController();

    await tester.pumpWidget(NiyuktiApp(controller: controller));
    await tester.pumpAndSettle();

    // Pitch-black AMOLED dark theme is active by default
    final scaffold = tester.widget<Scaffold>(find.byType(Scaffold).first);
    expect(scaffold.backgroundColor, isNull); // uses Theme.scaffoldBackgroundColor
    final element = tester.element(find.byType(Scaffold).first);
    expect(Theme.of(element).scaffoldBackgroundColor, AppTheme.amoledBlack);

    // Step 1 of Onboarding: Regions & Boards
    expect(find.text('Choose Regions & Boards'), findsOneWidget);
    expect(find.text('Central Government'), findsOneWidget);
    expect(find.text('Odisha'), findsOneWidget);
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    // Step 2: Qualifications
    expect(find.text('Select Your Qualifications'), findsOneWidget);
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    // Step 3: Categories
    expect(find.text('Pick Alert Categories'), findsOneWidget);
    await tester.tap(find.text('Enable Alerts & Finish'));
    await tester.pumpAndSettle();

    // Now in HomeShell ("For You" tab)
    expect(find.text('For You'), findsWidgets);
    expect(find.text('OSSC CGLRE Admit Card Released'), findsOneWidget);
    // SSC MTS is 10th level, so not in default Graduate For You feed
    expect(find.text('SSC MTS Result Declared'), findsNothing);

    // Subtle board-health indicator should be visible for unreachable SSC
    expect(find.textContaining('1 portal unreachable'), findsOneWidget);

    // Bookmark the OSSC notice
    await tester.tap(find.byTooltip('Save notice').first);
    await tester.pumpAndSettle();

    // Switch to "All Notices" tab -> both notices appear
    await tester.tap(find.text('All Notices').last);
    await tester.pumpAndSettle();
    expect(find.text('SSC MTS Result Declared'), findsOneWidget);

    // Switch to "Saved" tab -> OSSC notice is bookmarked
    await tester.tap(find.text('Saved').last);
    await tester.pumpAndSettle();
    expect(find.text('OSSC CGLRE Admit Card Released'), findsOneWidget);

    // Switch to "Settings" tab -> verify disclaimer & toggle light theme
    await tester.tap(find.text('Settings').last);
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text(AppConstants.governmentDisclaimer),
      300,
    );
    expect(find.text(AppConstants.governmentDisclaimer), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Pitch-Black AMOLED Dark Theme'),
      -300,
    );
    await tester.tap(find.text('Pitch-Black AMOLED Dark Theme'));
    await tester.pumpAndSettle();
    expect(controller.preferences.themeMode, ThemeMode.light);
  });
}
