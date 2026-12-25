# Changelog

All notable changes to **NetOps H188A** are documented in this file.

## [1.4.3] - 2026-12-25

### Improved
- **Instant UI Sync on MAC Block**: Automatically hides any device present in `Blocked Devices` (`aclRules`) from `Connected Devices` and the Wi-Fi Radar immediately upon blocking.

## [1.4.2] - 2026-12-25

### Fixed
- **Wi-Fi MAC Block Policy & Rule Name**: Updated `setWlanAclPolicy` to send indexed `_InstNum`, `_InstID_i`, and `ACLPolicy_i` fields expected by ZTE's `wlan_macfilteraclpolicy_lua.lua`, and enforced the router's 1–10 character limit on `OBJ_ACLCFG_ID.Name`.

## [1.4.1] - 2026-12-25

### Fixed
- **Wi-Fi MAC Block (`OBJ_ACLCFG_ID`)**: Fixed SSID matching when device `interfaceAlias` includes RSSI suffixes (e.g. `SSID6:62`), sanitized ACL rule names (`[a-zA-Z0-9_-]`), uppercased MAC addresses, and added SnackBar feedback on block/error.

## [1.4.0] - 2026-12-25

### Added
- **Background Stranger Device Monitoring & Instant Alerts**: Periodic Android background worker (`workmanager` every 15 minutes) checks connected devices using saved Keystore credentials and fires local notifications (`flutter_local_notifications`) when a new/unknown MAC address joins the network.
- **Interactive Wi-Fi Radar (Pinch-to-Zoom, Online/Offline Colors & Tap Device Cards)**: Zoom up to `4x` and pan inside `WifiRadarWidget` (double-tap or tap the reset icon to reset zoom), distinguish **Online** devices (cyan/teal/amber) vs **Offline** devices (muted slate) on both the radar and Connected Devices list, and tap any device dot on the radar to open its interactive bottom-sheet card with IP/MAC/Lease details and instant Rename, Trust, Static IP, and MAC Block actions.

## [1.3.5] - 2026-12-25

### Added
- **NetOps H188A** branding, custom cyber launcher icon, and Mr. Robot-inspired Obsidian & Neon dark theme (with automatic System Light/Dark support).
- **Live Wi-Fi & Device Radar** (`WifiRadarWidget`) with 360° sweep animation and real-time stranger device highlighting.
- **Arc Speedometer Gauges** (`ArcGaugeCard`) for Download & Upload sync speeds vs. max line capacity.
- **One-Tap Public IP Renewal** (`PPPALWAYSONDISCONNECT` / `PPPALWAYSONCONNECT`) without rebooting the router.
- **VDSL2 Line Health & Root-Cause Diagnostics**, interactive **Ping & Traceroute** tools, **Line Quality History**, and **ARP Table**.
- **Monthly Data Usage Tracker** reading `OBJ_WLANCONFIGDRV_ID` + `LAN1–LAN3` hardware counters with reboot-resilient cumulative tracking.
- **Full Wi-Fi & Device Controls**: SSID/password editing, channel/TX power, Band Steering & Roaming RSSI sensitivity (`2.4G / 5G`), Wi-Fi QR Code sharing, MAC Block/Unblock (`OBJ_ACLCFG_ID` / `Ban`), custom device nicknames, and Static DHCP IP pinning.
- **Advanced Router Controls**: Port 4 `LAN4 / WAN` mode switcher, VDSL2 line config (`SRA`, `BitSwap`, `G.INP`, `Vectoring`, `SOS`), Firewall (`Low/Middle/High`), DMZ, Port Forwarding, URL Filter, Parental Controls, DDNS, DHCP/DNS editor, USB/FTP Server, and SNTP Clock/NTP telemetry.
- **Biometric Fingerprint Login** backed by **Android Keystore** (`local_auth` + `flutter_secure_storage`).
- **Bilingual EN/AR UI** (English default, Arabic RTL supported).
