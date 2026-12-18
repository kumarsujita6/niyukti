import 'dart:convert';

import 'package:http/http.dart' as http;

import '../constants/app_constants.dart';
import '../models/board_status.dart';
import '../models/notice.dart';
import 'local_storage_service.dart';

class RepositorySnapshot {
  const RepositorySnapshot({
    required this.feed,
    required this.status,
    required this.lastSyncedAt,
    required this.fromNetwork,
    required this.errorMessage,
  });

  final NoticesFeed? feed;
  final PortalHealthSummary? status;
  final String? lastSyncedAt;
  final bool fromNetwork;
  final String? errorMessage;
}

class NoticeRepository {
  NoticeRepository({
    required this.storage,
    http.Client? client,
  }) : _client = client ?? http.Client();

  final LocalStorageService storage;
  final http.Client _client;

  RepositorySnapshot loadCachedSnapshot() {
    return RepositorySnapshot(
      feed: storage.readCachedNotices(),
      status: storage.readCachedStatus(),
      lastSyncedAt: storage.readLastSyncedAt(),
      fromNetwork: false,
      errorMessage: null,
    );
  }

  Future<RepositorySnapshot> refreshFromNetwork() async {
    NoticesFeed? latestFeed = storage.readCachedNotices();
    PortalHealthSummary? latestStatus = storage.readCachedStatus();
    String? lastSyncedAt = storage.readLastSyncedAt();
    var anySuccess = false;
    String? firstError;

    final results = await Future.wait([
      _fetchJsonWithFallback([
        AppConstants.noticesRawUrl,
        AppConstants.noticesCdnUrl,
      ]),
      _fetchJsonWithFallback([
        AppConstants.statusRawUrl,
        AppConstants.statusCdnUrl,
      ]),
    ]);

    final noticesRes = results[0];
    if (noticesRes.rawJson != null && noticesRes.decoded != null) {
      try {
        latestFeed = NoticesFeed.fromJson(noticesRes.decoded!);
        await storage.saveCachedNoticesJson(noticesRes.rawJson!);
        anySuccess = true;
      } catch (err) {
        firstError ??= 'Invalid notices data format: $err';
      }
    } else if (noticesRes.error != null) {
      firstError ??= noticesRes.error;
    }

    final statusRes = results[1];
    if (statusRes.rawJson != null && statusRes.decoded != null) {
      try {
        latestStatus = PortalHealthSummary.fromJson(statusRes.decoded!);
        await storage.saveCachedStatusJson(statusRes.rawJson!);
        anySuccess = true;
      } catch (err) {
        firstError ??= 'Invalid status data format: $err';
      }
    } else if (statusRes.error != null) {
      firstError ??= statusRes.error;
    }

    if (anySuccess) {
      lastSyncedAt = DateTime.now().toUtc().toIso8601String();
      await storage.saveLastSyncedAt(lastSyncedAt);
    }

    return RepositorySnapshot(
      feed: latestFeed,
      status: latestStatus,
      lastSyncedAt: lastSyncedAt,
      fromNetwork: anySuccess,
      errorMessage: anySuccess ? null : (firstError ?? 'Network unavailable'),
    );
  }

  Future<_JsonFetchResult> _fetchJsonWithFallback(List<String> urls) async {
    String? lastError;
    for (final url in urls) {
      try {
        final response = await _client
            .get(
              Uri.parse(url),
              headers: const {
                'Accept': 'application/json',
                'Cache-Control': 'no-cache',
              },
            )
            .timeout(AppConstants.networkTimeout);

        if (response.statusCode < 200 || response.statusCode >= 300) {
          lastError = 'HTTP ${response.statusCode} while fetching updates';
          continue;
        }

        final body = utf8.decode(response.bodyBytes);
        final decoded = jsonDecode(body);
        if (decoded is Map<String, dynamic>) {
          return _JsonFetchResult(rawJson: body, decoded: decoded);
        }
        if (decoded is Map) {
          return _JsonFetchResult(
            rawJson: body,
            decoded: Map<String, dynamic>.from(decoded),
          );
        }
        lastError = 'Unexpected JSON structure';
      } catch (err) {
        lastError = 'Unable to reach update server ($err)';
      }
    }
    return _JsonFetchResult(error: lastError ?? 'Unable to fetch data');
  }
}

class _JsonFetchResult {
  const _JsonFetchResult({this.rawJson, this.decoded, this.error});

  final String? rawJson;
  final Map<String, dynamic>? decoded;
  final String? error;
}
