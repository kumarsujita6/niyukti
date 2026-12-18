import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../services/fcm_service.dart';
import '../services/link_launcher_service.dart';
import '../state/niyukti_controller.dart';
import 'feed_screen.dart';
import 'saved_screen.dart';
import 'settings_screen.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({
    super.key,
    required this.controller,
  });

  final NiyuktiController controller;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _selectedIndex = 0;
  StreamSubscription<IncomingPushNotice>? _fgSub;
  StreamSubscription<IncomingPushNotice>? _openSub;

  @override
  void initState() {
    super.initState();
    _fgSub = widget.controller.foregroundBannerStream.listen((push) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${push.title}: ${push.body}'),
          action: push.url.isNotEmpty
              ? SnackBarAction(
                  label: 'Open',
                  onPressed: () => LinkLauncherService.openUrl(
                    push.url,
                    forceExternal:
                        widget.controller.preferences.openInExternalBrowser,
                    isPdf: push.url.toLowerCase().endsWith('.pdf'),
                  ),
                )
              : null,
        ),
      );
      unawaited(widget.controller.refreshNotices(silent: true));
    });

    _openSub = widget.controller.openedNoticeStream.listen((push) {
      if (!mounted) return;
      if (push.url.isNotEmpty) {
        LinkLauncherService.openUrl(
          push.url,
          forceExternal: widget.controller.preferences.openInExternalBrowser,
          isPdf: push.url.toLowerCase().endsWith('.pdf'),
        );
      }
      unawaited(widget.controller.refreshNotices(silent: true));
    });
  }

  @override
  void dispose() {
    _fgSub?.cancel();
    _openSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.controller;
    final savedCount = ctrl.savedNotices.length;
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      body: IndexedStack(
        index: _selectedIndex,
        children: [
          FeedScreen(
            controller: ctrl,
            personalized: true,
            onNavigateToAllNotices: () => setState(() => _selectedIndex = 1),
            onNavigateToSettings: () => setState(() => _selectedIndex = 3),
          ),
          FeedScreen(
            controller: ctrl,
            personalized: false,
          ),
          SavedScreen(controller: ctrl),
          SettingsScreen(controller: ctrl),
        ],
      ),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          border: Border(
            top: BorderSide(color: scheme.outlineVariant, width: 0.8),
          ),
        ),
        child: NavigationBar(
          selectedIndex: _selectedIndex,
          onDestinationSelected: (idx) => setState(() => _selectedIndex = idx),
          destinations: [
            const NavigationDestination(
              icon: Icon(Icons.auto_awesome_outlined),
              selectedIcon: Icon(Icons.auto_awesome),
              label: 'For You',
            ),
            const NavigationDestination(
              icon: Icon(Icons.dynamic_feed_outlined),
              selectedIcon: Icon(Icons.dynamic_feed),
              label: 'All Notices',
            ),
            NavigationDestination(
              icon: savedCount > 0
                  ? Badge.count(
                      count: savedCount,
                      child: const Icon(Icons.bookmarks_outlined),
                    )
                  : const Icon(Icons.bookmarks_outlined),
              selectedIcon: savedCount > 0
                  ? Badge.count(
                      count: savedCount,
                      child: const Icon(Icons.bookmarks),
                    )
                  : const Icon(Icons.bookmarks),
              label: 'Saved',
            ),
            const NavigationDestination(
              icon: Icon(Icons.tune_outlined),
              selectedIcon: Icon(Icons.tune),
              label: 'Settings',
            ),
          ],
        ),
      ),
    );
  }
}
