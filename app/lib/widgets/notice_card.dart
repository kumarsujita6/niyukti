import 'package:material_ui/material_ui.dart';

import '../constants/board_catalog.dart';
import '../models/notice.dart';
import '../theme/app_theme.dart';
import '../utils/date_formatter.dart';

class NoticeCard extends StatelessWidget {
  const NoticeCard({
    super.key,
    required this.notice,
    required this.isSaved,
    this.isRead = false,
    required this.onTap,
    required this.onToggleSave,
    required this.onShare,
    this.onOpenOfficial,
  });

  final Notice notice;
  final bool isSaved;
  final bool isRead;
  final VoidCallback onTap;
  final VoidCallback onToggleSave;
  final VoidCallback onShare;
  final VoidCallback? onOpenOfficial;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final brightness = theme.brightness;
    final isDark = brightness == Brightness.dark;

    final accentColor = AppTheme.noticeAccentColor(
      category: notice.category,
      isCorrigendum: notice.isCorrigendum,
      brightness: brightness,
    );
    final boardColor = AppTheme.boardColor(notice.board, brightness);
    final categoryColor = AppTheme.categoryColor(notice.category, brightness);
    final amberColor =
        isDark ? const Color(0xFFFBBF24) : const Color(0xFFD97706);

    final boardLabel = BoardCatalog.boardShortLabel(notice.board);
    final categoryLabel =
        BoardCatalog.categoryLabel(notice.category, short: true);
    final dateText = DateFormatter.formatNoticeDate(
      publishedAt: notice.publishedAt,
      publishedDate: notice.publishedDate,
      scrapedAt: notice.scrapedAt,
    );

    final daysLeft = notice.daysUntilDeadline();
    final deadlineLabel = DateFormatter.formatDeadlinePill(daysLeft);
    final urgentColor = (daysLeft != null && daysLeft <= 3)
        ? (isDark ? const Color(0xFFFB7185) : const Color(0xFFE11D48))
        : amberColor;

    final corrigendumLabel =
        notice.displayNoticeType == 'Extension' ? 'Extension' : 'Corrigendum';

    final headlineColor = isRead
        ? scheme.onSurface.withValues(alpha: isDark ? 0.68 : 0.62)
        : scheme.onSurface;

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Stack(
          children: [
            Positioned(
              left: 0,
              top: 0,
              bottom: 0,
              width: 4,
              child: ColoredBox(
                color: isRead ? accentColor.withValues(alpha: 0.45) : accentColor,
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Wrap(
                          spacing: 6,
                          runSpacing: 5,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            _BadgePill(
                              label: boardLabel,
                              color: boardColor,
                              filled: true,
                            ),
                            _BadgePill(
                              label: categoryLabel,
                              color: categoryColor,
                              filled: false,
                            ),
                            if (notice.isCorrigendum)
                              _BadgePill(
                                label: corrigendumLabel,
                                color: amberColor,
                                filled: true,
                              ),
                            if (deadlineLabel != null)
                              _BadgePill(
                                label: deadlineLabel,
                                color: urgentColor,
                                filled: true,
                                icon: Icons.schedule_rounded,
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Padding(
                        padding: const EdgeInsets.only(top: 2, right: 6),
                        child: Text(
                          dateText,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 9),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (!isRead)
                        Padding(
                          padding: const EdgeInsets.only(top: 6, right: 8),
                          child: Container(
                            width: 7,
                            height: 7,
                            decoration: BoxDecoration(
                              color: scheme.primary,
                              shape: BoxShape.circle,
                            ),
                          ),
                        ),
                      Expanded(
                        child: Text(
                          notice.displayTitle,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: isRead ? FontWeight.w500 : FontWeight.w700,
                            height: 1.32,
                            fontSize: 14.5,
                            color: headlineColor,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                    ],
                  ),
                  const SizedBox(height: 9),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            if (notice.refNumber != null &&
                                notice.refNumber!.isNotEmpty)
                              ConstrainedBox(
                                constraints: const BoxConstraints(maxWidth: 165),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: scheme.surfaceContainerLow,
                                    borderRadius: BorderRadius.circular(6),
                                    border: Border.all(
                                      color: scheme.outlineVariant,
                                      width: 0.7,
                                    ),
                                  ),
                                  child: Text(
                                    notice.refNumber!,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: scheme.onSurfaceVariant,
                                      fontWeight: FontWeight.w600,
                                      fontSize: 10.5,
                                    ),
                                  ),
                                ),
                              ),
                            ...notice.allQualifications.map((q) {
                              return Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: scheme.surfaceContainerHigh,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  BoardCatalog.qualificationLabel(q, short: true),
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: scheme.onSurfaceVariant,
                                    fontWeight: FontWeight.w600,
                                    fontSize: 10.5,
                                  ),
                                ),
                              );
                            }),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: isSaved ? 'Remove bookmark' : 'Save notice',
                        onPressed: onToggleSave,
                        visualDensity: VisualDensity.compact,
                        constraints:
                            const BoxConstraints(minWidth: 34, minHeight: 34),
                        padding: const EdgeInsets.all(6),
                        icon: Icon(
                          isSaved
                              ? Icons.bookmark_rounded
                              : Icons.bookmark_border_rounded,
                          size: 19,
                          color: isSaved
                              ? scheme.primary
                              : scheme.onSurfaceVariant,
                        ),
                      ),
                      IconButton(
                        tooltip: 'Share notice',
                        onPressed: onShare,
                        visualDensity: VisualDensity.compact,
                        constraints:
                            const BoxConstraints(minWidth: 34, minHeight: 34),
                        padding: const EdgeInsets.all(6),
                        icon: Icon(
                          Icons.share_outlined,
                          size: 18,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      IconButton(
                        tooltip: 'Open official notice',
                        onPressed: onOpenOfficial ?? onTap,
                        visualDensity: VisualDensity.compact,
                        constraints:
                            const BoxConstraints(minWidth: 34, minHeight: 34),
                        padding: const EdgeInsets.all(6),
                        icon: Icon(
                          Icons.open_in_new_rounded,
                          size: 18,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BadgePill extends StatelessWidget {
  const _BadgePill({
    required this.label,
    required this.color,
    required this.filled,
    this.icon,
  });

  final String label;
  final Color color;
  final bool filled;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: filled ? 0.16 : 0.08),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: color.withValues(alpha: filled ? 0.42 : 0.28),
          width: 0.8,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 11, color: color),
            const SizedBox(width: 3),
          ],
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.15,
            ),
          ),
        ],
      ),
    );
  }
}
