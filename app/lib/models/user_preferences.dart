import 'package:material_ui/material_ui.dart';

import '../constants/board_catalog.dart';

class UserPreferences {
  const UserPreferences({
    required this.selectedBoards,
    required this.selectedQualifications,
    required this.selectedCategories,
    required this.onboardingCompleted,
    required this.themeMode,
    required this.openInExternalBrowser,
    required this.subscribedTopics,
  });

  final Set<String> selectedBoards;
  final Set<String> selectedQualifications;
  final Set<String> selectedCategories;
  final bool onboardingCompleted;
  final ThemeMode themeMode;
  final bool openInExternalBrowser;
  final Set<String> subscribedTopics;

  factory UserPreferences.defaults() {
    return UserPreferences(
      selectedBoards: {'ssc', 'opsc', 'ossc', 'osssc'},
      selectedQualifications: {'grad', 'general'},
      selectedCategories: {'vacancy', 'admit', 'result', 'key', 'exam_date'},
      onboardingCompleted: false,
      themeMode: ThemeMode.dark,
      openInExternalBrowser: false,
      subscribedTopics: const {},
    );
  }

  /// Exact set of FCM topics expected by `scraper/notifier.py`.
  Set<String> get desiredFcmTopics {
    return {
      for (final board in selectedBoards) BoardCatalog.boardTopic(board),
      for (final qual in selectedQualifications) BoardCatalog.qualTopic(qual),
      for (final cat in selectedCategories) BoardCatalog.catTopic(cat),
    };
  }

  UserPreferences copyWith({
    Set<String>? selectedBoards,
    Set<String>? selectedQualifications,
    Set<String>? selectedCategories,
    bool? onboardingCompleted,
    ThemeMode? themeMode,
    bool? openInExternalBrowser,
    Set<String>? subscribedTopics,
  }) {
    return UserPreferences(
      selectedBoards: selectedBoards ?? this.selectedBoards,
      selectedQualifications:
          selectedQualifications ?? this.selectedQualifications,
      selectedCategories: selectedCategories ?? this.selectedCategories,
      onboardingCompleted: onboardingCompleted ?? this.onboardingCompleted,
      themeMode: themeMode ?? this.themeMode,
      openInExternalBrowser:
          openInExternalBrowser ?? this.openInExternalBrowser,
      subscribedTopics: subscribedTopics ?? this.subscribedTopics,
    );
  }

  factory UserPreferences.fromJson(Map<String, dynamic> json) {
    final defaults = UserPreferences.defaults();
    Set<String> readSet(String key, Set<String> fallback) {
      final raw = json[key];
      if (raw is! List) return fallback;
      return raw
          .map((e) => e.toString().trim().toLowerCase())
          .where((e) => e.isNotEmpty)
          .toSet();
    }

    final rawTheme = (json['theme_mode'] ?? 'dark').toString();
    final themeMode = switch (rawTheme) {
      'light' => ThemeMode.light,
      'system' => ThemeMode.system,
      _ => ThemeMode.dark,
    };

    return UserPreferences(
      selectedBoards: readSet('selected_boards', defaults.selectedBoards),
      selectedQualifications:
          readSet('selected_qualifications', defaults.selectedQualifications),
      selectedCategories:
          readSet('selected_categories', defaults.selectedCategories),
      onboardingCompleted: json['onboarding_completed'] == true,
      themeMode: themeMode,
      openInExternalBrowser: json['open_in_external_browser'] == true,
      subscribedTopics: readSet('subscribed_topics', const {}),
    );
  }

  Map<String, dynamic> toJson() => {
        'selected_boards': selectedBoards.toList()..sort(),
        'selected_qualifications': selectedQualifications.toList()..sort(),
        'selected_categories': selectedCategories.toList()..sort(),
        'onboarding_completed': onboardingCompleted,
        'theme_mode': switch (themeMode) {
          ThemeMode.light => 'light',
          ThemeMode.system => 'system',
          ThemeMode.dark => 'dark',
        },
        'open_in_external_browser': openInExternalBrowser,
        'subscribed_topics': subscribedTopics.toList()..sort(),
      };
}
