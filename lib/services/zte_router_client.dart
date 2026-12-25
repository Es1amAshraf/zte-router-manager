import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';

import '../models/router_models.dart';
import 'zte_xml_parser.dart';

class ZteRouterClient {
  final String host;
  late final http.Client _client;
  final Map<String, String> _cookies = {};
  String _sessionToken = '';

  ZteRouterClient({this.host = '192.168.1.1'}) {
    final ioHttp = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10)
      ..badCertificateCallback = (X509Certificate cert, String certHost, int port) {
        return certHost == host;
      };
    _client = IOClient(ioHttp);
  }

  String get baseUrl => 'https://$host';

  Map<String, String> get _baseHeaders => {
        if (_cookies.isNotEmpty)
          'Cookie': _cookies.entries.map((e) => '${e.key}=${e.value}').join('; '),
        'X-Requested-With': 'XMLHttpRequest',
      };

  void _updateCookies(http.Response res) {
    final setCookie = res.headers['set-cookie'];
    if (setCookie == null || setCookie.isEmpty) return;
    final parts = setCookie.split(RegExp(r',(?=\s*[A-Za-z0-9_\-]+=)'));
    for (final part in parts) {
      final firstSegment = part.split(';').first.trim();
      final eqIdx = firstSegment.indexOf('=');
      if (eqIdx > 0) {
        final name = firstSegment.substring(0, eqIdx).trim();
        final value = firstSegment.substring(eqIdx + 1).trim();
        _cookies[name] = value;
      }
    }
  }

  void _updateSessionTokenFromHtml(String html) {
    final matches = RegExp(r'_sessionTmpToken\s*=\s*"([^"]*)"').allMatches(html);
    if (matches.isEmpty) return;
    final raw = matches.last.group(1) ?? '';
    if (raw.isEmpty) return;
    // Decode \xNN hex escapes used by ZTE templates.
    final decoded = raw.replaceAllMapped(
      RegExp(r'\\x([0-9a-fA-F]{2})'),
      (m) => String.fromCharCode(int.parse(m.group(1)!, radix: 16)),
    );
    if (decoded.isNotEmpty) {
      _sessionToken = decoded;
    }
  }

  Future<String> _get(String path) async {
    final res = await _client.get(Uri.parse('$baseUrl$path'), headers: _baseHeaders);
    _updateCookies(res);
    final body = utf8.decode(res.bodyBytes, allowMalformed: true);
    _updateSessionTokenFromHtml(body);
    return body;
  }

  Future<String> _postForm(
    String path,
    Map<String, String> data, {
    bool includeCheckHeader = true,
  }) async {
    final entries = <MapEntry<String, String>>[];
    for (final e in data.entries) {
      if (e.key != '_sessionTOKEN') {
        entries.add(e);
      }
    }
    if (data.containsKey('_sessionTOKEN')) {
      entries.add(MapEntry('_sessionTOKEN', data['_sessionTOKEN']!));
    }

    final bodyStr = entries
        .map((e) => '${Uri.encodeQueryComponent(e.key)}=${Uri.encodeQueryComponent(e.value)}')
        .join('&');

    final headers = <String, String>{
      ..._baseHeaders,
      'Content-Type': 'application/x-www-form-urlencoded; charset=UTF-8',
      'Referer': '$baseUrl/',
      'Origin': baseUrl,
      if (includeCheckHeader) 'Check': sha256.convert(utf8.encode(bodyStr)).toString(),
    };

    final res = await _client.post(
      Uri.parse('$baseUrl$path'),
      headers: headers,
      body: bodyStr,
    );
    _updateCookies(res);
    return utf8.decode(res.bodyBytes, allowMalformed: true);
  }

  Future<void> login({required String username, required String password}) async {
    _cookies.clear();
    _sessionToken = '';

    await _get('/');

    final entryRaw = await _get('/?_type=loginData&_tag=login_entry');
    final entryJson = jsonDecode(entryRaw) as Map<String, dynamic>;
    final lockSeconds = (entryJson['lockingTime'] as num?)?.toInt() ?? 0;
    if (lockSeconds > 0) {
      throw ZteXmlException('تم قفل تسجيل الدخول مؤقتاً، انتظر $lockSeconds ثانية.');
    }
    _sessionToken = (entryJson['sess_token'] ?? '').toString();

    final tokenXml = await _get('/?_type=loginData&_tag=login_token');
    final loginToken = ZteXmlParser.parseLoginToken(tokenXml);

    final pwHash = sha256.convert(utf8.encode('$password$loginToken')).toString();

    final loginResRaw = await _postForm(
      '/?_type=loginData&_tag=login_entry',
      {
        'Password': pwHash,
        'Username': username,
        '_sessionTOKEN': _sessionToken,
        'action': 'login',
      },
      includeCheckHeader: false,
    );

    final loginRes = jsonDecode(loginResRaw) as Map<String, dynamic>;
    _sessionToken = (loginRes['sess_token'] ?? _sessionToken).toString();

    final errMsg = (loginRes['loginErrMsg'] ?? '').toString().trim();
    if (errMsg.isNotEmpty) {
      throw ZteXmlException(errMsg);
    }
    if (loginRes['login_need_refresh'] != true) {
      throw ZteXmlException('فشل تسجيل الدخول، تحقق من اسم المستخدم وكلمة المرور.');
    }

    await _get('/');
  }

  Future<Map<String, List<Map<String, String>>>> openViewAndFetch(
    String menuId,
    String luaTag,
  ) async {
    await _get('/?_type=menuView&_tag=$menuId&Menu3Location=0');
    final xml = await _get('/?_type=menuData&_tag=$luaTag');
    return ZteXmlParser.parseObjects(xml);
  }

  Future<String> fetchPublicIp() async {
    try {
      final res = await http
          .get(Uri.parse('https://api.ipify.org'))
          .timeout(const Duration(seconds: 4));
      if (res.statusCode == 200 && res.body.trim().isNotEmpty) {
        return res.body.trim();
      }
    } catch (_) {}
    return '-';
  }

  Future<RouterSnapshot> fetchAllDashboardData() async {
    SntpInfo sntpInfo = const SntpInfo();
    try {
      final sntpXml = await _get('/?_type=hiddenData&_tag=sntp_data');
      final sntpParsed = ZteXmlParser.parseObjects(sntpXml);
      final sntpMap = sntpParsed['OBJ_SNTP_ID']?.firstOrNull ?? {};
      final servers = <String>[];
      for (var i = 1; i <= 5; i++) {
        final s = sntpMap['NtpServer$i'] ?? '';
        if (s.isNotEmpty) servers.add(s);
      }
      sntpInfo = SntpInfo(
        currentLocalTime: sntpMap['CurrentLocalTime'] ?? '-',
        ntpServers: servers,
      );
    } catch (_) {}

    final devData = await openViewAndFetch('statusMgr', 'devmgr_statusmgr_lua.lua');
    final devMap = devData['OBJ_DEVINFO_ID']?.firstOrNull ?? {};
    final deviceInfo = DeviceInfo.fromMap(devMap);

    final dslData = await openViewAndFetch('dslWanStatus', 'dsl_interface_status_lua.lua');
    final dslMap = dslData['OBJ_DSLINTERFACE_ID']?.firstOrNull ?? {};
    final dslStatus = DslLineStatus.fromMap(dslMap);

    final dslCfgData = await openViewAndFetch('dslWanConfig', 'dsl_interface_config_lua.lua');
    final dslCfgMap = dslCfgData['OBJ_DSLINTERFACE_ID']?.firstOrNull ?? {};
    final dslAdvanced = DslAdvancedConfig(
      sraEnabled: dslCfgMap['SRAEnable'] == '1',
      bitSwapEnabled: dslCfgMap['BitSwapEnable'] == '1',
      ginpDsEnabled: dslCfgMap['GINPDSEnable'] == '1',
      ginpUsEnabled: dslCfgMap['GINPUSEnable'] == '1',
      vectorEnabled: dslCfgMap['VectorEnable'] == '1',
      sosEnabled: dslCfgMap['SOSEnable'] == '1',
    );

    final lanEthData = await openViewAndFetch('localNetStatus', 'eth_lanstatus_lua.lua');
    final usbXml = ZteXmlParser.parseObjects(
      await _get('/?_type=menuData&_tag=usb_usbdevs_lua.lua'),
    );
    final usbDevices = <UsbStorageDevice>[];
    for (final u in usbXml['OBJ_USBSTORAGE_ID'] ?? const <Map<String, String>>[]) {
      usbDevices.add(
        UsbStorageDevice(
          name: u['Name'] ?? u['DeviceName'] ?? 'USB Drive',
          capacity: u['Capacity'] ?? '-',
          freeSpace: u['FreeSpace'] ?? '-',
        ),
      );
    }
    final wlanTrafficData = ZteXmlParser.parseObjects(
      await _get('/?_type=menuData&_tag=wlan_status_lua.lua'),
    );
    final wlanBytesByInstId = <String, (int, int)>{};
    for (final w in wlanTrafficData['OBJ_WLANCONFIGDRV_ID'] ?? const <Map<String, String>>[]) {
      final instId = w['_InstID'] ?? '';
      final sent = int.tryParse(w['TotalBytesSent'] ?? '') ?? 0;
      final recv = int.tryParse(w['TotalBytesReceived'] ?? '') ?? 0;
      if (instId.isNotEmpty) {
        wlanBytesByInstId[instId] = (sent, recv);
      }
    }

    final lanPorts = <LanPortStatus>[];
    for (final p in lanEthData['OBJ_ETH_ID'] ?? const <Map<String, String>>[]) {
      lanPorts.add(
        LanPortStatus(
          alias: p['AliasName'] ?? '-',
          status: p['Status'] ?? 'NoLink',
          speed: p['LinkSpeed'] ?? '-',
          duplex: p['LinkDuplex'] ?? '-',
          bytesSent: int.tryParse(p['BytesSent'] ?? '') ?? 0,
          bytesReceived: int.tryParse(p['BytesReceived'] ?? '') ?? 0,
        ),
      );
    }

    final wlanOnOff = await openViewAndFetch('wlanBasic', 'wlan_basiconoff_lua.lua');
    final wlanAdv = ZteXmlParser.parseObjects(
      await _get('/?_type=menuData&_tag=wlan_basicadconf_lua.lua'),
    );
    final wlanSsidXml = ZteXmlParser.parseObjects(
      await _get('/?_type=menuData&_tag=wlan_sssidconf_lua.lua'),
    );

    final radioStatusByInst = <String, bool>{};
    for (final r in wlanOnOff['OBJ_WLANSETTING_ID'] ?? const <Map<String, String>>[]) {
      final id = r['_InstID'] ?? '';
      radioStatusByInst[id] = r['RadioStatus'] == '1';
    }
    final roamMap = wlanOnOff['OBJ_MULTIAP_ROAM_ID']?.firstOrNull ?? {};
    final roamSensitivity = RoamSensitivityConfig(
      rssi24g: int.tryParse(roamMap['RoamRssiLmt24G'] ?? '') ?? -60,
      rssi5g: int.tryParse(roamMap['RoamRssiLmt5G'] ?? '') ?? -70,
    );

    final radios = <WlanRadioConfig>[];
    for (final r in wlanAdv['OBJ_WLANSETTING_ID'] ?? const <Map<String, String>>[]) {
      final id = r['_InstID'] ?? '';
      radios.add(
        WlanRadioConfig(
          instId: id,
          band: r['Band'] ?? '',
          enabled: radioStatusByInst[id] ?? false,
          channel: r['Channel'] ?? '-',
          autoChannel: r['AutoChannelEnabled'] == '1',
          standard: r['Standard'] ?? '-',
          txPower: r['TxPower'] ?? '-',
        ),
      );
    }

    final ssids = <WlanSsidConfig>[];
    for (final s in wlanSsidXml['OBJ_WLANAP_ID'] ?? const <Map<String, String>>[]) {
      final instId = s['_InstID'] ?? '';
      final alias = s['Alias'] ?? '';
      final traffic = wlanBytesByInstId[instId] ?? (0, 0);
      ssids.add(
        WlanSsidConfig(
          instId: instId,
          alias: alias,
          essid: s['ESSID'] ?? '',
          enabled: s['Enable'] == '1',
          hidden: s['ESSIDHideEnable'] == '1',
          radioId: s['WLANViewName'] ?? '',
          encryptType: s['11iEncryptType'] ?? s['WPAEncryptType'] ?? '-',
          bytesSent: traffic.$1,
          bytesReceived: traffic.$2,
        ),
      );
    }

    final steerData = await openViewAndFetch('wlanbandsteer', 'wlan_band_steering_lua.lua');
    final bandSteering =
        (steerData['OBJ_WLANBANDSTEER_ID']?.firstOrNull?['BandSteering'] ?? '0') == '1';

    final aclPolicyData = await openViewAndFetch('wlanAdvanced', 'wlan_macfilteraclpolicy_lua.lua');
    final aclRulesData = ZteXmlParser.parseObjects(
      await _get('/?_type=menuData&_tag=wlan_macfilterrule_m.lua'),
    );
    final aclPolicies = <String, String>{};
    for (final a in aclPolicyData['OBJ_WLANACL_ID'] ?? const <Map<String, String>>[]) {
      final id = a['_InstID'] ?? '';
      if (id.isNotEmpty) {
        aclPolicies[id] = a['ACLPolicy'] ?? 'Disabled';
      }
    }
    final aclRules = <WlanAclRule>[];
    for (final r in aclRulesData['OBJ_ACLCFG_ID'] ?? const <Map<String, String>>[]) {
      aclRules.add(
        WlanAclRule(
          instId: r['OBJ_ACLCFG_ID._OBJ_InstID'] ?? r['_InstID'] ?? '',
          macAddress: r['OBJ_ACLCFG_ID.MACAddress'] ?? r['MACAddress'] ?? '-',
          name: r['OBJ_ACLCFG_ID.Name'] ?? r['Name'] ?? 'Blocked',
          ssidInstId: r['OBJ_ACLCFG_ID.Interface'] ?? r['Interface'] ?? '',
        ),
      );
    }

    final dhcpBasic = await openViewAndFetch('lanMgrIpv4', 'dhcp4s_dhcpbasiccfg_lua.lua');
    final dhcpHosts = ZteXmlParser.parseObjects(
      await _get('/?_type=menuData&_tag=dhcp4s_dhcphostinfo_m.lua'),
    );
    final dhcpStatic = ZteXmlParser.parseObjects(
      await _get('/?_type=menuData&_tag=dhcp4s_dhcpbinding_m.lua'),
    );

    final dhcpMap = dhcpBasic['OBJ_Br0AndDhcpsHosCfg_ID']?.firstOrNull ?? {};
    final dhcpConfig = DhcpConfig(
      routerIp: dhcpMap['IPAddr'] ?? host,
      subnetMask: dhcpMap['SubnetMask'] ?? '255.255.255.0',
      serverEnabled: dhcpMap['ServerEnable'] == '1',
      minAddress: dhcpMap['MinAddress'] ?? '192.168.1.2',
      maxAddress: dhcpMap['MaxAddress'] ?? '192.168.1.254',
      leaseTimeSeconds: int.tryParse(dhcpMap['LeaseTime'] ?? '') ?? 86400,
      dnsServer1: dhcpMap['DNSServer1'] ?? host,
      dnsServer2: dhcpMap['DNSServer2'] ?? '0.0.0.0',
    );

    final rawDhcpHosts =
        dhcpHosts['OBJ_DHCPHOSTINFO_ID'] ?? const <Map<String, String>>[];

    final staticBindings = <DhcpStaticBinding>[];
    for (final b in dhcpStatic['OBJ_DHCPSTATICRULE_ID'] ?? const <Map<String, String>>[]) {
      staticBindings.add(
        DhcpStaticBinding(
          instId: b['OBJ_DHCPSTATICRULE_ID._OBJ_InstID'] ?? '',
          macAddress: b['OBJ_DHCPSTATICRULE_ID.MACAddr'] ?? '-',
          ipAddress: b['OBJ_DHCPSTATICRULE_ID.IPAddr'] ?? '-',
          hostName: b['OBJ_DHCPSTATICRULE_ID.HostName'] ?? '-',
        ),
      );
    }

    final fwData = await openViewAndFetch('firewall', 'firewall_config_lua.lua');
    final dosData = ZteXmlParser.parseObjects(
      await _get('/?_type=menuData&_tag=firewall_dos_lua.lua'),
    );
    final dmzData = await openViewAndFetch('dmzMenu', 'firewall_dmz_m.lua');
    final pfData = await openViewAndFetch('portForwardingMenu', 'firewall_portforwarding_m.lua');
    final filterData = await openViewAndFetch('filterCriteria', 'firewall_filterglobal_m.lua');
    final urlFilterData = ZteXmlParser.parseObjects(
      await _get('/?_type=menuData&_tag=firewall_urlfilter_m.lua'),
    );

    final urlFilterRules = <UrlFilterRule>[];
    for (final u in urlFilterData['OBJ_URLFILTER_ID'] ?? const <Map<String, String>>[]) {
      urlFilterRules.add(
        UrlFilterRule(
          instId: u['OBJ_URLFILTER_ID._OBJ_InstID'] ?? u['_InstID'] ?? '',
          url: u['OBJ_URLFILTER_ID.Url'] ?? u['Url'] ?? '',
        ),
      );
    }

    final fwLevel = fwData['OBJ_FWLEVEL_ID']?.firstOrNull?['Level'] ?? 'Unknown';
    final dosMap = dosData['OBJ_FWDOS_ID']?.firstOrNull ?? {};
    final dmzMap = dmzData['OBJ_FWDMZ_ID']?.firstOrNull ?? {};
    final filterMap = filterData['OBJ_FWBASE_ID']?.firstOrNull ?? {};

    final portForwards = <PortForwardRule>[];
    for (final pf in pfData['OBJ_PORTFW_ID'] ?? const <Map<String, String>>[]) {
      portForwards.add(
        PortForwardRule(
          instId: pf['OBJ_PORTFW_ID._OBJ_InstID'] ?? '',
          name: pf['OBJ_PORTFW_ID.Name'] ?? 'Rule',
          protocol: pf['OBJ_PORTFW_ID.Protocol'] ?? 'TCP',
          wanStartPort: pf['OBJ_PORTFW_ID.MinExtPort'] ?? '-',
          wanEndPort: pf['OBJ_PORTFW_ID.MaxExtPort'] ?? '-',
          lanIp: pf['OBJ_PORTFW_ID.InternalClient'] ?? '-',
          lanPort: pf['OBJ_PORTFW_ID.MinIntPort'] ?? '-',
          enabled: pf['OBJ_PORTFW_ID.Enable'] == '1',
        ),
      );
    }

    final security = SecurityStatus(
      firewallLevel: fwLevel,
      dosEnabled: dosMap['Enable'] == '1',
      dosThreshold: int.tryParse(dosMap['Threshold'] ?? '') ?? 100,
      dmzEnabled: dmzMap['OBJ_FWDMZ_ID.Enable'] == '1',
      dmzClient: dmzMap['OBJ_FWDMZ_ID.InternalClient'] ?? '',
      dmzInstId: dmzMap['OBJ_FWDMZ_ID._OBJ_InstID'] ?? 'IGD.FWDMZ.FWDMZ1',
      macFilterEnabled: filterMap['OBJ_FWBASE_ID.MacFilterEnable'] == '1',
      urlFilterEnabled: filterMap['OBJ_FWBASE_ID.UrlFilterEnable'] == '1',
    );

    final ftpData = await openViewAndFetch('ftp', 'ftp_ftpserver_m.lua');
    final ftpSrv = ftpData['OBJ_FMFTPSERVERCFG_ID']?.firstOrNull ?? {};
    final ftpUsr = ftpData['OBJ_FMFTPUSER_ID']?.firstOrNull ?? {};
    final ftpConfig = FtpConfig(
      enabled: (ftpSrv['OBJ_FMFTPSERVERCFG_ID.FtpEnable'] ?? ftpSrv['FtpEnable']) == '1',
      allowAnon: (ftpSrv['OBJ_FMFTPSERVERCFG_ID.FtpAnon'] ?? ftpSrv['FtpAnon']) == '1',
      username: ftpUsr['OBJ_FMFTPUSER_ID.Username'] ?? ftpUsr['Username'] ?? 'admin',
      userInstId: ftpUsr['OBJ_FMFTPUSER_ID._OBJ_InstID'] ?? 'IGD.FTPUSER0',
    );

    final lanWanData = await openViewAndFetch('smLanWanManag', 'ManagDiag_LanManag_lua.lua');
    final lan4PortMode =
        lanWanData['OBJ_ETHERNET_WAN_ID']?.firstOrNull?['CurrType'] ?? 'Wan';

    final ddnsData = await openViewAndFetch('ddns', 'ddns_lua.lua');
    final ddnsMap = ddnsData['OBJ_DDNSCLIENT_ID']?.firstOrNull ?? {};
    final ddnsConfig = DdnsConfig(
      instId: ddnsMap['_InstID'] ?? 'IGD.DDNSC1',
      enabled: ddnsMap['Enable'] == '1',
      service: ddnsMap['Service'] ?? '',
      username: ddnsMap['Username'] ?? '',
      domainName: ddnsMap['DomainName'] ?? '',
      status: ddnsMap['Status'] ?? 'Disconnected',
    );

    final parentData = await openViewAndFetch('parentCtrl', 'firewall_parentctrl_lua.lua');
    final parentalRules = <ParentalControlRule>[];
    for (final p in parentData['OBJ_PARENTCTRL_ID'] ?? const <Map<String, String>>[]) {
      parentalRules.add(
        ParentalControlRule(
          instId: p['_InstID'] ?? '',
          name: p['Name'] ?? 'Rule',
          macAddress: p['MACAddress'] ?? p['MAC'] ?? '-',
          enabled: p['Enable'] == '1',
        ),
      );
    }

    final arpData = await openViewAndFetch('arpTable', 'arp_arptable_lua.lua');
    final arpEntries = <ArpEntry>[];
    for (final a in arpData['OBJ_ARPTABLE_ID'] ?? const <Map<String, String>>[]) {
      arpEntries.add(
        ArpEntry(
          ipAddress: a['IPAddress'] ?? '-',
          macAddress: a['MACAddress'] ?? '-',
          interfaceName: a['Interface'] ?? '-',
        ),
      );
    }

    final onlineArpMacs = arpEntries
        .map((a) => a.macAddress.trim().toLowerCase())
        .where((m) => m.isNotEmpty && m != '-')
        .toSet();

    final devices = <ConnectedDevice>[];
    for (final h in rawDhcpHosts) {
      final mac = h['OBJ_DHCPHOSTINFO_ID.MACAddr'] ?? '-';
      final activeFlag = h['OBJ_DHCPHOSTINFO_ID.Active'];
      final bool isOnline = activeFlag == '1'
          ? true
          : (activeFlag == '0'
              ? false
              : (onlineArpMacs.isEmpty
                  ? true
                  : onlineArpMacs.contains(mac.trim().toLowerCase())));
      devices.add(
        ConnectedDevice(
          hostName: (h['OBJ_DHCPHOSTINFO_ID.HostName'] ?? '').isEmpty
              ? 'Unknown Device'
              : h['OBJ_DHCPHOSTINFO_ID.HostName']!,
          ipAddress: h['OBJ_DHCPHOSTINFO_ID.IPAddr'] ?? '-',
          macAddress: mac,
          interfaceAlias: h['OBJ_DHCPHOSTINFO_ID.PhyPortName'] ?? '-',
          leaseTime: h['OBJ_DHCPHOSTINFO_ID.ExpiredTime'] ?? '-',
          isOnline: isOnline,
        ),
      );
    }
    devices.sort((a, b) {
      if (a.isOnline == b.isOnline) return 0;
      return a.isOnline ? -1 : 1;
    });
    final blockedMacs = aclRules
        .map((r) => r.macAddress.trim().toLowerCase())
        .where((m) => m.isNotEmpty && m != '-')
        .toSet();
    if (blockedMacs.isNotEmpty) {
      devices.removeWhere(
        (d) => blockedMacs.contains(d.macAddress.trim().toLowerCase()),
      );
    }

    final routeData = await openViewAndFetch('routeIpv4', 'route_routetableipv4_lua.lua');
    var wanGw = '-';
    for (final r in routeData['OBJ_ROUTETABLE_ID'] ?? const <Map<String, String>>[]) {
      if (r['DestIP'] == '0.0.0.0' && (r['GWIP'] ?? '').isNotEmpty) {
        wanGw = r['GWIP']!;
        break;
      }
    }

    final wanTs = DateTime.now().millisecondsSinceEpoch;
    await _get('/?_type=menuView&_tag=dslWanStatus&Menu3Location=0');
    final wanXml = await _get(
      '/?_type=menuData&_tag=wan_internet_lua.lua&TypeUplink=1&pageType=1&_=$wanTs',
    );
    final wanParsed = ZteXmlParser.parseObjects(wanXml);
    var routerPublicIp = '-';
    for (final w in wanParsed['ID_WAN_COMFIG'] ?? const <Map<String, String>>[]) {
      if ((w['ConnStatus'] == 'Connected' || w['WANCName'] == 'VDSL WAN Interface') &&
          (w['IPAddress'] ?? '').isNotEmpty &&
          w['IPAddress'] != '0.0.0.0') {
        routerPublicIp = w['IPAddress']!;
        break;
      }
    }
    final publicIp = routerPublicIp != '-' ? routerPublicIp : await fetchPublicIp();

    return RouterSnapshot(
      deviceInfo: deviceInfo,
      dslStatus: dslStatus,
      radios: radios,
      ssids: ssids,
      bandSteeringEnabled: bandSteering,
      connectedDevices: devices,
      lanPorts: lanPorts,
      arpEntries: arpEntries,
      aclPolicies: aclPolicies,
      aclRules: aclRules,
      urlFilterRules: urlFilterRules,
      staticBindings: staticBindings,
      portForwardRules: portForwards,
      dhcpConfig: dhcpConfig,
      securityStatus: security,
      ftpConfig: ftpConfig,
      usbDevices: usbDevices,
      lan4PortMode: lan4PortMode,
      sntpInfo: sntpInfo,
      dslAdvanced: dslAdvanced,
      roamSensitivity: roamSensitivity,
      ddnsConfig: ddnsConfig,
      parentalRules: parentalRules,
      wanGateway: wanGw,
      publicIp: publicIp,
      fetchedAt: DateTime.now(),
    );
  }

  Future<void> toggleRadio(String radioInstId, bool enable) async {
    await _get('/?_type=menuView&_tag=wlanBasic&Menu3Location=0');
    final res = await _postForm('/?_type=menuData&_tag=wlan_basiconoff_lua.lua', {
      'IF_ACTION': 'Apply',
      '_InstID': radioInstId,
      'RadioStatus': enable ? '1' : '0',
      '_sessionTOKEN': _sessionToken,
    });
    ZteXmlParser.parseObjects(res);
  }

  Future<void> updateRadioConfig({
    required String radioInstId,
    required bool autoChannel,
    required String channel,
    required String txPower,
  }) async {
    await _get('/?_type=menuView&_tag=wlanBasic&Menu3Location=0');
    final res = await _postForm('/?_type=menuData&_tag=wlan_basicadconf_lua.lua', {
      'IF_ACTION': 'Apply',
      '_InstID': radioInstId,
      'AutoChannelEnabled': autoChannel ? '1' : '0',
      if (!autoChannel) 'Channel': channel,
      'TxPower': txPower,
      '_sessionTOKEN': _sessionToken,
    });
    ZteXmlParser.parseObjects(res);
  }

  Future<void> updateSsid({
    required String instId,
    required String essid,
    required bool enabled,
    required bool hidden,
    String? newPassword,
  }) async {
    await _get('/?_type=menuView&_tag=wlanBasic&Menu3Location=0');
    final payload = <String, String>{
      'IF_ACTION': 'Apply',
      '_InstID': instId,
      'ESSID': essid,
      'Enable': enabled ? '1' : '0',
      'ESSIDHideEnable': hidden ? '1' : '0',
      '_sessionTOKEN': _sessionToken,
    };
    if (newPassword != null && newPassword.trim().length >= 8) {
      payload['KeyPassphrase'] = newPassword.trim();
    }
    final res = await _postForm('/?_type=menuData&_tag=wlan_sssidconf_lua.lua', payload);
    ZteXmlParser.parseObjects(res);
  }

  Future<void> toggleBandSteering(bool enable) async {
    await _get('/?_type=menuView&_tag=wlanbandsteer&Menu3Location=0');
    final res = await _postForm('/?_type=menuData&_tag=wlan_band_steering_lua.lua', {
      'IF_ACTION': 'Apply',
      '_InstID': 'IGD',
      'BandSteering': enable ? '1' : '0',
      '_sessionTOKEN': _sessionToken,
    });
    ZteXmlParser.parseObjects(res);
  }

  Future<void> setWlanAclPolicy(String ssidInstId, String policy) async {
    final aclData = await openViewAndFetch('wlanAdvanced', 'wlan_macfilteraclpolicy_lua.lua');
    final instances = aclData['OBJ_WLANACL_ID'] ?? const <Map<String, String>>[];
    final payload = <String, String>{
      'IF_ACTION': 'Apply',
      '_sessionTOKEN': _sessionToken,
    };
    if (instances.isNotEmpty) {
      payload['_InstNum'] = '${instances.length}';
      for (var i = 0; i < instances.length; i++) {
        final id = instances[i]['_InstID'] ?? '';
        final existing = instances[i]['ACLPolicy'] ?? 'Disabled';
        payload['_InstID_$i'] = id;
        payload['ACLPolicy_$i'] = (id == ssidInstId) ? policy : existing;
      }
    } else {
      payload['_InstID'] = ssidInstId;
      payload['ACLPolicy'] = policy;
    }
    final res = await _postForm('/?_type=menuData&_tag=wlan_macfilteraclpolicy_lua.lua', payload);
    ZteXmlParser.parseObjects(res);
  }

  Future<void> blockMacOnSsid({
    required String ssidInstId,
    required String macAddress,
    required String deviceName,
  }) async {
    await setWlanAclPolicy(ssidInstId, 'Ban');
    await _get('/?_type=menuView&_tag=wlanAdvanced&Menu3Location=0');
    final cleanedName = deviceName.replaceAll(RegExp(r'[^a-zA-Z0-9_\-]'), '').trim();
    final safeName = cleanedName.isEmpty
        ? 'Blocked'
        : (cleanedName.length > 10 ? cleanedName.substring(0, 10) : cleanedName);
    final res = await _postForm('/?_type=menuData&_tag=wlan_macfilterrule_m.lua', {
      'IF_ACTION': 'Apply',
      'OBJ_ACLCFG_ID._OBJ_InstID': '-1',
      'OBJ_ACLCFG_ID.Interface': ssidInstId,
      'OBJ_ACLCFG_ID.MACAddress': macAddress.trim().toUpperCase(),
      'OBJ_ACLCFG_ID.Name': safeName,
      '_sessionTOKEN': _sessionToken,
    });
    ZteXmlParser.parseObjects(res);
  }

  Future<void> unblockMacRule(String ruleInstId) async {
    await _get('/?_type=menuView&_tag=wlanAdvanced&Menu3Location=0');
    final res = await _postForm('/?_type=menuData&_tag=wlan_macfilterrule_m.lua', {
      'IF_ACTION': 'Delete',
      'OBJ_ACLCFG_ID._OBJ_InstID': ruleInstId,
      '_sessionTOKEN': _sessionToken,
    });
    ZteXmlParser.parseObjects(res);
  }

  Future<void> toggleUrlFilter(bool enable) async {
    await _get('/?_type=menuView&_tag=filterCriteria&Menu3Location=0');
    final res = await _postForm('/?_type=menuData&_tag=firewall_filterglobal_m.lua', {
      'IF_ACTION': 'Apply',
      'OBJ_FWBASE_ID._OBJ_InstID': 'IGD',
      'OBJ_FWBASE_ID.UrlFilterEnable': enable ? '1' : '0',
      '_sessionTOKEN': _sessionToken,
    });
    ZteXmlParser.parseObjects(res);
  }

  Future<void> addUrlFilter(String url) async {
    await _get('/?_type=menuView&_tag=filterCriteria&Menu3Location=0');
    await toggleUrlFilter(true);
    final res = await _postForm('/?_type=menuData&_tag=firewall_urlfilter_m.lua', {
      'IF_ACTION': 'Apply',
      'OBJ_URLFILTER_ID._OBJ_InstID': '-1',
      'OBJ_URLFILTER_ID.Url': url,
      '_sessionTOKEN': _sessionToken,
    });
    ZteXmlParser.parseObjects(res);
  }

  Future<void> deleteUrlFilter(String instId) async {
    await _get('/?_type=menuView&_tag=filterCriteria&Menu3Location=0');
    final res = await _postForm('/?_type=menuData&_tag=firewall_urlfilter_m.lua', {
      'IF_ACTION': 'Delete',
      'OBJ_URLFILTER_ID._OBJ_InstID': instId,
      '_sessionTOKEN': _sessionToken,
    });
    ZteXmlParser.parseObjects(res);
  }

  Future<void> updateFtpConfig({
    required bool enabled,
    required bool allowAnon,
    String? userInstId,
    String? username,
    String? password,
  }) async {
    await _get('/?_type=menuView&_tag=ftp&Menu3Location=0');
    final res = await _postForm('/?_type=menuData&_tag=ftp_ftpserver_m.lua', {
      'IF_ACTION': 'Apply',
      'OBJ_FMFTPSERVERCFG_ID._OBJ_InstID': 'IGD',
      'OBJ_FMFTPSERVERCFG_ID.FtpEnable': enabled ? '1' : '0',
      'OBJ_FMFTPSERVERCFG_ID.FtpAnon': allowAnon ? '1' : '0',
      '_sessionTOKEN': _sessionToken,
    });
    ZteXmlParser.parseObjects(res);

    if (username != null && username.trim().isNotEmpty) {
      final userPayload = <String, String>{
        'IF_ACTION': 'Apply',
        'OBJ_FMFTPUSER_ID._OBJ_InstID': userInstId ?? 'IGD.FTPUSER0',
        'OBJ_FMFTPUSER_ID.Username': username.trim(),
        '_sessionTOKEN': _sessionToken,
      };
      if (password != null && password.isNotEmpty) {
        userPayload['OBJ_FMFTPUSER_ID.Password'] = password;
      }
      final uRes = await _postForm('/?_type=menuData&_tag=ftp_ftpserver_m.lua', userPayload);
      ZteXmlParser.parseObjects(uRes);
    }
  }

  Future<void> updateDhcpAndDns({
    required String minAddress,
    required String maxAddress,
    required int leaseTimeSeconds,
    required String dnsServer1,
    required String dnsServer2,
  }) async {
    await _get('/?_type=menuView&_tag=lanMgrIpv4&Menu3Location=0');
    final res = await _postForm('/?_type=menuData&_tag=dhcp4s_dhcpbasiccfg_lua.lua', {
      'IF_ACTION': 'Apply',
      '_InstID': 'IGD',
      'MinAddress': minAddress,
      'MaxAddress': maxAddress,
      'LeaseTime': leaseTimeSeconds.toString(),
      'DNSServer1': dnsServer1,
      'DNSServer2': dnsServer2,
      '_sessionTOKEN': _sessionToken,
    });
    ZteXmlParser.parseObjects(res);
  }

  Future<void> addStaticDhcpBinding({
    required String macAddress,
    required String ipAddress,
  }) async {
    await _get('/?_type=menuView&_tag=lanMgrIpv4&Menu3Location=0');
    final res = await _postForm('/?_type=menuData&_tag=dhcp4s_dhcpbinding_m.lua', {
      'IF_ACTION': 'Apply',
      'OBJ_DHCPSTATICRULE_ID._OBJ_InstID': '-1',
      'OBJ_DHCPSTATICRULE_ID.MACAddr': macAddress,
      'OBJ_DHCPSTATICRULE_ID.IPAddr': ipAddress,
      '_sessionTOKEN': _sessionToken,
    });
    ZteXmlParser.parseObjects(res);
  }

  Future<void> setFirewallLevel(String level) async {
    await _get('/?_type=menuView&_tag=firewall&Menu3Location=0');
    final res = await _postForm('/?_type=menuData&_tag=firewall_config_lua.lua', {
      'IF_ACTION': 'Apply',
      '_InstID': 'IGD',
      'Level': level,
      '_sessionTOKEN': _sessionToken,
    });
    ZteXmlParser.parseObjects(res);
  }

  Future<void> setDmz({
    required String instId,
    required bool enabled,
    required String clientIp,
  }) async {
    await _get('/?_type=menuView&_tag=dmzMenu&Menu3Location=0');
    final res = await _postForm('/?_type=menuData&_tag=firewall_dmz_m.lua', {
      'IF_ACTION': 'Apply',
      'OBJ_FWDMZ_ID._OBJ_InstID': instId,
      'OBJ_FWDMZ_ID.Enable': enabled ? '1' : '0',
      'OBJ_FWDMZ_ID.InternalClient': clientIp,
      '_sessionTOKEN': _sessionToken,
    });
    ZteXmlParser.parseObjects(res);
  }

  Future<void> addPortForward({
    required String name,
    required String protocol,
    required String wanPort,
    required String lanIp,
    required String lanPort,
  }) async {
    await _get('/?_type=menuView&_tag=portForwardingMenu&Menu3Location=0');
    final res = await _postForm('/?_type=menuData&_tag=firewall_portforwarding_m.lua', {
      'IF_ACTION': 'Apply',
      'OBJ_PORTFW_ID._OBJ_InstID': '-1',
      'OBJ_PORTFW_ID.Enable': '1',
      'OBJ_PORTFW_ID.Name': name,
      'OBJ_PORTFW_ID.Protocol': protocol,
      'OBJ_PORTFW_ID.MinExtPort': wanPort,
      'OBJ_PORTFW_ID.MaxExtPort': wanPort,
      'OBJ_PORTFW_ID.InternalClient': lanIp,
      'OBJ_PORTFW_ID.MinIntPort': lanPort,
      'OBJ_PORTFW_ID.MaxIntPort': lanPort,
      '_sessionTOKEN': _sessionToken,
    });
    ZteXmlParser.parseObjects(res);
  }

  /// Disconnects and reconnects the active VDSL WAN PPPoE interface to obtain a new Public IP.
  Future<bool> renewWanIp() async {
    await _get('/?_type=menuView&_tag=dslWanStatus&Menu3Location=0');
    final ts = DateTime.now().millisecondsSinceEpoch;
    final xml = await _get(
      '/?_type=menuData&_tag=wan_internet_lua.lua&TypeUplink=1&pageType=1&_=$ts',
    );
    final parsed = ZteXmlParser.parseObjects(xml);

    Map<String, String>? wanRow;
    for (final w in parsed['ID_WAN_COMFIG'] ?? const <Map<String, String>>[]) {
      if (w['WANCName'] == 'VDSL WAN Interface' || w['ConnStatus'] == 'Connected') {
        wanRow = w;
        break;
      }
    }

    final wanInstId = wanRow?['_InstID'];
    if (wanRow == null || wanInstId == null || wanInstId.isEmpty) {
      return false;
    }

    final isAlwaysOn = (wanRow['ConnTrigger'] ?? 'AlwaysOn') == 'AlwaysOn';
    final disconnectAction = isAlwaysOn ? 'PPPALWAYSONDISCONNECT' : 'PPPDISCONNECT';
    final connectAction = isAlwaysOn ? 'PPPALWAYSONCONNECT' : 'PPPCONNECT';

    Map<String, String> buildPayload(String action) => {
          'IF_ACTION': action,
          '_InstID': wanInstId,
          'IF_UPLINK': '1',
          'xdslMode': wanRow!['xdslMode'] ?? '2',
          'Status': wanRow['Status'] ?? '-1',
          'linkMode': wanRow['linkMode'] ?? '-1',
          'TransType': wanRow['TransType'] ?? 'PPPoE',
          'IpMode': wanRow['IpMode'] ?? 'IPv4',
          'mode': wanRow['mode'] ?? 'Route',
          '_sessionTOKEN': _sessionToken,
        };

    await _postForm(
      '/?_type=menuData&_tag=wan_internet_lua.lua&TypeUplink=1&pageType=1',
      buildPayload(disconnectAction),
    );

    await Future.delayed(const Duration(seconds: 5));

    await _postForm(
      '/?_type=menuData&_tag=wan_internet_lua.lua&TypeUplink=1&pageType=1',
      buildPayload(connectAction),
    );

    await Future.delayed(const Duration(seconds: 7));
    return true;
  }

  Future<void> updateDslAdvancedConfig(DslAdvancedConfig cfg) async {
    await _get('/?_type=menuView&_tag=dslWanConfig&Menu3Location=0');
    final res = await _postForm('/?_type=menuData&_tag=dsl_interface_config_lua.lua', {
      'IF_ACTION': 'Apply',
      '_InstID': 'IGD.WD1.WDCfg',
      'SRAEnable': cfg.sraEnabled ? '1' : '0',
      'BitSwapEnable': cfg.bitSwapEnabled ? '1' : '0',
      'GINPDSEnable': cfg.ginpDsEnabled ? '1' : '0',
      'GINPUSEnable': cfg.ginpUsEnabled ? '1' : '0',
      'VectorEnable': cfg.vectorEnabled ? '1' : '0',
      'SOSEnable': cfg.sosEnabled ? '1' : '0',
      '_sessionTOKEN': _sessionToken,
    });
    ZteXmlParser.parseObjects(res);
  }

  Future<void> updateRoamSensitivity(int rssi24g, int rssi5g) async {
    await _get('/?_type=menuView&_tag=wlanBasic&Menu3Location=0');
    final res = await _postForm('/?_type=menuData&_tag=wlan_basiconoff_lua.lua', {
      'IF_ACTION': 'Apply',
      '_InstID_MULTIAP': 'IGD',
      'RoamRssiLmt24G': rssi24g.toString(),
      'RoamRssiLmt5G': rssi5g.toString(),
      '_sessionTOKEN': _sessionToken,
    });
    ZteXmlParser.parseObjects(res);
  }

  Future<void> updateDdnsConfig({
    required String instId,
    required bool enabled,
    required String service,
    required String username,
    required String password,
    required String domainName,
  }) async {
    await _get('/?_type=menuView&_tag=ddns&Menu3Location=0');
    final res = await _postForm('/?_type=menuData&_tag=ddns_lua.lua', {
      'IF_ACTION': 'Apply',
      '_InstID': instId,
      'Enable': enabled ? '1' : '0',
      'Service': service,
      'Username': username,
      if (password.isNotEmpty) 'Password': password,
      'DomainName': domainName,
      '_sessionTOKEN': _sessionToken,
    });
    ZteXmlParser.parseObjects(res);
  }

  Future<void> addParentalRule({
    required String name,
    required String macAddress,
  }) async {
    await _get('/?_type=menuView&_tag=parentCtrl&Menu3Location=0');
    final res = await _postForm('/?_type=menuData&_tag=firewall_parentctrl_lua.lua', {
      'IF_ACTION': 'Apply',
      '_InstID': '-1',
      'Enable': '1',
      'Name': name,
      'MACAddress': macAddress,
      '_sessionTOKEN': _sessionToken,
    });
    ZteXmlParser.parseObjects(res);
  }

  Future<void> deleteParentalRule(String instId) async {
    await _get('/?_type=menuView&_tag=parentCtrl&Menu3Location=0');
    final res = await _postForm('/?_type=menuData&_tag=firewall_parentctrl_lua.lua', {
      'IF_ACTION': 'Delete',
      '_InstID': instId,
      '_sessionTOKEN': _sessionToken,
    });
    ZteXmlParser.parseObjects(res);
  }

  Future<void> setLan4WanMode(String mode) async {
    await _get('/?_type=menuView&_tag=smLanWanManag&Menu3Location=0');
    final res = await _postForm('/?_type=menuData&_tag=ManagDiag_LanManag_lua.lua', {
      'IF_ACTION': 'Apply',
      '_InstID': 'IGD',
      'CurrType': mode,
      '_sessionTOKEN': _sessionToken,
    });
    ZteXmlParser.parseObjects(res);

    // ZTE requires an explicit Restart action on the same endpoint to apply LAN4/WAN mode.
    final restartRes = await _postForm('/?_type=menuData&_tag=ManagDiag_LanManag_lua.lua', {
      'IF_ACTION': 'Restart',
      '_InstID': 'IGD',
      '_sessionTOKEN': _sessionToken,
    });
    ZteXmlParser.parseObjects(restartRes);
  }

  Future<void> rebootRouter() async {
    await _get('/?_type=menuView&_tag=rebootAndReset&Menu3Location=0');
    final res = await _postForm('/?_type=menuData&_tag=devmgr_restartmgr_lua.lua', {
      'IF_ACTION': 'Restart',
      '_sessionTOKEN': _sessionToken,
    });
    ZteXmlParser.parseObjects(res);
  }

  Future<void> logout() async {
    if (_sessionToken.isEmpty) return;
    try {
      await _postForm(
        '/?_type=loginData&_tag=logout_entry',
        {
          'IF_LogOff': '1',
          '_sessionTOKEN': _sessionToken,
        },
        includeCheckHeader: false,
      );
    } catch (_) {
    } finally {
      _cookies.clear();
      _sessionToken = '';
    }
  }

  void dispose() {
    _client.close();
  }
}
