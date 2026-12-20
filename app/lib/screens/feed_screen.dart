import 'package:material_ui/material_ui.dart';

import '../constants/board_catalog.dart';
import '../models/notice.dart';
import '../services/link_launcher_service.dart';
import '../state/niyukti_controller.dart';
import '../utils/date_formatter.dart';
import '../widgets/notice_card.dart';
import '../widgets/notice_detail_sheet.dart';
import '../widgets/portal_health_sheet.dart';
import '../widgets/update_dialog.dart';

class FeedScreen extends StatefulWidget {
  const FeedScreen({
    super.key,
    required this.controller,
    required this.personalized,
    this.onNavigateToAllNotices,
    this.onNavigateToSettings,
  });

  final NiyuktiController controller;
  final bool personalized;
  final VoidCallback? onNavigateToAllNotices;
  final VoidCallback? onNavigateToSettings;

  @override
  State<FeedScreen> createState() => _FeedScreenState();
}

class _FeedScreenState extends State<FeedScreen> {
  TextEditingController? _searchController;

  @override
  void initState() {
    super.initState();
    if (!widget.personalized) {
      _searchController =
          TextEditingController(text: widget.controller.allSearchQuery);
    }
  }

  @override
  void dispose() {
    _searchController?.dispose();
    super.dispose();
  }

  Future<void> _onRefresh() async {
    final ok = await widget.controller.refreshNotices();
    if (!mounted) return;
    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Offline — showing cached notices from device storage'),
        ),
      );
    }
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

  Future<void> _markAllForYouRead() async {
    final unread = widget.controller.forYouUnreadCount;
    if (unread == 0) return;
    await widget.controller.markForYouAllRead();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Marked $unread ${unread == 1 ? 'notice' : 'notices'} as read',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.controller;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    final notices = widget.personalized
        ? ctrl.forYouBaseNotices
        : ctrl.allFilteredNotices;
    final unreadCount = widget.personalized ? ctrl.forYouUnreadCount : 0;

    final syncLabel = ctrl.lastSyncedAt != null
        ? 'Synced ${DateFormatter.formatSyncTimestamp(ctrl.lastSyncedAt!)}'
        : 'Offline cache';
    final subtitleText = widget.personalized
        ? (unreadCount > 0
            ? '${notices.length} notices • $unreadCount unread • $syncLabel'
            : '${notices.length} ${notices.length == 1 ? 'notice' : 'notices'} • $syncLabel')
        : '${notices.length} ${notices.length == 1 ? 'notice' : 'notices'} • $syncLabel';

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.personalized ? 'For You' : 'All Notices'),
            Text(
              subtitleText,
              style: theme.textTheme.labelSmall?.copyWith(
                color: scheme.onSurfaceVariant,
                fontWeight: FontWeight.w500,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
        actions: [
          if (widget.personalized)
            IconButton(
              tooltip: 'Mark all read',
              onPressed: unreadCount > 0 ? _markAllForYouRead : null,
              icon: const Icon(Icons.done_all_rounded),
            ),
          if (ctrl.health != null)
            Padding(
              padding: const EdgeInsets.only(right: 4),
              child: PortalHealthPill(
                health: ctrl.health!,
                onTap: () => PortalHealthSheet.show(context, ctrl.health!),
              ),
            ),
          if (ctrl.isRefreshing)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 14),
              child: SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            )
          else
            IconButton(
              tooltip: 'Refresh notices',
              onPressed: _onRefresh,
              icon: const Icon(Icons.refresh_rounded),
            ),
        ],
      ),
      body: Column(
        children: [
          if (ctrl.availableUpdate != null)
            _UpdateStrip(
              versionTag: ctrl.availableUpdate!.tagName,
              onTap: () => UpdateAvailableDialog.show(
                context,
                release: ctrl.availableUpdate!,
                currentVersion: ctrl.appVersion,
              ),
              onDismiss: ctrl.dismissUpdateBanner,
            ),
          if (!widget.personalized) _buildAllNoticesFilters(context),
          Expanded(
            child: RefreshIndicator(
              onRefresh: _onRefresh,
              child: notices.isEmpty
                  ? _EmptyFeedView(
                      personalized: widget.personalized,
                      hasAnyNotices: ctrl.allNotices.isNotEmpty,
                      hasActiveFilters: !widget.personalized && _hasAllFilters(),
                      isRefreshing: ctrl.isRefreshing,
                      onRetry: _onRefresh,
                      onClearFilters: _resetAllFilters,
                      onBrowseAll: widget.onNavigateToAllNotices,
                      onEditPreferences: widget.onNavigateToSettings,
                    )
                  : (widget.personalized
                      ? _buildGroupedForYouList(context, notices)
                      : _buildFlatAllList(context, notices)),
            ),
          ),
        ],
      ),
    );
  }

  bool _hasAllFilters() {
    final ctrl = widget.controller;
    return ctrl.allBoardFilter != null ||
        ctrl.allCategoryFilter != null ||
        ctrl.allQualificationFilter != null ||
        ctrl.allSearchQuery.trim().isNotEmpty;
  }

  void _resetAllFilters() {
    _searchController?.clear();
    widget.controller.clearAllNoticesFilters();
  }

  Widget _buildAllNoticesFilters(BuildContext context) {
    final ctrl = widget.controller;
    final scheme = Theme.of(context).colorScheme;
    final searchCtrl = _searchController!;
    final searchQuery = ctrl.allSearchQuery;

    if (searchCtrl.text != searchQuery) {
      searchCtrl.value = TextEditingValue(
        text: searchQuery,
        selection: TextSelection.collapsed(offset: searchQuery.length),
      );
    }

    final availableBoardIds = ctrl.boardCatalog
        .expand((g) => g.boards)
        .map((b) => b.id)
        .toList()
      ..sort();
    final hasActiveFilters = _hasAllFilters();

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: TextField(
            controller: searchCtrl,
            onChanged: (value) => ctrl.setAllNoticesFilters(searchQuery: value),
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: 'Search exams, ref no., boards...',
              prefixIcon: const Icon(Icons.search_rounded, size: 20),
              suffixIcon: searchQuery.isNotEmpty
                  ? IconButton(
                      tooltip: 'Clear search',
                      onPressed: () {
                        searchCtrl.clear();
                        ctrl.setAllNoticesFilters(searchQuery: '');
                      },
                      icon: const Icon(Icons.close_rounded, size: 18),
                    )
                  : null,
            ),
          ),
        ),
        SizedBox(
          height: 38,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            children: [
              if (hasActiveFilters) ...[
                ActionChip(
                  avatar: const Icon(Icons.clear_all_rounded, size: 16),
                  label: const Text('Reset'),
                  onPressed: _resetAllFilters,
                ),
                const SizedBox(width: 8),
              ],
              ...availableBoardIds.map((boardId) {
                final selected = ctrl.allBoardFilter == boardId;
                final boardHealth = ctrl.health?.boards[boardId];
                final dotColor = boardHealth == null
                    ? null
                    : (boardHealth.healthy ? scheme.secondary : scheme.tertiary);
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: FilterChip(
                    selected: selected,
                    showCheckmark: false,
                    avatar: dotColor == null
                        ? null
                        : Container(
                            width: 7,
                            height: 7,
                            decoration: BoxDecoration(
                              color: dotColor,
                              shape: BoxShape.circle,
                            ),
                          ),
                    label: Text(BoardCatalog.boardShortLabel(boardId)),
                    onSelected: (isSelected) => ctrl.setAllNoticesFilters(
                      boardFilter: isSelected ? boardId : null,
                      updateBoard: true,
                    ),
                  ),
                );
              }),
              ...BoardCatalog.categories.map((cat) {
                final selected = ctrl.allCategoryFilter == cat.id;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: FilterChip(
                    selected: selected,
                    showCheckmark: false,
                    label: Text(cat.shortLabel),
                    onSelected: (isSelected) => ctrl.setAllNoticesFilters(
                      categoryFilter: isSelected ? cat.id : null,
                      updateCategory: true,
                    ),
                  ),
                );
              }),
              ...BoardCatalog.qualifications.map((qual) {
                final selected = ctrl.allQualificationFilter == qual.id;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: FilterChip(
                    selected: selected,
                    showCheckmark: false,
                    label: Text(qual.shortLabel),
                    onSelected: (isSelected) => ctrl.setAllNoticesFilters(
                      qualificationFilter: isSelected ? qual.id : null,
                      updateQualification: true,
                    ),
                  ),
                );
              }),
            ],
          ),
        ),
        const SizedBox(height: 8),
      ],
    );
  }

  Widget _buildGroupedForYouList(BuildContext context, List<Notice> notices) {
    final ctrl = widget.controller;
    final now = DateTime.now();
    final buckets = <NoticeDateBucket, List<Notice>>{
      NoticeDateBucket.today: [],
      NoticeDateBucket.thisWeek: [],
      NoticeDateBucket.earlier: [],
    };
    for (final notice in notices) {
      final bucket = DateFormatter.bucketForNotice(
        publishedAt: notice.publishedAt,
        publishedDate: notice.publishedDate,
        scrapedAt: notice.scrapedAt,
        now: now,
      );
      buckets[bucket]!.add(notice);
    }

    final nonEmptyBuckets = [
      NoticeDateBucket.today,
      NoticeDateBucket.thisWeek,
      NoticeDateBucket.earlier,
    ].where((b) => buckets[b]!.isNotEmpty).toList(growable: false);

    return CustomScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: [
        for (final bucket in nonEmptyBuckets)
          SliverMainAxisGroup(
            slivers: [
              SliverPersistentHeader(
                pinned: true,
                delegate: _StickySectionHeaderDelegate(
                  label: DateFormatter.bucketLabel(bucket),
                  count: buckets[bucket]!.length,
                  backgroundColor: Theme.of(context).scaffoldBackgroundColor,
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                sliver: SliverList.separated(
                  itemCount: buckets[bucket]!.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    final notice = buckets[bucket]![index];
                    return NoticeCard(
                      notice: notice,
                      isSaved: ctrl.isSaved(notice.id),
                      isRead: ctrl.isRead(notice.id),
                      onTap: () => _openDetail(notice),
                      onToggleSave: () => ctrl.toggleSaved(notice),
                      onShare: () => LinkLauncherService.shareNotice(notice),
                      onOpenOfficial: () => _openOfficial(notice),
                    );
                  },
                ),
              ),
            ],
          ),
        const SliverPadding(padding: EdgeInsets.only(bottom: 16)),
      ],
    );
  }

  Widget _buildFlatAllList(BuildContext context, List<Notice> notices) {
    final ctrl = widget.controller;
    return ListView.separated(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      itemCount: notices.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        final notice = notices[index];
        return NoticeCard(
          notice: notice,
          isSaved: ctrl.isSaved(notice.id),
          isRead: ctrl.isRead(notice.id),
          onTap: () => _openDetail(notice),
          onToggleSave: () => ctrl.toggleSaved(notice),
          onShare: () => LinkLauncherService.shareNotice(notice),
          onOpenOfficial: () => _openOfficial(notice),
        );
      },
    );
  }
}

class _StickySectionHeaderDelegate extends SliverPersistentHeaderDelegate {
  _StickySectionHeaderDelegate({
    required this.label,
    required this.count,
    required this.backgroundColor,
  });

  final String label;
  final int count;
  final Color backgroundColor;

  @override
  double get minExtent => 36;

  @override
  double get maxExtent => 36;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Container(
      color: backgroundColor,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      alignment: Alignment.centerLeft,
      child: Row(
        children: [
          Text(
            label.toUpperCase(),
            style: theme.textTheme.labelSmall?.copyWith(
              color: scheme.primary,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.8,
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              '$count',
              style: theme.textTheme.labelSmall?.copyWith(
                color: scheme.onSurfaceVariant,
                fontWeight: FontWeight.w700,
                fontSize: 10,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Divider(
              height: 1,
              color: scheme.outlineVariant.withValues(alpha: 0.65),
            ),
          ),
        ],
      ),
    );
  }

  @override
  bool shouldRebuild(covariant _StickySectionHeaderDelegate oldDelegate) {
    return oldDelegate.label != label ||
        oldDelegate.count != count ||
        oldDelegate.backgroundColor != backgroundColor;
  }
}

class _UpdateStrip extends StatelessWidget {
  const _UpdateStrip({
    required this.versionTag,
    required this.onTap,
    required this.onDismiss,
  });

  final String versionTag;
  final VoidCallback onTap;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
      child: Material(
        color: scheme.primaryContainer.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
            child: Row(
              children: [
                Icon(Icons.system_update_rounded, size: 17, color: scheme.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Update $versionTag available — tap to download APK',
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: scheme.onSurface,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Dismiss',
                  onPressed: onDismiss,
                  visualDensity: VisualDensity.compact,
                  icon: Icon(
                    Icons.close_rounded,
                    size: 16,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _EmptyFeedView extends StatelessWidget {
  const _EmptyFeedView({
    required this.personalized,
    required this.hasAnyNotices,
    required this.hasActiveFilters,
    required this.isRefreshing,
    required this.onRetry,
    required this.onClearFilters,
    this.onBrowseAll,
    this.onEditPreferences,
  });

  final bool personalized;
  final bool hasAnyNotices;
  final bool hasActiveFilters;
  final bool isRefreshing;
  final VoidCallback onRetry;
  final VoidCallback onClearFilters;
  final VoidCallback? onBrowseAll;
  final VoidCallback? onEditPreferences;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    String title;
    String message;
    if (!hasAnyNotices) {
      title = isRefreshing ? 'Fetching latest notices...' : 'No notices cached yet';
      message = isRefreshing
          ? 'Pulling the latest official updates from GitHub.'
          : 'Connect to the internet and pull down to sync official board notices.';
    } else if (hasActiveFilters) {
      title = 'No matching notices';
      message = 'Try clearing your search text or filter chips.';
    } else if (personalized) {
      title = 'Nothing matching your preferences yet';
      message =
          'Adjust your boards, qualifications, or categories in Settings, or check All Notices so you never miss edge cases.';
    } else {
      title = 'No notices available';
      message = 'Pull down to check for fresh notices.';
    }

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 64),
      children: [
        Icon(
          !hasAnyNotices
              ? Icons.cloud_download_outlined
              : Icons.filter_list_off_rounded,
          size: 46,
          color: scheme.onSurfaceVariant,
        ),
        const SizedBox(height: 16),
        Text(
          title,
          textAlign: TextAlign.center,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          message,
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: scheme.onSurfaceVariant,
            height: 1.4,
          ),
        ),
        const SizedBox(height: 20),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 10,
          runSpacing: 10,
          children: [
            if (!hasAnyNotices && !isRefreshing)
              FilledButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('Sync Now'),
              ),
            if (hasActiveFilters)
              OutlinedButton.icon(
                onPressed: onClearFilters,
                icon: const Icon(Icons.clear_all_rounded, size: 18),
                label: const Text('Clear Filters'),
              ),
            if (hasAnyNotices && personalized && onBrowseAll != null)
              FilledButton.tonal(
                onPressed: onBrowseAll,
                child: const Text('View All Notices'),
              ),
            if (hasAnyNotices && personalized && onEditPreferences != null)
              OutlinedButton(
                onPressed: onEditPreferences,
                child: const Text('Edit Preferences'),
              ),
          ],
        ),
      ],
    );
  }
}
