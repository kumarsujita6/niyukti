import 'package:material_ui/material_ui.dart';

import '../models/board_status.dart';
import '../services/link_launcher_service.dart';
import '../utils/date_formatter.dart';

/// Compact AppBar status pill replacing the legacy full-width warning banner.
class PortalHealthPill extends StatelessWidget {
  const PortalHealthPill({
    super.key,
    required this.health,
    required this.onTap,
  });

  final PortalHealthSummary health;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final degradedCount = health.unhealthyBoards.length;
    final allHealthy = degradedCount == 0;
    final color = allHealthy ? scheme.secondary : scheme.tertiary;

    return Tooltip(
      message: allHealthy
          ? 'All ${health.totalBoards} portals healthy — tap for details'
          : '$degradedCount ${degradedCount == 1 ? 'portal' : 'portals'} degraded — tap for details',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: color.withValues(alpha: 0.35), width: 0.9),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (allHealthy)
                Icon(Icons.check_circle_rounded, size: 14, color: color)
              else
                Container(
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                  ),
                ),
              const SizedBox(width: 5),
              Text(
                allHealthy
                    ? '${health.healthyBoards}/${health.totalBoards}'
                    : '$degradedCount',
                style: TextStyle(
                  color: color,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class PortalHealthSheet extends StatelessWidget {
  const PortalHealthSheet({
    super.key,
    required this.health,
  });

  final PortalHealthSummary health;

  static Future<void> show(BuildContext context, PortalHealthSummary health) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => PortalHealthSheet(health: health),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final boards = health.boards.values.toList(growable: false);

    return SafeArea(
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.62,
        minChildSize: 0.4,
        maxChildSize: 0.9,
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
                      'Government Portal Status',
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${health.healthyBoards} of ${health.totalBoards} boards reachable • Checked ${DateFormatter.formatSyncTimestamp(health.lastChecked)}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: ListView.separated(
                  controller: scrollController,
                  padding: const EdgeInsets.all(16),
                  itemCount: boards.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    final board = boards[index];
                    final statusColor =
                        board.healthy ? scheme.secondary : scheme.tertiary;
                    final lastSuccess = board.lastSuccess != null &&
                            board.lastSuccess!.isNotEmpty
                        ? DateFormatter.formatSyncTimestamp(board.lastSuccess!)
                        : 'Never';
                    final lastChecked = board.lastChecked.isNotEmpty
                        ? DateFormatter.formatSyncTimestamp(board.lastChecked)
                        : 'Unknown';

                    return Card(
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  width: 9,
                                  height: 9,
                                  decoration: BoxDecoration(
                                    color: statusColor,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    board.boardName,
                                    style: theme.textTheme.titleSmall?.copyWith(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                Text(
                                  board.healthy ? 'Healthy' : 'Degraded',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: statusColor,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              board.healthy
                                  ? 'Fetched ${board.noticesFetched} notices in ${(board.durationMs / 1000).toStringAsFixed(1)}s • Synced $lastChecked${board.sslFallback ? ' • SSL fallback' : ''}'
                                  : '${board.shortError} • Last success: $lastSuccess',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                            if (!board.healthy &&
                                board.error != null &&
                                board.error!.trim().isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Text(
                                board.error!.trim(),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: scheme.onSurfaceVariant
                                      .withValues(alpha: 0.78),
                                ),
                              ),
                            ],
                            if (board.url.isNotEmpty) ...[
                              const SizedBox(height: 8),
                              Align(
                                alignment: Alignment.centerRight,
                                child: TextButton.icon(
                                  onPressed: () =>
                                      LinkLauncherService.openUrl(board.url),
                                  icon: const Icon(
                                    Icons.open_in_new_rounded,
                                    size: 16,
                                  ),
                                  label: const Text('Open Official Portal'),
                                  style: TextButton.styleFrom(
                                    visualDensity: VisualDensity.compact,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
