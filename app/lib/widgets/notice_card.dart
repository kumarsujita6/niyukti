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
    required this.onTap,
    required this.onToggleSave,
    required this.onShare,
  });

  final Notice notice;
  final bool isSaved;
  final VoidCallback onTap;
  final VoidCallback onToggleSave;
  final VoidCallback onShare;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final brightness = theme.brightness;

    final boardColor = AppTheme.boardColor(notice.board, brightness);
    final categoryColor = AppTheme.categoryColor(notice.category, brightness);
    final boardLabel = BoardCatalog.boardShortLabel(notice.board);
    final categoryLabel =
        BoardCatalog.categoryLabel(notice.category, short: true);
    final dateText = DateFormatter.formatNoticeDate(
      publishedAt: notice.publishedAt,
      publishedDate: notice.publishedDate,
      scrapedAt: notice.scrapedAt,
    );

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 13, 10, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  _BadgePill(
                    label: boardLabel,
                    color: boardColor,
                    filled: true,
                  ),
                  const SizedBox(width: 6),
                  _BadgePill(
                    label: categoryLabel,
                    color: categoryColor,
                    filled: false,
                  ),
                  if (notice.isPdf) ...[
                    const SizedBox(width: 6),
                    _BadgePill(
                      label: 'PDF',
                      color: scheme.error,
                      filled: false,
                    ),
                  ],
                  const Spacer(),
                  Padding(
                    padding: const EdgeInsets.only(right: 4),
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
              const SizedBox(height: 10),
              Text(
                notice.title,
                maxLines: 4,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                  height: 1.35,
                  fontSize: 14.5,
                  color: scheme.onSurface,
                ),
              ),
              if (notice.extra.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  notice.extra,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
              const SizedBox(height: 10),
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: notice.allQualifications.map((q) {
                        return Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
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
                            ),
                          ),
                        );
                      }).toList(growable: false),
                    ),
                  ),
                  IconButton(
                    tooltip: isSaved ? 'Remove bookmark' : 'Save notice',
                    onPressed: onToggleSave,
                    visualDensity: VisualDensity.compact,
                    icon: Icon(
                      isSaved
                          ? Icons.bookmark_rounded
                          : Icons.bookmark_border_rounded,
                      size: 20,
                      color: isSaved ? scheme.primary : scheme.onSurfaceVariant,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Share notice',
                    onPressed: onShare,
                    visualDensity: VisualDensity.compact,
                    icon: Icon(
                      Icons.share_outlined,
                      size: 19,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(left: 2, right: 4),
                    child: Icon(
                      Icons.open_in_new_rounded,
                      size: 17,
                      color: scheme.onSurfaceVariant.withValues(alpha: 0.75),
                    ),
                  ),
                ],
              ),
            ],
          ),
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
  });

  final String label;
  final Color color;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: filled ? 0.18 : 0.10),
        borderRadius: BorderRadius.circular(7),
        border: Border.all(
          color: color.withValues(alpha: filled ? 0.45 : 0.30),
          width: 0.8,
        ),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.2,
        ),
      ),
    );
  }
}
