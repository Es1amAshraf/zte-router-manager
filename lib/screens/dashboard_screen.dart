import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../models/router_models.dart';
import '../providers/router_provider.dart';
import '../services/network_diagnostics_service.dart';
import '../widgets/speed_gauge_widget.dart';
import '../widgets/wifi_radar_widget.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  int _tabIndex = 0;

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<RouterProvider>();
    final snap = provider.snapshot;
    final tr = provider.tr;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          provider.isDemoMode
              ? '${snap?.deviceInfo.modelName ?? 'H188A'} (${tr('Demo', 'تجريبي')})'
              : '${tr('Router', 'راوتر')} ${snap?.deviceInfo.modelName ?? 'H188A'}',
        ),
        actions: [
          IconButton(
            tooltip: tr('Switch Language', 'تغيير اللغة'),
            icon: const Icon(Icons.translate),
            onPressed: () => provider.toggleLanguage(),
          ),
          if (provider.isLoading)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 12),
              child: Center(
                child: SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            )
          else
            IconButton(
              tooltip: tr('Refresh', 'تحديث البيانات'),
              icon: const Icon(Icons.refresh),
              onPressed: () => provider.refreshAll(),
            ),
          IconButton(
            tooltip: tr('Logout', 'تسجيل الخروج'),
            icon: const Icon(Icons.logout),
            onPressed: () => provider.logout(),
          ),
        ],
      ),
      body: snap == null
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                if (provider.errorMessage != null)
                  MaterialBanner(
                    backgroundColor: Colors.red.withValues(alpha: 0.12),
                    content: Text(provider.errorMessage!, style: const TextStyle(color: Colors.red)),
                    actions: [
                      TextButton(
                        onPressed: () => provider.refreshAll(),
                        child: Text(tr('Retry', 'تحديث')),
                      ),
                    ],
                  ),
                Expanded(
                  child: IndexedStack(
                    index: _tabIndex,
                    children: [
                      _OverviewTab(snap: snap),
                      _DiagnosticsTab(snap: snap, report: provider.diagnosticReport),
                      _WifiAndDevicesTab(snap: snap),
                      _SecurityAndSystemTab(snap: snap),
                    ],
                  ),
                ),
              ],
            ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tabIndex,
        onDestinationSelected: (idx) => setState(() => _tabIndex = idx),
        destinations: [
          NavigationDestination(icon: const Icon(Icons.dashboard_outlined), label: tr('Home', 'الرئيسية')),
          NavigationDestination(icon: const Icon(Icons.health_and_safety_outlined), label: tr('Diagnostics', 'الأعطال')),
          NavigationDestination(icon: const Icon(Icons.wifi_outlined), label: tr('Wi-Fi', 'الواي فاي')),
          NavigationDestination(icon: const Icon(Icons.security_outlined), label: tr('Network', 'الشبكة')),
        ],
      ),
    );
  }
}

Future<void> _confirmReboot(BuildContext context) async {
  final provider = context.read<RouterProvider>();
  final tr = provider.tr;
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(tr('Reboot Router', 'إعادة تشغيل الراوتر')),
      content: Text(tr(
        'Are you sure you want to reboot the router now? Internet will disconnect for a few minutes.',
        'هل أنت متأكد من رغبتك في إعادة تشغيل الراوتر الآن؟ سينقطع الإنترنت لدقائق.',
      )),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Cancel', 'إلغاء'))),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('Reboot', 'رسترة الراوتر'))),
      ],
    ),
  );
  if (ok == true) {
    await provider.rebootRouter();
  }
}

Future<void> _handleRenewIp(BuildContext context) async {
  final provider = context.read<RouterProvider>();
  final tr = provider.tr;
  final messenger = ScaffoldMessenger.of(context);
  final ok = await provider.renewWanIp();
  if (!context.mounted) return;

  if (ok) {
    messenger.showSnackBar(
      SnackBar(content: Text(tr('PPPoE reconnected and Public IP renewed', 'تم فصل وإعادة توصيل الإنترنت وتجديد الـ IP بنجاح'))),
    );
  } else {
    final rebootInstead = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('WAN Control Restricted', 'صلاحية فصل الـ VDSL مقيدة')),
        content: Text(tr(
          'Could not access the VDSL WAN interface directly. You can reboot the router to get a new IP.',
          'تعذر الوصول لواجهة الـ VDSL مباشرة. يمكنك تغيير الـ IP عن طريق إعادة تشغيل الراوتر.',
        )),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Cancel', 'إلغاء'))),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(tr('Reboot Router', 'رسترة الراوتر')),
          ),
        ],
      ),
    );
    if (rebootInstead == true) {
      await provider.rebootRouter();
    }
  }
}

class _OverviewTab extends StatelessWidget {
  final RouterSnapshot snap;
  const _OverviewTab({required this.snap});

  String _formatUptime(int seconds, String Function(String, String) tr) {
    final d = Duration(seconds: seconds);
    return tr('${d.inHours}h ${d.inMinutes.remainder(60)}m', '${d.inHours} ساعة و ${d.inMinutes.remainder(60)} دقيقة');
  }

  Future<void> _editQuotaDialog(BuildContext context, double currentQuota) async {
    final provider = context.read<RouterProvider>();
    final tr = provider.tr;
    final ctrl = TextEditingController(text: currentQuota.toStringAsFixed(0));
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('Monthly Quota (GB)', 'تحديد حجم الباقة الشهرية (GB)')),
        content: TextField(
          controller: ctrl,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(labelText: tr('Quota in GB (e.g. 140 or 250)', 'حجم الباقة بالجيجابايت (مثلاً 140 أو 250)')),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('Cancel', 'إلغاء'))),
          FilledButton(
            onPressed: () {
              final q = double.tryParse(ctrl.text.trim()) ?? 250.0;
              Navigator.pop(ctx);
              provider.setMonthlyQuotaGb(q);
            },
            child: Text(tr('Save', 'حفظ')),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<RouterProvider>();
    final tr = provider.tr;
    final dsl = snap.dslStatus;
    final usage = provider.monthlyUsage;
    final strangers = provider.strangerDevices;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (strangers.isNotEmpty) ...[
          Card(
            color: Colors.amber.withValues(alpha: 0.16),
            child: ListTile(
              leading: const Icon(Icons.warning_amber_rounded, color: Colors.orange, size: 32),
              title: Text(tr('Alert: ${strangers.length} new device(s) detected!', 'تنبيه: تم رصد ${strangers.length} جهاز جديد على الشبكة!')),
              subtitle: Text(strangers.map((e) => '${e.hostName} (${e.ipAddress})').join(', ')),
            ),
          ),
          const SizedBox(height: 10),
        ],
        Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: Colors.orange.shade700),
                onPressed: () => _handleRenewIp(context),
                icon: const Icon(Icons.public),
                label: Text(tr('Renew IP', 'رسترة الـ IP')),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
                onPressed: () => _confirmReboot(context),
                icon: const Icon(Icons.restart_alt),
                label: Text(tr('Reboot Router', 'رسترة الراوتر')),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (usage != null) ...[
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(tr('Usage (${usage.monthKey})', 'استهلاك شهر ${usage.monthKey}'),
                          style: Theme.of(context).textTheme.titleMedium),
                      Row(
                        children: [
                          IconButton(
                            tooltip: tr('Set Quota', 'تعديل حجم الباقة'),
                            icon: const Icon(Icons.edit_outlined, size: 20),
                            onPressed: () => _editQuotaDialog(context, usage.quotaGb),
                          ),
                          IconButton(
                            tooltip: tr('Reset Month', 'تصفير عداد الشهر'),
                            icon: const Icon(Icons.restart_alt, size: 20),
                            onPressed: () => provider.resetMonthUsage(),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  LinearProgressIndicator(
                    value: usage.quotaProgress,
                    minHeight: 10,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    tr(
                      'Total: ${usage.totalGb.toStringAsFixed(2)} GB of ${usage.quotaGb.toStringAsFixed(0)} GB',
                      'الإجمالي: ${usage.totalGb.toStringAsFixed(2)} GB من ${usage.quotaGb.toStringAsFixed(0)} GB',
                    ),
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  Text(
                    tr(
                      'Down: ${usage.downloadGb.toStringAsFixed(2)} GB • Up: ${usage.uploadGb.toStringAsFixed(2)} GB\n'
                      'Current router session: ${((snap.sessionDownloadBytes + snap.sessionUploadBytes) / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB',
                      'تحميل: ${usage.downloadGb.toStringAsFixed(2)} GB • رفع: ${usage.uploadGb.toStringAsFixed(2)} GB\n'
                      'الجلسة الحالية للراوتر: ${((snap.sessionDownloadBytes + snap.sessionUploadBytes) / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB',
                    ),
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Colors.grey[600]),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
        ],
        Card(
          child: ListTile(
            leading: Icon(
              dsl.isUp ? Icons.check_circle : Icons.error,
              color: dsl.isUp ? Colors.green : Colors.red,
              size: 36,
            ),
            title: Text(tr(
              'Line: ${dsl.isUp ? "Connected (Up)" : dsl.status} • Public IP: ${snap.publicIp}',
              'حالة الخط: ${dsl.isUp ? "متصل (Up)" : dsl.status} • Public IP: ${snap.publicIp}',
            )),
            subtitle: Text(
              '${dsl.moduleType} (${dsl.currentProfile}) • ${tr('Uptime', 'مدة الاتصال')}: ${_formatUptime(dsl.showtimeSeconds, tr)}',
            ),
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: ArcGaugeCard(
                title: tr('Download', 'التحميل'),
                currentValue: dsl.downstreamMbps,
                maxValue: dsl.downstreamMaxMbps > 0 ? dsl.downstreamMaxMbps : 100,
                unit: 'Mbps',
                subtitle: '${tr('Max', 'الأقصى')}: ${dsl.downstreamMaxMbps.toStringAsFixed(1)} Mbps',
                color: Colors.tealAccent.shade700,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: ArcGaugeCard(
                title: tr('Upload', 'الرفع'),
                currentValue: dsl.upstreamMbps,
                maxValue: dsl.upstreamMaxMbps > 0 ? dsl.upstreamMaxMbps : 20,
                unit: 'Mbps',
                subtitle: '${tr('Max', 'الأقصى')}: ${dsl.upstreamMaxMbps.toStringAsFixed(1)} Mbps',
                color: Colors.cyan.shade600,
              ),
            ),
          ],
        ),
        if (snap.lanPorts.isNotEmpty) ...[
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(tr('Ethernet LAN Ports', 'منافذ الكابلات (Ethernet LAN)'), style: Theme.of(context).textTheme.titleSmall),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: snap.lanPorts
                        .map(
                          (p) => Chip(
                            avatar: Icon(
                              Icons.settings_ethernet,
                              size: 16,
                              color: p.isUp ? Colors.green : Colors.grey,
                            ),
                            label: Text('${p.alias}: ${p.isUp ? "${p.speed}M" : tr("Unplugged", "غير متصل")}'),
                          ),
                        )
                        .toList(),
                  ),
                ],
              ),
            ),
          ),
        ],
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(tr('Device & Network Info', 'معلومات الجهاز والشبكة'), style: Theme.of(context).textTheme.titleMedium),
                const Divider(),
                _kv(tr('Model', 'الموديل'), snap.deviceInfo.modelName),
                _kv(tr('Software Ver', 'إصدار السوفتوير'), snap.deviceInfo.softwareVer),
                _kv(tr('Hardware Ver', 'إصدار الهاردوير'), snap.deviceInfo.hardwareVer),
                _kv(tr('Serial Number', 'الرقم التسلسلي'), snap.deviceInfo.serialNumber),
                _kv(tr('WAN Gateway', 'البوابة الخارجية'), snap.wanGateway),
                _kv(tr('Router Clock', 'ساعة الراوتر'), snap.sntpInfo.currentLocalTime),
                if (snap.sntpInfo.ntpServers.isNotEmpty)
                  _kv(tr('NTP Servers', 'خوادم الوقت'), snap.sntpInfo.ntpServers.join(', ')),
                _kv(tr('Connected Devices', 'الأجهزة المتصلة'), '${snap.connectedDevices.length}'),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _kv(String k, String v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(k, style: const TextStyle(color: Colors.grey)),
            Text(v, style: const TextStyle(fontWeight: FontWeight.w600)),
          ],
        ),
      );
}

class _DiagnosticsTab extends StatefulWidget {
  final RouterSnapshot snap;
  final NetworkDiagnosticReport? report;
  const _DiagnosticsTab({required this.snap, required this.report});

  @override
  State<_DiagnosticsTab> createState() => _DiagnosticsTabState();
}

class _DiagnosticsTabState extends State<_DiagnosticsTab> {
  final _targetCtrl = TextEditingController(text: '1.1.1.1');
  final _diagService = NetworkDiagnosticsService();
  String _toolOutput = '';
  bool _runningTool = false;

  @override
  void dispose() {
    _targetCtrl.dispose();
    super.dispose();
  }

  Future<void> _runPing() async {
    setState(() {
      _runningTool = true;
      _toolOutput = 'Running Ping...';
    });
    final res = await _diagService.runPingTool(_targetCtrl.text);
    if (!mounted) return;
    setState(() {
      _toolOutput = res;
      _runningTool = false;
    });
  }

  Future<void> _runTrace() async {
    setState(() {
      _runningTool = true;
      _toolOutput = '';
    });
    await for (final line in _diagService.runTracerouteTool(_targetCtrl.text)) {
      if (!mounted) return;
      setState(() {
        _toolOutput = _toolOutput.isEmpty ? line : '$_toolOutput\n$line';
      });
    }
    if (!mounted) return;
    setState(() => _runningTool = false);
  }

  Color _colorFor(HealthSeverity s) => switch (s) {
        HealthSeverity.healthy => Colors.green,
        HealthSeverity.warning => Colors.orange,
        HealthSeverity.critical => Colors.red,
      };

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<RouterProvider>();
    final tr = provider.tr;
    final snap = widget.snap;
    final report = widget.report;
    if (report == null) {
      return Center(
        child: FilledButton.icon(
          onPressed: () => provider.runDiagnosticsOnly(),
          icon: const Icon(Icons.play_arrow),
          label: Text(tr('Run Diagnostics', 'بدء فحص الأعطال')),
        ),
      );
    }

    final r = report;
    final color = _colorFor(r.overallSeverity);
    final history = provider.lineHistory;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          color: color.withValues(alpha: 0.1),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  r.rootCauseHeadline,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: color,
                      ),
                ),
                const SizedBox(height: 6),
                Text(r.rootCauseDetails),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: () => provider.runDiagnosticsOnly(),
                  icon: const Icon(Icons.radar),
                  label: Text(tr('Re-scan Network', 'إعادة فحص الشبكة الآن')),
                ),
              ],
            ),
          ),
        ),
        if (r.connectivity != null) ...[
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(tr('Live Mobile Connectivity Probe', 'فحص الاتصال الحي من الموبايل'), style: Theme.of(context).textTheme.titleMedium),
                  const Divider(),
                  _probeRow(tr('Local Gateway (Router)', 'البوابة المحلية (Router)'), r.connectivity!.gatewayReachable, r.connectivity!.gatewayLatencyMs, tr),
                  _probeRow(tr('External Internet (1.1.1.1)', 'الإنترنت الخارجي (1.1.1.1)'), r.connectivity!.internetReachable, r.connectivity!.internetLatencyMs, tr),
                  _probeRow(tr('DNS Resolution', 'خادم الأسماء (DNS)'), r.connectivity!.dnsWorking, r.connectivity!.dnsLatencyMs, tr),
                ],
              ),
            ),
          ),
        ],
        const SizedBox(height: 12),
        Text(tr('VDSL2 Line Analysis', 'تحليل خط الـ VDSL2'), style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        for (final item in r.dslChecks)
          Card(
            child: ListTile(
              leading: Icon(Icons.circle, color: _colorFor(item.severity), size: 14),
              title: Text(item.title),
              subtitle: Text('${item.value}\n${item.explanation}'),
              isThreeLine: true,
            ),
          ),
        if (history.isNotEmpty) ...[
          const SizedBox(height: 12),
          ExpansionTile(
            title: Text(tr('Line Quality History (${history.length})', 'سجل جودة الخط (${history.length} قراءة)')),
            children: history.take(15).map((h) {
              final t = '${h.timestamp.hour.toString().padLeft(2, '0')}:${h.timestamp.minute.toString().padLeft(2, '0')}';
              return ListTile(
                dense: true,
                title: Text('SNR: ${h.downSnrDb.toStringAsFixed(1)} dB • ${h.downMbps.toStringAsFixed(1)} Mbps'),
                subtitle: Text('CRC Errors: ${h.downCrcErrors} • ${tr('Time', 'الوقت')}: $t'),
              );
            }).toList(),
          ),
        ],
        if (snap.arpEntries.isNotEmpty) ...[
          const SizedBox(height: 8),
          ExpansionTile(
            title: Text(tr('ARP Table (${snap.arpEntries.length})', 'جدول ARP (${snap.arpEntries.length})')),
            children: snap.arpEntries
                .map((a) => ListTile(
                      dense: true,
                      title: Text(a.ipAddress),
                      subtitle: Text('${a.macAddress} • ${a.interfaceName}'),
                    ))
                .toList(),
          ),
        ],
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(tr('Ping & Traceroute Tools', 'أدوات Ping و Traceroute'),
                    style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 10),
                TextField(
                  controller: _targetCtrl,
                  decoration: InputDecoration(
                    labelText: tr('Host or IP (e.g. 1.1.1.1, google.com)', 'العنوان أو الـ IP'),
                    border: const OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  children: ['1.1.1.1', '8.8.8.8', 'google.com', '192.168.1.1']
                      .map((h) => ActionChip(
                            label: Text(h),
                            onPressed: () => setState(() => _targetCtrl.text = h),
                          ))
                      .toList(),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: _runningTool ? null : _runPing,
                        icon: const Icon(Icons.network_ping),
                        label: const Text('Ping'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton.tonalIcon(
                        onPressed: _runningTool ? null : _runTrace,
                        icon: const Icon(Icons.route),
                        label: const Text('Traceroute'),
                      ),
                    ),
                  ],
                ),
                if (_toolOutput.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: SelectableText(
                      _toolOutput,
                      style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _probeRow(String label, bool ok, int? ms, String Function(String, String) tr) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label),
            Text(
              ok ? '${tr('OK', 'متصل')} (${ms ?? "-"} ms)' : tr('Failed', 'فشل الاتصال'),
              style: TextStyle(color: ok ? Colors.green : Colors.red, fontWeight: FontWeight.bold),
            ),
          ],
        ),
      );
}

class _WifiAndDevicesTab extends StatelessWidget {
  final RouterSnapshot snap;
  const _WifiAndDevicesTab({required this.snap});

  Future<void> _editRadioDialog(BuildContext context, WlanRadioConfig radio) async {
    final provider = context.read<RouterProvider>();
    final tr = provider.tr;
    bool autoCh = radio.autoChannel;
    final chCtrl = TextEditingController(text: radio.channel);
    String txPower = radio.txPower;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: Text('${radio.band} ${tr('Settings', 'إعدادات')}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SwitchListTile(
                title: Text(tr('Auto Channel', 'اختيار القناة تلقائياً')),
                value: autoCh,
                onChanged: (v) => setState(() => autoCh = v),
              ),
              if (!autoCh)
                TextField(
                  controller: chCtrl,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(labelText: tr('Channel Number', 'رقم القناة (Channel)')),
                ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                initialValue: ['20%', '40%', '60%', '80%', '100%'].contains(txPower) ? txPower : '100%',
                decoration: InputDecoration(labelText: tr('TX Power', 'قوة الإشارة (TxPower)')),
                items: ['20%', '40%', '60%', '80%', '100%']
                    .map((p) => DropdownMenuItem(value: p, child: Text(p)))
                    .toList(),
                onChanged: (v) {
                  if (v != null) setState(() => txPower = v);
                },
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('Cancel', 'إلغاء'))),
            FilledButton(
              onPressed: () {
                Navigator.pop(ctx);
                provider.updateRadioConfig(
                  radioInstId: radio.instId,
                  autoChannel: autoCh,
                  channel: chCtrl.text.trim(),
                  txPower: txPower,
                );
              },
              child: Text(tr('Save', 'حفظ')),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _editSsidDialog(BuildContext context, WlanSsidConfig ssid) async {
    final provider = context.read<RouterProvider>();
    final tr = provider.tr;
    final nameCtrl = TextEditingController(text: ssid.essid);
    final passCtrl = TextEditingController();
    bool enabled = ssid.enabled;
    bool hidden = ssid.hidden;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: Text('${tr('Edit', 'تعديل')} ${ssid.alias} (${ssid.bandLabel})'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                decoration: InputDecoration(labelText: tr('Network Name (SSID)', 'اسم الشبكة (SSID)')),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: passCtrl,
                obscureText: true,
                decoration: InputDecoration(
                  labelText: tr('New Password (leave blank to keep)', 'كلمة سر جديدة (اتركه فارغاً للإبقاء على الحالية)'),
                ),
              ),
              SwitchListTile(
                title: Text(tr('Enable SSID', 'تفعيل الشبكة')),
                value: enabled,
                onChanged: (v) => setState(() => enabled = v),
              ),
              SwitchListTile(
                title: Text(tr('Hide SSID', 'إخفاء الشبكة')),
                value: hidden,
                onChanged: (v) => setState(() => hidden = v),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('Cancel', 'إلغاء'))),
            FilledButton(
              onPressed: () {
                Navigator.pop(ctx);
                provider.updateSsid(
                  instId: ssid.instId,
                  essid: nameCtrl.text.trim(),
                  enabled: enabled,
                  hidden: hidden,
                  newPassword: passCtrl.text,
                );
              },
              child: Text(tr('Apply', 'تطبيق')),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showWifiQrDialog(BuildContext context, WlanSsidConfig ssid) async {
    final tr = context.read<RouterProvider>().tr;
    final passCtrl = TextEditingController();
    String? password;

    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${tr('Share', 'مشاركة')} ${ssid.essid} QR'),
        content: TextField(
          controller: passCtrl,
          decoration: InputDecoration(labelText: tr('Enter Wi-Fi password for QR', 'أدخل كلمة سر الواي فاي لتضمينها في الـ QR')),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('Cancel', 'إلغاء'))),
          FilledButton(
            onPressed: () {
              password = passCtrl.text;
              Navigator.pop(ctx);
            },
            child: Text(tr('Generate QR', 'توليد QR')),
          ),
        ],
      ),
    );

    if (password == null || !context.mounted) return;
    final qrPayload = 'WIFI:T:WPA;S:${ssid.essid};P:$password;H:${ssid.hidden};;';

    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${tr('Scan to join', 'امسح للاتصال بـ')} ${ssid.essid}'),
        content: SizedBox(
          width: 240,
          height: 240,
          child: Center(
            child: QrImageView(
              data: qrPayload,
              version: QrVersions.auto,
              size: 220,
              backgroundColor: Colors.white,
            ),
          ),
        ),
        actions: [
          FilledButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('Close', 'إغلاق'))),
        ],
      ),
    );
  }

  Future<void> _renameDeviceDialog(BuildContext context, ConnectedDevice d, String currentName) async {
    final provider = context.read<RouterProvider>();
    final tr = provider.tr;
    final ctrl = TextEditingController(text: currentName);
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('Rename Device', 'تسمية الجهاز')),
        content: TextField(
          controller: ctrl,
          decoration: InputDecoration(labelText: tr('Custom nickname (e.g. Living Room TV)', 'اسم مخصص (مثلاً: تلفزيون الصالة)')),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('Cancel', 'إلغاء'))),
          FilledButton(
            onPressed: () {
              Navigator.pop(ctx);
              provider.setDeviceAlias(d.macAddress, ctrl.text);
            },
            child: Text(tr('Save', 'حفظ')),
          ),
        ],
      ),
    );
  }

  Future<void> _editRoamDialog(BuildContext context, RoamSensitivityConfig roam) async {
    final provider = context.read<RouterProvider>();
    final tr = provider.tr;
    int r24 = roam.rssi24g;
    int r5 = roam.rssi5g;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: Text(tr('Roaming Sensitivity (RSSI)', 'حساسية تبديل التردد (RSSI)')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('2.4 GHz Threshold: $r24 dBm'),
              Slider(
                value: r24.toDouble().clamp(-90, -30),
                min: -90,
                max: -30,
                divisions: 12,
                onChanged: (v) => setState(() => r24 = v.round()),
              ),
              Text('5 GHz Threshold: $r5 dBm'),
              Slider(
                value: r5.toDouble().clamp(-90, -30),
                min: -90,
                max: -30,
                divisions: 12,
                onChanged: (v) => setState(() => r5 = v.round()),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('Cancel', 'إلغاء'))),
            FilledButton(
              onPressed: () {
                Navigator.pop(ctx);
                provider.updateRoamSensitivity(r24, r5);
              },
              child: Text(tr('Save', 'حفظ')),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<RouterProvider>();
    final tr = provider.tr;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        WifiRadarWidget(
          devices: snap.connectedDevices,
          nameResolver: provider.displayNameForDevice,
          isStranger: provider.isStrangerDevice,
          title: tr('LIVE WIFI & DEVICE RADAR', 'رادار الشبكة والأجهزة الحي'),
          onDeviceTap: (d) => _showDeviceCardSheet(context, d),
        ),
        const SizedBox(height: 12),
        Text(tr('Wi-Fi Radios', 'بث الواي فاي (Radios)'), style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        for (final r in snap.radios)
          Card(
            child: ListTile(
              title: Text('${r.band} (${r.standard})'),
              subtitle: Text('${tr('Channel', 'القناة')}: ${r.channel} ${r.autoChannel ? tr("(Auto)", "(تلقائي)") : ""} • ${tr('Power', 'الطاقة')}: ${r.txPower}'),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    icon: const Icon(Icons.tune),
                    tooltip: tr('Channel & Power', 'تعديل القناة والطاقة'),
                    onPressed: () => _editRadioDialog(context, r),
                  ),
                  Switch(
                    value: r.enabled,
                    onChanged: (val) => provider.toggleRadio(r.instId, val),
                  ),
                ],
              ),
            ),
          ),
        Card(
          child: ListTile(
            title: Text(tr('Band Steering', 'دمج الترددات (Band Steering)')),
            subtitle: Text(
              '2.4G: ${snap.roamSensitivity.rssi24g} dBm • 5G: ${snap.roamSensitivity.rssi5g} dBm',
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  icon: const Icon(Icons.tune),
                  tooltip: tr('Roaming Sensitivity', 'حساسية التبديل'),
                  onPressed: () => _editRoamDialog(context, snap.roamSensitivity),
                ),
                Switch(
                  value: snap.bandSteeringEnabled,
                  onChanged: (val) => provider.toggleBandSteering(val),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Text(tr('SSIDs', 'الشبكات (SSIDs)'), style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        for (final s in snap.ssids)
          Card(
            child: ListTile(
              leading: Icon(Icons.wifi, color: s.enabled ? Colors.teal : Colors.grey),
              title: Text('${s.essid} (${s.bandLabel})'),
              subtitle: Text('${s.alias} • ${s.enabled ? tr("Enabled", "مفعلة") : tr("Disabled", "معطلة")} • ${s.hidden ? tr("Hidden", "مخفية") : tr("Visible", "ظاهرة")}'),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    icon: const Icon(Icons.qr_code),
                    tooltip: tr('Share QR Code', 'مشاركة QR Code'),
                    onPressed: () => _showWifiQrDialog(context, s),
                  ),
                  IconButton(
                    icon: const Icon(Icons.edit_outlined),
                    tooltip: tr('Edit SSID / Password', 'تعديل الاسم/الباسورد'),
                    onPressed: () => _editSsidDialog(context, s),
                  ),
                ],
              ),
            ),
          ),
        const SizedBox(height: 16),
        Text('${tr('Connected Devices', 'الأجهزة المتصلة')} (${snap.connectedDevices.length})', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        for (final d in snap.connectedDevices)
          Builder(builder: (context) {
            final label = provider.displayNameForDevice(d);
            final isStranger = provider.isStrangerDevice(d);
            return Card(
              child: ListTile(
                leading: Icon(
                  isStranger ? Icons.new_releases : Icons.devices,
                  color: !d.isOnline
                      ? Colors.grey
                      : (isStranger ? Colors.orange : Colors.teal),
                ),
                title: Row(
                  children: [
                    Expanded(
                      child: Text(
                        isStranger ? '$label (${tr('New!', 'جهاز جديد!')})' : label,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(
                        color: d.isOnline
                            ? Colors.teal.withValues(alpha: 0.14)
                            : Colors.grey.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        d.isOnline ? tr('Online', 'أونلاين') : tr('Offline', 'أوفلاين'),
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: d.isOnline ? Colors.teal : Colors.grey,
                        ),
                      ),
                    ),
                  ],
                ),
                subtitle: Text('${d.ipAddress} • ${d.macAddress}\n${d.interfaceAlias} • ${tr('Lease', 'الإيجار')}: ${d.leaseTime}'),
                isThreeLine: true,
                trailing: PopupMenuButton<String>(
                  onSelected: (action) {
                    if (action == 'rename') {
                      _renameDeviceDialog(context, d, label);
                    } else if (action == 'known') {
                      provider.markDeviceKnown(d.macAddress);
                    } else if (action == 'pin') {
                      provider.addStaticDhcpBinding(macAddress: d.macAddress, ipAddress: d.ipAddress);
                    } else if (action == 'block') {
                      _blockDeviceWithFeedback(context, provider, d, label);
                    }
                  },
                  itemBuilder: (_) => [
                    PopupMenuItem(value: 'rename', child: Text(tr('Rename Device', 'تسمية الجهاز'))),
                    if (isStranger)
                      PopupMenuItem(value: 'known', child: Text(tr('Mark as Known', 'اعتماد كجهاز معروف'))),
                    PopupMenuItem(value: 'pin', child: Text(tr('Pin Static IP (DHCP)', 'تثبيت IP ثابت (Static DHCP)'))),
                    PopupMenuItem(value: 'block', child: Text(tr('Block MAC from Wi-Fi', 'حظر الجهاز من الواي فاي'))),
                  ],
                ),
              ),
            );
          }),
        if (snap.aclRules.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text('${tr('Blocked Devices', 'الأجهزة المحظورة')} (${snap.aclRules.length})', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          for (final rule in snap.aclRules)
            Card(
              child: ListTile(
                leading: const Icon(Icons.block, color: Colors.red),
                title: Text(rule.name),
                subtitle: Text('${rule.macAddress} • ${rule.ssidInstId}'),
                trailing: TextButton(
                  onPressed: () => provider.unblockMacRule(rule.instId),
                  child: Text(tr('Unblock', 'فك الحظر')),
                ),
              ),
            ),
        ],
      ],
    );
  }

  void _showDeviceCardSheet(BuildContext context, ConnectedDevice d) {
    final provider = context.read<RouterProvider>();
    final tr = provider.tr;
    final label = provider.displayNameForDevice(d);
    final isStranger = provider.isStrangerDevice(d);
    final is5g = d.interfaceAlias.contains('5') || d.interfaceAlias.contains('6');

    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    backgroundColor: isStranger
                        ? Colors.amber.withValues(alpha: 0.2)
                        : Colors.teal.withValues(alpha: 0.15),
                    child: Icon(
                      isStranger ? Icons.new_releases : Icons.devices,
                      color: isStranger ? Colors.orange : Colors.teal,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          label,
                          style: Theme.of(ctx).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                        ),
                        Text(
                          '${d.isOnline ? tr('Online', 'أونلاين') : tr('Offline', 'أوفلاين')} • ${isStranger ? tr('New / Stranger Device', 'جهاز جديد / غريب') : (is5g ? '5 GHz • ${d.interfaceAlias}' : '2.4 GHz • ${d.interfaceAlias}')}',
                          style: TextStyle(
                            color: !d.isOnline
                                ? Colors.grey
                                : (isStranger ? Colors.orange : Colors.teal),
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              ListTile(
                dense: true,
                leading: const Icon(Icons.lan_outlined),
                title: Text(tr('IP Address', 'عنوان الـ IP')),
                trailing: SelectableText(d.ipAddress, style: const TextStyle(fontFamily: 'monospace')),
              ),
              ListTile(
                dense: true,
                leading: const Icon(Icons.memory_outlined),
                title: Text(tr('MAC Address', 'عنوان الماك (MAC)')),
                trailing: SelectableText(d.macAddress, style: const TextStyle(fontFamily: 'monospace')),
              ),
              ListTile(
                dense: true,
                leading: const Icon(Icons.timer_outlined),
                title: Text(tr('Lease Time', 'مدة الإيجار')),
                trailing: Text(d.leaseTime),
              ),
              const Divider(),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ActionChip(
                    avatar: const Icon(Icons.edit_outlined, size: 18),
                    label: Text(tr('Rename', 'تسمية')),
                    onPressed: () {
                      Navigator.pop(ctx);
                      _renameDeviceDialog(context, d, label);
                    },
                  ),
                  if (isStranger)
                    ActionChip(
                      avatar: const Icon(Icons.verified_user_outlined, size: 18),
                      label: Text(tr('Mark Known', 'اعتماد كمعروف')),
                      onPressed: () {
                        Navigator.pop(ctx);
                        provider.markDeviceKnown(d.macAddress);
                      },
                    ),
                  ActionChip(
                    avatar: const Icon(Icons.push_pin_outlined, size: 18),
                    label: Text(tr('Pin Static IP', 'تثبيت IP')),
                    onPressed: () {
                      Navigator.pop(ctx);
                      provider.addStaticDhcpBinding(macAddress: d.macAddress, ipAddress: d.ipAddress);
                    },
                  ),
                  ActionChip(
                    avatar: const Icon(Icons.block, size: 18, color: Colors.red),
                    label: Text(tr('Block MAC', 'حظر'), style: const TextStyle(color: Colors.red)),
                    onPressed: () {
                      Navigator.pop(ctx);
                      _blockDeviceWithFeedback(context, provider, d, label);
                    },
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _blockDeviceWithFeedback(
    BuildContext context,
    RouterProvider provider,
    ConnectedDevice d,
    String label,
  ) async {
    final tr = provider.tr;
    if (snap.ssids.isEmpty) return;
    final rawAlias = d.interfaceAlias.split(':').first.trim().toLowerCase();
    final ssid = snap.ssids.firstWhere(
      (s) =>
          s.alias.trim().toLowerCase() == rawAlias ||
          s.instId.trim().toLowerCase() == rawAlias,
      orElse: () => snap.ssids.first,
    );
    await provider.blockDeviceMac(
      ssidInstId: ssid.instId,
      macAddress: d.macAddress,
      deviceName: label,
    );
    if (!context.mounted) return;
    final err = provider.errorMessage;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          err != null && err.isNotEmpty
              ? err
              : tr(
                  'Blocked $label on ${ssid.essid}',
                  'تم حظر $label على شبكة ${ssid.essid}',
                ),
        ),
      ),
    );
  }
}

class _SecurityAndSystemTab extends StatelessWidget {
  final RouterSnapshot snap;
  const _SecurityAndSystemTab({required this.snap});

  Future<void> _editDhcpDialog(BuildContext context, DhcpConfig dhcp) async {
    final provider = context.read<RouterProvider>();
    final tr = provider.tr;
    final minCtrl = TextEditingController(text: dhcp.minAddress);
    final maxCtrl = TextEditingController(text: dhcp.maxAddress);
    final dns1Ctrl = TextEditingController(text: dhcp.dnsServer1);
    final dns2Ctrl = TextEditingController(text: dhcp.dnsServer2);

    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('Edit DHCP & DNS', 'تعديل DHCP و DNS الراوتر')),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: minCtrl, decoration: InputDecoration(labelText: tr('Min IP', 'بداية IP (Min)'))),
              TextField(controller: maxCtrl, decoration: InputDecoration(labelText: tr('Max IP', 'نهاية IP (Max)'))),
              TextField(controller: dns1Ctrl, decoration: InputDecoration(labelText: tr('DNS 1 (e.g. 1.1.1.1)', 'DNS 1 (مثلاً 1.1.1.1)'))),
              TextField(controller: dns2Ctrl, decoration: InputDecoration(labelText: tr('DNS 2 (e.g. 8.8.8.8)', 'DNS 2 (مثلاً 8.8.8.8)'))),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('Cancel', 'إلغاء'))),
          FilledButton(
            onPressed: () {
              Navigator.pop(ctx);
              provider.updateDhcpAndDns(
                minAddress: minCtrl.text.trim(),
                maxAddress: maxCtrl.text.trim(),
                leaseTimeSeconds: dhcp.leaseTimeSeconds,
                dnsServer1: dns1Ctrl.text.trim(),
                dnsServer2: dns2Ctrl.text.trim(),
              );
            },
            child: Text(tr('Save', 'حفظ')),
          ),
        ],
      ),
    );
  }

  Future<void> _editDmzDialog(BuildContext context, SecurityStatus sec) async {
    final provider = context.read<RouterProvider>();
    final tr = provider.tr;
    bool enabled = sec.dmzEnabled;
    final ipCtrl = TextEditingController(text: sec.dmzClient);

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: Text(tr('DMZ Settings', 'إعدادات DMZ')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SwitchListTile(
                title: Text(tr('Enable DMZ', 'تفعيل DMZ')),
                value: enabled,
                onChanged: (v) => setState(() => enabled = v),
              ),
              TextField(
                controller: ipCtrl,
                decoration: InputDecoration(labelText: tr('Local Client IP', 'عنوان IP الجهاز المحلي')),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('Cancel', 'إلغاء'))),
            FilledButton(
              onPressed: () {
                Navigator.pop(ctx);
                provider.setDmz(instId: sec.dmzInstId, enabled: enabled, clientIp: ipCtrl.text.trim());
              },
              child: Text(tr('Save', 'حفظ')),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _addPortForwardDialog(BuildContext context) async {
    final provider = context.read<RouterProvider>();
    final tr = provider.tr;
    final nameCtrl = TextEditingController();
    final wanPortCtrl = TextEditingController();
    final lanIpCtrl = TextEditingController(text: '192.168.1.');
    final lanPortCtrl = TextEditingController();
    String protocol = 'TCP';

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: Text(tr('Add Port Forwarding Rule', 'إضافة قاعدة Port Forwarding')),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(controller: nameCtrl, decoration: InputDecoration(labelText: tr('Rule Name', 'اسم القاعدة'))),
                DropdownButtonFormField<String>(
                  initialValue: protocol,
                  decoration: InputDecoration(labelText: tr('Protocol', 'البروتوكول')),
                  items: const [
                    DropdownMenuItem(value: 'TCP', child: Text('TCP')),
                    DropdownMenuItem(value: 'UDP', child: Text('UDP')),
                    DropdownMenuItem(value: 'TCP AND UDP', child: Text('TCP & UDP')),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => protocol = v);
                  },
                ),
                TextField(controller: wanPortCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'WAN Port')),
                TextField(controller: lanIpCtrl, decoration: const InputDecoration(labelText: 'LAN IP')),
                TextField(controller: lanPortCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'LAN Port')),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('Cancel', 'إلغاء'))),
            FilledButton(
              onPressed: () {
                Navigator.pop(ctx);
                provider.addPortForward(
                  name: nameCtrl.text.trim(),
                  protocol: protocol,
                  wanPort: wanPortCtrl.text.trim(),
                  lanIp: lanIpCtrl.text.trim(),
                  lanPort: lanPortCtrl.text.trim(),
                );
              },
              child: Text(tr('Add', 'إضافة')),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _addUrlFilterDialog(BuildContext context) async {
    final provider = context.read<RouterProvider>();
    final tr = provider.tr;
    final ctrl = TextEditingController();
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('Block URL', 'حظر موقع (URL Filter)')),
        content: TextField(
          controller: ctrl,
          decoration: InputDecoration(labelText: tr('Domain or keyword (e.g. example.com)', 'الرابط أو الكلمة (مثلاً: example.com)')),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('Cancel', 'إلغاء'))),
          FilledButton(
            onPressed: () {
              Navigator.pop(ctx);
              if (ctrl.text.trim().isNotEmpty) {
                provider.addUrlFilter(ctrl.text.trim());
              }
            },
            child: Text(tr('Block', 'حظر')),
          ),
        ],
      ),
    );
  }

  Future<void> _editFtpDialog(BuildContext context, FtpConfig ftp) async {
    final provider = context.read<RouterProvider>();
    final tr = provider.tr;
    bool enabled = ftp.enabled;
    bool anon = ftp.allowAnon;
    final userCtrl = TextEditingController(text: ftp.username);
    final passCtrl = TextEditingController();

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: Text(tr('FTP Server Settings', 'إعدادات خادم FTP')),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SwitchListTile(
                  title: Text(tr('Enable FTP Server (Port 21)', 'تفعيل خادم FTP (المنفذ 21)')),
                  value: enabled,
                  onChanged: (v) => setState(() => enabled = v),
                ),
                SwitchListTile(
                  title: Text(tr('Allow Anonymous Login', 'السماح بالدخول المجهول')),
                  value: anon,
                  onChanged: (v) => setState(() => anon = v),
                ),
                TextField(controller: userCtrl, decoration: InputDecoration(labelText: tr('FTP Username', 'اسم مستخدم FTP'))),
                TextField(
                  controller: passCtrl,
                  obscureText: true,
                  decoration: InputDecoration(labelText: tr('New Password (optional)', 'كلمة سر جديدة (اختياري)')),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('Cancel', 'إلغاء'))),
            FilledButton(
              onPressed: () {
                Navigator.pop(ctx);
                provider.updateFtpConfig(
                  enabled: enabled,
                  allowAnon: anon,
                  userInstId: ftp.userInstId,
                  username: userCtrl.text.trim(),
                  password: passCtrl.text,
                );
              },
              child: Text(tr('Save', 'حفظ')),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _editDslAdvancedDialog(BuildContext context, DslAdvancedConfig cfg) async {
    final provider = context.read<RouterProvider>();
    final tr = provider.tr;
    bool sra = cfg.sraEnabled;
    bool bitSwap = cfg.bitSwapEnabled;
    bool ginpDs = cfg.ginpDsEnabled;
    bool ginpUs = cfg.ginpUsEnabled;
    bool vector = cfg.vectorEnabled;
    bool sos = cfg.sosEnabled;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: Text(tr('VDSL2 Line Settings', 'إعدادات خط VDSL2 المتقدمة')),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SwitchListTile(title: const Text('SRA (Seamless Rate Adaptation)'), value: sra, onChanged: (v) => setState(() => sra = v)),
                SwitchListTile(title: const Text('BitSwap'), value: bitSwap, onChanged: (v) => setState(() => bitSwap = v)),
                SwitchListTile(title: const Text('G.INP Downstream'), value: ginpDs, onChanged: (v) => setState(() => ginpDs = v)),
                SwitchListTile(title: const Text('G.INP Upstream'), value: ginpUs, onChanged: (v) => setState(() => ginpUs = v)),
                SwitchListTile(title: const Text('Vectoring'), value: vector, onChanged: (v) => setState(() => vector = v)),
                SwitchListTile(title: const Text('SOS'), value: sos, onChanged: (v) => setState(() => sos = v)),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('Cancel', 'إلغاء'))),
            FilledButton(
              onPressed: () {
                Navigator.pop(ctx);
                provider.updateDslAdvancedConfig(DslAdvancedConfig(
                  sraEnabled: sra,
                  bitSwapEnabled: bitSwap,
                  ginpDsEnabled: ginpDs,
                  ginpUsEnabled: ginpUs,
                  vectorEnabled: vector,
                  sosEnabled: sos,
                ));
              },
              child: Text(tr('Apply', 'تطبيق')),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _editDdnsDialog(BuildContext context, DdnsConfig ddns) async {
    final provider = context.read<RouterProvider>();
    final tr = provider.tr;
    bool enabled = ddns.enabled;
    final srvCtrl = TextEditingController(text: ddns.service.isEmpty ? 'dyndns' : ddns.service);
    final usrCtrl = TextEditingController(text: ddns.username);
    final pwdCtrl = TextEditingController();
    final domCtrl = TextEditingController(text: ddns.domainName);

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: Text(tr('DDNS Settings', 'إعدادات DDNS')),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SwitchListTile(title: Text(tr('Enable DDNS', 'تفعيل DDNS')), value: enabled, onChanged: (v) => setState(() => enabled = v)),
                TextField(controller: srvCtrl, decoration: InputDecoration(labelText: tr('Provider (e.g. dyndns, no-ip)', 'المزود'))),
                TextField(controller: domCtrl, decoration: InputDecoration(labelText: tr('Domain Name', 'الدومين'))),
                TextField(controller: usrCtrl, decoration: InputDecoration(labelText: tr('Username', 'اسم المستخدم'))),
                TextField(controller: pwdCtrl, obscureText: true, decoration: InputDecoration(labelText: tr('Password', 'كلمة المرور'))),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('Cancel', 'إلغاء'))),
            FilledButton(
              onPressed: () {
                Navigator.pop(ctx);
                provider.updateDdnsConfig(
                  instId: ddns.instId,
                  enabled: enabled,
                  service: srvCtrl.text.trim(),
                  username: usrCtrl.text.trim(),
                  password: pwdCtrl.text,
                  domainName: domCtrl.text.trim(),
                );
              },
              child: Text(tr('Save', 'حفظ')),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _addParentalDialog(BuildContext context) async {
    final provider = context.read<RouterProvider>();
    final tr = provider.tr;
    final nameCtrl = TextEditingController();
    final macCtrl = TextEditingController();
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('Add Parental Control Rule', 'إضافة قاعدة تحكم أبوي')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: nameCtrl, decoration: InputDecoration(labelText: tr('Rule Name', 'اسم القاعدة'))),
            TextField(controller: macCtrl, decoration: InputDecoration(labelText: tr('Device MAC Address', 'عنوان MAC للجهاز'))),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('Cancel', 'إلغاء'))),
          FilledButton(
            onPressed: () {
              Navigator.pop(ctx);
              if (macCtrl.text.trim().isNotEmpty) {
                provider.addParentalRule(name: nameCtrl.text.trim(), macAddress: macCtrl.text.trim());
              }
            },
            child: Text(tr('Add', 'إضافة')),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<RouterProvider>();
    final tr = provider.tr;
    final sec = snap.securityStatus;
    final dhcp = snap.dhcpConfig;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(tr('App Preferences', 'تفضيلات التطبيق'), style: Theme.of(context).textTheme.titleMedium),
                const Divider(),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(tr('Theme', 'المظهر')),
                    DropdownButton<ThemeMode>(
                      value: provider.themeMode,
                      items: [
                        DropdownMenuItem(value: ThemeMode.system, child: Text(tr('System Default', 'حسب الموبايل'))),
                        DropdownMenuItem(value: ThemeMode.light, child: Text(tr('Light', 'فاتح'))),
                        DropdownMenuItem(value: ThemeMode.dark, child: Text(tr('Dark', 'داكن'))),
                      ],
                      onChanged: (m) {
                        if (m != null) provider.setThemeMode(m);
                      },
                    ),
                  ],
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(tr('Language', 'اللغة')),
                    TextButton.icon(
                      onPressed: () => provider.toggleLanguage(),
                      icon: const Icon(Icons.translate),
                      label: Text(provider.isArabic ? 'العربية (Switch to EN)' : 'English (التبديل للعربية)'),
                    ),
                  ],
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(tr('Background Stranger Alert (15m)', 'مراقبة الغرباء بالخلفية (كل 15 د)')),
                  subtitle: Text(
                    tr(
                      'Check connected devices periodically and notify on new devices',
                      'فحص الأجهزة المتصلة دورياً وإرسال إشعار عند دخول جهاز غريب',
                    ),
                    style: const TextStyle(fontSize: 12),
                  ),
                  value: provider.bgMonitorEnabled,
                  onChanged: (val) async {
                    final ok = await provider.toggleBackgroundMonitor(val);
                    if (!ok && context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            tr(
                              'Please sign in with "Save Password / Fingerprint" enabled first.',
                              'يرجى تسجيل الدخول مع حفظ الباسورد / البصمة أولاً لتفعيل المراقبة.',
                            ),
                          ),
                        ),
                      );
                    }
                  },
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(tr('Firewall & NAT', 'الجدار الناري والـ NAT'), style: Theme.of(context).textTheme.titleMedium),
                const Divider(),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(tr('Firewall Level', 'مستوى Firewall')),
                    DropdownButton<String>(
                      value: ['Low', 'Middle', 'High'].contains(sec.firewallLevel)
                          ? sec.firewallLevel
                          : 'High',
                      items: [
                        DropdownMenuItem(value: 'Low', child: Text(tr('Low', 'منخفض (Low)'))),
                        DropdownMenuItem(value: 'Middle', child: Text(tr('Middle', 'متوسط (Middle)'))),
                        DropdownMenuItem(value: 'High', child: Text(tr('High', 'عالي (High)'))),
                      ],
                      onChanged: (v) {
                        if (v != null) provider.setFirewallLevel(v);
                      },
                    ),
                  ],
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(tr('DoS Protection', 'الحماية من هجمات DoS')),
                  trailing: Text(sec.dosEnabled ? '${tr('On', 'مفعّلة')} (${sec.dosThreshold})' : tr('Off', 'معطّلة')),
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(tr('DMZ Status', 'حالة DMZ')),
                  subtitle: Text(sec.dmzEnabled ? '${tr('Enabled on', 'مفعّل على')} ${sec.dmzClient}' : tr('Disabled', 'معطّل')),
                  trailing: TextButton(
                    onPressed: () => _editDmzDialog(context, sec),
                    child: Text(tr('Edit', 'تعديل')),
                  ),
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('${tr('Port Forwarding', 'توجيه المنافذ')}: ${snap.portForwardRules.length}'),
                  trailing: TextButton.icon(
                    onPressed: () => _addPortForwardDialog(context),
                    icon: const Icon(Icons.add),
                    label: Text(tr('Add', 'إضافة')),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(tr('URL Filter', 'حظر المواقع (URL Filter)'), style: Theme.of(context).textTheme.titleMedium),
                    Switch(
                      value: sec.urlFilterEnabled,
                      onChanged: (v) => provider.toggleUrlFilter(v),
                    ),
                  ],
                ),
                const Divider(),
                for (final u in snap.urlFilterRules)
                  ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text(u.url),
                    trailing: IconButton(
                      icon: const Icon(Icons.delete_outline, color: Colors.red),
                      onPressed: () => provider.deleteUrlFilter(u.instId),
                    ),
                  ),
                TextButton.icon(
                  onPressed: () => _addUrlFilterDialog(context),
                  icon: const Icon(Icons.add),
                  label: Text(tr('Add Blocked URL', 'إضافة موقع للحظر')),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(tr('DHCP & DNS Settings', 'إعدادات DHCP و DNS'), style: Theme.of(context).textTheme.titleMedium),
                    TextButton(
                      onPressed: () => _editDhcpDialog(context, dhcp),
                      child: Text(tr('Edit', 'تعديل')),
                    ),
                  ],
                ),
                const Divider(),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(tr('IP Pool', 'نطاق الـ IP')),
                  trailing: Text('${dhcp.minAddress} - ${dhcp.maxAddress}'),
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(tr('Primary / Secondary DNS', 'DNS الأساسي / الثانوي')),
                  trailing: Text('${dhcp.dnsServer1} / ${dhcp.dnsServer2}'),
                ),
                if (snap.staticBindings.isNotEmpty)
                  Text('${tr('Static IP Bindings', 'عناوين IP الثابتة')}: ${snap.staticBindings.length}',
                      style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(tr('USB & FTP Server', 'منفذ USB وخادم FTP'), style: Theme.of(context).textTheme.titleMedium),
                    TextButton(
                      onPressed: () => _editFtpDialog(context, snap.ftpConfig),
                      child: Text(tr('Edit', 'تعديل')),
                    ),
                  ],
                ),
                const Divider(),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(tr('FTP Server Status', 'حالة خادم FTP')),
                  subtitle: Text('${tr('User', 'المستخدم')}: ${snap.ftpConfig.username} • ${tr('Anon', 'مجهول')}: ${snap.ftpConfig.allowAnon ? tr("Yes", "نعم") : tr("No", "لا")}'),
                  trailing: Text(snap.ftpConfig.enabled ? tr('Enabled (Port 21)', 'مفعّل (Port 21)') : tr('Disabled', 'معطّل')),
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(tr('USB Storage Devices', 'أجهزة USB المتصلة')),
                  trailing: Text(snap.usbDevices.isEmpty
                      ? tr('None', 'لا يوجد')
                      : snap.usbDevices.map((e) => e.name).join(', ')),
                ),
                const Divider(),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(tr('Port 4 Mode: Ethernet WAN', 'وضع المنفذ الرابع (LAN4 / WAN)')),
                  subtitle: Text(
                    snap.lan4PortMode == 'Wan'
                        ? tr('Currently WAN (On) • Switch Off for 4th LAN port (reboots router)',
                            'يعمل كـ WAN حالياً • أغلقه ليصبح LAN4 (يعيد تشغيل الراوتر)')
                        : tr('Currently LAN4 (Off) • Switch On for Ethernet WAN (reboots router)',
                            'يعمل كـ LAN4 حالياً • فعّله ليصبح WAN (يعيد تشغيل الراوتر)'),
                  ),
                  value: snap.lan4PortMode == 'Wan',
                  onChanged: (isWan) async {
                    final targetMode = isWan ? 'Wan' : 'Lan';
                    final ok = await showDialog<bool>(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        title: Text(tr('Change Port 4 Mode', 'تغيير وضع المنفذ الرابع')),
                        content: Text(tr(
                          'Switching Port 4 to $targetMode will immediately reboot the router. Continue?',
                          'تحويل المنفذ الرابع إلى $targetMode سيعيد تشغيل الراوتر فوراً. هل تريد المتابعة؟',
                        )),
                        actions: [
                          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Cancel', 'إلغاء'))),
                          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('Apply & Reboot', 'تطبيق ورسترة'))),
                        ],
                      ),
                    );
                    if (ok == true) {
                      await provider.setLan4WanMode(targetMode);
                    }
                  },
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(tr('VDSL2 Line & DDNS', 'إعدادات الخط و DDNS'), style: Theme.of(context).textTheme.titleMedium),
                    TextButton(
                      onPressed: () => _editDslAdvancedDialog(context, snap.dslAdvanced),
                      child: Text(tr('DSL Config', 'إعدادات الخط')),
                    ),
                  ],
                ),
                const Divider(),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('SRA / BitSwap / G.INP / Vectoring'),
                  subtitle: Text(
                    'SRA: ${snap.dslAdvanced.sraEnabled ? "ON" : "OFF"} • '
                    'BitSwap: ${snap.dslAdvanced.bitSwapEnabled ? "ON" : "OFF"} • '
                    'G.INP: ${snap.dslAdvanced.ginpDsEnabled ? "ON" : "OFF"}',
                  ),
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('DDNS (${snap.ddnsConfig.status})'),
                  subtitle: Text(snap.ddnsConfig.enabled
                      ? '${snap.ddnsConfig.service} • ${snap.ddnsConfig.domainName}'
                      : tr('Disabled', 'معطّل')),
                  trailing: TextButton(
                    onPressed: () => _editDdnsDialog(context, snap.ddnsConfig),
                    child: Text(tr('Edit', 'تعديل')),
                  ),
                ),
                const Divider(),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('${tr('Parental Controls', 'التحكم الأبوي')}: ${snap.parentalRules.length}'),
                    TextButton.icon(
                      onPressed: () => _addParentalDialog(context),
                      icon: const Icon(Icons.add),
                      label: Text(tr('Add', 'إضافة')),
                    ),
                  ],
                ),
                for (final pr in snap.parentalRules)
                  ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text(pr.name),
                    subtitle: Text(pr.macAddress),
                    trailing: IconButton(
                      icon: const Icon(Icons.delete_outline, color: Colors.red),
                      onPressed: () => provider.deleteParentalRule(pr.instId),
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: Colors.orange.shade700),
                onPressed: () => _handleRenewIp(context),
                icon: const Icon(Icons.public),
                label: Text(tr('Renew IP', 'رسترة الـ IP')),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
                onPressed: () => _confirmReboot(context),
                icon: const Icon(Icons.restart_alt),
                label: Text(tr('Reboot Router', 'رسترة الراوتر')),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
