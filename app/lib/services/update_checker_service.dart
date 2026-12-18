import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';

import '../constants/app_constants.dart';
import '../models/app_release.dart';

enum UpdateStatus {
  upToDate,
  updateAvailable,
  noReleasesYet,
  error,
}

class UpdateCheckResult {
  const UpdateCheckResult({
    required this.status,
    required this.currentVersion,
    this.latestRelease,
    this.message,
  });

  final UpdateStatus status;
  final String currentVersion;
  final AppRelease? latestRelease;
  final String? message;
}

class UpdateCheckerService {
  UpdateCheckerService({
    http.Client? client,
    Future<String> Function()? versionReader,
  })  : _client = client ?? http.Client(),
        _versionReader = versionReader ?? _defaultVersionReader;

  final http.Client _client;
  final Future<String> Function() _versionReader;

  static Future<String> _defaultVersionReader() async {
    final info = await PackageInfo.fromPlatform();
    return info.version;
  }

  Future<String> getCurrentVersion() => _versionReader();

  Future<UpdateCheckResult> checkForUpdate() async {
    final currentVersion = await _versionReader();
    try {
      final response = await _client
          .get(
            Uri.parse(AppConstants.latestReleaseApiUrl),
            headers: const {
              'Accept': 'application/vnd.github+json',
              'User-Agent': 'Niyukti-Android-App',
            },
          )
          .timeout(AppConstants.networkTimeout);

      if (response.statusCode == 404) {
        return UpdateCheckResult(
          status: UpdateStatus.noReleasesYet,
          currentVersion: currentVersion,
          message: 'No public APK releases published yet.',
        );
      }

      if (response.statusCode < 200 || response.statusCode >= 300) {
        return UpdateCheckResult(
          status: UpdateStatus.error,
          currentVersion: currentVersion,
          message: 'GitHub returned HTTP ${response.statusCode}.',
        );
      }

      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is! Map) {
        return UpdateCheckResult(
          status: UpdateStatus.error,
          currentVersion: currentVersion,
          message: 'Unexpected release metadata response.',
        );
      }

      final release = AppRelease.fromGitHubJson(
        Map<String, dynamic>.from(decoded),
      );
      if (release.tagName.isEmpty) {
        return UpdateCheckResult(
          status: UpdateStatus.noReleasesYet,
          currentVersion: currentVersion,
          message: 'No release tag found.',
        );
      }

      if (release.isNewerThan(currentVersion)) {
        return UpdateCheckResult(
          status: UpdateStatus.updateAvailable,
          currentVersion: currentVersion,
          latestRelease: release,
        );
      }

      return UpdateCheckResult(
        status: UpdateStatus.upToDate,
        currentVersion: currentVersion,
        latestRelease: release,
        message: 'You are on the latest version (v$currentVersion).',
      );
    } catch (err) {
      return UpdateCheckResult(
        status: UpdateStatus.error,
        currentVersion: currentVersion,
        message: 'Unable to check for updates right now.',
      );
    }
  }
}
