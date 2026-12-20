import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../constants/board_catalog.dart';
import '../models/notice.dart';
import '../services/link_launcher_service.dart';
import '../state/niyukti_controller.dart';
import '../theme/app_theme.dart';
import '../utils/date_formatter.dart';

class NoticeDetailSheet extends StatefulWidget {
  const NoticeDetailSheet({
    super.key,
    required this.notice,
    required this.controller,
  });

  final Notice notice;
  final NiyuktiController controller;

  static Future<void> show(
    BuildContext context, {
    required Notice notice,
    required NiyuktiController controller,
  }) async {
    await controller.markAsRead(notice.id);
    if (!context.mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => NoticeDetailSheet(
        notice: notice,
        controller: controller,
      ),
    );
  }

  @override
  State<NoticeDetailSheet> createState() => _NoticeDetailSheetState();
}

class _NoticeDetailSheetState extends State<NoticeDetailSheet> {
  bool _showRawText = false;

  Future<void> _openOfficial() async {
    final opened = await LinkLauncherService.openUrl(
      widget.notice.url,
      forceExternal: widget.controller.preferences.openInExternalBrowser,
      isPdf: widget.notice.isPdf,
    );
    if (!mounted || opened) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Could not open official link on this device'),
      ),
    );
  }

  Future<void> _addReminder() async {
    final opened = await LinkLauncherService.addCalendarReminder(widget.notice);
    if (!mounted || opened) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Could not launch Calendar on this device'),
      ),
    );
  }

  Future<void> _copyRefNumber(String ref) async {
    await Clipboard.setData(ClipboardData(text: ref));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Copied reference number: $ref')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final notice = widget.notice;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final brightness = theme.brightness;
    final isDark = brightness == Brightness.dark;

    final boardColor = AppTheme.boardColor(notice.board, brightness);
    final categoryColor = AppTheme.categoryColor(notice.category, brightness);
    final accentColor = AppTheme.noticeAccentColor(
      category: notice.category,
      isCorrigendum: notice.isCorrigendum,
      brightness: brightness,
    );
    final amberColor =
        isDark ? const Color(0xFFFBBF24) : const Color(0xFFD97706);

    final daysLeft = notice.daysUntilDeadline();
    final deadlinePill = DateFormatter.formatDeadlinePill(daysLeft);
    final publishedText = notice.publishedDate.isNotEmpty
        ? DateFormatter.formatIsoDateReadable(notice.publishedDate)
        : DateFormatter.formatNoticeDate(
            publishedAt: notice.publishedAt,
            publishedDate: notice.publishedDate,
            scrapedAt: notice.scrapedAt,
          );
    final scrapedText = notice.scrapedAt.isNotEmpty
        ? DateFormatter.formatSyncTimestamp(notice.scrapedAt)
        : null;
    final domainLabel = notice.sourceDomain;

    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final isSaved = widget.controller.isSaved(notice.id);
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 2, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    _DetailBadge(
                      label: BoardCatalog.boardShortLabel(notice.board),
                      color: boardColor,
                      filled: true,
                    ),
                    _DetailBadge(
                      label: BoardCatalog.categoryLabel(notice.category,
                          short: true),
                      color: categoryColor,
                      filled: false,
                    ),
                    if (notice.isCorrigendum)
                      _DetailBadge(
                        label: notice.displayNoticeType,
                        color: amberColor,
                        filled: true,
                      ),
                    if (deadlinePill != null)
                      _DetailBadge(
                        label: deadlinePill,
                        color: (daysLeft != null && daysLeft <= 3)
                            ? (isDark
                                ? const Color(0xFFFB7185)
                                : const Color(0xFFE11D48))
                            : amberColor,
                        filled: true,
                      ),
                    if (notice.isPdf)
                      _DetailBadge(
                        label: 'PDF',
                        color: scheme.error,
                        filled: false,
                      ),
                    ...notice.allQualifications.map(
                      (q) => Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: scheme.surfaceContainerHigh,
                          borderRadius: BorderRadius.circular(7),
                        ),
                        child: Text(
                          BoardCatalog.qualificationLabel(q, short: true),
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 4,
                      height: 44,
                      margin: const EdgeInsets.only(top: 2, right: 12),
                      decoration: BoxDecoration(
                        color: accentColor,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                    Expanded(
                      child: Text(
                        notice.displayTitle,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          height: 1.35,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: scheme.outlineVariant),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (notice.boardName.isNotEmpty)
                        _MetaRow(
                          icon: Icons.account_balance_outlined,
                          label: 'Board',
                          value: notice.boardName,
                        ),
                      if (notice.refNumber != null &&
                          notice.refNumber!.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        InkWell(
                          onTap: () => _copyRefNumber(notice.refNumber!),
                          borderRadius: BorderRadius.circular(6),
                          child: _MetaRow(
                            icon: Icons.tag_rounded,
                            label: 'Ref No.',
                            value: notice.refNumber!,
                            trailingIcon: Icons.copy_rounded,
                          ),
                        ),
                      ],
                      const SizedBox(height: 6),
                      _MetaRow(
                        icon: Icons.calendar_today_outlined,
                        label: 'Published',
                        value: publishedText,
                      ),
                      if (notice.deadlineDate != null &&
                          notice.deadlineDate!.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        _MetaRow(
                          icon: Icons.event_available_outlined,
                          label: 'Important Date',
                          value: DateFormatter.formatIsoDateReadable(
                            notice.deadlineDate!,
                          ),
                        ),
                      ],
                      if (scrapedText != null) ...[
                        const SizedBox(height: 6),
                        _MetaRow(
                          icon: Icons.sync_rounded,
                          label: 'Synced',
                          value: scrapedText,
                        ),
                      ],
                    ],
                  ),
                ),
                if (notice.hasDistinctRawTitle || notice.extra.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  InkWell(
                    onTap: () => setState(() => _showRawText = !_showRawText),
                    borderRadius: BorderRadius.circular(10),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: 6,
                        horizontal: 4,
                      ),
                      child: Row(
                        children: [
                          Icon(
                            _showRawText
                                ? Icons.expand_less_rounded
                                : Icons.expand_more_rounded,
                            size: 18,
                            color: scheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'Original Official Text',
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: scheme.onSurfaceVariant,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (_showRawText)
                    Container(
                      width: double.infinity,
                      margin: const EdgeInsets.only(top: 4),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: scheme.surfaceContainer,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SelectableText(
                            notice.title,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                              height: 1.4,
                            ),
                          ),
                          if (notice.extra.isNotEmpty) ...[
                            const SizedBox(height: 6),
                            Text(
                              notice.extra,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: scheme.onSurfaceVariant,
                                fontStyle: FontStyle.italic,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                ],
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _openOfficial,
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                    icon: const Icon(Icons.open_in_new_rounded, size: 18),
                    label: Text(
                      domainLabel.isNotEmpty
                          ? 'Open Official Notice ($domainLabel)'
                          : 'Open Official Notice',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () =>
                            widget.controller.toggleSaved(notice),
                        icon: Icon(
                          isSaved
                              ? Icons.bookmark_rounded
                              : Icons.bookmark_border_rounded,
                          size: 18,
                          color: isSaved ? scheme.primary : null,
                        ),
                        label: Text(isSaved ? 'Saved' : 'Save'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => LinkLauncherService.shareNotice(notice),
                        icon: const Icon(Icons.share_outlined, size: 18),
                        label: const Text('Share'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _addReminder,
                        icon: const Icon(
                          Icons.notification_add_outlined,
                          size: 18,
                        ),
                        label: const Text('Remind'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _DetailBadge extends StatelessWidget {
  const _DetailBadge({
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
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: filled ? 0.16 : 0.08),
        borderRadius: BorderRadius.circular(7),
        border: Border.all(
          color: color.withValues(alpha: filled ? 0.42 : 0.28),
          width: 0.8,
        ),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 11,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _MetaRow extends StatelessWidget {
  const _MetaRow({
    required this.icon,
    required this.label,
    required this.value,
    this.trailingIcon,
  });

  final IconData icon;
  final String label;
  final String value;
  final IconData? trailingIcon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Row(
      children: [
        Icon(icon, size: 15, color: scheme.onSurfaceVariant),
        const SizedBox(width: 8),
        Text(
          '$label: ',
          style: theme.textTheme.labelSmall?.copyWith(
            color: scheme.onSurfaceVariant,
            fontWeight: FontWeight.w600,
          ),
        ),
        Expanded(
          child: Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelSmall?.copyWith(
              color: scheme.onSurface,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        if (trailingIcon != null) ...[
          const SizedBox(width: 4),
          Icon(trailingIcon, size: 14, color: scheme.onSurfaceVariant),
        ],
      ],
    );
  }
}
