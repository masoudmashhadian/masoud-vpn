import 'dart:convert';
import 'package:flutter_v2ray/flutter_v2ray.dart';

class VpnEngineService {
  late final FlutterV2ray _v2ray;
  V2RayStatus currentStatus = V2RayStatus();
  String? activeConfigName;
  bool initialized = false;
  bool allowLan = false;

  void Function(V2RayStatus status)? onStatusChanged;

  VpnEngineService({this.onStatusChanged}) {
    _v2ray = FlutterV2ray(
      onStatusChanged: (status) {
        currentStatus = status;
        onStatusChanged?.call(status);
      },
    );
  }

  Future<void> init() async {
    if (initialized) return;
    await _v2ray.initializeV2Ray(
      notificationIconResourceType: 'mipmap',
      notificationIconResourceName: 'ic_launcher',
    );
    initialized = true;
  }

  bool get isConnected =>
      currentStatus.state.toUpperCase() == 'CONNECTED';

  static bool supportsBuiltInCore(String uri) {
    final lower = uri.trim().toLowerCase();
    return lower.startsWith('vless://') ||
        lower.startsWith('vmess://') ||
        lower.startsWith('trojan://') ||
        lower.startsWith('ss://');
  }

  Future<void> connect(
    String shareLink, {
    String remark = 'Masoud VPN',
    bool? shareOverLan,
  }) async {
    await init();
    final link = shareLink.trim();
    if (!supportsBuiltInCore(link)) {
      throw Exception(
          'هسته داخلی از لینک‌های VLESS / VMess / Trojan / Shadowsocks پشتیبانی می‌کند.');
    }

    final hasPermission = await _v2ray.requestPermission();
    if (!hasPermission) {
      throw Exception('مجوز اتصال VPN توسط سیستم رد شد.');
    }

    final useLan = shareOverLan ?? allowLan;
    final parsed = FlutterV2ray.parseFromURL(link);
    var configJson = parsed.getFullConfiguration();

    if (useLan) {
      configJson = _enableLanSharing(configJson);
    }

    activeConfigName = parsed.remark.isNotEmpty ? parsed.remark : remark;

    await _v2ray.startV2Ray(
      remark: activeConfigName!,
      config: configJson,
      blockedApps: null,
      bypassSubnets: null,
      proxyOnly: false,
    );
  }

  /// Rewrites Xray inbound listeners to 0.0.0.0 so devices on Wi-Fi/Hotspot can connect.
  String _enableLanSharing(String rawJson) {
    try {
      final map = jsonDecode(rawJson) as Map<String, dynamic>;
      final inbounds = map['inbounds'];
      if (inbounds is List) {
        for (final item in inbounds) {
          if (item is Map<String, dynamic>) {
            final proto = (item['protocol'] ?? '').toString().toLowerCase();
            if (proto == 'socks' || proto == 'http' || proto == 'mixed') {
              item['listen'] = '0.0.0.0';
            }
          }
        }
      }
      return jsonEncode(map);
    } catch (_) {
      return rawJson;
    }
  }

  Future<void> disconnect() async {
    if (!initialized) return;
    await _v2ray.stopV2Ray();
    activeConfigName = null;
  }
}
