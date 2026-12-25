import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/router_models.dart';
import '../services/background_monitor_service.dart';
import '../services/local_storage_service.dart';
import '../services/network_diagnostics_service.dart';
import '../services/zte_router_client.dart';

class RouterProvider extends ChangeNotifier {
  final NetworkDiagnosticsService _diagnosticsService = NetworkDiagnosticsService();
  final LocalStorageService _storage = LocalStorageService();
  final FlutterSecureStorage _secureStorage = const FlutterSecureStorage();
  final LocalAuthentication _localAuth = LocalAuthentication();

  ZteRouterClient? _client;
  RouterSnapshot? _snapshot;
  NetworkDiagnosticReport? _diagnosticReport;
  MonthlyUsageState? _monthlyUsage;
  Map<String, String> _deviceAliases = {};
  Set<String> _knownMacs = {};
  List<LineHistoryEntry> _lineHistory = [];

  bool _isLoggedIn = false;
  bool _isDemoMode = false;
  bool _isLoading = false;
  bool _isArabic = false;
  bool _biometricAvailable = false;
  bool _biometricEnabled = false;
  bool _bgMonitorEnabled = false;
  ThemeMode _themeMode = ThemeMode.system;
  String? _errorMessage;

  RouterSnapshot? get snapshot => _snapshot;
  NetworkDiagnosticReport? get diagnosticReport => _diagnosticReport;
  MonthlyUsageState? get monthlyUsage => _monthlyUsage;
  Map<String, String> get deviceAliases => _deviceAliases;
  Set<String> get knownMacs => _knownMacs;
  List<LineHistoryEntry> get lineHistory => _lineHistory;
  bool get isLoggedIn => _isLoggedIn;
  bool get isDemoMode => _isDemoMode;
  bool get isLoading => _isLoading;
  bool get isArabic => _isArabic;
  bool get biometricAvailable => _biometricAvailable;
  bool get biometricEnabled => _biometricEnabled;
  bool get bgMonitorEnabled => _bgMonitorEnabled;
  ThemeMode get themeMode => _themeMode;
  String? get errorMessage => _errorMessage;

  String tr(String en, String ar) => _isArabic ? ar : en;

  Future<void> loadPreferences() async {
    final prefs = await SharedPreferences.getInstance();
    _isArabic = (prefs.getString('app_lang') ?? 'en') == 'ar';
    final themeStr = prefs.getString('app_theme') ?? 'system';
    _themeMode = switch (themeStr) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
    try {
      final canCheck = await _localAuth.canCheckBiometrics;
      final supported = await _localAuth.isDeviceSupported();
      _biometricAvailable = canCheck || supported;
      final savedPass = await _secureStorage.read(key: 'router_pass');
      _biometricEnabled = (prefs.getBool('biometric_enabled') ?? false) &&
          savedPass != null &&
          savedPass.isNotEmpty;
      _bgMonitorEnabled = (prefs.getBool('bg_monitor_enabled') ?? false) &&
          savedPass != null &&
          savedPass.isNotEmpty;
    } catch (_) {
      _biometricAvailable = false;
      _biometricEnabled = false;
      _bgMonitorEnabled = false;
    }
    notifyListeners();
  }

  Future<void> toggleLanguage() async {
    _isArabic = !_isArabic;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('app_lang', _isArabic ? 'ar' : 'en');
    if (_snapshot != null) {
      _diagnosticReport = await _diagnosticsService.runFullDiagnostics(
        _snapshot!.dslStatus,
        routerHost: _client?.host ?? '192.168.1.1',
        runActiveProbe: false,
        isArabic: _isArabic,
      );
    }
    notifyListeners();
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    _themeMode = mode;
    final prefs = await SharedPreferences.getInstance();
    final str = switch (mode) {
      ThemeMode.light => 'light',
      ThemeMode.dark => 'dark',
      ThemeMode.system => 'system',
    };
    await prefs.setString('app_theme', str);
    notifyListeners();
  }

  Future<bool> toggleBackgroundMonitor(bool enable) async {
    if (enable) {
      final savedPass = await _secureStorage.read(key: 'router_pass');
      if (savedPass == null || savedPass.isEmpty) {
        return false;
      }
    }
    await BackgroundMonitorService.setEnabled(enable);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('bg_monitor_enabled', enable);
    _bgMonitorEnabled = enable;
    notifyListeners();
    return true;
  }

  String displayNameForDevice(ConnectedDevice d) {
    final alias = _deviceAliases[d.macAddress.toLowerCase()];
    return (alias != null && alias.isNotEmpty) ? alias : d.hostName;
  }

  bool isStrangerDevice(ConnectedDevice d) {
    if (_knownMacs.isEmpty) return false;
    return !_knownMacs.contains(d.macAddress.toLowerCase());
  }

  List<ConnectedDevice> get strangerDevices {
    if (_snapshot == null || _knownMacs.isEmpty) return const [];
    return _snapshot!.connectedDevices.where(isStrangerDevice).toList();
  }

  Future<Map<String, String>> loadSavedCredentials() async {
    final prefs = await SharedPreferences.getInstance();
    return {
      'host': prefs.getString('router_host') ?? '192.168.1.1',
      'username': prefs.getString('router_user') ?? 'user',
    };
  }

  Future<bool> login({
    required String host,
    required String username,
    required String password,
    bool enableBiometric = false,
  }) async {
    _setLoading(true);
    _errorMessage = null;
    _isDemoMode = false;

    try {
      _client?.dispose();
      _client = ZteRouterClient(host: host.trim());
      await _client!.login(username: username.trim(), password: password);

      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('router_host', host.trim());
      await prefs.setString('router_user', username.trim());

      if (enableBiometric && _biometricAvailable) {
        await _secureStorage.write(key: 'router_pass', value: password);
        await prefs.setBool('biometric_enabled', true);
        _biometricEnabled = true;
      }

      _isLoggedIn = true;
      await refreshAll();
      return true;
    } catch (e) {
      _errorMessage = e.toString().replaceFirst('ZteXmlException: ', '');
      _isLoggedIn = false;
      notifyListeners();
      return false;
    } finally {
      _setLoading(false);
    }
  }

  Future<bool> loginWithBiometrics() async {
    if (!_biometricEnabled || _isLoading) return false;
    try {
      final didAuth = await _localAuth.authenticate(
        localizedReason: tr(
          'Authenticate with your fingerprint to sign in to the router',
          'قم بتأكيد بصمتك للدخول إلى الراوتر',
        ),
        options: const AuthenticationOptions(stickyAuth: true),
      );
      if (!didAuth) return false;

      final prefs = await SharedPreferences.getInstance();
      final host = prefs.getString('router_host') ?? '192.168.1.1';
      final user = prefs.getString('router_user') ?? 'user';
      final pass = await _secureStorage.read(key: 'router_pass');
      if (pass == null || pass.isEmpty) return false;

      return await login(
        host: host,
        username: user,
        password: pass,
        enableBiometric: true,
      );
    } catch (e) {
      _errorMessage = e.toString();
      notifyListeners();
      return false;
    }
  }

  Future<void> disableBiometricLogin() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('biometric_enabled', false);
    await _secureStorage.delete(key: 'router_pass');
    _biometricEnabled = false;
    notifyListeners();
  }

  Future<void> _syncLocalStateFromSnapshot(RouterSnapshot snap) async {
    _deviceAliases = await _storage.loadDeviceAliases();
    _knownMacs = await _storage.loadKnownMacs();
    if (_knownMacs.isEmpty && snap.connectedDevices.isNotEmpty) {
      await _storage.markMacsKnown(snap.connectedDevices.map((d) => d.macAddress));
      _knownMacs = await _storage.loadKnownMacs();
    }

    _monthlyUsage = await _storage.recordTrafficSample(
      sessionDownBytes: snap.sessionDownloadBytes,
      sessionUpBytes: snap.sessionUploadBytes,
    );

    _lineHistory = await _storage.appendLineHistory(
      LineHistoryEntry(
        timestamp: snap.fetchedAt,
        downSnrDb: snap.dslStatus.downstreamSnrDb,
        downCrcErrors: snap.dslStatus.downCrcErrors,
        downMbps: snap.dslStatus.downstreamMbps,
      ),
    );
  }

  Future<void> enterDemoMode() async {
    _setLoading(true);
    _errorMessage = null;
    _isDemoMode = true;
    _isLoggedIn = true;

    _snapshot = RouterSnapshot(
      deviceInfo: const DeviceInfo(
        modelName: 'H188A',
        hardwareVer: 'V2.1.1',
        softwareVer: 'V2.1.1P1_EGO',
        bootVer: 'V1.0.2',
        serialNumber: 'ZTE000000000000',
        verDate: '20220224165205',
      ),
      dslStatus: const DslLineStatus(
        status: 'Up',
        moduleType: 'VDSL2',
        currentProfile: '17a',
        dataPath: 'Interleaved/Interleaved',
        downstreamCurrentKbps: 30719,
        upstreamCurrentKbps: 3066,
        downstreamMaxKbps: 82499,
        upstreamMaxKbps: 19671,
        downstreamSnrDb: 12.8,
        upstreamSnrDb: 30.6,
        downstreamAttenuationDb: 10.9,
        upstreamAttenuationDb: 0.8,
        downCrcErrors: 0,
        upCrcErrors: 0,
        fecErrors: 16615,
        showtimeSeconds: 68806,
        linkRetrain: 1,
      ),
      radios: const [
        WlanRadioConfig(
          instId: 'DEV.WIFI.RD1',
          band: '2.4GHz',
          enabled: true,
          channel: '1',
          autoChannel: true,
          standard: 'b,g,n',
          txPower: '100%',
        ),
        WlanRadioConfig(
          instId: 'DEV.WIFI.RD2',
          band: '5GHz',
          enabled: true,
          channel: '36',
          autoChannel: true,
          standard: 'a,n,ac',
          txPower: '100%',
        ),
      ],
      ssids: const [
        WlanSsidConfig(
          instId: 'DEV.WIFI.AP1',
          alias: 'SSID1',
          essid: 'Home_WiFi_2.4G',
          enabled: true,
          hidden: true,
          radioId: 'DEV.WIFI.RD1',
          encryptType: 'AESEncryption',
          bytesSent: 30405,
          bytesReceived: 42283,
        ),
        WlanSsidConfig(
          instId: 'DEV.WIFI.AP2',
          alias: 'SSID2',
          essid: 'Home_WiFi_5G',
          enabled: true,
          hidden: false,
          radioId: 'DEV.WIFI.RD1',
          encryptType: 'AESEncryption',
          bytesSent: 237193554,
          bytesReceived: 15839579,
        ),
        WlanSsidConfig(
          instId: 'DEV.WIFI.AP6',
          alias: 'SSID6',
          essid: 'Home_WiFi_5G',
          enabled: true,
          hidden: false,
          radioId: 'DEV.WIFI.RD2',
          encryptType: 'AESEncryption',
          bytesSent: 691722544,
          bytesReceived: 70551167,
        ),
      ],
      bandSteeringEnabled: true,
      connectedDevices: const [
        ConnectedDevice(
          hostName: 'Pixel-8-Pro',
          ipAddress: '192.168.1.3',
          macAddress: 'AA:BB:CC:11:22:33',
          interfaceAlias: 'SSID6',
          leaseTime: 'Infinity',
        ),
        ConnectedDevice(
          hostName: 'Smart-TV',
          ipAddress: '192.168.1.5',
          macAddress: 'AA:BB:CC:44:55:66',
          interfaceAlias: 'SSID1',
          leaseTime: 'Infinity',
        ),
        ConnectedDevice(
          hostName: 'MacBook-Air',
          ipAddress: '192.168.1.11',
          macAddress: 'AA:BB:CC:77:88:99',
          interfaceAlias: 'SSID6',
          leaseTime: 'Infinity',
        ),
      ],
      lanPorts: const [
        LanPortStatus(alias: 'LAN1', status: 'NoLink', speed: '10', duplex: 'Half'),
        LanPortStatus(alias: 'LAN2', status: 'NoLink', speed: '10', duplex: 'Half'),
        LanPortStatus(alias: 'LAN3', status: 'NoLink', speed: '10', duplex: 'Half'),
      ],
      dhcpConfig: const DhcpConfig(
        routerIp: '192.168.1.1',
        subnetMask: '255.255.255.0',
        serverEnabled: true,
        minAddress: '192.168.1.2',
        maxAddress: '192.168.1.254',
        leaseTimeSeconds: 86400,
        dnsServer1: '192.168.1.1',
        dnsServer2: '0.0.0.0',
      ),
      securityStatus: const SecurityStatus(
        firewallLevel: 'High',
        dosEnabled: true,
        dosThreshold: 100,
        dmzEnabled: false,
        dmzClient: '',
        macFilterEnabled: false,
        urlFilterEnabled: false,
      ),
      wanGateway: '100.64.0.1',
      publicIp: '100.64.12.34 (Demo)',
      fetchedAt: DateTime.now(),
    );

    await _syncLocalStateFromSnapshot(_snapshot!);
    _diagnosticReport = await _diagnosticsService.runFullDiagnostics(
      _snapshot!.dslStatus,
      runActiveProbe: false,
      isArabic: _isArabic,
    );
    _setLoading(false);
  }

  Future<void> refreshAll() async {
    if (_isDemoMode) {
      await enterDemoMode();
      return;
    }
    if (_client == null) return;

    _setLoading(true);
    _errorMessage = null;
    try {
      _snapshot = await _client!.fetchAllDashboardData();
      await _syncLocalStateFromSnapshot(_snapshot!);
      _diagnosticReport = await _diagnosticsService.runFullDiagnostics(
        _snapshot!.dslStatus,
        routerHost: _client!.host,
        runActiveProbe: true,
        isArabic: _isArabic,
      );
    } catch (e) {
      _errorMessage = e.toString().replaceFirst('ZteXmlException: ', '');
    } finally {
      _setLoading(false);
    }
  }

  Future<void> setMonthlyQuotaGb(double quotaGb) async {
    await _storage.setMonthlyQuotaGb(quotaGb);
    if (_snapshot != null) {
      _monthlyUsage = await _storage.recordTrafficSample(
        sessionDownBytes: _snapshot!.sessionDownloadBytes,
        sessionUpBytes: _snapshot!.sessionUploadBytes,
      );
      notifyListeners();
    }
  }

  Future<void> resetMonthUsage() async {
    if (_snapshot == null) return;
    await _storage.resetCurrentMonthUsage(
      currentSessionDown: _snapshot!.sessionDownloadBytes,
      currentSessionUp: _snapshot!.sessionUploadBytes,
    );
    _monthlyUsage = await _storage.recordTrafficSample(
      sessionDownBytes: _snapshot!.sessionDownloadBytes,
      sessionUpBytes: _snapshot!.sessionUploadBytes,
    );
    notifyListeners();
  }

  Future<void> setDeviceAlias(String mac, String alias) async {
    await _storage.saveDeviceAlias(mac, alias);
    _deviceAliases = await _storage.loadDeviceAliases();
    notifyListeners();
  }

  Future<void> markDeviceKnown(String mac) async {
    await _storage.markMacsKnown([mac]);
    _knownMacs = await _storage.loadKnownMacs();
    notifyListeners();
  }

  Future<void> runDiagnosticsOnly() async {
    if (_snapshot == null) return;
    _setLoading(true);
    try {
      _diagnosticReport = await _diagnosticsService.runFullDiagnostics(
        _snapshot!.dslStatus,
        routerHost: _client?.host ?? '192.168.1.1',
        runActiveProbe: !_isDemoMode,
        isArabic: _isArabic,
      );
    } finally {
      _setLoading(false);
    }
  }

  Future<void> _runAction(Future<void> Function() fn) async {
    if (_isDemoMode || _client == null) return;
    _setLoading(true);
    _errorMessage = null;
    try {
      await fn();
      await refreshAll();
    } catch (e) {
      _errorMessage = e.toString().replaceFirst('ZteXmlException: ', '');
      _setLoading(false);
    }
  }

  Future<void> toggleRadio(String instId, bool enable) =>
      _runAction(() => _client!.toggleRadio(instId, enable));

  Future<void> updateRadioConfig({
    required String radioInstId,
    required bool autoChannel,
    required String channel,
    required String txPower,
  }) =>
      _runAction(() => _client!.updateRadioConfig(
            radioInstId: radioInstId,
            autoChannel: autoChannel,
            channel: channel,
            txPower: txPower,
          ));

  Future<void> toggleBandSteering(bool enable) =>
      _runAction(() => _client!.toggleBandSteering(enable));

  Future<void> updateSsid({
    required String instId,
    required String essid,
    required bool enabled,
    required bool hidden,
    String? newPassword,
  }) =>
      _runAction(() => _client!.updateSsid(
            instId: instId,
            essid: essid,
            enabled: enabled,
            hidden: hidden,
            newPassword: newPassword,
          ));

  Future<void> blockDeviceMac({
    required String ssidInstId,
    required String macAddress,
    required String deviceName,
  }) =>
      _runAction(() => _client!.blockMacOnSsid(
            ssidInstId: ssidInstId,
            macAddress: macAddress,
            deviceName: deviceName,
          ));

  Future<void> unblockMacRule(String ruleInstId) =>
      _runAction(() => _client!.unblockMacRule(ruleInstId));

  Future<void> toggleUrlFilter(bool enable) =>
      _runAction(() => _client!.toggleUrlFilter(enable));

  Future<void> addUrlFilter(String url) =>
      _runAction(() => _client!.addUrlFilter(url));

  Future<void> deleteUrlFilter(String instId) =>
      _runAction(() => _client!.deleteUrlFilter(instId));

  Future<void> updateFtpConfig({
    required bool enabled,
    required bool allowAnon,
    String? userInstId,
    String? username,
    String? password,
  }) =>
      _runAction(() => _client!.updateFtpConfig(
            enabled: enabled,
            allowAnon: allowAnon,
            userInstId: userInstId,
            username: username,
            password: password,
          ));

  Future<void> updateDhcpAndDns({
    required String minAddress,
    required String maxAddress,
    required int leaseTimeSeconds,
    required String dnsServer1,
    required String dnsServer2,
  }) =>
      _runAction(() => _client!.updateDhcpAndDns(
            minAddress: minAddress,
            maxAddress: maxAddress,
            leaseTimeSeconds: leaseTimeSeconds,
            dnsServer1: dnsServer1,
            dnsServer2: dnsServer2,
          ));

  Future<void> addStaticDhcpBinding({
    required String macAddress,
    required String ipAddress,
  }) =>
      _runAction(() => _client!.addStaticDhcpBinding(
            macAddress: macAddress,
            ipAddress: ipAddress,
          ));

  Future<void> setFirewallLevel(String level) =>
      _runAction(() => _client!.setFirewallLevel(level));

  Future<void> setDmz({
    required String instId,
    required bool enabled,
    required String clientIp,
  }) =>
      _runAction(() => _client!.setDmz(instId: instId, enabled: enabled, clientIp: clientIp));

  Future<void> addPortForward({
    required String name,
    required String protocol,
    required String wanPort,
    required String lanIp,
    required String lanPort,
  }) =>
      _runAction(() => _client!.addPortForward(
            name: name,
            protocol: protocol,
            wanPort: wanPort,
            lanIp: lanIp,
            lanPort: lanPort,
          ));

  Future<bool> renewWanIp() async {
    if (_isDemoMode) return true;
    if (_client == null) return false;
    _setLoading(true);
    _errorMessage = null;
    try {
      final supported = await _client!.renewWanIp();
      if (supported) {
        await Future.delayed(const Duration(seconds: 2));
        await refreshAll();
      } else {
        _setLoading(false);
      }
      return supported;
    } catch (e) {
      _errorMessage = e.toString().replaceFirst('ZteXmlException: ', '');
      _setLoading(false);
      return false;
    }
  }

  Future<void> updateDslAdvancedConfig(DslAdvancedConfig cfg) =>
      _runAction(() => _client!.updateDslAdvancedConfig(cfg));

  Future<void> updateRoamSensitivity(int rssi24g, int rssi5g) =>
      _runAction(() => _client!.updateRoamSensitivity(rssi24g, rssi5g));

  Future<void> updateDdnsConfig({
    required String instId,
    required bool enabled,
    required String service,
    required String username,
    required String password,
    required String domainName,
  }) =>
      _runAction(() => _client!.updateDdnsConfig(
            instId: instId,
            enabled: enabled,
            service: service,
            username: username,
            password: password,
            domainName: domainName,
          ));

  Future<void> addParentalRule({
    required String name,
    required String macAddress,
  }) =>
      _runAction(() => _client!.addParentalRule(name: name, macAddress: macAddress));

  Future<void> deleteParentalRule(String instId) =>
      _runAction(() => _client!.deleteParentalRule(instId));

  Future<void> setLan4WanMode(String mode) async {
    if (_isDemoMode || _client == null) return;
    await _client!.setLan4WanMode(mode);
    await logout();
  }

  Future<void> rebootRouter() async {
    if (_isDemoMode || _client == null) return;
    await _client!.rebootRouter();
    await logout();
  }

  Future<void> logout() async {
    await _client?.logout();
    _client?.dispose();
    _client = null;
    _snapshot = null;
    _diagnosticReport = null;
    _isLoggedIn = false;
    _isDemoMode = false;
    notifyListeners();
  }

  void _setLoading(bool v) {
    _isLoading = v;
    notifyListeners();
  }
}
