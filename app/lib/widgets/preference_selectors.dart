import 'package:material_ui/material_ui.dart';

import '../constants/board_catalog.dart';

class BoardRegionSelector extends StatelessWidget {
  const BoardRegionSelector({
    super.key,
    required this.catalog,
    required this.selectedBoards,
    required this.onChanged,
  });

  final List<RegionBoardsGroup> catalog;
  final Set<String> selectedBoards;
  final ValueChanged<Set<String>> onChanged;

  void _toggleBoard(String boardId) {
    final next = Set<String>.from(selectedBoards);
    if (next.contains(boardId)) {
      if (next.length == 1) return; // Keep at least one board active.
      next.remove(boardId);
    } else {
      next.add(boardId);
    }
    onChanged(next);
  }

  void _toggleRegion(RegionBoardsGroup group) {
    final regionIds = group.boards.map((b) => b.id).toSet();
    final allSelected = regionIds.every(selectedBoards.contains);
    final next = Set<String>.from(selectedBoards);
    if (allSelected) {
      if (next.difference(regionIds).isEmpty) return;
      next.removeAll(regionIds);
    } else {
      next.addAll(regionIds);
    }
    onChanged(next);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: catalog.map((group) {
        final regionAllSelected =
            group.boards.every((b) => selectedBoards.contains(b.id));
        return Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              group.region.name,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              group.region.subtitle,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      TextButton(
                        onPressed: () => _toggleRegion(group),
                        style: TextButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                        ),
                        child: Text(regionAllSelected ? 'Clear' : 'Select All'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  ...group.boards.map((board) {
                    final selected = selectedBoards.contains(board.id);
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: InkWell(
                        onTap: () => _toggleBoard(board.id),
                        borderRadius: BorderRadius.circular(12),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(12),
                            color: selected
                                ? scheme.primaryContainer.withValues(alpha: 0.45)
                                : scheme.surfaceContainerLow,
                            border: Border.all(
                              color: selected
                                  ? scheme.primary.withValues(alpha: 0.7)
                                  : scheme.outlineVariant,
                            ),
                          ),
                          child: Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: selected
                                      ? scheme.primary.withValues(alpha: 0.18)
                                      : scheme.surfaceContainerHigh,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  board.shortName,
                                  style: theme.textTheme.labelMedium?.copyWith(
                                    fontWeight: FontWeight.w800,
                                    color: selected
                                        ? scheme.primary
                                        : scheme.onSurface,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  board.fullName,
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                              Icon(
                                selected
                                    ? Icons.check_circle_rounded
                                    : Icons.radio_button_unchecked_rounded,
                                color: selected
                                    ? scheme.primary
                                    : scheme.onSurfaceVariant,
                                size: 22,
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  }),
                ],
              ),
            ),
          ),
        );
      }).toList(growable: false),
    );
  }
}

class FilterOptionSelector extends StatelessWidget {
  const FilterOptionSelector({
    super.key,
    required this.options,
    required this.selectedIds,
    required this.onChanged,
  });

  final List<FilterOptionMeta> options;
  final Set<String> selectedIds;
  final ValueChanged<Set<String>> onChanged;

  void _toggle(String id) {
    final next = Set<String>.from(selectedIds);
    if (next.contains(id)) {
      if (next.length == 1) return; // Require at least one selection.
      next.remove(id);
    } else {
      next.add(id);
    }
    onChanged(next);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Column(
      children: options.map((opt) {
        final selected = selectedIds.contains(opt.id);
        return Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: InkWell(
            onTap: () => _toggle(opt.id),
            borderRadius: BorderRadius.circular(14),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                color: selected
                    ? scheme.primaryContainer.withValues(alpha: 0.40)
                    : theme.cardTheme.color,
                border: Border.all(
                  color: selected
                      ? scheme.primary.withValues(alpha: 0.75)
                      : scheme.outlineVariant,
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          opt.label,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          opt.description,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Icon(
                    selected
                        ? Icons.check_circle_rounded
                        : Icons.radio_button_unchecked_rounded,
                    color: selected ? scheme.primary : scheme.onSurfaceVariant,
                    size: 22,
                  ),
                ],
              ),
            ),
          ),
        );
      }).toList(growable: false),
    );
  }
}
