<div align="center">
  <img src="assets/icon/app_icon.png" alt="NetOps H188A Logo" width="110" />
  <h1>NetOps H188A</h1>
  <p><strong>Cyber-grade Flutter Manager & VDSL2 Diagnostics for ZTE ZXHN H188A Routers (Egypt ISPs)</strong></p>

  <p>
    <img src="https://img.shields.io/badge/Platform-Android%20(Flutter)-00E5A3?style=for-the-badge&logo=flutter&logoColor=white" />
    <img src="https://img.shields.io/badge/Router-ZTE%20ZXHN%20H188A-0F766E?style=for-the-badge" />
    <img src="https://img.shields.io/badge/ISPs-WE%20%7C%20Orange%20%7C%20Vodafone%20%7C%20Etisalat-orange?style=for-the-badge" />
    <img src="https://img.shields.io/badge/License-MIT-blue?style=for-the-badge" />
  </p>
</div>

---

## 🇪🇬 Built for Egyptian Home Internet Users

If you use a **ZTE ZXHN H188A** router in Egypt—whether from **WE (Telecom Egypt)**, **Orange**, **Vodafone**, or **Etisalat**—you know how tedious the stock web UI is on mobile. **NetOps H188A** gives you a fast, cyber-styled mobile command center using your standard `user` account—no root, no firmware flashing, and no browser SSL warnings.

> **بالعربي:** التطبيق مصمم خصيصاً لمستخدمي راوتر **ZTE H188A** في مصر (شركات **WE / Orange / Vodafone / Etisalat**) لتسهيل إدارة الراوتر بالكامل من الموبايل بدون تعقيدات صفحة المتصفح، مع تشخيص ذكي لأعطال الخط الأرضي وحساب الاستهلاك الشهري.

---

## 📱 Screenshots

<div align="center">
  <table>
    <tr>
      <td align="center"><strong>Home &amp; Telemetry</strong></td>
      <td align="center"><strong>Live Wi-Fi Radar</strong></td>
      <td align="center"><strong>Diagnostics &amp; Ping/Trace</strong></td>
    </tr>
    <tr>
      <td><img src="assets/screenshots/home.jpg" width="240" alt="Home Dashboard" /></td>
      <td><img src="assets/screenshots/radar.jpg" width="240" alt="Live Wi-Fi Radar" /></td>
      <td><img src="assets/screenshots/diagnostics.jpg" width="240" alt="Diagnostics & Ping" /></td>
    </tr>
  </table>
</div>

---

## ✨ Key Features

### ⚡ One-Tap Actions & Telemetry
- **Instant Public IP Renewal (`Renew IP`)**: Executes `PPPALWAYSONDISCONNECT` / `PPPALWAYSONCONNECT` directly on the VDSL WAN PPPoE interface—getting a fresh Public IP in seconds **without rebooting the router**.
- **One-Tap Router Reboot** & **Port 4 Mode Switcher (`LAN4 <-> Ethernet WAN`)**.
- **Arc Speedometer Gauges**: Live Download & Upload sync speeds plotted against your line's maximum attainable rate.
- **Router Clock & NTP Telemetry**: Reads `CurrentLocalTime` and configured NTP servers.

### 📡 Live Wi-Fi & Device Radar
- **Animated 360° Cyber Radar**: Plots connected 5 GHz and 2.4 GHz devices and highlights **New / Stranger Devices** in real time.
- **Full Wi-Fi Control**: Edit SSID names, passwords, visibility (hide/unhide), radio channels, TX power, **Band Steering**, and **Roaming RSSI sensitivity (`2.4G / 5G`)**.
- **Wi-Fi QR Code Sharing**: Generate instant scannable QR codes for guests.
- **MAC Block & Unblock (`WLAN ACL`)**: Block or unblock devices on any SSID, assign custom device nicknames, and pin **Static DHCP IPs**.

### 🩺 VDSL2 Line Health & Network Diagnostics
- **Automatic Root-Cause Verdict**: Analyzes `SNR Margin`, `Line Attenuation`, `CRC / FEC Errors`, `Link Retrain`, and runs live **Gateway / Internet / DNS** probes to pinpoint whether an issue is Wi-Fi, copper wiring, ISP/PPPoE, or DNS.
- **Interactive Ping & Traceroute Tools**: Run ICMP/TCP Ping and hop-by-hop Traceroute directly from the Diagnostics tab.
- **Line Quality History & ARP Table**: Tracks `SNR` and `CRC` history over time and inspects the router's ARP table.

### 📊 Monthly Data Usage Tracker
- Reads real hardware byte counters from Wi-Fi (`OBJ_WLANCONFIGDRV_ID`) and Ethernet LAN ports (`eth_lanstatus_lua.lua`), maintaining a **cumulative monthly ledger** even across router reboots so you can compare actual usage against your ISP quota.

### 🛡️ Security, NAT, USB & Preferences
- **Firewall Level (`Low / Middle / High`)**, **DoS Status**, **DMZ**, **Port Forwarding**, **URL Filter**, **Parental Controls**, **DDNS**, **DHCP & DNS Editor**, and **USB Storage / FTP Server** controls.
- **Biometric Fingerprint Login**: Stores your router password encrypted inside **Android Keystore** (`flutter_secure_storage` + `local_auth`) for instant fingerprint sign-in.
- **Bilingual UI**: **English (default)** & **Arabic (RTL)** with instant switching.
- **System-Aware Theme**: Follows your phone's Light/Dark theme automatically, featuring a custom **Mr. Robot-inspired Obsidian & Neon** dark mode.

---

## 🏗️ Architecture

```text
lib/
├── l10n/          # Bilingual EN/AR helper
├── models/        # Immutable router & diagnostics models
├── providers/     # State management, biometric auth & local ledger
├── screens/       # Login & 4-tab Dashboard (Home, Diagnostics, Wi-Fi, Network)
├── services/      # ZteRouterClient (SHA-256 auth, Check header, _sessionTmpToken rotation)
│                  # NetworkDiagnosticsService (VDSL2 analyzer, Ping & Traceroute)
│                  # LocalStorageService (Monthly usage, aliases, stranger detection, history)
└── widgets/       # Animated WifiRadarWidget & ArcGaugeCard CustomPainters
```

---

## 📥 Download & Build

### Option 1: Download Prebuilt APK
Grab the latest `app-release.apk` directly from the **[Releases](../../releases)** page.

### Option 2: Build from Source
```bash
git clone https://github.com/Es1amAshraf/zte-router-manager.git
cd zte-router-manager
flutter create --platforms=android .
flutter pub get
flutter test
flutter run
```

---

## ⚠️ Disclaimer
This project is an independent, unofficial client built for personal router administration on local networks (`192.168.1.1`). It operates strictly within the permissions of the standard `user` web interface and does not bypass ISP restrictions.
