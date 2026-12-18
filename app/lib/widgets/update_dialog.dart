import 'package:material_ui/material_ui.dart';

import '../models/app_release.dart';
import '../services/link_launcher_service.dart';

class UpdateAvailableDialog extends StatelessWidget {
  const UpdateAvailableDialog({
    super.key,
    required this.release,
    required this.currentVersion,
  });

  final AppRelease release;
  final String currentVersion;

  static Future<void> show(
    BuildContext context, {
    required AppRelease release,
    required String currentVersion,
  }) {
    return showDialog<void>(
      context: context,
      builder: (_) => UpdateAvailableDialog(
        release: release,
        currentVersion: currentVersion,
      ),
    );
  }

  String _formatSize(int? bytes) {
    if (bytes == null || bytes <= 0) return '';
    final mb = bytes / (1024 * 1024);
    return ' (${mb.toStringAsFixed(1)} MB)';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return AlertDialog(
      icon: Icon(Icons.system_update_rounded, color: scheme.primary, size: 32),
      title: Text('Update Available: ${release.tagName}'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'You are running v$currentVersion. A newer open-source APK release is ready${_formatSize(release.apkSizeBytes)}.',
              style: theme.textTheme.bodyMedium,
            ),
            if (release.body.isNotEmpty) ...[
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHigh,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  release.body,
                  maxLines: 8,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                    height: 1.4,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Later'),
        ),
        FilledButton.icon(
          onPressed: () async {
            Navigator.of(context).pop();
            await LinkLauncherService.openUrl(
              release.downloadTargetUrl,
              forceExternal: true,
            );
          },
          icon: const Icon(Icons.download_rounded, size: 18),
          label: const Text('Download APK'),
        ),
      ],
    );
  }
}
