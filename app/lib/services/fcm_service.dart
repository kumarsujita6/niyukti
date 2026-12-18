import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

enum NotificationPermissionState {
  granted,
  denied,
  unavailable,
  unknown,
}

class IncomingPushNotice {
  const IncomingPushNotice({
    required this.title,
    required this.body,
    required this.noticeId,
    required this.board,
    required this.url,
  });

  final String title;
  final String body;
  final String noticeId;
  final String board;
  final String url;

  factory IncomingPushNotice.fromRemoteMessage(RemoteMessage message) {
    final data = message.data;
    final rawTitle = message.notification?.title ??
        (data['board'] != null
            ? '[${data['board'].toString().toUpperCase()}] Official Notice'
            : 'Niyukti Alert');
    final rawBody =
        message.notification?.body ?? (data['title'] ?? '').toString();

    return IncomingPushNotice(
      title: rawTitle.trim(),
      body: rawBody.trim(),
      noticeId: (data['id'] ?? '').toString().trim(),
      board: (data['board'] ?? '').toString().trim().toLowerCase(),
      url: (data['url'] ?? '').toString().trim(),
    );
  }
}

class TopicSyncResult {
  const TopicSyncResult({
    required this.syncedTopics,
    required this.failedTopics,
    required this.firebaseAvailable,
  });

  final Set<String> syncedTopics;
  final Set<String> failedTopics;
  final bool firebaseAvailable;

  bool get hasFailures => failedTopics.isNotEmpty;
}

abstract class NotificationSyncClient {
  bool get isAvailable;
  String? get unavailableReason;
  NotificationPermissionState get permissionState;

  Stream<IncomingPushNotice> get onForegroundNotice;
  Stream<IncomingPushNotice> get onNoticeOpened;

  Future<void> initialize();
  Future<NotificationPermissionState> requestPermission();
  Future<NotificationPermissionState> refreshPermissionState();
  Future<TopicSyncResult> syncTopics({
    required Set<String> currentSubscribed,
    required Set<String> desiredTopics,
  });
}

@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  try {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp();
    }
  } catch (_) {
    // Ignore when Firebase config is intentionally omitted in local/debug builds.
  }
}

class FcmNotificationClient implements NotificationSyncClient {
  final StreamController<IncomingPushNotice> _foregroundController =
      StreamController<IncomingPushNotice>.broadcast();
  final StreamController<IncomingPushNotice> _openedController =
      StreamController<IncomingPushNotice>.broadcast();

  bool _initialized = false;
  bool _available = false;
  String? _unavailableReason;
  NotificationPermissionState _permissionState =
      NotificationPermissionState.unknown;
  StreamSubscription<RemoteMessage>? _fgSub;
  StreamSubscription<RemoteMessage>? _openSub;

  @override
  bool get isAvailable => _available;

  @override
  String? get unavailableReason => _unavailableReason;

  @override
  NotificationPermissionState get permissionState => _permissionState;

  @override
  Stream<IncomingPushNotice> get onForegroundNotice =>
      _foregroundController.stream;

  @override
  Stream<IncomingPushNotice> get onNoticeOpened => _openedController.stream;

  @override
  Future<void> initialize() async {
    if (_initialized) return;
    _initialized = true;

    try {
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp();
      }
      _available = true;
      _unavailableReason = null;

      FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);

      final messaging = FirebaseMessaging.instance;
      await messaging.setAutoInitEnabled(true);

      _fgSub = FirebaseMessaging.onMessage.listen((message) {
        _foregroundController.add(IncomingPushNotice.fromRemoteMessage(message));
      });

      _openSub = FirebaseMessaging.onMessageOpenedApp.listen((message) {
        _openedController.add(IncomingPushNotice.fromRemoteMessage(message));
      });

      final initialMessage = await messaging.getInitialMessage();
      if (initialMessage != null) {
        scheduleMicrotask(() {
          _openedController.add(
            IncomingPushNotice.fromRemoteMessage(initialMessage),
          );
        });
      }

      await refreshPermissionState();
    } catch (err) {
      _available = false;
      _permissionState = NotificationPermissionState.unavailable;
      _unavailableReason =
          'Firebase is not configured in this APK build (local feed works normally).';
      debugPrint('FCM initialization skipped: $err');
    }
  }

  @override
  Future<NotificationPermissionState> refreshPermissionState() async {
    if (!_available) {
      _permissionState = NotificationPermissionState.unavailable;
      return _permissionState;
    }
    try {
      final settings =
          await FirebaseMessaging.instance.getNotificationSettings();
      _permissionState = _mapStatus(settings.authorizationStatus);
    } catch (_) {
      _permissionState = NotificationPermissionState.unknown;
    }
    return _permissionState;
  }

  @override
  Future<NotificationPermissionState> requestPermission() async {
    if (!_available) {
      _permissionState = NotificationPermissionState.unavailable;
      return _permissionState;
    }
    try {
      final settings = await FirebaseMessaging.instance.requestPermission(
        alert: true,
        badge: true,
        sound: true,
        provisional: false,
      );
      _permissionState = _mapStatus(settings.authorizationStatus);
    } catch (err) {
      debugPrint('Notification permission request failed: $err');
    }
    return _permissionState;
  }

  @override
  Future<TopicSyncResult> syncTopics({
    required Set<String> currentSubscribed,
    required Set<String> desiredTopics,
  }) async {
    if (!_available) {
      return TopicSyncResult(
        syncedTopics: currentSubscribed,
        failedTopics: const {},
        firebaseAvailable: false,
      );
    }

    final messaging = FirebaseMessaging.instance;
    final nextSubscribed = Set<String>.from(currentSubscribed);
    final failed = <String>{};

    final toSubscribe = desiredTopics.difference(currentSubscribed);
    final toUnsubscribe = currentSubscribed.difference(desiredTopics);

    for (final topic in toSubscribe) {
      try {
        await messaging.subscribeToTopic(topic);
        nextSubscribed.add(topic);
      } catch (err) {
        failed.add(topic);
        debugPrint('Failed subscribing to $topic: $err');
      }
    }

    for (final topic in toUnsubscribe) {
      try {
        await messaging.unsubscribeFromTopic(topic);
        nextSubscribed.remove(topic);
      } catch (err) {
        failed.add(topic);
        debugPrint('Failed unsubscribing from $topic: $err');
      }
    }

    return TopicSyncResult(
      syncedTopics: nextSubscribed,
      failedTopics: failed,
      firebaseAvailable: true,
    );
  }

  NotificationPermissionState _mapStatus(AuthorizationStatus status) {
    switch (status) {
      case AuthorizationStatus.authorized:
      case AuthorizationStatus.provisional:
        return NotificationPermissionState.granted;
      case AuthorizationStatus.denied:
      case AuthorizationStatus.deniedPermanently:
        return NotificationPermissionState.denied;
      case AuthorizationStatus.notDetermined:
        return NotificationPermissionState.unknown;
    }
  }

  void dispose() {
    _fgSub?.cancel();
    _openSub?.cancel();
    _foregroundController.close();
    _openedController.close();
  }
}

class NoopNotificationClient implements NotificationSyncClient {
  @override
  bool get isAvailable => false;

  @override
  String? get unavailableReason => 'Notifications disabled in test mode';

  @override
  NotificationPermissionState get permissionState =>
      NotificationPermissionState.unavailable;

  @override
  Stream<IncomingPushNotice> get onForegroundNotice => const Stream.empty();

  @override
  Stream<IncomingPushNotice> get onNoticeOpened => const Stream.empty();

  @override
  Future<void> initialize() async {}

  @override
  Future<NotificationPermissionState> refreshPermissionState() async =>
      NotificationPermissionState.unavailable;

  @override
  Future<NotificationPermissionState> requestPermission() async =>
      NotificationPermissionState.unavailable;

  @override
  Future<TopicSyncResult> syncTopics({
    required Set<String> currentSubscribed,
    required Set<String> desiredTopics,
  }) async {
    return TopicSyncResult(
      syncedTopics: desiredTopics,
      failedTopics: const {},
      firebaseAvailable: false,
    );
  }
}
