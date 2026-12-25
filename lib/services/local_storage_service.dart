import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

class MonthlyUsageState {
  final String monthKey;
  final int downloadBytes;
  final int uploadBytes;
  final int lastSessionDownBytes;
  final int lastSessionUpBytes;
  final double quotaGb;

  const MonthlyUsageState({
    required this.monthKey,
    required this.downloadBytes,
    required this.uploadBytes,
    required this.lastSessionDownBytes,
    required this.lastSessionUpBytes,
    required this.quotaGb,
  });

  double get downloadGb => downloadBytes / (1024 * 1024 * 1024);
  double get uploadGb => uploadBytes / (1024 * 1024 * 1024);
  double get totalGb => downloadGb + uploadGb;
  double get quotaProgress => quotaGb <= 0 ? 0 : (totalGb / quotaGb).clamp(0.0, 1.0);
}

class LineHistoryEntry {
  final DateTime timestamp;
  final double downSnrDb;
  final int downCrcErrors;
  final double downMbps;

  const LineHistoryEntry({
    required this.timestamp,
    required this.downSnrDb,
    required this.downCrcErrors,
    required this.downMbps,
  });

  Map<String, dynamic> toJson() => {
        'ts': timestamp.toIso8601String(),
        'snr': downSnrDb,
        'crc': downCrcErrors,
        'mbps': downMbps,
      };

  factory LineHistoryEntry.fromJson(Map<String, dynamic> j) => LineHistoryEntry(
        timestamp: DateTime.tryParse(j['ts']?.toString() ?? '') ?? DateTime.now(),
        downSnrDb: (j['snr'] as num?)?.toDouble() ?? 0.0,
        downCrcErrors: (j['crc'] as num?)?.toInt() ?? 0,
        downMbps: (j['mbps'] as num?)?.toDouble() ?? 0.0,
      );
}

class LocalStorageService {
  static const _kUsagePrefix = 'usage_';
  static const _kQuotaGb = 'monthly_quota_gb';
  static const _kAliases = 'device_aliases_json';
  static const _kKnownMacs = 'known_macs_list';
  static const _kLineHistory = 'line_history_json';

  static String currentMonthKey([DateTime? now]) {
    final d = now ?? DateTime.now();
    return '${d.year}-${d.month.toString().padLeft(2, '0')}';
  }

  /// Updates cumulative monthly usage from router's current session byte counters.
  /// Handles router reboots (counter resets) seamlessly.
  Future<MonthlyUsageState> recordTrafficSample({
    required int sessionDownBytes,
    required int sessionUpBytes,
    DateTime? now,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final key = currentMonthKey(now);
    final quotaGb = prefs.getDouble(_kQuotaGb) ?? 250.0;

    final raw = prefs.getString('$_kUsagePrefix$key');
    int totalDown = 0;
    int totalUp = 0;
    int lastDown = 0;
    int lastUp = 0;

    if (raw != null) {
      final j = jsonDecode(raw) as Map<String, dynamic>;
      totalDown = (j['down'] as num?)?.toInt() ?? 0;
      totalUp = (j['up'] as num?)?.toInt() ?? 0;
      lastDown = (j['lastDown'] as num?)?.toInt() ?? 0;
      lastUp = (j['lastUp'] as num?)?.toInt() ?? 0;
    }

    final deltaDown =
        sessionDownBytes >= lastDown ? (sessionDownBytes - lastDown) : sessionDownBytes;
    final deltaUp = sessionUpBytes >= lastUp ? (sessionUpBytes - lastUp) : sessionUpBytes;

    totalDown += deltaDown;
    totalUp += deltaUp;

    await prefs.setString(
      '$_kUsagePrefix$key',
      jsonEncode({
        'down': totalDown,
        'up': totalUp,
        'lastDown': sessionDownBytes,
        'lastUp': sessionUpBytes,
      }),
    );

    return MonthlyUsageState(
      monthKey: key,
      downloadBytes: totalDown,
      uploadBytes: totalUp,
      lastSessionDownBytes: sessionDownBytes,
      lastSessionUpBytes: sessionUpBytes,
      quotaGb: quotaGb,
    );
  }

  Future<void> setMonthlyQuotaGb(double quotaGb) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_kQuotaGb, quotaGb);
  }

  Future<void> resetCurrentMonthUsage({
    required int currentSessionDown,
    required int currentSessionUp,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final key = currentMonthKey();
    await prefs.setString(
      '$_kUsagePrefix$key',
      jsonEncode({
        'down': 0,
        'up': 0,
        'lastDown': currentSessionDown,
        'lastUp': currentSessionUp,
      }),
    );
  }

  Future<Map<String, String>> loadDeviceAliases() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_kAliases);
    if (raw == null) return {};
    final decoded = jsonDecode(raw) as Map<String, dynamic>;
    return decoded.map((k, v) => MapEntry(k.toLowerCase(), v.toString()));
  }

  Future<void> saveDeviceAlias(String mac, String alias) async {
    final prefs = await SharedPreferences.getInstance();
    final map = await loadDeviceAliases();
    final norm = mac.toLowerCase();
    if (alias.trim().isEmpty) {
      map.remove(norm);
    } else {
      map[norm] = alias.trim();
    }
    await prefs.setString(_kAliases, jsonEncode(map));
  }

  Future<Set<String>> loadKnownMacs() async {
    final prefs = await SharedPreferences.getInstance();
    return (prefs.getStringList(_kKnownMacs) ?? const <String>[])
        .map((e) => e.toLowerCase())
        .toSet();
  }

  Future<void> markMacsKnown(Iterable<String> macs) async {
    final prefs = await SharedPreferences.getInstance();
    final existing = await loadKnownMacs();
    existing.addAll(macs.map((e) => e.toLowerCase()));
    await prefs.setStringList(_kKnownMacs, existing.toList());
  }

  Future<List<LineHistoryEntry>> appendLineHistory(LineHistoryEntry entry) async {
    final prefs = await SharedPreferences.getInstance();
    final list = await loadLineHistory();
    list.insert(0, entry);
    if (list.length > 30) {
      list.removeRange(30, list.length);
    }
    await prefs.setString(
      _kLineHistory,
      jsonEncode(list.map((e) => e.toJson()).toList()),
    );
    return list;
  }

  Future<List<LineHistoryEntry>> loadLineHistory() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_kLineHistory);
    if (raw == null) return [];
    final decoded = jsonDecode(raw) as List<dynamic>;
    return decoded
        .map((e) => LineHistoryEntry.fromJson(e as Map<String, dynamic>))
        .toList();
  }
}
