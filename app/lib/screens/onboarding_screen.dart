import 'package:material_ui/material_ui.dart';

import '../constants/app_constants.dart';
import '../constants/board_catalog.dart';
import '../state/niyukti_controller.dart';
import '../widgets/preference_selectors.dart';

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({
    super.key,
    required this.controller,
  });

  final NiyuktiController controller;

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  int _step = 0;
  bool _submitting = false;

  late Set<String> _boards;
  late Set<String> _qualifications;
  late Set<String> _categories;

  @override
  void initState() {
    super.initState();
    final prefs = widget.controller.preferences;
    _boards = Set<String>.from(prefs.selectedBoards);
    _qualifications = Set<String>.from(prefs.selectedQualifications);
    _categories = Set<String>.from(prefs.selectedCategories);
  }

  Future<void> _finish({required bool requestPermission}) async {
    if (_submitting) return;
    setState(() => _submitting = true);
    await widget.controller.completeOnboarding(
      boards: _boards,
      qualifications: _qualifications,
      categories: _categories,
      requestPermission: requestPermission,
    );
    if (mounted) {
      setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    const titles = [
      'Choose Regions & Boards',
      'Select Your Qualifications',
      'Pick Alert Categories',
    ];
    const subtitles = [
      'Follow the recruitment boards you care about. More states & boards sync automatically.',
      'We match official notices to your eligibility so your feed stays focused.',
      'Choose which notice updates trigger instant alerts on your device.',
    ];

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: scheme.primaryContainer,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          AppConstants.appName,
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: scheme.onPrimaryContainer,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        'Zero-login • Ad-free • Offline-first',
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      const Spacer(),
                      Text(
                        '${_step + 1}/3',
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: scheme.primary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: LinearProgressIndicator(
                      value: (_step + 1) / 3,
                      minHeight: 5,
                      backgroundColor: scheme.surfaceContainerHigh,
                    ),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    titles[_step],
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.4,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    subtitles[_step],
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                      height: 1.35,
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                child: SingleChildScrollView(
                  key: ValueKey(_step),
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
                  child: _buildStepBody(context),
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
              decoration: BoxDecoration(
                color: theme.scaffoldBackgroundColor,
                border: Border(
                  top: BorderSide(color: scheme.outlineVariant),
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      if (_step > 0) ...[
                        OutlinedButton(
                          onPressed: _submitting
                              ? null
                              : () => setState(() => _step -= 1),
                          child: const Text('Back'),
                        ),
                        const SizedBox(width: 12),
                      ],
                      Expanded(
                        child: FilledButton(
                          onPressed: _submitting
                              ? null
                              : () {
                                  if (_step < 2) {
                                    setState(() => _step += 1);
                                  } else {
                                    _finish(requestPermission: true);
                                  }
                                },
                          style: FilledButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 14),
                          ),
                          child: _submitting
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.2,
                                  ),
                                )
                              : Text(
                                  _step < 2
                                      ? 'Continue'
                                      : 'Enable Alerts & Finish',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                        ),
                      ),
                    ],
                  ),
                  if (_step == 2) ...[
                    const SizedBox(height: 6),
                    TextButton(
                      onPressed: _submitting
                          ? null
                          : () => _finish(requestPermission: false),
                      child: const Text('Continue without notifications'),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStepBody(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    switch (_step) {
      case 0:
        return BoardRegionSelector(
          catalog: widget.controller.boardCatalog,
          selectedBoards: _boards,
          onChanged: (next) => setState(() => _boards = next),
        );
      case 1:
        return FilterOptionSelector(
          options: BoardCatalog.qualifications,
          selectedIds: _qualifications,
          onChanged: (next) => setState(() => _qualifications = next),
        );
      default:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FilterOptionSelector(
              options: BoardCatalog.categories,
              selectedIds: _categories,
              onChanged: (next) => setState(() => _categories = next),
            ),
            const SizedBox(height: 8),
            Card(
              color: scheme.surfaceContainerLow,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.notifications_active_outlined,
                      size: 20,
                      color: scheme.primary,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'No account or phone number needed. Your device subscribes anonymously only to the topics you pick (${_boards.length} boards, ${_qualifications.length} qualifications, ${_categories.length} categories).',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                          height: 1.35,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
    }
  }
}
