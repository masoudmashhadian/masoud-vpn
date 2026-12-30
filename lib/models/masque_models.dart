import 'dart:convert';

class MasqueKey {
  final String privateKey;
  final String endpointPublicKey;
  final String ipv4;
  final String ipv6;
  final String sourceApi;
  final DateTime createdAt;

  MasqueKey({
    required this.privateKey,
    required this.endpointPublicKey,
    required this.ipv4,
    required this.ipv6,
    required this.sourceApi,
    DateTime? createdAt,
  }) : createdAt = createdAt ?? DateTime.now();

  bool get isValid =>
      privateKey.isNotEmpty && endpointPublicKey.isNotEmpty && ipv4.isNotEmpty;

  Map<String, dynamic> toJson() => {
        'private_key': privateKey,
        'endpoint_pub_key': endpointPublicKey,
        'ipv4': ipv4,
        'ipv6': ipv6,
        'source_api': sourceApi,
        'created_at': createdAt.toIso8601String(),
      };

  factory MasqueKey.fromJson(Map<String, dynamic> json, {String source = 'Manual'}) {
    // Support both API worker response formats and usque JSON format
    final priv = (json['private_key'] ??
            json['privateKey'] ??
            json['priv_key'] ??
            json['key'] ??
            '')
        .toString()
        .trim();
    final pub = (json['endpoint_pub_key'] ??
            json['endpointPublicKey'] ??
            json['endpoint_public_key'] ??
            json['public_key'] ??
            json['peer_public_key'] ??
            '')
        .toString()
        .trim();
    final v4 = (json['ipv4'] ?? json['v4'] ?? json['address_v4'] ?? '').toString().trim();
    final v6 = (json['ipv6'] ?? json['v6'] ?? json['address_v6'] ?? '').toString().trim();

    return MasqueKey(
      privateKey: priv,
      endpointPublicKey: pub,
      ipv4: v4.contains('/') ? v4.split('/').first : v4,
      ipv6: v6.contains('/') ? v6.split('/').first : v6,
      sourceApi: source,
    );
  }
}

class GeneratedConfig {
  final String id;
  final String name;
  final String server;
  final int port;
  final String sni;
  final String transport;
  final String ipVersion;
  final String link;
  final String xrayJson;
  final DateTime createdAt;

  GeneratedConfig({
    required this.id,
    required this.name,
    required this.server,
    required this.port,
    required this.sni,
    required this.transport,
    required this.ipVersion,
    required this.link,
    required this.xrayJson,
    DateTime? createdAt,
  }) : createdAt = createdAt ?? DateTime.now();

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'server': server,
        'port': port,
        'sni': sni,
        'transport': transport,
        'ipVersion': ipVersion,
        'link': link,
        'xrayJson': xrayJson,
        'createdAt': createdAt.toIso8601String(),
      };

  factory GeneratedConfig.fromJson(Map<String, dynamic> json) => GeneratedConfig(
        id: json['id'] ?? '',
        name: json['name'] ?? '',
        server: json['server'] ?? '',
        port: json['port'] ?? 443,
        sni: json['sni'] ?? '',
        transport: json['transport'] ?? 'h2',
        ipVersion: json['ipVersion'] ?? 'IPv4',
        link: json['link'] ?? '',
        xrayJson: json['xrayJson'] ?? '',
        createdAt: DateTime.tryParse(json['createdAt'] ?? '') ?? DateTime.now(),
      );
}

class MasqueSettings {
  String brandName;
  String transport; // 'h2' or 'h3'
  int count; // 1..10
  String endpointMode;
  String portMode;
  String sni;
  bool randomSni;
  bool includeIpv6;
  bool fragmentMasking;
  String dnsPreset;
  String clientFormat; // 'link' or 'json'

  MasqueSettings({
    this.brandName = 'masoud',
    this.transport = 'h2',
    this.count = 3,
    this.endpointMode = 'range_v4',
    this.portMode = 'all',
    this.sni = 'tgju.org',
    this.randomSni = true,
    this.includeIpv6 = true,
    this.fragmentMasking = true,
    this.dnsPreset = '1.1.1.1,8.8.8.8',
    this.clientFormat = 'link',
  });

  String toSubscriptionBase64(List<GeneratedConfig> configs) {
    final text = configs.map((c) => c.link).join('\n');
    return base64Encode(utf8.encode(text));
  }
}
