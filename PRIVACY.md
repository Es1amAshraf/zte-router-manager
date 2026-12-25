# Privacy Policy — NetOps H188A

**Effective Date:** December 25, 2026

## 1. Local-First, Zero-Telemetry Architecture
**NetOps H188A** is an open-source, local network management application for **ZTE ZXHN H188A** routers. We do **not** collect, store, sell, or transmit your personal data to any external analytics, advertising, or tracking servers.

## 2. Data Stored on Your Device
All preferences and telemetry stay strictly on your Android device:
- **Router IP & Username:** Saved locally in `SharedPreferences` for convenience.
- **Router Password (Optional):** Only saved if you enable **Biometric Fingerprint Login**, in which case it is encrypted inside **Android Keystore** via `flutter_secure_storage` and never stored in plaintext.
- **Usage Ledger, Device Nicknames, Known MACs & Line History:** Stored locally on your device so you can track monthly usage and detect unfamiliar devices on your LAN.

## 3. Network Communication
- All router management requests go directly from your phone to your local router (default `https://192.168.1.1`).
- During diagnostics, the app performs local connectivity checks (`192.168.1.1`, `1.1.1.1`, `8.8.8.8`, `google.com`, and `api.ipify.org` only as a fallback if the router does not report your WAN IP).

## 4. Permissions
- `INTERNET`: Required to communicate with your router on the local network and run connectivity diagnostics.
- `USE_BIOMETRIC`: Optional, used only when you enable fingerprint sign-in.

## 5. Contact
For privacy questions or concerns, please open an issue on [GitHub](https://github.com/Es1amAshraf/zte-router-manager/issues) or email `eslamashraf.it@gmail.com`.
