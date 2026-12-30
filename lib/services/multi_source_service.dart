import 'dart:convert';
import 'package:http/http.dart' as http;

class ExternalSource {
  final String id;
  final String title;
  final String subtitle;
  final String url;
  final String badge;

  const ExternalSource({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.url,
    required this.badge,
  });
}

class FetchedNode {
  final String name;
  final String uri;
  final String sourceTitle;
  final String protocol;

  FetchedNode({
    required this.name,
    required this.uri,
    required this.sourceTitle,
    required this.protocol,
  });
}

class MultiSourceService {
  static const List<ExternalSource> sources = [
    ExternalSource(
      id: 'darkpx',
      title: 'DarkPX Sub',
      subtitle: 'استخراج مستقیم VLESS / VMess / Trojan / SS',
      url: 'https://sub.darkpx.workers.dev/',
      badge: 'SUB',
    ),
    ExternalSource(
      id: 'sstp',
      title: 'SSTP WireConf',
      subtitle: 'سرورهای پرسرعت SSTP و کانفیگ‌های آماده',
      url: 'https://sstp.wireconf.workers.dev/',
      badge: 'SSTP',
    ),
    ExternalSource(
      id: 'l2tp',
      title: 'IPSpeed L2TP/IPSec',
      subtitle: 'لیست سرورهای رایگان L2TP / IPSec',
      url: 'https://ipspeed.info/free-l2tpipsec.php',
      badge: 'L2TP',
    ),
    ExternalSource(
      id: 'tor',
      title: 'Tor Bridges',
      subtitle: 'پل‌های ضد فیلتر obfs4 و WebTunnel',
      url: 'https://seyedng.github.io/TorBridges/',
      badge: 'TOR',
    ),
  ];

  /// Fetches configs from a URL, decodes Base64 if needed, and rebrands them.
  Future<List<FetchedNode>> fetchFromSource(
    ExternalSource source,
    String brandName,
  ) async {
    final brand = brandName.trim().isEmpty ? 'masoud' : brandName.trim();
    final response = await http
        .get(
          Uri.parse(source.url),
          headers: {'User-Agent': 'MasoudVPN/1.1'},
        )
        .timeout(const Duration(seconds: 15));

    if (response.statusCode != 200) {
      throw Exception('خطای HTTP ${response.statusCode} از ${source.title}');
    }

    String body = response.body.trim();
    if (body.isEmpty) {
      throw Exception('پاسخ خالی از ${source.title}');
    }

    // Try Base64 decoding for subscription endpoints
    final maybeDecoded = _tryBase64Decode(body);
    if (maybeDecoded != null &&
        (maybeDecoded.contains('://') || maybeDecoded.contains('obfs4'))) {
      body = maybeDecoded;
    }

    final List<FetchedNode> nodes = [];
    final lines = body
        .split(RegExp(r'[\r\n]+'))
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();

    int idx = 1;
    for (final line in lines) {
      if (line.startsWith('vless://') ||
          line.startsWith('vmess://') ||
          line.startsWith('trojan://') ||
          line.startsWith('ss://') ||
          line.startsWith('hysteria2://') ||
          line.startsWith('hy2://') ||
          line.startsWith('tuic://') ||
          line.startsWith('masque://') ||
          line.startsWith('wireguard://')) {
        final proto = line.split('://').first.toUpperCase();
        final branded = _rebrandUri(line, '$brand ${source.badge} #$idx');
        nodes.add(FetchedNode(
          name: '$brand $proto #$idx',
          uri: branded,
          sourceTitle: source.title,
          protocol: proto,
        ));
        idx++;
        if (nodes.length >= 60) break;
      } else if (line.startsWith('obfs4 ') ||
          line.startsWith('webtunnel ') ||
          line.startsWith('snowflake ')) {
        final proto = line.split(' ').first.toUpperCase();
        nodes.add(FetchedNode(
          name: '$brand TOR $proto #$idx',
          uri: line,
          sourceTitle: source.title,
          protocol: 'TOR-$proto',
        ));
        idx++;
        if (nodes.length >= 40) break;
      }
    }

    // Fallback: if HTML page (like L2TP table or SSTP page), extract any IPs or raw snippet
    if (nodes.isEmpty) {
      final ipMatches = RegExp(
              r'\b(?:(?:25[0-5]|2[0-4]\d|[01]?\d\d?)\.){3}(?:25[0-5]|2[0-4]\d|[01]?\d\d?)\b')
          .allMatches(body)
          .map((m) => m.group(0)!)
          .toSet()
          .take(25)
          .toList();

      for (final ip in ipMatches) {
        nodes.add(FetchedNode(
          name: '$brand ${source.badge} $ip',
          uri: ip,
          sourceTitle: source.title,
          protocol: source.badge,
        ));
      }
    }

    return nodes;
  }

  String _rebrandUri(String uri, String newLabel) {
    if (uri.startsWith('vmess://')) {
      try {
        final raw = uri.substring('vmess://'.length);
        final decoded = utf8.decode(base64Decode(base64.normalize(raw)));
        final map = jsonDecode(decoded) as Map<String, dynamic>;
        map['ps'] = newLabel;
        final encoded = base64Encode(utf8.encode(jsonEncode(map)));
        return 'vmess://$encoded';
      } catch (_) {
        return uri;
      }
    }
    final hashIdx = uri.indexOf('#');
    final base = hashIdx >= 0 ? uri.substring(0, hashIdx) : uri;
    return '$base#${Uri.encodeComponent(newLabel)}';
  }

  String? _tryBase64Decode(String input) {
    try {
      final cleaned = input.replaceAll(RegExp(r'\s+'), '');
      if (cleaned.length < 16) return null;
      final normalized = base64.normalize(cleaned);
      final bytes = base64Decode(normalized);
      return utf8.decode(bytes);
    } catch (_) {
      return null;
    }
  }
}
