import 'package:material_ui/material_ui.dart';

import '../constants/app_constants.dart';
import '../constants/board_catalog.dart';
import '../services/fcm_service.dart';
import '../services/link_launcher_service.dart';
import '../services/update_checker_service.dart';
import '../state/niyukti_controller.dart';
import '../utils/date_formatter.dart';
import '../widgets/portal_health_sheet.dart';
import '../widgets/preference_selectors.dart';
import '../widgets/update_dialog.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({
    super.key,
    required this.controller,
  });

  final NiyuktiController controller;

  Future<void> _editBoards(BuildContext context) async {
    var draft = Set<String>.from(controller.preferences.selectedBoards);
    final saved = await showModalBottomSheet<Set<String>>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            return _EditorSheet(
              title: 'Regions & Boards',
              subtitle:
                  'Select the recruitment commissions you want in For You and push alerts.',
              child: BoardRegionSelector(
                catalog: controller.boardCatalog,
                selectedBoards: draft,
                onChanged: (next) => setModalState(() => draft = next),
              ),
              onSave: () => Navigator.of(context).pop(draft),
            );
          },
        );
      },
    );
    if (saved != null) {
      await controller.updateAlertPreferences(boards: saved);
    }
  }

  Future<void> _editOptions({
    required BuildContext context,
    required String title,
    required String subtitle,
    required List<FilterOptionMeta> options,
    required Set<String> current,
    required Future<void> Function(Set<String> next) onApply,
  }) async {
    var draft = Set<String>.from(current);
    final saved = await showModalBottomSheet<Set<String>>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            return _EditorSheet(
              title: title,
              subtitle: subtitle,
              child: FilterOptionSelector(
                options: options,
                selectedIds: draft,
                onChanged: (next) => setModalState(() => draft = next),
              ),
              onSave: () => Navigator.of(context).pop(draft),
            );
          },
        );
      },
    );
    if (saved != null) {
      await onApply(saved);
    }
  }

  Future<void> _checkUpdates(BuildContext context) async {
    final result = await controller.checkForUpdates(manual: true);
    if (!context.mounted) return;

    if (result.status == UpdateStatus.updateAvailable &&
        result.latestRelease != null) {
      await UpdateAvailableDialog.show(
        context,
        release: result.latestRelease!,
        currentVersion: result.currentVersion,
      );
      return;
    }

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          result.message ?? 'Checked GitHub Releases.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final prefs = controller.preferences;
    final isDark = prefs.themeMode != ThemeMode.light;
    final health = controller.health;

    final boardSummary = prefs.selectedBoards
        .map(BoardCatalog.boardShortLabel)
        .toList()
      ..sort();
    final qualSummary = prefs.selectedQualifications
        .map((q) => BoardCatalog.qualificationLabel(q, short: true))
        .toList();
    final catSummary = prefs.selectedCategories
        .map((c) => BoardCatalog.categoryLabel(c, short: true))
        .toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Settings'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
        children: [
          _SectionLabel('Appearance & Reading'),
          Card(
            child: Column(
              children: [
                SwitchListTile(
                  secondary: Icon(
                    isDark ? Icons.dark_mode_rounded : Icons.light_mode_rounded,
                  ),
                  title: const Text('Pitch-Black AMOLED Dark Theme'),
                  subtitle: Text(
                    isDark
                        ? 'Pure #000000 background active'
                        : 'Light theme active',
                  ),
                  value: isDark,
                  onChanged: (_) => controller.toggleDarkLightTheme(),
                ),
                const Divider(height: 1),
                SwitchListTile(
                  secondary: const Icon(Icons.open_in_browser_rounded),
                  title: const Text('Always Open in External Browser'),
                  subtitle: const Text(
                    'Off uses Chrome Custom Tab for web pages and external viewer for PDFs',
                  ),
                  value: prefs.openInExternalBrowser,
                  onChanged: controller.setOpenInExternalBrowser,
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          _SectionLabel('Alert Preferences'),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.account_balance_outlined),
                  title: const Text('Regions & Boards'),
                  subtitle: Text(boardSummary.join(', ')),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => _editBoards(context),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.school_outlined),
                  title: const Text('Qualifications'),
                  subtitle: Text(qualSummary.join(', ')),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => _editOptions(
                    context: context,
                    title: 'Qualifications',
                    subtitle:
                        'Select your education levels for For You filtering and push alerts.',
                    options: BoardCatalog.qualifications,
                    current: prefs.selectedQualifications,
                    onApply: (next) =>
                        controller.updateAlertPreferences(qualifications: next),
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.category_outlined),
                  title: const Text('Alert Categories'),
                  subtitle: Text(catSummary.join(', ')),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => _editOptions(
                    context: context,
                    title: 'Alert Categories',
                    subtitle:
                        'Choose which notice types appear in For You and push alerts.',
                    options: BoardCatalog.categories,
                    current: prefs.selectedCategories,
                    onApply: (next) =>
                        controller.updateAlertPreferences(categories: next),
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: Icon(
                    controller.notificationPermission ==
                            NotificationPermissionState.granted
                        ? Icons.notifications_active_rounded
                        : Icons.notifications_off_outlined,
                    color: controller.notificationPermission ==
                            NotificationPermissionState.granted
                        ? scheme.secondary
                        : scheme.onSurfaceVariant,
                  ),
                  title: const Text('Push Notification Permission'),
                  subtitle: Text(_permissionText(controller)),
                  trailing: controller.isFirebaseAvailable &&
                          controller.notificationPermission !=
                              NotificationPermissionState.granted
                      ? FilledButton.tonal(
                          onPressed: () async {
                            await controller.requestNotificationPermission();
                          },
                          child: const Text('Allow'),
                        )
                      : null,
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          _SectionLabel('App & Updates'),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.system_update_rounded),
                  title: const Text('Check for Updates'),
                  subtitle: Text('Installed version v${controller.appVersion}'),
                  trailing: controller.isCheckingUpdates
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.chevron_right_rounded),
                  onTap: controller.isCheckingUpdates
                      ? null
                      : () => _checkUpdates(context),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.code_rounded),
                  title: const Text('Open-Source Repository'),
                  subtitle: Text(
                    '${AppConstants.githubOwner}/${AppConstants.githubRepo}',
                  ),
                  trailing: const Icon(Icons.open_in_new_rounded, size: 18),
                  onTap: () => LinkLauncherService.openUrl(
                    AppConstants.githubRepoUrl,
                    forceExternal: true,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          Card(
            clipBehavior: Clip.antiAlias,
            child: Theme(
              data: theme.copyWith(dividerColor: Colors.transparent),
              child: ExpansionTile(
                leading: const Icon(Icons.build_circle_outlined),
                title: const Text(
                  'Sync & Diagnostics',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: Text(
                  health == null
                      ? '${controller.allNotices.length} cached notices • v${controller.appVersion}'
                      : '${health.healthyBoards}/${health.totalBoards} portals online • v${controller.appVersion}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                children: [
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.offline_pin_outlined),
                    title: const Text('Offline Notice Cache'),
                    subtitle: Text(
                      '${controller.allNotices.length} notices cached • ${controller.lastSyncedAt != null ? 'Synced ${DateFormatter.formatSyncTimestamp(controller.lastSyncedAt!)}' : 'Not synced yet'}',
                    ),
                    trailing: TextButton(
                      onPressed: controller.isRefreshing
                          ? null
                          : () => controller.refreshNotices(),
                      child:
                          Text(controller.isRefreshing ? 'Syncing...' : 'Sync'),
                    ),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: Icon(
                      health != null && health.hasUnreachableBoards
                          ? Icons.warning_amber_rounded
                          : Icons.check_circle_outline_rounded,
                      color: health != null && health.hasUnreachableBoards
                          ? scheme.tertiary
                          : scheme.secondary,
                    ),
                    title: const Text('Government Portal Health'),
                    subtitle: Text(
                      health == null
                          ? 'Sync once to load portal status'
                          : '${health.healthyBoards} of ${health.totalBoards} boards reachable',
                    ),
                    trailing: health != null
                        ? const Icon(Icons.chevron_right_rounded)
                        : null,
                    onTap: health != null
                        ? () => PortalHealthSheet.show(context, health)
                        : null,
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: controller.isSyncingTopics
                        ? const SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.hub_outlined),
                    title: const Text('FCM Topic Channels'),
                    subtitle: Text(
                      controller.isFirebaseAvailable
                          ? '${prefs.desiredFcmTopics.length} FCM topic channels configured (${prefs.subscribedTopics.length} synced)'
                          : controller.firebaseUnavailableReason ??
                              'Local filtering active (Firebase not configured)',
                    ),
                    trailing: controller.isFirebaseAvailable
                        ? TextButton(
                            onPressed: controller.isSyncingTopics
                                ? null
                                : controller.resyncTopics,
                            child: const Text('Resync'),
                          )
                        : null,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),
          _SectionLabel('Disclaimer'),
          Card(
            color: scheme.surfaceContainerLow,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.info_outline_rounded,
                    size: 20,
                    color: scheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      AppConstants.governmentDisclaimer,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                        height: 1.45,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _permissionText(NiyuktiController ctrl) {
    if (!ctrl.isFirebaseAvailable) {
      return 'Push notifications disabled (no google-services.json in this build)';
    }
    return switch (ctrl.notificationPermission) {
      NotificationPermissionState.granted =>
        'Granted — instant topic alerts enabled',
      NotificationPermissionState.denied =>
        'Denied — enable notifications in Android settings or tap Allow',
      NotificationPermissionState.unavailable => 'Unavailable on this device',
      NotificationPermissionState.unknown => 'Tap Allow to enable instant alerts',
    };
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8),
      child: Text(
        text,
        style: theme.textTheme.labelLarge?.copyWith(
          color: theme.colorScheme.primary,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _EditorSheet extends StatelessWidget {
  const _EditorSheet({
    required this.title,
    required this.subtitle,
    required this.child,
    required this.onSave,
  });

  final String title;
  final String subtitle;
  final Widget child;
  final VoidCallback onSave;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return SafeArea(
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.78,
        minChildSize: 0.45,
        maxChildSize: 0.94,
        builder: (context, scrollController) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: SingleChildScrollView(
                  controller: scrollController,
                  padding: const EdgeInsets.all(16),
                  child: child,
                ),
              ),
              Container(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
                decoration: BoxDecoration(
                  border: Border(top: BorderSide(color: scheme.outlineVariant)),
                ),
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: onSave,
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                    child: const Text(
                      'Save & Sync Preferences',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
