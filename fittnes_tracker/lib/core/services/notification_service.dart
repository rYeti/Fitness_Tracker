import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

class NotificationService {
  static const _planExpiryId = 1001;

  /// The weekly check-in reminders take ids 1002 to 1002 + [checkInReminderCount] − 1,
  /// one per upcoming check-in day.
  static const _checkInFirstId = 1002;

  /// How many check-in days ahead are armed at once. See
  /// [scheduleCheckInReminders] for why these are one-offs, not a repeat.
  static const checkInReminderCount = 4;

  /// A tap on a check-in reminder carries this payload, so the tap handler can
  /// tell it from a chat notification, whose payload is a thread id.
  static const checkInPayload = 'check_in';

  static const _checkInChannelId = 'check_in';

  /// The Android channel every chat notification is drawn on.
  ///
  /// Wholly this app's business now. It used to have to match a constant on the
  /// server, which sent a `notification` payload and named the channel the OS
  /// should render it on. Push went data-only when chat became end-to-end
  /// encrypted — the server cannot read a message, so it cannot render one — so
  /// this app raises every chat notification itself and names its own channel.
  ///
  /// Android silently drops a notification naming a channel that does not
  /// exist: no error anywhere, just nothing on screen. [_ensureInitialized]
  /// creates it before anything can be shown.
  static const chatChannelId = 'chat_messages';

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  Future<void>? _initialization;

  /// Invoked when the user taps a chat notification this plugin displayed, with
  /// the thread id carried in its payload. Wired up by [PushService].
  ///
  /// Read inside the plugin's tap callback rather than captured, so it can be
  /// set after initialisation — which it is, since initialisation is lazy.
  void Function(String? threadId)? onChatNotificationTap;

  /// Invoked when the user taps a weekly check-in reminder. Wired up in
  /// `main.dart`, read at tap time for the same reason as
  /// [onChatNotificationTap].
  void Function()? onCheckInNotificationTap;

  /// Initialises the plugin at most once, on first use.
  ///
  /// Deliberately not called from `main()`: this loads the full timezone
  /// database and used to also raise the Android 13+ notification permission
  /// dialog, which blocks on the user's tap — so a first launch sat on the
  /// splash screen until they answered. The permission is now requested where
  /// it means something, in [schedulePlanExpiryWarning].
  Future<void> _ensureInitialized() {
    if (kIsWeb) return Future.value();
    return _initialization ??= _init();
  }

  Future<void> _init() async {
    tz.initializeTimeZones();
    const androidInit = AndroidInitializationSettings('@mipmap/launcher_icon');
    const initSettings = InitializationSettings(android: androidInit);
    await _plugin.initialize(
      initSettings,
      // Was an empty stub, which meant a tap on any locally-shown notification
      // opened the app and did nothing else. Chat needs the tap to land
      // somewhere, so the payload is routed out to whoever is listening.
      onDidReceiveNotificationResponse: (response) {
        if (response.payload == checkInPayload) {
          onCheckInNotificationTap?.call();
          return;
        }
        onChatNotificationTap?.call(response.payload);
      },
    );

    // Created up front so it exists before the first push names it. Android
    // creates channels lazily from a notification otherwise, which loses the
    // name and importance we want it to have.
    await _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >()
        ?.createNotificationChannel(
          const AndroidNotificationChannel(
            chatChannelId,
            'Messages',
            description: 'Messages from your trainer or your clients',
            importance: Importance.high,
          ),
        );
  }

  /// Shows a chat notification this app is rendering itself.
  ///
  /// **Every** chat notification now, foreground or not. It used to be the
  /// foreground-only case, because a backgrounded app let the OS draw the FCM
  /// `notification` payload directly. Encryption removed that option — the
  /// server cannot write a notification for a message it cannot read — so push
  /// is data-only and this is on the delivery path for the case push exists to
  /// solve. See docs/chat-encryption.md.
  Future<void> showChatMessage({
    required String title,
    required String body,
    required String? threadId,
  }) async {
    if (kIsWeb) return;
    await _ensureInitialized();
    await presentChatNotification(
      plugin: _plugin,
      title: title,
      body: body,
      threadId: threadId,
    );
  }

  /// Arms the one reminder that the user's own plan is running out, to ring at [at]
  /// and replacing any armed before; with [at] already past it only disarms.
  ///
  /// A one-off at an absolute instant, as the check-in reminders are, and for the
  /// same reason: the caller re-arms whenever it learns where the plan stands (on
  /// launch, on resume, after an extension), which also drops a reminder for a plan
  /// that has since been extended. The caller builds [at] from the plan's last
  /// session — not from its start and length, which a postponement or an extension
  /// makes wrong.
  ///
  /// Never asks for the notification permission: that is asked at sign-in
  /// (docs/push-notifications.md). Without it Android simply shows nothing.
  Future<void> schedulePlanEndReminder({
    required DateTime at,
    required String title,
    required String body,
  }) async {
    if (kIsWeb) return;
    await _ensureInitialized();
    await cancelPlanEndReminder();
    if (!at.isAfter(DateTime.now())) return;

    const androidDetails = AndroidNotificationDetails(
      'plan_expiry',
      'Workout Plan Expiry',
      channelDescription: 'Notifies when a workout plan is ending soon',
      importance: Importance.defaultImportance,
      priority: Priority.defaultPriority,
    );

    await _plugin.zonedSchedule(
      _planExpiryId,
      title,
      body,
      tz.TZDateTime.from(at, tz.local),
      const NotificationDetails(android: androidDetails),
      // Inexact: a reminder a few minutes late is fine, and exact alarms need a
      // permission of their own on Android 14.
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
    );
  }

  /// Arms one reminder for each of [times], replacing any armed before.
  ///
  /// One-offs at absolute instants rather than one weekly repeat. A repeat
  /// (`matchDateTimeComponents: dayOfWeekAndTime`) is matched in the
  /// [tz.TZDateTime]'s own zone, and this app has no way to name the device's
  /// zone (it only loads the database; `tz.local` stays UTC), so 18:00 in
  /// Berlin would repeat as 16:00 UTC and ring at 17:00 all winter. Each of
  /// [times] is a local wall-clock time the caller computed with [DateTime],
  /// which knows the device's offset on that date, so every one is right. The
  /// caller re-arms whenever it learns the check-in's state, which also drops
  /// the reminder for a week already answered.
  ///
  /// Never asks for the notification permission: that is asked at sign-in
  /// (docs/push-notifications.md). Without it Android simply shows nothing.
  Future<void> scheduleCheckInReminders({
    required List<DateTime> times,
    required String title,
    required String body,
  }) async {
    if (kIsWeb) return;
    await _ensureInitialized();
    await cancelCheckInReminders();

    const androidDetails = AndroidNotificationDetails(
      _checkInChannelId,
      'Weekly check-in',
      channelDescription: 'Reminds you when your weekly check-in is due',
      importance: Importance.defaultImportance,
      priority: Priority.defaultPriority,
    );

    final now = DateTime.now();
    final upcoming = times.where((t) => t.isAfter(now)).take(checkInReminderCount);
    var id = _checkInFirstId;
    for (final at in upcoming) {
      await _plugin.zonedSchedule(
        id++,
        title,
        body,
        tz.TZDateTime.from(at, tz.local),
        const NotificationDetails(android: androidDetails),
        // Inexact: a reminder a few minutes late is fine, and exact alarms
        // need a permission of their own on Android 14.
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
        payload: checkInPayload,
      );
    }
  }

  /// Removes every armed check-in reminder.
  Future<void> cancelCheckInReminders() async {
    if (kIsWeb) return;
    await _ensureInitialized();
    for (var i = 0; i < checkInReminderCount; i++) {
      await _plugin.cancel(_checkInFirstId + i);
    }
  }

  Future<void> cancelPlanEndReminder() async {
    if (kIsWeb) return;
    await _ensureInitialized();
    await _plugin.cancel(_planExpiryId);
  }
}

/// Draws one chat notification on [plugin].
///
/// Top-level, and takes its plugin as an argument, because the push background
/// isolate has no [NotificationService] and no service locator to find one
/// with. Both callers have to agree on the notification id and channel or a
/// backgrounded message and a foregrounded one would stack instead of replacing
/// each other, so there is exactly one place that decides.
Future<void> presentChatNotification({
  required FlutterLocalNotificationsPlugin plugin,
  required String title,
  required String body,
  required String? threadId,
}) {
  return plugin.show(
    // Hashed off the thread so a second message from the same person replaces
    // the first rather than stacking. Chat is a conversation, not a log.
    threadId.hashCode,
    title,
    body,
    const NotificationDetails(
      android: AndroidNotificationDetails(
        NotificationService.chatChannelId,
        'Messages',
        importance: Importance.high,
        priority: Priority.high,
      ),
    ),
    payload: threadId,
  );
}
