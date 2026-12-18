import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'services/fcm_service.dart';
import 'services/local_storage_service.dart';
import 'services/notice_repository.dart';
import 'services/update_checker_service.dart';
import 'state/niyukti_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final storage = await LocalStorageService.create();
  final controller = NiyuktiController(
    storage: storage,
    repository: NoticeRepository(storage: storage),
    notifications: FcmNotificationClient(),
    updateChecker: UpdateCheckerService(),
  );

  await controller.initialize();

  runApp(NiyuktiApp(controller: controller));
}
