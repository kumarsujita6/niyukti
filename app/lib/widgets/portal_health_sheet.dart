import 'package:material_ui/material_ui.dart';

import '../constants/board_catalog.dart';
import '../models/board_status.dart';
import '../services/link_launcher_service.dart';
import '../utils/date_formatter.dart';

class PortalHealthBanner extends StatelessWidget {
  const PortalHealthBanner({
    super.key,
    required this.health,
    required this.onTap,
  });

  final PortalHealthSummary health;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    if (!health.hasUnreachableBoards) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final downBoards = health.unhealthyBoards;
    final names = downBoards
        .map((b) => BoardCatalog.boardShortLabel(b.board))
        .take(3)
        .join(', ');
    final extraCount = downBoards.length > 3 ? ' +${downBoards.length - 3}' : '';
    final warningColor = scheme.tertiary;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
      child: Material(
        color: warningColor.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: warningColor.withValues(alpha: 0.35)),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.cloud_off_rounded,
                  size: 16,
                  color: warningColor,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${downBoards.length} ${downBoards.length == 1 ? 'portal' : 'portals'} unreachable ($names$extraCount) • Showing cached notices',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: scheme.onSurface,
                      fontWeight: FontWeight.w500,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 4),
                Icon(
                  Icons.chevron_right_rounded,
                  size: 18,
                  color: scheme.onSurfaceVariant,
                ),
              ],
            ),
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
                      'Government Portal Health',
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
                        board.healthy ? scheme.secondary : scheme.error;
                    final lastSuccess = board.lastSuccess != null &&
                            board.lastSuccess!.isNotEmpty
                        ? DateFormatter.formatSyncTimestamp(board.lastSuccess!)
                        : 'Never';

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
                                  board.healthy ? 'Online' : 'Unreachable',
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
                                  ? 'Fetched ${board.noticesFetched} notices in ${(board.durationMs / 1000).toStringAsFixed(1)}s'
                                  : '${board.shortError} • Last success: $lastSuccess',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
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
