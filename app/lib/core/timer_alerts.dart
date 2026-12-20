import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

/// Systembenachrichtigung für abgelaufene Küchentimer, damit sie auch melden,
/// wenn die App im Hintergrund ist oder das Handy gesperrt. Im Browser: nichts.
class TimerAlerts {
  TimerAlerts._();

  static final _plugin = FlutterLocalNotificationsPlugin();
  static bool _ready = false;
  static int _nextId = 1;

  static bool get supported =>
      !kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS);

  static const _details = NotificationDetails(
    android: AndroidNotificationDetails(
      'cook_timers',
      'Timer',
      importance: Importance.high,
      priority: Priority.high,
      category: AndroidNotificationCategory.alarm,
    ),
    iOS: DarwinNotificationDetails(presentAlert: true, presentSound: true, interruptionLevel: InterruptionLevel.active),
  );

  static Future<bool> _init() async {
    if (_ready) return true;
    if (!supported) return false;
    tzdata.initializeTimeZones();
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      ),
    );
    return _ready = true;
  }

  /// Fragt die Erlaubnis für Benachrichtigungen (einmalig vom System angezeigt).
  static Future<void> requestPermission() async {
    if (!await _init()) return;
    await _plugin
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
        ?.requestNotificationsPermission();
    await _plugin
        .resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>()
        ?.requestPermissions(alert: true, sound: true);
  }

  /// Ab Android 14 braucht ein pünktlicher Timer die Erlaubnis „Wecker und Erinnerungen“.
  static Future<bool> exactAllowed() async {
    if (!await _init()) return true;
    final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    return await android?.canScheduleExactNotifications() ?? true;
  }

  /// Öffnet die Systemeinstellung für pünktliche Wecker (nur Android).
  static Future<void> requestExact() async {
    if (!await _init()) return;
    await _plugin
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
        ?.requestExactAlarmsPermission();
  }

  /// Plant die Meldung für [at]; liefert die Kennung zum Zurückziehen.
  static Future<int?> schedule(DateTime at, String title, String body) async {
    if (!await _init()) return null;
    final id = _nextId++;
    final exact = await exactAllowed();
    try {
      await _plugin.zonedSchedule(
        id: id,
        scheduledDate: tz.TZDateTime.from(at.toUtc(), tz.UTC),
        notificationDetails: _details,
        androidScheduleMode: exact ? AndroidScheduleMode.exactAllowWhileIdle : AndroidScheduleMode.inexactAllowWhileIdle,
        title: title,
        body: body,
      );
      return id;
    } catch (_) {
      // Ohne Erlaubnis bleibt es beim Klingeln in der App
      return null;
    }
  }

  static Future<void> cancel(int? id) async {
    if (id == null || !_ready) return;
    await _plugin.cancel(id: id);
  }
}
