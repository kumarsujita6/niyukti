import 'package:material_ui/material_ui.dart';

import '../constants/board_catalog.dart';
import '../models/notice.dart';
import '../services/link_launcher_service.dart';
import '../state/niyukti_controller.dart';
import '../utils/date_formatter.dart';
import '../widgets/notice_card.dart';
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
  late final TextEditingController _searchController;

  @override
  void initState() {
    super.initState();
    final initialQuery = widget.personalized
        ? widget.controller.forYouSearchQuery
        : widget.controller.allSearchQuery;
    _searchController = TextEditingController(text: initialQuery);
  }

  @override
  void dispose() {
    _searchController.dispose();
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

  Future<void> _openNotice(Notice notice) async {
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

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.controller;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    final notices = widget.personalized
        ? ctrl.forYouFilteredNotices
        : ctrl.allFilteredNotices;
    final activeBoard = widget.personalized
        ? ctrl.forYouBoardFilter
        : ctrl.allBoardFilter;
    final activeCategory = widget.personalized
        ? ctrl.forYouCategoryFilter
        : ctrl.allCategoryFilter;
    final searchQuery =
        widget.personalized ? ctrl.forYouSearchQuery : ctrl.allSearchQuery;

    if (_searchController.text != searchQuery) {
      _searchController.value = TextEditingValue(
        text: searchQuery,
        selection: TextSelection.collapsed(offset: searchQuery.length),
      );
    }

    final availableBoardIds = widget.personalized
        ? ctrl.preferences.selectedBoards.toList()
        : ctrl.boardCatalog
            .expand((g) => g.boards)
            .map((b) => b.id)
            .toList();
    availableBoardIds.sort();

    final availableCategories = widget.personalized
        ? BoardCatalog.categories
            .where((c) => ctrl.preferences.selectedCategories.contains(c.id))
            .toList(growable: false)
        : BoardCatalog.categories;

    final hasActiveFilters = activeBoard != null ||
        activeCategory != null ||
        searchQuery.trim().isNotEmpty;

    final syncLabel = ctrl.lastSyncedAt != null
        ? 'Synced ${DateFormatter.formatSyncTimestamp(ctrl.lastSyncedAt!)}'
        : 'Offline cache';

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.personalized ? 'For You' : 'All Notices'),
            Text(
              '${notices.length} ${notices.length == 1 ? 'notice' : 'notices'} • $syncLabel',
              style: theme.textTheme.labelSmall?.copyWith(
                color: scheme.onSurfaceVariant,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
        actions: [
          if (ctrl.isRefreshing)
            const Padding(
              padding: EdgeInsets.only(right: 16),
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
          if (ctrl.health != null && ctrl.health!.hasUnreachableBoards)
            PortalHealthBanner(
              health: ctrl.health!,
              onTap: () => PortalHealthSheet.show(context, ctrl.health!),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: TextField(
              controller: _searchController,
              onChanged: (value) {
                if (widget.personalized) {
                  ctrl.setForYouFilters(searchQuery: value);
                } else {
                  ctrl.setAllNoticesFilters(searchQuery: value);
                }
              },
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: 'Search notices, exams, boards...',
                prefixIcon: const Icon(Icons.search_rounded, size: 20),
                suffixIcon: searchQuery.isNotEmpty
                    ? IconButton(
                        tooltip: 'Clear search',
                        onPressed: () {
                          _searchController.clear();
                          if (widget.personalized) {
                            ctrl.setForYouFilters(searchQuery: '');
                          } else {
                            ctrl.setAllNoticesFilters(searchQuery: '');
                          }
                        },
                        icon: const Icon(Icons.close_rounded, size: 18),
                      )
                    : null,
              ),
            ),
          ),
          SizedBox(
            height: 40,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                if (hasActiveFilters) ...[
                  ActionChip(
                    avatar: const Icon(Icons.clear_all_rounded, size: 16),
                    label: const Text('Reset'),
                    onPressed: () {
                      _searchController.clear();
                      if (widget.personalized) {
                        ctrl.clearForYouFilters();
                      } else {
                        ctrl.clearAllNoticesFilters();
                      }
                    },
                  ),
                  const SizedBox(width: 8),
                ],
                ...availableBoardIds.map((boardId) {
                  final selected = activeBoard == boardId;
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: FilterChip(
                      selected: selected,
                      showCheckmark: false,
                      label: Text(BoardCatalog.boardShortLabel(boardId)),
                      onSelected: (isSelected) {
                        final next = isSelected ? boardId : null;
                        if (widget.personalized) {
                          ctrl.setForYouFilters(
                            boardFilter: next,
                            updateBoard: true,
                          );
                        } else {
                          ctrl.setAllNoticesFilters(
                            boardFilter: next,
                            updateBoard: true,
                          );
                        }
                      },
                    ),
                  );
                }),
                ...availableCategories.map((cat) {
                  final selected = activeCategory == cat.id;
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: FilterChip(
                      selected: selected,
                      showCheckmark: false,
                      label: Text(cat.shortLabel),
                      onSelected: (isSelected) {
                        final next = isSelected ? cat.id : null;
                        if (widget.personalized) {
                          ctrl.setForYouFilters(
                            categoryFilter: next,
                            updateCategory: true,
                          );
                        } else {
                          ctrl.setAllNoticesFilters(
                            categoryFilter: next,
                            updateCategory: true,
                          );
                        }
                      },
                    ),
                  );
                }),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: RefreshIndicator(
              onRefresh: _onRefresh,
              child: notices.isEmpty
                  ? _EmptyFeedView(
                      personalized: widget.personalized,
                      hasAnyNotices: ctrl.allNotices.isNotEmpty,
                      hasActiveFilters: hasActiveFilters,
                      isRefreshing: ctrl.isRefreshing,
                      onRetry: _onRefresh,
                      onClearFilters: () {
                        _searchController.clear();
                        if (widget.personalized) {
                          ctrl.clearForYouFilters();
                        } else {
                          ctrl.clearAllNoticesFilters();
                        }
                      },
                      onBrowseAll: widget.onNavigateToAllNotices,
                      onEditPreferences: widget.onNavigateToSettings,
                    )
                  : ListView.separated(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                      itemCount: notices.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 10),
                      itemBuilder: (context, index) {
                        final notice = notices[index];
                        return NoticeCard(
                          notice: notice,
                          isSaved: ctrl.isSaved(notice.id),
                          onTap: () => _openNotice(notice),
                          onToggleSave: () => ctrl.toggleSaved(notice),
                          onShare: () =>
                              LinkLauncherService.shareNotice(notice),
                        );
                      },
                    ),
            ),
          ),
        ],
      ),
    );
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
