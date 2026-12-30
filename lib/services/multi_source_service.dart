import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;

class ExternalSource {
  final String id;
  final String title;
  final String subtitle;
  final String url;
  final String badge;
  final bool isWebPortal;

  const ExternalSource({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.url,
    required this.badge,
    this.isWebPortal = false,
  });
}

class FetchedNode {
  final String name;
  final String uri;
  final String sourceTitle;
  final String protocol;
  int? pingMs;

  FetchedNode({
    required this.name,
    required this.uri,
    required this.sourceTitle,
    required this.protocol,
    this.pingMs,
  });

  Map<String, dynamic> toJson() => {
        'name': name,
        'uri': uri,
        'sourceTitle': sourceTitle,
        'protocol': protocol,
      };

  factory FetchedNode.fromJson(Map<String, dynamic> json) => FetchedNode(
        name: (json['name'] ?? '').toString(),
        uri: (json['uri'] ?? '').toString(),
        sourceTitle: (json['sourceTitle'] ?? '').toString(),
        protocol: (json['protocol'] ?? '').toString(),
      );
}

class MultiSourceService {
  /// Direct raw subscription feeds that return real VLESS/VMess/Trojan/SS configs.
  static const List<ExternalSource> autoSubSources = [
    ExternalSource(
      id: 'barry_all',
      title: 'Barry-Far All Configs',
      subtitle: 'فید مستقیم و به‌روز VLESS / VMess / Trojan / SS',
      url:
          'https://raw.githubusercontent.com/barry-far/V2ray-Configs/main/Splitted-By-Protocol/vless.txt',
      badge: 'VLESS',
    ),
    ExternalSource(
      id: 'barry_vmess',
      title: 'Barry-Far VMess',
      subtitle: 'کانفیگ‌های مستقیم VMess',
      url:
          'https://raw.githubusercontent.com/barry-far/V2ray-Configs/main/Splitted-By-Protocol/vmess.txt',
      badge: 'VMESS',
    ),
    ExternalSource(
      id: 'barry_trojan',
      title: 'Barry-Far Trojan',
      subtitle: 'کانفیگ‌های مستقیم Trojan',
      url:
          'https://raw.githubusercontent.com/barry-far/V2ray-Configs/main/Splitted-By-Protocol/trojan.txt',
      badge: 'TROJAN',
    ),
    ExternalSource(
      id: 'barry_ss',
      title: 'Barry-Far Shadowsocks',
      subtitle: 'کانفیگ‌های مستقیم Shadowsocks',
      url:
          'https://raw.githubusercontent.com/barry-far/V2ray-Configs/main/Splitted-By-Protocol/ss.txt',
      badge: 'SS',
    ),
  ];

  /// User-requested web portals (HTML pages opened directly inside browser/webview).
  static const List<ExternalSource> sources = [
    ExternalSource(
      id: 'darkpx',
      title: 'DarkPX Sub Patchbay',
      subtitle: 'پنل وب اشتراک‌های DarkPX',
      url: 'https://sub.darkpx.workers.dev/',
      badge: 'WEB',
      isWebPortal: true,
    ),
    ExternalSource(
      id: 'sstp',
      title: 'SSTP WireConf',
      subtitle: 'پنل سرورهای SSTP VpnGate',
      url: 'https://sstp.wireconf.workers.dev/',
      badge: 'SSTP',
      isWebPortal: true,
    ),
    ExternalSource(
      id: 'l2tp',
      title: 'IPSpeed L2TP/IPSec',
      subtitle: 'لیست وب سرورهای L2TP / IPSec',
      url: 'https://ipspeed.info/free-l2tpipsec.php',
      badge: 'L2TP',
      isWebPortal: true,
    ),
    ExternalSource(
      id: 'tor',
      title: 'Tor Bridges',
      subtitle: 'پل‌های ضد فیلتر obfs4 و WebTunnel',
      url: 'https://seyedng.github.io/TorBridges/',
      badge: 'TOR',
      isWebPortal: true,
    ),
  ];

  /// Fetches ALL raw subscription feeds automatically and categorizes them by protocol.
  Future<List<FetchedNode>> fetchAllAuto(String brandName) async {
    final List<FetchedNode> all = [];
    for (final src in autoSubSources) {
      try {
        final items = await fetchFromUrl(
          src.url,
          brandName,
          sourceTitle: src.title,
          limit: 20,
        );
        all.addAll(items);
      } catch (_) {
        // Skip unreachable feed and continue
      }
    }
    if (all.isEmpty) {
      throw Exception(
          'دریافت خودکار انجام نشد؛ لطفاً اتصال اینترنت را بررسی کنید یا از بخش «ورود لینک/ساب» استفاده نمایید.');
    }
    return all;
  }

  /// Fetches configs from an ExternalSource descriptor.
  Future<List<FetchedNode>> fetchFromSource(
    ExternalSource source,
    String brandName,
  ) {
    return fetchFromUrl(
      source.url,
      brandName,
      sourceTitle: source.title,
      limit: 40,
    );
  }

  /// Fetches configs from any custom subscription URL or raw text.
  Future<List<FetchedNode>> fetchFromUrl(
    String url,
    String brandName, {
    String sourceTitle = 'Custom Sub',
    int limit = 40,
  }) async {
    final response = await http
        .get(
          Uri.parse(url.trim()),
          headers: {'User-Agent': 'MasoudVPN/2.0'},
        )
        .timeout(const Duration(seconds: 12));

    if (response.statusCode != 200) {
      throw Exception('خطای HTTP ${response.statusCode}');
    }
    return parseRawText(
      response.body,
      brandName,
      sourceTitle: sourceTitle,
      limit: limit,
    );
  }

  List<FetchedNode> parseRawText(
    String rawBody,
    String brandName, {
    String sourceTitle = 'Manual',
    int limit = 50,
  }) {
    final brand = brandName.trim().isEmpty ? 'masoud' : brandName.trim();
    String body = rawBody.trim();
    if (body.isEmpty) return [];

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
        final branded = _rebrandUri(line, '$brand $proto #$idx');
        nodes.add(FetchedNode(
          name: '$brand $proto #$idx',
          uri: branded,
          sourceTitle: sourceTitle,
          protocol: proto,
        ));
        idx++;
        if (nodes.length >= limit) break;
      }
    }
    return nodes;
  }

  /// Measures real TCP handshake latency (ms) to a node's host:port.
  Future<int?> pingNode(FetchedNode node) async {
    try {
      String? host;
      int? port;
      if (node.uri.startsWith('vmess://')) {
        final raw = node.uri.substring('vmess://'.length);
        final decoded = utf8.decode(base64Decode(base64.normalize(raw)));
        final map = jsonDecode(decoded) as Map<String, dynamic>;
        host = map['add']?.toString();
        port = int.tryParse(map['port']?.toString() ?? '');
      } else {
        final u = Uri.tryParse(node.uri);
        if (u != null && u.host.isNotEmpty) {
          host = u.host;
          port = u.hasPort ? u.port : 443;
        }
      }
      if (host == null || port == null || host.isEmpty) return null;
      final sw = Stopwatch()..start();
      final socket = await Socket.connect(
        host,
        port,
        timeout: const Duration(milliseconds: 1800),
      );
      sw.stop();
      socket.destroy();
      node.pingMs = sw.elapsedMilliseconds;
      return node.pingMs;
    } catch (_) {
      node.pingMs = null;
      return null;
    }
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
