import 'dart:io';

import '../models/router_models.dart';

enum HealthSeverity { healthy, warning, critical }

class DiagnosticCheckItem {
  final String title;
  final String value;
  final String explanation;
  final HealthSeverity severity;

  const DiagnosticCheckItem({
    required this.title,
    required this.value,
    required this.explanation,
    required this.severity,
  });
}

class ConnectivityProbeResult {
  final bool gatewayReachable;
  final int? gatewayLatencyMs;
  final bool internetReachable;
  final int? internetLatencyMs;
  final bool dnsWorking;
  final int? dnsLatencyMs;

  const ConnectivityProbeResult({
    required this.gatewayReachable,
    this.gatewayLatencyMs,
    required this.internetReachable,
    this.internetLatencyMs,
    required this.dnsWorking,
    this.dnsLatencyMs,
  });
}

class NetworkDiagnosticReport {
  final HealthSeverity overallSeverity;
  final String rootCauseHeadline;
  final String rootCauseDetails;
  final List<DiagnosticCheckItem> dslChecks;
  final ConnectivityProbeResult? connectivity;

  const NetworkDiagnosticReport({
    required this.overallSeverity,
    required this.rootCauseHeadline,
    required this.rootCauseDetails,
    required this.dslChecks,
    this.connectivity,
  });
}

class NetworkDiagnosticsService {
  Future<NetworkDiagnosticReport> runFullDiagnostics(
    DslLineStatus dsl, {
    String routerHost = '192.168.1.1',
    bool runActiveProbe = true,
    bool isArabic = false,
  }) async {
    final checks = analyzeDslMetrics(dsl, isArabic: isArabic);
    ConnectivityProbeResult? probe;
    if (runActiveProbe) {
      probe = await probeConnectivity(routerHost: routerHost);
    }

    return buildVerdict(dsl, checks, probe, isArabic: isArabic);
  }

  List<DiagnosticCheckItem> analyzeDslMetrics(
    DslLineStatus dsl, {
    bool isArabic = false,
  }) {
    String t(String en, String ar) => isArabic ? ar : en;
    final items = <DiagnosticCheckItem>[];

    items.add(
      DiagnosticCheckItem(
        title: t('DSL Sync Status', 'حالة خط الأرضي (DSL Sync)'),
        value: dsl.isUp ? t('Connected (Up)', 'متصل (Up)') : t('Down (${dsl.status})', 'منقطع (${dsl.status})'),
        explanation: dsl.isUp
            ? t(
                'Router is synced with the VDSL2 cabinet (${dsl.currentProfile}).',
                'الراوتر متزامن بنجاح مع كابينة الـ VDSL2 (${dsl.currentProfile}).',
              )
            : t(
                'DSL signal is down. Check the phone cable, splitter, or contact your ISP.',
                'الخط الأرضي فاصل إشارة؛ تأكد من سلك التليفون والسبليتر أو تواصل مع الدعم الفني.',
              ),
        severity: dsl.isUp ? HealthSeverity.healthy : HealthSeverity.critical,
      ),
    );

    final snr = dsl.downstreamSnrDb;
    final snrSeverity = snr < 6.0
        ? HealthSeverity.critical
        : (snr < 10.0 ? HealthSeverity.warning : HealthSeverity.healthy);
    items.add(
      DiagnosticCheckItem(
        title: t('Downstream SNR Margin', 'هامش التشويش للتحميل (Down SNR)'),
        value: '${snr.toStringAsFixed(1)} dB',
        explanation: snrSeverity == HealthSeverity.healthy
            ? t('Excellent and very stable (above 10 dB).', 'ممتاز ومستقر جداً (أعلى من 10 dB).')
            : (snrSeverity == HealthSeverity.warning
                ? t(
                    'Moderate; minor drops may occur during peak hours or rain.',
                    'متوسط؛ قد يظهر تقطيع بسيط وقت الذروة أو المطر.',
                  )
                : t(
                    'Critically low (under 6 dB), causing frequent drops. Inspect indoor wiring.',
                    'منخفض جداً (أقل من 6 dB) ويسبب سقوط متكرر للإنترنت — راجع وصلات السلك الداخلي.',
                  )),
        severity: snrSeverity,
      ),
    );

    final att = dsl.downstreamAttenuationDb;
    final attSeverity = att > 45.0
        ? HealthSeverity.critical
        : (att > 28.0 ? HealthSeverity.warning : HealthSeverity.healthy);
    items.add(
      DiagnosticCheckItem(
        title: t('Line Attenuation', 'توهين الإشارة (Attenuation)'),
        value: '${att.toStringAsFixed(1)} dB',
        explanation: attSeverity == HealthSeverity.healthy
            ? t(
                'Excellent; close to the street cabinet with good copper quality.',
                'ممتاز؛ المسافة بينك وبين الكابينة قريبة وجودة النحاس جيدة.',
              )
            : (attSeverity == HealthSeverity.warning
                ? t('Moderate; line is relatively far from the cabinet.', 'متوسط؛ الخط بعيد نسبياً عن الكابينة.')
                : t(
                    'Very high attenuation; indicates long distance or poor wire splices.',
                    'توهين مرتفع جداً؛ يشير إلى بُعد كبير عن الكابينة أو لحامات رديئة في السلك.',
                  )),
        severity: attSeverity,
      ),
    );

    final totalCrc = dsl.downCrcErrors + dsl.upCrcErrors;
    final crcSeverity = totalCrc > 1000
        ? HealthSeverity.critical
        : (totalCrc > 100 ? HealthSeverity.warning : HealthSeverity.healthy);
    items.add(
      DiagnosticCheckItem(
        title: t('CRC Packet Errors', 'أخطاء نقل البيانات (CRC Errors)'),
        value: 'Down: ${dsl.downCrcErrors} | Up: ${dsl.upCrcErrors}',
        explanation: crcSeverity == HealthSeverity.healthy
            ? t('No impactful packet errors detected.', 'لا توجد أخطاء مؤثرة على جودة الاتصال.')
            : t('Packet errors detected due to noise on the copper line.', 'توجد أخطاء حزم بيانات نتيجة تشويش على السلك الأرضي.'),
        severity: crcSeverity,
      ),
    );

    final maxMbps = dsl.downstreamMaxMbps;
    final curMbps = dsl.downstreamMbps;
    final speedNote = maxMbps > curMbps * 1.2
        ? t(
            'Line supports up to ${maxMbps.toStringAsFixed(1)} Mbps (current speed is capped by plan).',
            'الخط يتحمل حتى ${maxMbps.toStringAsFixed(1)} Mbps (السرعة الحالية مقفولة حسب الباقة).',
          )
        : t(
            'Line is running near its maximum capacity (${maxMbps.toStringAsFixed(1)} Mbps).',
            'الخط يعمل قريباً من أقصى طاقته (${maxMbps.toStringAsFixed(1)} Mbps).',
          );
    items.add(
      DiagnosticCheckItem(
        title: t('Download Speed Efficiency', 'كفاءة سرعة التحميل'),
        value: '${curMbps.toStringAsFixed(1)} / ${maxMbps.toStringAsFixed(1)} Mbps',
        explanation: speedNote,
        severity: HealthSeverity.healthy,
      ),
    );

    return items;
  }

  Future<ConnectivityProbeResult> probeConnectivity({
    String routerHost = '192.168.1.1',
  }) async {
    Future<int?> tcpPing(String ip, int port) async {
      final sw = Stopwatch()..start();
      try {
        final socket = await Socket.connect(
          ip,
          port,
          timeout: const Duration(seconds: 3),
        );
        sw.stop();
        socket.destroy();
        return sw.elapsedMilliseconds;
      } catch (_) {
        return null;
      }
    }

    final gwMs = await tcpPing(routerHost, 443);
    final inetMs = await tcpPing('1.1.1.1', 443) ?? await tcpPing('8.8.8.8', 53);

    int? dnsMs;
    final dnsSw = Stopwatch()..start();
    try {
      final addrs = await InternetAddress.lookup('google.com')
          .timeout(const Duration(seconds: 3));
      dnsSw.stop();
      if (addrs.isNotEmpty) {
        dnsMs = dnsSw.elapsedMilliseconds;
      }
    } catch (_) {
      dnsMs = null;
    }

    return ConnectivityProbeResult(
      gatewayReachable: gwMs != null,
      gatewayLatencyMs: gwMs,
      internetReachable: inetMs != null,
      internetLatencyMs: inetMs,
      dnsWorking: dnsMs != null,
      dnsLatencyMs: dnsMs,
    );
  }

  bool _isValidTarget(String host) {
    final trimmed = host.trim();
    return trimmed.isNotEmpty && RegExp(r'^[a-zA-Z0-9.\-:]+$').hasMatch(trimmed);
  }

  /// Runs ICMP ping on Android/Linux (`ping -c <count> -W 2 <host>`),
  /// falling back to TCP latency checks if ICMP is unavailable.
  Future<String> runPingTool(String target, {int count = 4}) async {
    final host = target.trim();
    if (!_isValidTarget(host)) {
      return 'Invalid host or IP address.';
    }

    try {
      final res = await Process.run(
        'ping',
        ['-c', '$count', '-W', '2', host],
      ).timeout(const Duration(seconds: 15));
      final out = '${res.stdout}\n${res.stderr}'.trim();
      if (out.isNotEmpty) return out;
    } catch (_) {}

    // Fallback to TCP ping if system ping binary is unavailable.
    final buf = StringBuffer('TCP Ping to $host (port 443/80):\n');
    final times = <int>[];
    for (var i = 1; i <= count; i++) {
      final sw = Stopwatch()..start();
      try {
        final s = await Socket.connect(host, 443, timeout: const Duration(seconds: 2));
        sw.stop();
        s.destroy();
        times.add(sw.elapsedMilliseconds);
        buf.writeln('Seq $i: connected in ${sw.elapsedMilliseconds} ms');
      } catch (_) {
        buf.writeln('Seq $i: timeout');
      }
    }
    if (times.isNotEmpty) {
      final avg = times.reduce((a, b) => a + b) / times.length;
      buf.writeln('Avg: ${avg.toStringAsFixed(1)} ms (${times.length}/$count succeeded)');
    }
    return buf.toString();
  }

  /// Performs hop-by-hop traceroute using incrementing TTL values via `ping`.
  Stream<String> runTracerouteTool(String target, {int maxHops = 18}) async* {
    final host = target.trim();
    if (!_isValidTarget(host)) {
      yield 'Invalid host or IP address.';
      return;
    }

    String destIp = host;
    try {
      final addrs = await InternetAddress.lookup(host).timeout(const Duration(seconds: 3));
      if (addrs.isNotEmpty) {
        destIp = addrs.first.address;
      }
    } catch (_) {
      yield 'Could not resolve $host';
      return;
    }

    yield 'Traceroute to $host ($destIp), max $maxHops hops:';

    for (var ttl = 1; ttl <= maxHops; ttl++) {
      try {
        final sw = Stopwatch()..start();
        final res = await Process.run(
          'ping',
          ['-c', '1', '-t', '$ttl', '-W', '2', destIp],
        ).timeout(const Duration(seconds: 4));
        sw.stop();
        final out = '${res.stdout}\n${res.stderr}';

        final fromMatch = RegExp(r'[Ff]rom\s+([^\s:()]+)').firstMatch(out);
        final timeMatch = RegExp(r'time[=<]\s*([0-9.]+)\s*ms').firstMatch(out);
        final hopIp = fromMatch?.group(1);

        if (hopIp != null) {
          final ms = timeMatch != null ? '${timeMatch.group(1)} ms' : '${sw.elapsedMilliseconds} ms';
          yield '${ttl.toString().padLeft(2)}. $hopIp  ($ms)';
          if (res.exitCode == 0 || hopIp == destIp) {
            yield 'Trace complete.';
            return;
          }
        } else {
          yield '${ttl.toString().padLeft(2)}. *  (timeout)';
        }
      } catch (_) {
        yield '${ttl.toString().padLeft(2)}. *  (timeout)';
      }
    }
    yield 'Max hops reached.';
  }

  NetworkDiagnosticReport buildVerdict(
    DslLineStatus dsl,
    List<DiagnosticCheckItem> checks,
    ConnectivityProbeResult? probe, {
    bool isArabic = false,
  }) {
    String t(String en, String ar) => isArabic ? ar : en;

    if (probe != null && !probe.gatewayReachable) {
      return NetworkDiagnosticReport(
        overallSeverity: HealthSeverity.critical,
        rootCauseHeadline: t(
          'Cannot reach router (Wi-Fi / LAN issue)',
          'تعذر الوصول للراوتر (مشكلة واي فاي/شبكة محلية)',
        ),
        rootCauseDetails: t(
          'Your device cannot reach the local router gateway. Make sure you are connected to the right Wi-Fi.',
          'الجهاز لا يستطيع الوصول إلى البوابة المحلية للراوتر. تأكد من اتصالك بشبكة الواي فاي الصحيحة.',
        ),
        dslChecks: checks,
        connectivity: probe,
      );
    }

    if (!dsl.isUp) {
      return NetworkDiagnosticReport(
        overallSeverity: HealthSeverity.critical,
        rootCauseHeadline: t(
          'Phone line disconnected (DSL Down)',
          'انقطاع في خط التليفون الأرضي (DSL Down)',
        ),
        rootCauseDetails: t(
          'The router is powered on, but the VDSL signal is missing from the line or cabinet.',
          'الراوتر يعمل لكن إشارة الـ VDSL منقطعة من السلك أو السنترال.',
        ),
        dslChecks: checks,
        connectivity: probe,
      );
    }

    if (probe != null && !probe.internetReachable) {
      return NetworkDiagnosticReport(
        overallSeverity: HealthSeverity.critical,
        rootCauseHeadline: t(
          'DSL synced, but no Internet (ISP / PPPoE issue)',
          'الخط الأرضي متصل لكن الإنترنت متوقف (مشكلة مزود الخدمة)',
        ),
        rootCauseDetails: t(
          'VDSL signal is active, but external internet is unreachable (check quota, PPPoE, or ISP outage).',
          'إشارة الـ VDSL واصلة للراوتر، لكن لا يوجد اتصال بالإنترنت الخارجي (قد تكون مشكلة باقة/PPPoE أو عطل عام لدى الشركة).',
        ),
        dslChecks: checks,
        connectivity: probe,
      );
    }

    if (probe != null && probe.internetReachable && !probe.dnsWorking) {
      return NetworkDiagnosticReport(
        overallSeverity: HealthSeverity.warning,
        rootCauseHeadline: t(
          'Internet is up, but DNS resolution failed',
          'الإنترنت يعمل لكن هناك عطل في الـ DNS',
        ),
        rootCauseDetails: t(
          'External IP connectivity works, but domain lookups fail. Try switching DNS to 1.1.1.1 or 8.8.8.8.',
          'يوجد اتصال خارجي بالـ IP، لكن ترجمة أسماء المواقع (DNS) تفشل. جرّب تغيير الـ DNS إلى 1.1.1.1 أو 8.8.8.8.',
        ),
        dslChecks: checks,
        connectivity: probe,
      );
    }

    final hasCriticalDsl = checks.any((c) => c.severity == HealthSeverity.critical);
    final hasWarningDsl = checks.any((c) => c.severity == HealthSeverity.warning);

    if (hasCriticalDsl || hasWarningDsl) {
      return NetworkDiagnosticReport(
        overallSeverity: hasCriticalDsl ? HealthSeverity.critical : HealthSeverity.warning,
        rootCauseHeadline: t(
          'Internet is up with line quality warnings',
          'الإنترنت يعمل مع وجود ضعف/تشويش في جودة الخط',
        ),
        rootCauseDetails: t(
          'External connectivity works, but copper line metrics (SNR or errors) need attention to avoid drops.',
          'الاتصال الخارجي شغال، لكن قياسات خط النحاس (SNR أو الأخطاء) تحتاج مراجعة لتفادي التقطيع.',
        ),
        dslChecks: checks,
        connectivity: probe,
      );
    }

    return NetworkDiagnosticReport(
      overallSeverity: HealthSeverity.healthy,
      rootCauseHeadline: t(
        'Network and VDSL line are healthy & stable',
        'الشبكة والخط في حالة ممتازة ومستقرة',
      ),
      rootCauseDetails: t(
        'Router, VDSL2 line, Internet, and DNS are all working properly with no impactful errors.',
        'الراوتر، خط الـ VDSL2، الاتصال بالإنترنت، والـ DNS جميعها تعمل بكفاءة وبدون أخطاء مؤثرة.',
      ),
      dslChecks: checks,
      connectivity: probe,
    );
  }
}
