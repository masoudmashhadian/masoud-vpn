import 'package:flutter_v2ray/flutter_v2ray.dart';

class VpnEngineService {
  late final FlutterV2ray _v2ray;
  V2RayStatus currentStatus = V2RayStatus();
  String? activeConfigName;
  bool initialized = false;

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

  Future<void> connect(String shareLink, {String remark = 'Masoud VPN'}) async {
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

    final parsed = FlutterV2ray.parseFromURL(link);
    final configJson = parsed.getFullConfiguration();
    activeConfigName = parsed.remark.isNotEmpty ? parsed.remark : remark;

    await _v2ray.startV2Ray(
      remark: activeConfigName!,
      config: configJson,
      blockedApps: null,
      bypassSubnets: null,
      proxyOnly: false,
    );
  }

  Future<void> disconnect() async {
    if (!initialized) return;
    await _v2ray.stopV2Ray();
    activeConfigName = null;
  }
}
