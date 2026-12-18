import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../constants/board_catalog.dart';
import '../models/notice.dart';

class LinkLauncherService {
  LinkLauncherService._();

  static Future<bool> openUrl(
    String rawUrl, {
    bool forceExternal = false,
    bool isPdf = false,
  }) async {
    final uri = Uri.tryParse(rawUrl.trim());
    if (uri == null || !(uri.scheme == 'https' || uri.scheme == 'http')) {
      return false;
    }

    // PDFs open much more cleanly in external PDF viewers / download managers.
    final preferredMode = (forceExternal || isPdf)
        ? LaunchMode.externalApplication
        : LaunchMode.inAppBrowserView;

    try {
      final launched = await launchUrl(uri, mode: preferredMode);
      if (launched) return true;
    } catch (_) {
      // Fall through to alternative mode.
    }

    try {
      return await launchUrl(
        uri,
        mode: preferredMode == LaunchMode.inAppBrowserView
            ? LaunchMode.externalApplication
            : LaunchMode.platformDefault,
      );
    } catch (_) {
      return false;
    }
  }

  static Future<void> shareNotice(Notice notice) async {
    final boardCode = BoardCatalog.boardShortLabel(notice.board);
    final catLabel = BoardCatalog.categoryLabel(notice.category, short: true);
    final buffer = StringBuffer()
      ..writeln('[$boardCode • $catLabel]')
      ..writeln(notice.title);

    if (notice.publishedDate.isNotEmpty) {
      buffer.writeln('Date: ${notice.publishedDate}');
    }
    if (notice.url.isNotEmpty) {
      buffer
        ..writeln()
        ..writeln('Official Link: ${notice.url}');
    }
    buffer
      ..writeln()
      ..write('Shared via Niyukti (Ad-free Govt Job Alerts)');

    await SharePlus.instance.share(
      ShareParams(
        text: buffer.toString(),
        subject: '$boardCode: ${notice.title}',
      ),
    );
  }
}
