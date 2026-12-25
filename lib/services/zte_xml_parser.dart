import 'package:xml/xml.dart';

class ZteXmlException implements Exception {
  final String message;
  ZteXmlException(this.message);

  @override
  String toString() => 'ZteXmlException: $message';
}

/// Parses ZTE router `<ajax_response_xml_root>` XML payloads into structured maps.
class ZteXmlParser {
  /// Returns a map of `OBJ_*_ID` -> list of instance key/value maps.
  static Map<String, List<Map<String, String>>> parseObjects(String xmlText) {
    final trimmed = xmlText.trim();
    if (!trimmed.startsWith('<')) {
      throw ZteXmlException('Non-XML response received');
    }

    final doc = XmlDocument.parse(trimmed);
    final root = doc.rootElement;

    final errStr = root.getElement('IF_ERRORSTR')?.innerText.trim();
    if (errStr != null && errStr.isNotEmpty && errStr != 'SUCC') {
      throw ZteXmlException(errStr);
    }

    final result = <String, List<Map<String, String>>>{};
    for (final child in root.childElements) {
      if (child.name.local.startsWith('IF_')) continue;

      final instances = <Map<String, String>>[];
      for (final inst in child.findElements('Instance')) {
        final names = inst.findElements('ParaName').map((e) => e.innerText).toList();
        final values = inst.findElements('ParaValue').map((e) => e.innerText).toList();
        final obj = <String, String>{};
        final count = names.length < values.length ? names.length : values.length;
        for (var i = 0; i < count; i++) {
          obj[names[i]] = values[i];
        }
        if (obj.isNotEmpty) {
          instances.add(obj);
        }
      }
      if (instances.isNotEmpty) {
        result[child.name.local] = instances;
      }
    }
    return result;
  }

  /// Extracts inner text from simple XML responses such as `<ajax_response_xml_root>18703239</ajax_response_xml_root>`.
  static String parseLoginToken(String xmlText) {
    final doc = XmlDocument.parse(xmlText.trim());
    return doc.rootElement.innerText.trim();
  }
}
