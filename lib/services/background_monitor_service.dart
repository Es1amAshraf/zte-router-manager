import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmanager/workmanager.dart';

import 'local_storage_service.dart';
import 'zte_router_client.dart';

const String bgMonitorTaskUniqueName = 'netops_bg_monitor';
const String bgMonitorTaskName = 'netopsBgMonitorTask';

@pragma('vm:entry-point')
void callbackDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    if (task != bgMonitorTaskName) return true;

    final prefs = await SharedPreferences.getInstance();
    if (!(prefs.getBool('bg_monitor_enabled') ?? false)) return true;

    final host = prefs.getString('router_host') ?? '192.168.1.1';
    final user = prefs.getString('router_user') ?? 'user';
    const secure = FlutterSecureStorage();
    final pass = await secure.read(key: 'router_pass');
    if (pass == null || pass.isEmpty) return true;

    final client = ZteRouterClient(host: host);
    try {
      await client.login(username: user, password: pass);
      final snap = await client.fetchAllDashboardData();
      await client.logout();

      final storage = LocalStorageService();
      await storage.recordTrafficSample(
        sessionDownBytes: snap.sessionDownloadBytes,
        sessionUpBytes: snap.sessionUploadBytes,
      );

      final known = await storage.loadKnownMacs();
      if (known.isEmpty) {
        await storage.markMacsKnown(snap.connectedDevices.map((d) => d.macAddress));
        return true;
      }

      final alerted = (prefs.getStringList('alerted_stranger_macs') ?? const <String>[])
          .map((e) => e.toLowerCase())
          .toSet();

      final newStrangers = snap.connectedDevices.where((d) {
        final mac = d.macAddress.toLowerCase();
        return !known.contains(mac) && !alerted.contains(mac);
      }).toList();

      if (newStrangers.isNotEmpty) {
        final isAr = (prefs.getString('app_lang') ?? 'en') == 'ar';
        final names = newStrangers.map((d) => '${d.hostName} (${d.ipAddress})').join(', ');
        await BackgroundMonitorService.showStrangerNotification(
          title: isAr
              ? '⚠️ جهاز جديد متصل بالواي فاي!'
              : '⚠️ New Device Detected on Wi-Fi!',
          body: names,
        );
        alerted.addAll(newStrangers.map((d) => d.macAddress.toLowerCase()));
        await prefs.setStringList('alerted_stranger_macs', alerted.toList());
      }
    } catch (_) {
      // Router unreachable (e.g., user is away from home Wi-Fi); skip silently.
    } finally {
      client.dispose();
    }
    return true;
  });
}

class BackgroundMonitorService {
  static final FlutterLocalNotificationsPlugin _notifications =
      FlutterLocalNotificationsPlugin();
  static bool _initialized = false;

  static Future<void> init() async {
    if (_initialized) return;
    const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
    const initSettings = InitializationSettings(android: androidInit);
    await _notifications.initialize(initSettings);
    await Workmanager().initialize(callbackDispatcher);
    _initialized = true;
  }

  static Future<void> requestNotificationPermission() async {
    final android = _notifications.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    await android?.requestNotificationsPermission();
  }

  static Future<void> showStrangerNotification({
    required String title,
    required String body,
  }) async {
    const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
    await _notifications.initialize(const InitializationSettings(android: androidInit));

    const androidDetails = AndroidNotificationDetails(
      'netops_stranger_alerts',
      'Stranger Device Alerts',
      channelDescription: 'Alerts when an unknown MAC address connects to your router',
      importance: Importance.high,
      priority: Priority.high,
    );
    await _notifications.show(
      1001,
      title,
      body,
      const NotificationDetails(android: androidDetails),
    );
  }

  static Future<void> setEnabled(bool enable) async {
    await init();
    if (enable) {
      await requestNotificationPermission();
      await Workmanager().registerPeriodicTask(
        bgMonitorTaskUniqueName,
        bgMonitorTaskName,
        frequency: const Duration(minutes: 15),
        constraints: Constraints(networkType: NetworkType.connected),
        existingWorkPolicy: ExistingPeriodicWorkPolicy.replace,
      );
    } else {
      await Workmanager().cancelByUniqueName(bgMonitorTaskUniqueName);
    }
  }
}
