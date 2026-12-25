# Security Policy

## Security Model

**NetOps H188A** is a local-only client that communicates exclusively with your router on your local network (default `https://192.168.1.1`).

- **No telemetry or external tracking:** The app does not send your router credentials, connected device lists, or usage statistics to any third-party server.
- **Encrypted local credential storage:** When Biometric Fingerprint Login is enabled, your router password is encrypted using **Android Keystore** via `flutter_secure_storage`.
- **Self-signed router certificates:** The HTTP client accepts self-signed HTTPS certificates **strictly** for the configured local router host (`certHost == host`), never globally.

## Reporting a Vulnerability

If you discover a security issue in the app, please **do not** open a public issue with exploit details. Instead, report it privately via GitHub Security Advisories or email the maintainer (`eslamashraf.it@gmail.com`) with steps to reproduce.
