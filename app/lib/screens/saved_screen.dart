import 'package:material_ui/material_ui.dart';

import '../models/notice.dart';
import '../services/link_launcher_service.dart';
import '../state/niyukti_controller.dart';
import '../widgets/notice_card.dart';
import '../widgets/notice_detail_sheet.dart';

class SavedScreen extends StatefulWidget {
  const SavedScreen({
    super.key,
    required this.controller,
  });

  final NiyuktiController controller;

  @override
  State<SavedScreen> createState() => _SavedScreenState();
}

class _SavedScreenState extends State<SavedScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _openDetail(Notice notice) async {
    await NoticeDetailSheet.show(
      context,
      notice: notice,
      controller: widget.controller,
    );
  }

  Future<void> _openOfficial(Notice notice) async {
    await widget.controller.markAsRead(notice.id);
    final opened = await LinkLauncherService.openUrl(
      notice.url,
      forceExternal: widget.controller.preferences.openInExternalBrowser,
      isPdf: notice.isPdf,
    );
    if (!mounted || opened) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Could not open official link on this device'),
      ),
    );
  }

  Future<void> _confirmClearAll() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Clear all saved notices?'),
        content: const Text(
          'This removes all bookmarked notices from this device.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Clear All'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await widget.controller.clearAllSaved();
    }
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.controller;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final allSaved = ctrl.savedNotices;
    final filtered = _query.trim().isEmpty
        ? allSaved
        : allSaved.where((n) => n.matchesSearch(_query)).toList(growable: false);

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Saved'),
            Text(
              '${allSaved.length} ${allSaved.length == 1 ? 'bookmark' : 'bookmarks'} • Available offline',
              style: theme.textTheme.labelSmall?.copyWith(
                color: scheme.onSurfaceVariant,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
        actions: [
          if (allSaved.isNotEmpty)
            IconButton(
              tooltip: 'Clear all bookmarks',
              onPressed: _confirmClearAll,
              icon: const Icon(Icons.delete_sweep_outlined),
            ),
        ],
      ),
      body: allSaved.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.bookmark_border_rounded,
                      size: 48,
                      color: scheme.onSurfaceVariant,
                    ),
                    const SizedBox(height: 14),
                    Text(
                      'No saved notices yet',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Tap the bookmark icon on any vacancy, admit card, or result to keep it offline for quick reference.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
            )
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
                  child: TextField(
                    controller: _searchController,
                    onChanged: (v) => setState(() => _query = v),
                    decoration: InputDecoration(
                      hintText: 'Search saved notices...',
                      prefixIcon: const Icon(Icons.search_rounded, size: 20),
                      suffixIcon: _query.isNotEmpty
                          ? IconButton(
                              onPressed: () {
                                _searchController.clear();
                                setState(() => _query = '');
                              },
                              icon: const Icon(Icons.close_rounded, size: 18),
                            )
                          : null,
                    ),
                  ),
                ),
                Expanded(
                  child: filtered.isEmpty
                      ? Center(
                          child: Text(
                            'No saved notices match "$_query"',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                          itemCount: filtered.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: 10),
                          itemBuilder: (context, index) {
                            final notice = filtered[index];
                            return NoticeCard(
                              notice: notice,
                              isSaved: true,
                              isRead: ctrl.isRead(notice.id),
                              onTap: () => _openDetail(notice),
                              onToggleSave: () => ctrl.toggleSaved(notice),
                              onShare: () =>
                                  LinkLauncherService.shareNotice(notice),
                              onOpenOfficial: () => _openOfficial(notice),
                            );
                          },
                        ),
                ),
              ],
            ),
    );
  }
}
