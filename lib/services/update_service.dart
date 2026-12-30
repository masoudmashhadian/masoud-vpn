import 'dart:convert';
import 'package:http/http.dart' as http;

class UpdateInfo {
  final String version;
  final String notes;
  final String downloadUrl;
  final String htmlUrl;

  const UpdateInfo({
    required this.version,
    required this.notes,
    required this.downloadUrl,
    required this.htmlUrl,
  });
}

class UpdateService {
  static const String currentVersion = '3.0.0';
  static const String _latestReleaseApi =
      'https://api.github.com/repos/masoudmashhadian/masoud-vpn/releases/latest';

  Future<UpdateInfo?> checkForUpdate() async {
    final res = await http
        .get(
          Uri.parse(_latestReleaseApi),
          headers: {'Accept': 'application/vnd.github+json'},
        )
        .timeout(const Duration(seconds: 12));

    if (res.statusCode != 200) return null;

    final map = jsonDecode(res.body) as Map<String, dynamic>;
    final tagName = (map['tag_name'] ?? '').toString().trim();
    final remoteVer = tagName.replaceFirst(RegExp(r'^v'), '');
    if (remoteVer.isEmpty || !_isNewer(remoteVer, currentVersion)) {
      return null;
    }

    String downloadUrl = (map['html_url'] ?? '').toString();
    final assets = map['assets'];
    if (assets is List) {
      for (final a in assets) {
        if (a is Map<String, dynamic>) {
          final name = (a['name'] ?? '').toString().toLowerCase();
          final url = (a['browser_download_url'] ?? '').toString();
          if (name.endsWith('.apk') && url.isNotEmpty) {
            downloadUrl = url;
            break;
          }
        }
      }
    }

    return UpdateInfo(
      version: tagName,
      notes: (map['body'] ?? 'نسخه جدید با بهبودهای عملکردی و سرعت آماده است.')
          .toString()
          .trim(),
      downloadUrl: downloadUrl,
      htmlUrl: (map['html_url'] ?? '').toString(),
    );
  }

  bool _isNewer(String remote, String local) {
    final rParts =
        remote.split('.').map((e) => int.tryParse(e) ?? 0).toList();
    final lParts = local.split('.').map((e) => int.tryParse(e) ?? 0).toList();
    final maxLen =
        rParts.length > lParts.length ? rParts.length : lParts.length;
    for (int i = 0; i < maxLen; i++) {
      final r = i < rParts.length ? rParts[i] : 0;
      final l = i < lParts.length ? lParts[i] : 0;
      if (r > l) return true;
      if (r < l) return false;
    }
    return false;
  }
}
