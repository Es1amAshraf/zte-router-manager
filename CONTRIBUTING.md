# Contributing to NetOps H188A

Thank you for your interest in contributing to **NetOps H188A**! Contributions from Egyptian and global ZTE H188A users—especially testing across different ISP firmware variants (**WE, Orange, Vodafone, Etisalat**)—are warmly welcome.

## How to Contribute

1. **Fork** the repository and create a new branch from `main` (`git checkout -b feat/my-feature` or `fix/my-fix`).
2. **Make your changes** following existing Dart/Flutter conventions and `analysis_options.yaml`.
3. **Ensure no sensitive data** (router passwords, real serial numbers, real MAC addresses, PPPoE usernames, or public IPs) is included anywhere in code, tests, or screenshots.
4. **Run checks** before opening a Pull Request:
   ```bash
   flutter pub get
   flutter analyze --no-fatal-infos
   flutter test
   ```
5. **Open a Pull Request** describing what you changed and which router firmware version you tested on.

## Reporting ISP Firmware Differences

ZTE H188A firmware varies slightly between ISPs (`_EGO`, Orange, Vodafone, Etisalat). If an endpoint or XML tag behaves differently on your firmware, please open a **Bug Report** with your `SoftwareVer` (redacting your serial number and credentials).
