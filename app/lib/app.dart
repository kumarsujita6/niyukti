import 'package:material_ui/material_ui.dart';

import '../constants/app_constants.dart';
import '../screens/home_shell.dart';
import '../screens/onboarding_screen.dart';
import '../state/niyukti_controller.dart';
import '../theme/app_theme.dart';

class NiyuktiApp extends StatelessWidget {
  const NiyuktiApp({
    super.key,
    required this.controller,
  });

  final NiyuktiController controller;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final prefs = controller.preferences;
        return MaterialApp(
          title: AppConstants.appName,
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light(),
          darkTheme: AppTheme.darkAmoled(),
          themeMode: prefs.themeMode,
          home: prefs.onboardingCompleted
              ? HomeShell(controller: controller)
              : OnboardingScreen(controller: controller),
        );
      },
    );
  }
}
