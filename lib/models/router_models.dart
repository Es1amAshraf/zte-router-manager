class DeviceInfo {
  final String modelName;
  final String hardwareVer;
  final String softwareVer;
  final String bootVer;
  final String serialNumber;
  final String verDate;

  const DeviceInfo({
    required this.modelName,
    required this.hardwareVer,
    required this.softwareVer,
    required this.bootVer,
    required this.serialNumber,
    required this.verDate,
  });

  factory DeviceInfo.fromMap(Map<String, String> m) => DeviceInfo(
        modelName: m['ModelName'] ?? 'Unknown',
        hardwareVer: m['HardwareVer'] ?? '-',
        softwareVer: m['SoftwareVer'] ?? '-',
        bootVer: m['BootVer'] ?? '-',
        serialNumber: m['SerialNumber'] ?? '-',
        verDate: m['VerDate'] ?? '-',
      );
}

class DslLineStatus {
  final String status;
  final String moduleType;
  final String currentProfile;
  final String dataPath;
  final int downstreamCurrentKbps;
  final int upstreamCurrentKbps;
  final int downstreamMaxKbps;
  final int upstreamMaxKbps;
  final double downstreamSnrDb;
  final double upstreamSnrDb;
  final double downstreamAttenuationDb;
  final double upstreamAttenuationDb;
  final int downCrcErrors;
  final int upCrcErrors;
  final int fecErrors;
  final int showtimeSeconds;
  final int linkRetrain;

  const DslLineStatus({
    required this.status,
    required this.moduleType,
    required this.currentProfile,
    required this.dataPath,
    required this.downstreamCurrentKbps,
    required this.upstreamCurrentKbps,
    required this.downstreamMaxKbps,
    required this.upstreamMaxKbps,
    required this.downstreamSnrDb,
    required this.upstreamSnrDb,
    required this.downstreamAttenuationDb,
    required this.upstreamAttenuationDb,
    required this.downCrcErrors,
    required this.upCrcErrors,
    required this.fecErrors,
    required this.showtimeSeconds,
    required this.linkRetrain,
  });

  factory DslLineStatus.fromMap(Map<String, String> m) {
    int toInt(String k) => int.tryParse(m[k] ?? '') ?? 0;
    double toDb(String k) => toInt(k) / 10.0;

    return DslLineStatus(
      status: m['Status'] ?? 'Unknown',
      moduleType: m['Module_type'] ?? 'VDSL2',
      currentProfile: m['CurrentProfile'] ?? '-',
      dataPath: m['Data_path'] ?? '-',
      downstreamCurrentKbps: toInt('Downstream_current_rate'),
      upstreamCurrentKbps: toInt('Upstream_current_rate'),
      downstreamMaxKbps: toInt('Downstream_max_rate'),
      upstreamMaxKbps: toInt('Upstream_max_rate'),
      downstreamSnrDb: toDb('Downstream_noise_margin'),
      upstreamSnrDb: toDb('Upstream_noise_margin'),
      downstreamAttenuationDb: toDb('Downstream_attenuation'),
      upstreamAttenuationDb: toDb('Upstream_attenuation'),
      downCrcErrors: toInt('DownCrc_errors'),
      upCrcErrors: toInt('UpCrc_errors'),
      fecErrors: toInt('Fec_errors'),
      showtimeSeconds: toInt('Showtime_start'),
      linkRetrain: toInt('Link_retrain'),
    );
  }

  bool get isUp => status.toLowerCase() == 'up';
  double get downstreamMbps => downstreamCurrentKbps / 1000.0;
  double get upstreamMbps => upstreamCurrentKbps / 1000.0;
  double get downstreamMaxMbps => downstreamMaxKbps / 1000.0;
  double get upstreamMaxMbps => upstreamMaxKbps / 1000.0;
}

class WlanRadioConfig {
  final String instId;
  final String band;
  final bool enabled;
  final String channel;
  final bool autoChannel;
  final String standard;
  final String txPower;

  const WlanRadioConfig({
    required this.instId,
    required this.band,
    required this.enabled,
    required this.channel,
    required this.autoChannel,
    required this.standard,
    required this.txPower,
  });
}

class WlanSsidConfig {
  final String instId;
  final String alias;
  final String essid;
  final bool enabled;
  final bool hidden;
  final String radioId;
  final String encryptType;
  final int bytesSent;
  final int bytesReceived;

  const WlanSsidConfig({
    required this.instId,
    required this.alias,
    required this.essid,
    required this.enabled,
    required this.hidden,
    required this.radioId,
    required this.encryptType,
    this.bytesSent = 0,
    this.bytesReceived = 0,
  });

  String get bandLabel => radioId.endsWith('RD2') ? '5 GHz' : '2.4 GHz';
}

class ConnectedDevice {
  final String hostName;
  final String ipAddress;
  final String macAddress;
  final String ipv6Address;
  final String interfaceAlias;
  final String leaseTime;
  final bool isOnline;

  const ConnectedDevice({
    required this.hostName,
    required this.ipAddress,
    required this.macAddress,
    this.ipv6Address = '',
    required this.interfaceAlias,
    this.leaseTime = '-',
    this.isOnline = true,
  });
}

class LanPortStatus {
  final String alias;
  final String status;
  final String speed;
  final String duplex;
  final int bytesSent;
  final int bytesReceived;

  const LanPortStatus({
    required this.alias,
    required this.status,
    required this.speed,
    required this.duplex,
    this.bytesSent = 0,
    this.bytesReceived = 0,
  });

  bool get isUp => status.toLowerCase() != 'nolink';
}

class ArpEntry {
  final String ipAddress;
  final String macAddress;
  final String interfaceName;

  const ArpEntry({
    required this.ipAddress,
    required this.macAddress,
    required this.interfaceName,
  });
}

class WlanAclRule {
  final String instId;
  final String macAddress;
  final String name;
  final String ssidInstId;

  const WlanAclRule({
    required this.instId,
    required this.macAddress,
    required this.name,
    required this.ssidInstId,
  });
}

class UrlFilterRule {
  final String instId;
  final String url;

  const UrlFilterRule({
    required this.instId,
    required this.url,
  });
}

class UsbStorageDevice {
  final String name;
  final String capacity;
  final String freeSpace;

  const UsbStorageDevice({
    required this.name,
    this.capacity = '-',
    this.freeSpace = '-',
  });
}

class FtpConfig {
  final bool enabled;
  final bool allowAnon;
  final String username;
  final String userInstId;

  const FtpConfig({
    required this.enabled,
    required this.allowAnon,
    required this.username,
    this.userInstId = 'IGD.FTPUSER0',
  });
}

class SntpInfo {
  final String currentLocalTime;
  final List<String> ntpServers;

  const SntpInfo({
    this.currentLocalTime = '-',
    this.ntpServers = const [],
  });
}

class DslAdvancedConfig {
  final bool sraEnabled;
  final bool bitSwapEnabled;
  final bool ginpDsEnabled;
  final bool ginpUsEnabled;
  final bool vectorEnabled;
  final bool sosEnabled;

  const DslAdvancedConfig({
    this.sraEnabled = true,
    this.bitSwapEnabled = true,
    this.ginpDsEnabled = true,
    this.ginpUsEnabled = true,
    this.vectorEnabled = true,
    this.sosEnabled = false,
  });
}

class RoamSensitivityConfig {
  final int rssi24g;
  final int rssi5g;

  const RoamSensitivityConfig({
    this.rssi24g = -60,
    this.rssi5g = -70,
  });
}

class DdnsConfig {
  final String instId;
  final bool enabled;
  final String service;
  final String username;
  final String domainName;
  final String status;

  const DdnsConfig({
    this.instId = 'IGD.DDNSC1',
    this.enabled = false,
    this.service = '',
    this.username = '',
    this.domainName = '',
    this.status = 'Disconnected',
  });
}

class ParentalControlRule {
  final String instId;
  final String name;
  final String macAddress;
  final bool enabled;

  const ParentalControlRule({
    required this.instId,
    required this.name,
    required this.macAddress,
    required this.enabled,
  });
}

class DhcpStaticBinding {
  final String instId;
  final String macAddress;
  final String ipAddress;
  final String hostName;

  const DhcpStaticBinding({
    required this.instId,
    required this.macAddress,
    required this.ipAddress,
    required this.hostName,
  });
}

class PortForwardRule {
  final String instId;
  final String name;
  final String protocol;
  final String wanStartPort;
  final String wanEndPort;
  final String lanIp;
  final String lanPort;
  final bool enabled;

  const PortForwardRule({
    required this.instId,
    required this.name,
    required this.protocol,
    required this.wanStartPort,
    required this.wanEndPort,
    required this.lanIp,
    required this.lanPort,
    required this.enabled,
  });
}

class DhcpConfig {
  final String routerIp;
  final String subnetMask;
  final bool serverEnabled;
  final String minAddress;
  final String maxAddress;
  final int leaseTimeSeconds;
  final String dnsServer1;
  final String dnsServer2;

  const DhcpConfig({
    required this.routerIp,
    required this.subnetMask,
    required this.serverEnabled,
    required this.minAddress,
    required this.maxAddress,
    required this.leaseTimeSeconds,
    required this.dnsServer1,
    this.dnsServer2 = '0.0.0.0',
  });
}

class SecurityStatus {
  final String firewallLevel;
  final bool dosEnabled;
  final int dosThreshold;
  final bool dmzEnabled;
  final String dmzClient;
  final String dmzInstId;
  final bool macFilterEnabled;
  final bool urlFilterEnabled;

  const SecurityStatus({
    required this.firewallLevel,
    required this.dosEnabled,
    required this.dosThreshold,
    required this.dmzEnabled,
    required this.dmzClient,
    this.dmzInstId = 'IGD.FWDMZ.FWDMZ1',
    required this.macFilterEnabled,
    required this.urlFilterEnabled,
  });
}

class RouterSnapshot {
  final DeviceInfo deviceInfo;
  final DslLineStatus dslStatus;
  final List<WlanRadioConfig> radios;
  final List<WlanSsidConfig> ssids;
  final bool bandSteeringEnabled;
  final List<ConnectedDevice> connectedDevices;
  final List<LanPortStatus> lanPorts;
  final List<ArpEntry> arpEntries;
  final Map<String, String> aclPolicies;
  final List<WlanAclRule> aclRules;
  final List<UrlFilterRule> urlFilterRules;
  final List<DhcpStaticBinding> staticBindings;
  final List<PortForwardRule> portForwardRules;
  final DhcpConfig dhcpConfig;
  final SecurityStatus securityStatus;
  final FtpConfig ftpConfig;
  final List<UsbStorageDevice> usbDevices;
  final String lan4PortMode;
  final SntpInfo sntpInfo;
  final DslAdvancedConfig dslAdvanced;
  final RoamSensitivityConfig roamSensitivity;
  final DdnsConfig ddnsConfig;
  final List<ParentalControlRule> parentalRules;
  final String wanGateway;
  final String publicIp;
  final DateTime fetchedAt;

  const RouterSnapshot({
    required this.deviceInfo,
    required this.dslStatus,
    required this.radios,
    required this.ssids,
    required this.bandSteeringEnabled,
    required this.connectedDevices,
    this.lanPorts = const [],
    this.arpEntries = const [],
    this.aclPolicies = const {},
    this.aclRules = const [],
    this.urlFilterRules = const [],
    this.staticBindings = const [],
    this.portForwardRules = const [],
    required this.dhcpConfig,
    required this.securityStatus,
    this.ftpConfig = const FtpConfig(enabled: false, allowAnon: false, username: 'admin'),
    this.usbDevices = const [],
    this.lan4PortMode = 'Wan',
    this.sntpInfo = const SntpInfo(),
    this.dslAdvanced = const DslAdvancedConfig(),
    this.roamSensitivity = const RoamSensitivityConfig(),
    this.ddnsConfig = const DdnsConfig(),
    this.parentalRules = const [],
    required this.wanGateway,
    this.publicIp = '-',
    required this.fetchedAt,
  });

  /// Total bytes sent by router to clients (= Download from internet).
  int get sessionDownloadBytes {
    var total = 0;
    for (final s in ssids) {
      total += s.bytesSent;
    }
    for (final p in lanPorts) {
      total += p.bytesSent;
    }
    return total;
  }

  /// Total bytes received by router from clients (= Upload to internet).
  int get sessionUploadBytes {
    var total = 0;
    for (final s in ssids) {
      total += s.bytesReceived;
    }
    for (final p in lanPorts) {
      total += p.bytesReceived;
    }
    return total;
  }
}
