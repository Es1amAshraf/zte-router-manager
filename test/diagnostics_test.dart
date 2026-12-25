import 'package:flutter_test/flutter_test.dart';
import 'package:zte_router_manager/models/router_models.dart';
import 'package:zte_router_manager/services/network_diagnostics_service.dart';
import 'package:zte_router_manager/services/zte_xml_parser.dart';

void main() {
  group('ZteXmlParser', () {
    test('parses login token from xml', () {
      const xml = '<ajax_response_xml_root>18703239</ajax_response_xml_root>';
      expect(ZteXmlParser.parseLoginToken(xml), '18703239');
    });

    test('parses OBJ_DEVINFO_ID instances', () {
      const xml = '''
<ajax_response_xml_root>
  <IF_ERRORSTR>SUCC</IF_ERRORSTR>
  <OBJ_DEVINFO_ID>
    <Instance>
      <ParaName>ModelName</ParaName>
      <ParaValue>H188A</ParaValue>
      <ParaName>SoftwareVer</ParaName>
      <ParaValue>V2.1.1P1_EGO</ParaValue>
    </Instance>
  </OBJ_DEVINFO_ID>
</ajax_response_xml_root>
''';
      final parsed = ZteXmlParser.parseObjects(xml);
      expect(parsed['OBJ_DEVINFO_ID']?.first['ModelName'], 'H188A');
      expect(parsed['OBJ_DEVINFO_ID']?.first['SoftwareVer'], 'V2.1.1P1_EGO');
    });

    test('throws ZteXmlException on SessionTimeout', () {
      const xml = '<ajax_response_xml_root><IF_ERRORSTR>SessionTimeout</IF_ERRORSTR></ajax_response_xml_root>';
      expect(() => ZteXmlParser.parseObjects(xml), throwsA(isA<ZteXmlException>()));
    });
  });

  group('NetworkDiagnosticsService', () {
    final service = NetworkDiagnosticsService();

    test('reports healthy when SNR > 10 and CRC = 0', () {
      const dsl = DslLineStatus(
        status: 'Up',
        moduleType: 'VDSL2',
        currentProfile: '17a',
        dataPath: 'Interleaved',
        downstreamCurrentKbps: 30719,
        upstreamCurrentKbps: 3066,
        downstreamMaxKbps: 82499,
        upstreamMaxKbps: 19671,
        downstreamSnrDb: 12.8,
        upstreamSnrDb: 30.6,
        downstreamAttenuationDb: 10.9,
        upstreamAttenuationDb: 0.8,
        downCrcErrors: 0,
        upCrcErrors: 0,
        fecErrors: 100,
        showtimeSeconds: 3600,
        linkRetrain: 1,
      );

      final checks = service.analyzeDslMetrics(dsl);
      final report = service.buildVerdict(
        dsl,
        checks,
        const ConnectivityProbeResult(
          gatewayReachable: true,
          gatewayLatencyMs: 3,
          internetReachable: true,
          internetLatencyMs: 25,
          dnsWorking: true,
          dnsLatencyMs: 18,
        ),
      );
      expect(report.overallSeverity, HealthSeverity.healthy);
    });

    test('reports critical when DSL is down', () {
      const dsl = DslLineStatus(
        status: 'Down',
        moduleType: 'VDSL2',
        currentProfile: '17a',
        dataPath: '-',
        downstreamCurrentKbps: 0,
        upstreamCurrentKbps: 0,
        downstreamMaxKbps: 0,
        upstreamMaxKbps: 0,
        downstreamSnrDb: 0,
        upstreamSnrDb: 0,
        downstreamAttenuationDb: 0,
        upstreamAttenuationDb: 0,
        downCrcErrors: 0,
        upCrcErrors: 0,
        fecErrors: 0,
        showtimeSeconds: 0,
        linkRetrain: 0,
      );

      final checks = service.analyzeDslMetrics(dsl);
      final report = service.buildVerdict(dsl, checks, null);
      expect(report.overallSeverity, HealthSeverity.critical);
    });
  });
}
