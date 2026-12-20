import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../constants/board_catalog.dart';
import '../models/notice.dart';
import '../utils/date_formatter.dart';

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
    final typeLabel = notice.displayNoticeType;
    final headline = notice.displayTitle;
    final buffer = StringBuffer()
      ..writeln('[$boardCode • $typeLabel]')
      ..writeln(headline);

    if (notice.refNumber != null && notice.refNumber!.isNotEmpty) {
      buffer.writeln('Ref: ${notice.refNumber}');
    }
    if (notice.deadlineDate != null && notice.deadlineDate!.isNotEmpty) {
      buffer.writeln(
        'Important Date: ${DateFormatter.formatIsoDateReadable(notice.deadlineDate!)}',
      );
    } else if (notice.publishedDate.isNotEmpty) {
      buffer.writeln(
        'Date: ${DateFormatter.formatIsoDateReadable(notice.publishedDate)}',
      );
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
        subject: '$boardCode: $headline',
      ),
    );
  }

  static Uri buildCalendarReminderUri(Notice notice, {DateTime? now}) {
    final refNow = now ?? DateTime.now();
    final eventDate = notice.parsedDeadlineDate ??
        DateTime(refNow.year, refNow.month, refNow.day);
    final nextDay = DateTime(eventDate.year, eventDate.month, eventDate.day + 1);

    String fmt(DateTime d) =>
        '${d.year.toString().padLeft(4, '0')}'
        '${d.month.toString().padLeft(2, '0')}'
        '${d.day.toString().padLeft(2, '0')}';

    final boardCode = BoardCatalog.boardShortLabel(notice.board);
    final summary = '[$boardCode] ${notice.displayTitle}';
    final details = StringBuffer()
      ..writeln('${notice.displayNoticeType} — ${notice.boardName.isNotEmpty ? notice.boardName : boardCode}');
    if (notice.refNumber != null && notice.refNumber!.isNotEmpty) {
      details.writeln('Ref No.: ${notice.refNumber}');
    }
    if (notice.url.isNotEmpty) {
      details.writeln('Official Notice: ${notice.url}');
    }
    details
      ..writeln()
      ..write('Added via Niyukti Exam Tracker.');

    return Uri.https(
      'calendar.google.com',
      '/calendar/render',
      {
        'action': 'TEMPLATE',
        'text': summary.length > 140 ? '${summary.substring(0, 137)}...' : summary,
        'dates': '${fmt(eventDate)}/${fmt(nextDay)}',
        'details': details.toString(),
      },
    );
  }

  static Future<bool> addCalendarReminder(Notice notice) async {
    final uri = buildCalendarReminderUri(notice);
    try {
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      return false;
    }
  }
}
