import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/router_provider.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _hostCtrl = TextEditingController(text: '192.168.1.1');
  final _userCtrl = TextEditingController(text: 'user');
  final _passCtrl = TextEditingController();
  bool _obscure = true;
  bool _enableBiometric = true;
  bool _autoPrompted = false;

  @override
  void initState() {
    super.initState();
    _loadDefaults();
  }

  Future<void> _loadDefaults() async {
    final provider = context.read<RouterProvider>();
    final saved = await provider.loadSavedCredentials();
    if (!mounted) return;
    _hostCtrl.text = saved['host'] ?? '192.168.1.1';
    _userCtrl.text = saved['username'] ?? 'user';
    if (provider.biometricEnabled && !_autoPrompted) {
      _autoPrompted = true;
      await provider.loginWithBiometrics();
    }
  }

  @override
  void dispose() {
    _hostCtrl.dispose();
    _userCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<RouterProvider>();
    final tr = provider.tr;

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        actions: [
          TextButton.icon(
            onPressed: () => provider.toggleLanguage(),
            icon: const Icon(Icons.translate, size: 18),
            label: Text(provider.isArabic ? 'English' : 'العربية'),
          ),
          PopupMenuButton<ThemeMode>(
            tooltip: tr('Theme', 'المظهر'),
            icon: const Icon(Icons.brightness_6_outlined),
            onSelected: (m) => provider.setThemeMode(m),
            itemBuilder: (_) => [
              PopupMenuItem(
                value: ThemeMode.system,
                child: Text(tr('System Theme', 'حسب ثيم الموبايل')),
              ),
              PopupMenuItem(
                value: ThemeMode.light,
                child: Text(tr('Light', 'فاتح')),
              ),
              PopupMenuItem(
                value: ThemeMode.dark,
                child: Text(tr('Dark', 'داكن')),
              ),
            ],
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Icon(Icons.router_rounded, size: 64, color: Colors.teal),
                  const SizedBox(height: 12),
                  Text(
                    tr('ZTE H188A Router Manager', 'إدارة راوتر ZTE H188A'),
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    tr(
                      'Full control, monthly usage & VDSL2 diagnostics',
                      'تحكم كامل، مراقبة الاستهلاك وتشخيص أعطال خط الـ VDSL2',
                    ),
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: Colors.grey[600],
                        ),
                  ),
                  const SizedBox(height: 28),
                  TextField(
                    controller: _hostCtrl,
                    decoration: InputDecoration(
                      labelText: tr('Router IP Address', 'عنوان الراوتر (IP)'),
                      prefixIcon: const Icon(Icons.lan_outlined),
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: _userCtrl,
                    decoration: InputDecoration(
                      labelText: tr('Username', 'اسم المستخدم'),
                      prefixIcon: const Icon(Icons.person_outline),
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: _passCtrl,
                    obscureText: _obscure,
                    decoration: InputDecoration(
                      labelText: tr('Password', 'كلمة المرور'),
                      prefixIcon: const Icon(Icons.lock_outline),
                      border: const OutlineInputBorder(),
                      suffixIcon: IconButton(
                        icon: Icon(_obscure ? Icons.visibility : Icons.visibility_off),
                        onPressed: () => setState(() => _obscure = !_obscure),
                      ),
                    ),
                  ),
                  if (provider.biometricAvailable) ...[
                    const SizedBox(height: 8),
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      value: _enableBiometric,
                      onChanged: (v) => setState(() => _enableBiometric = v ?? false),
                      title: Text(tr('Save password in Keystore & use Fingerprint', 'حفظ كلمة المرور بأمان والدخول بالبصمة')),
                    ),
                  ],
                  if (provider.errorMessage != null) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.red.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        provider.errorMessage!,
                        style: const TextStyle(color: Colors.red),
                      ),
                    ),
                  ],
                  const SizedBox(height: 20),
                  if (provider.biometricEnabled) ...[
                    FilledButton.tonalIcon(
                      onPressed: provider.isLoading ? null : () => provider.loginWithBiometrics(),
                      icon: const Icon(Icons.fingerprint, size: 24),
                      label: Text(tr('Sign In with Fingerprint', 'الدخول بالبصمة')),
                    ),
                    const SizedBox(height: 10),
                  ],
                  FilledButton.icon(
                    onPressed: provider.isLoading
                        ? null
                        : () => provider.login(
                              host: _hostCtrl.text,
                              username: _userCtrl.text,
                              password: _passCtrl.text,
                              enableBiometric: _enableBiometric,
                            ),
                    icon: provider.isLoading
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.login),
                    label: Text(tr('Sign In to Router', 'تسجيل الدخول للراوتر')),
                  ),
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    onPressed: provider.isLoading ? null : () => provider.enterDemoMode(),
                    icon: const Icon(Icons.preview_outlined),
                    label: Text(tr('Demo Mode (Preview)', 'معاينة تجريبية (Demo Mode)')),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
