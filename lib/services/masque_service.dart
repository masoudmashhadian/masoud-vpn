import 'dart:convert';
import 'dart:math';
import 'package:http/http.dart' as http;
import '../models/masque_models.dart';

class MasqueService {
  static const List<String> apiPool = [
    'https://masque.configwireguard.workers.dev/',
    'https://masque.configwireguard2.workers.dev/',
    'https://masque.configwireguard3.workers.dev/',
    'https://masque.configwireguard4.workers.dev/',
  ];

  static const List<String> sniList = [
    'tgju.org',
    'chatgpt.com',
    'chat.openai.com',
    'github.com',
    'www.cloudflare.com',
    'speedtest.net',
    'www.speedtest.net',
    'cdnjs.cloudflare.com',
    'store.steampowered.com',
    'www.microsoft.com',
    'www.apple.com',
    'www.bing.com',
    'cdn.jsdelivr.net',
    'consumer-masque.cloudflareclient.com',
    'npmjs.com',
    'sourceforge.net',
    'chess.com',
    'grok.com',
  ];

  static const List<int> defaultPorts = [8095, 443, 8443, 4443, 1701, 4500, 500];

  static const Map<String, Map<String, String>> endpointOptions = {
    'range_v4': {'label': 'رنج IPv4 (162.159.198.x)', 'flag': '🌐'},
    'range_v6': {'label': 'رنج IPv6 (2606:4700:103::x)', 'flag': '🌐'},
    'combined': {'label': 'ترکیبی IPv4 + IPv6', 'flag': '⚡'},
    'official_v4': {'label': 'رسمی IPv4 (162.159.198.2)', 'flag': '☁️'},
    'official_v6': {'label': 'رسمی IPv6 (2606:4700:103::2)', 'flag': '☁️'},
    'us': {'label': 'آمریکا (US IPv6)', 'flag': '🇺🇸'},
    'de': {'label': 'آلمان (Germany IPv6)', 'flag': '🇩🇪'},
    'fi': {'label': 'فنلاند (Finland IPv6)', 'flag': '🇫🇮'},
    'uk': {'label': 'انگلیس (UK IPv6)', 'flag': '🇬🇧'},
    'nl': {'label': 'هلند (Netherlands IPv6)', 'flag': '🇳🇱'},
  };

  static const Map<String, String> dnsOptions = {
    '1.1.1.1,8.8.8.8': 'Cloudflare + Google',
    '94.140.14.14,94.140.15.15': 'AdGuard DNS',
    '94.140.14.14,1.1.1.1': 'AdGuard + Cloudflare',
    '1.1.1.1,1.0.0.1': 'Cloudflare (Primary + Backup)',
    '9.9.9.9,149.112.112.112': 'Quad9 DNS',
    '1.1.1.1,9.9.9.9': 'Cloudflare + Quad9',
  };

  int _nextApiIndex = 0;

  /// Fetches a new WARP MASQUE key from the API pool with automatic fallback.
  Future<MasqueKey> generateKey({
    void Function(int index, String state)? onApiStatus,
  }) async {
    final startIdx = _nextApiIndex;
    _nextApiIndex = (_nextApiIndex + 1) % apiPool.length;
    String? lastError;

    for (int i = 0; i < apiPool.length; i++) {
      final idx = (startIdx + i) % apiPool.length;
      final url = apiPool[idx];
      onApiStatus?.call(idx, 'loading');
      try {
        final response = await http
            .get(Uri.parse(url))
            .timeout(const Duration(seconds: 12));
        if (response.statusCode == 200) {
          final dynamic decoded = jsonDecode(response.body);
          if (decoded is Map<String, dynamic>) {
            final key = MasqueKey.fromJson(decoded, source: 'API ${idx + 1}');
            if (key.isValid) {
              onApiStatus?.call(idx, 'ok');
              return key;
            }
          }
          lastError = 'API ${idx + 1}: پاسخ نامعتبر';
          onApiStatus?.call(idx, 'fail');
        } else {
          lastError = 'API ${idx + 1}: خطای HTTP ${response.statusCode}';
          onApiStatus?.call(idx, 'fail');
        }
      } catch (e) {
        lastError = 'API ${idx + 1}: عدم دسترسی یا محدودیت';
        onApiStatus?.call(idx, 'fail');
      }
    }

    throw Exception(lastError ?? 'همه سرورهای استخراج کلید با خطا مواجه شدند.');
  }

  /// Generates branded MASQUE configs (both masque:// links and Xray JSON).
  List<GeneratedConfig> generateConfigs(MasqueKey key, MasqueSettings settings) {
    final rng = Random();
    final List<GeneratedConfig> results = [];
    final brand = settings.brandName.trim().isEmpty
        ? 'masoud'
        : settings.brandName.trim();

    for (int i = 0; i < settings.count; i++) {
      final endpointInfo = _pickEndpoint(settings.endpointMode, i, rng);
      final server = endpointInfo.$1;
      final ipVersion = endpointInfo.$2;
      final flag = endpointInfo.$3;

      final port = settings.portMode == 'all'
          ? defaultPorts[i % defaultPorts.length]
          : (int.tryParse(settings.portMode) ?? 443);

      final sni = (i == 0 || !settings.randomSni)
          ? settings.sni
          : sniList[(rng.nextInt(sniList.length))];

      final label = '$brand ${flag.isNotEmpty ? '$flag ' : ''}${ipVersion}_#${i + 1} (${settings.transport.toUpperCase()})';
      final host = server.contains(':') ? '[$server]' : server;

      final queryParams = <String, String>{
        'sni': sni,
        'alpn': settings.transport == 'h3' ? 'h3' : 'h2',
        'security': 'tls',
        'pub': key.endpointPublicKey,
        'ip': key.ipv4,
        if (settings.includeIpv6 && key.ipv6.isNotEmpty) 'ip6': key.ipv6,
        'dns': settings.dnsPreset,
        if (settings.fragmentMasking) 'fragment': '100-200,10-20,tlshello',
      };

      final queryString = queryParams.entries
          .map((e) => '${e.key}=${Uri.encodeQueryComponent(e.value)}')
          .join('&');

      final link =
          'masque://${Uri.encodeComponent(key.privateKey)}@$host:$port?$queryString#${Uri.encodeComponent(label)}';

      final xrayObj = _buildXrayJson(
        key: key,
        server: server,
        port: port,
        sni: sni,
        label: label,
        settings: settings,
      );

      results.add(GeneratedConfig(
        id: '${DateTime.now().millisecondsSinceEpoch}_$i',
        name: label,
        server: server,
        port: port,
        sni: sni,
        transport: settings.transport,
        ipVersion: ipVersion,
        link: link,
        xrayJson: const JsonEncoder.withIndent('  ').convert(xrayObj),
      ));
    }

    return results;
  }

  (String, String, String) _pickEndpoint(String mode, int idx, Random rng) {
    const usEndpoints = [
      '2602:fc59:b0:64::a29f:c601',
      '2602:fc59:b0:64::a29f:c602',
      '2602:fc59:b0:64::a29f:c701',
      '2602:fc59:b0:64::a29f:c702',
    ];
    const deEndpoints = [
      '2001:67c:2960:6464::a29f:c601',
      '2001:67c:2960:6464::a29f:c602',
      '2001:67c:2960:6464::a29f:c701',
    ];
    const fiEndpoints = [
      '2001:67c:2b0:db32::a29f:c601',
      '2001:67c:2b0:db32::a29f:c602',
    ];
    const ukEndpoints = [
      '2a00:1098:2c::5:a29f:c602',
      '2a00:1098:2c::5:a29f:c702',
    ];
    const nlEndpoints = [
      '2a00:1098:2b::1:a29f:c602',
      '2a00:1098:2b::1:a29f:c702',
    ];

    switch (mode) {
      case 'range_v4':
        return ('162.159.198.${1 + rng.nextInt(250)}', 'IPv4', '');
      case 'range_v6':
        final hex = (1 + rng.nextInt(250)).toRadixString(16);
        return ('2606:4700:103::$hex', 'IPv6', '');
      case 'combined':
        if (idx.isEven) {
          return ('162.159.198.${1 + rng.nextInt(250)}', 'IPv4', '');
        } else {
          final hex = (1 + rng.nextInt(250)).toRadixString(16);
          return ('2606:4700:103::$hex', 'IPv6', '');
        }
      case 'official_v4':
        return (idx.isEven ? '162.159.198.2' : '162.159.199.2', 'IPv4', '☁️');
      case 'official_v6':
        return (
          idx.isEven ? '2606:4700:103::2' : '2606:4700:104::2',
          'IPv6',
          '☁️'
        );
      case 'us':
        return (usEndpoints[idx % usEndpoints.length], 'IPv6', '🇺🇸');
      case 'de':
        return (deEndpoints[idx % deEndpoints.length], 'IPv6', '🇩🇪');
      case 'fi':
        return (fiEndpoints[idx % fiEndpoints.length], 'IPv6', '🇫🇮');
      case 'uk':
        return (ukEndpoints[idx % ukEndpoints.length], 'IPv6', '🇬🇧');
      case 'nl':
        return (nlEndpoints[idx % nlEndpoints.length], 'IPv6', '🇳🇱');
      default:
        return ('162.159.198.2', 'IPv4', '');
    }
  }

  Map<String, dynamic> _buildXrayJson({
    required MasqueKey key,
    required String server,
    required int port,
    required String sni,
    required String label,
    required MasqueSettings settings,
  }) {
    final dnsList = settings.dnsPreset.split(',').map((e) => e.trim()).toList();
    final addressList = [
      '${key.ipv4}/32',
      if (settings.includeIpv6 && key.ipv6.isNotEmpty) '${key.ipv6}/128',
    ];

    return {
      'remarks': label,
      'log': {'loglevel': 'warning'},
      'dns': {
        'servers': dnsList,
      },
      'inbounds': [
        {
          'tag': 'socks',
          'port': 10808,
          'listen': '127.0.0.1',
          'protocol': 'socks',
          'settings': {'auth': 'noauth', 'udp': true},
        },
        {
          'tag': 'http',
          'port': 10809,
          'listen': '127.0.0.1',
          'protocol': 'http',
        }
      ],
      'outbounds': [
        {
          'tag': 'proxy',
          'protocol': 'masque',
          'settings': {
            'secretKey': key.privateKey,
            'address': addressList,
            'peers': [
              {
                'publicKey': key.endpointPublicKey,
                'endpoint': server.contains(':') ? '[$server]:$port' : '$server:$port',
              }
            ],
            'sni': sni,
            'alpn': [settings.transport == 'h3' ? 'h3' : 'h2'],
          },
          'streamSettings': {
            'network': settings.transport == 'h3' ? 'quic' : 'tcp',
            'security': 'tls',
            'tlsSettings': {
              'serverName': sni,
              'alpn': [settings.transport == 'h3' ? 'h3' : 'h2'],
            }
          }
        },
        {'tag': 'direct', 'protocol': 'freedom'},
        {'tag': 'block', 'protocol': 'blackhole'}
      ]
    };
  }
}
