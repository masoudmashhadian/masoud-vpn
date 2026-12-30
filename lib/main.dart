import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'models/masque_models.dart';
import 'services/masque_service.dart';
import 'services/multi_source_service.dart';
import 'services/update_service.dart';
import 'services/vpn_engine_service.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const MasoudVpnApp());
}

class MasoudVpnApp extends StatelessWidget {
  const MasoudVpnApp({super.key});

  @override
  Widget build(BuildContext context) {
    const bg = Color(0xFF07090D);
    const card = Color(0xFF12151C);
    const primary = Color(0xFF2563EB);

    return MaterialApp(
      title: 'Masoud VPN',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: bg,
        colorScheme: const ColorScheme.dark(
          primary: primary,
          secondary: Color(0xFF00E5FF),
          surface: card,
        ),
        useMaterial3: true,
        cardTheme: CardThemeData(
          color: card,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: const BorderSide(color: Color(0xFF1F2430)),
          ),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: const Color(0xFF0B0E14),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: Color(0xFF232936)),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: Color(0xFF232936)),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: primary, width: 1.5),
          ),
        ),
      ),
      home: const Directionality(
        textDirection: TextDirection.rtl,
        child: HomeShell(),
      ),
    );
  }
}

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  final MasqueService _masqueService = MasqueService();
  final MultiSourceService _multiService = MultiSourceService();
  final UpdateService _updateService = UpdateService();
  final MasqueSettings _settings = MasqueSettings();
  final TextEditingController _brandController =
      TextEditingController(text: 'masoud');
  late final VpnEngineService _vpnEngine;

  int _tabIndex = 0;
  bool _busy = false;
  bool _checkingUpdate = false;
  MasqueKey? _currentKey;
  List<GeneratedConfig> _masqueConfigs = [];
  List<FetchedNode> _nodes = [];
  FetchedNode? _selectedNode;
  String _selectedProtocol = 'ALL';

  @override
  void initState() {
    super.initState();
    _vpnEngine = VpnEngineService(
      onStatusChanged: (_) {
        if (mounted) setState(() {});
      },
    );
    _vpnEngine.init().catchError((_) {});
    _loadSavedData();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkForUpdate(silent: true);
    });
  }

  Future<void> _loadSavedData() async {
    final prefs = await SharedPreferences.getInstance();
    final savedBrand = prefs.getString('brand_name') ?? 'masoud';
    final savedNodesRaw = prefs.getString('saved_nodes');
    final savedConfigsRaw = prefs.getString('saved_configs');
    final savedKeyRaw = prefs.getString('saved_key');
    final allowLan = prefs.getBool('allow_lan') ?? false;

    setState(() {
      _settings.brandName = savedBrand;
      _brandController.text = savedBrand;
      _vpnEngine.allowLan = allowLan;
      if (savedKeyRaw != null) {
        try {
          _currentKey = MasqueKey.fromJson(
            jsonDecode(savedKeyRaw) as Map<String, dynamic>,
            source: 'ذخیره شده',
          );
        } catch (_) {}
      }
      if (savedConfigsRaw != null) {
        try {
          final list = jsonDecode(savedConfigsRaw) as List<dynamic>;
          _masqueConfigs = list
              .map((e) => GeneratedConfig.fromJson(e as Map<String, dynamic>))
              .toList();
        } catch (_) {}
      }
      if (savedNodesRaw != null) {
        try {
          final list = jsonDecode(savedNodesRaw) as List<dynamic>;
          _nodes = list
              .map((e) => FetchedNode.fromJson(e as Map<String, dynamic>))
              .toList();
          if (_nodes.isNotEmpty) _selectedNode = _nodes.first;
        } catch (_) {}
      }
    });
  }

  Future<void> _persistData() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('brand_name', _settings.brandName);
    await prefs.setBool('allow_lan', _vpnEngine.allowLan);
    await prefs.setString(
      'saved_nodes',
      jsonEncode(_nodes.take(120).map((e) => e.toJson()).toList()),
    );
    await prefs.setString(
      'saved_configs',
      jsonEncode(_masqueConfigs.map((e) => e.toJson()).toList()),
    );
    if (_currentKey != null) {
      await prefs.setString('saved_key', jsonEncode(_currentKey!.toJson()));
    }
  }

  Future<void> _checkForUpdate({bool silent = false}) async {
    if (_checkingUpdate) return;
    setState(() => _checkingUpdate = true);
    try {
      final info = await _updateService.checkForUpdate();
      if (!mounted) return;
      if (info != null) {
        showDialog(
          context: context,
          builder: (ctx) => Directionality(
            textDirection: TextDirection.rtl,
            child: AlertDialog(
              backgroundColor: const Color(0xFF12151C),
              title: Row(
                children: [
                  const Icon(Icons.system_update_rounded,
                      color: Color(0xFF2563EB)),
                  const SizedBox(width: 8),
                  Text('نسخه جدید ${info.version}'),
                ],
              ),
              content: SingleChildScrollView(
                child: Text(info.notes,
                    style: const TextStyle(height: 1.5, fontSize: 13)),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('بعداً'),
                ),
                FilledButton.icon(
                  onPressed: () {
                    Navigator.pop(ctx);
                    _openExternalUrl(info.downloadUrl);
                  },
                  icon: const Icon(Icons.download_rounded, size: 18),
                  label: const Text('دانلود مستقیم APK'),
                ),
              ],
            ),
          ),
        );
      } else if (!silent) {
        _showSnack(
            'شما از آخرین نسخه (${UpdateService.currentVersion}) استفاده می‌کنید.');
      }
    } catch (_) {
      if (!silent) _showSnack('خطا در بررسی بروزرسانی', isError: true);
    } finally {
      if (mounted) setState(() => _checkingUpdate = false);
    }
  }

  void _showSnack(String msg, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Directionality(
          textDirection: TextDirection.rtl,
          child: Text(msg),
        ),
        backgroundColor:
            isError ? const Color(0xFFB91C1C) : const Color(0xFF0F766E),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    );
  }

  Future<void> _openExternalUrl(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      _showSnack('امکان باز کردن لینک وجود ندارد', isError: true);
    }
  }

  void _copyText(String text, String message) {
    Clipboard.setData(ClipboardData(text: text));
    _showSnack(message);
  }

  Future<void> _smartAutoConnect() async {
    if (_vpnEngine.isConnected) {
      await _vpnEngine.disconnect();
      _showSnack('اتصال VPN قطع شد');
      return;
    }

    if (_selectedNode != null &&
        VpnEngineService.supportsBuiltInCore(_selectedNode!.uri)) {
      try {
        await _vpnEngine.connect(_selectedNode!.uri,
            remark: _selectedNode!.name);
        _showSnack('در حال اتصال به ${_selectedNode!.name}...');
        return;
      } catch (e) {
        _showSnack(e.toString().replaceFirst('Exception: ', ''), isError: true);
        return;
      }
    }

    setState(() => _busy = true);
    try {
      final fetched = await _multiService.fetchAllAuto(_settings.brandName);
      if (fetched.isEmpty) {
        throw Exception('سروری پیدا نشد');
      }
      setState(() {
        _nodes = fetched;
        _selectedNode = fetched.first;
      });
      await _persistData();
      await _vpnEngine.connect(fetched.first.uri, remark: fetched.first.name);
      _showSnack('در حال اتصال هوشمند به ${fetched.first.name}');
    } catch (e) {
      _showSnack(e.toString().replaceFirst('Exception: ', ''), isError: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _connectNextNode() async {
    if (_nodes.isEmpty) {
      await _smartAutoConnect();
      return;
    }
    final currentIdx =
        _selectedNode == null ? -1 : _nodes.indexOf(_selectedNode!);
    final next = _nodes[(currentIdx + 1) % _nodes.length];
    setState(() => _selectedNode = next);
    try {
      await _vpnEngine.connect(next.uri, remark: next.name);
      _showSnack('تعویض سرور به ${next.name}');
    } catch (e) {
      _showSnack(e.toString().replaceFirst('Exception: ', ''), isError: true);
    }
  }

  Future<void> _openFullTestSheet() async {
    if (_nodes.isEmpty) {
      setState(() => _busy = true);
      try {
        final fetched = await _multiService.fetchAllAuto(_settings.brandName);
        setState(() {
          _nodes = fetched;
          if (_nodes.isNotEmpty) _selectedNode = _nodes.first;
        });
        await _persistData();
      } catch (e) {
        _showSnack(e.toString().replaceFirst('Exception: ', ''), isError: true);
        if (mounted) setState(() => _busy = false);
        return;
      }
      if (mounted) setState(() => _busy = false);
    }

    if (!mounted) return;
    bool cancelled = false;
    final sample = _nodes.take(24).toList();
    final List<FetchedNode> working = [];
    int doneCount = 0;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF0E1117),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) {
          if (doneCount == 0 && !cancelled) {
            Future.microtask(() async {
              for (final n in sample) {
                if (cancelled || !ctx.mounted) break;
                final ms = await _multiService.pingNode(n);
                if (cancelled || !ctx.mounted) break;
                setSheet(() {
                  doneCount++;
                  if (ms != null) {
                    working.add(n);
                    working.sort(
                        (a, b) => (a.pingMs ?? 9999).compareTo(b.pingMs ?? 9999));
                  }
                });
              }
            });
          }

          final progress =
              sample.isEmpty ? 0.0 : doneCount / sample.length.toDouble();

          return Directionality(
            textDirection: TextDirection.rtl,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 42,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.grey.shade700,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Row(
                    children: [
                      Icon(Icons.speed_rounded, color: Color(0xFF2563EB)),
                      SizedBox(width: 8),
                      Text(
                        'تست کامل سرورها',
                        style: TextStyle(
                            fontSize: 18, fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'در حال تست: $doneCount از ${sample.length} انجام شد',
                    style: TextStyle(color: Colors.grey.shade400, fontSize: 13),
                  ),
                  const SizedBox(height: 10),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: LinearProgressIndicator(
                      value: progress,
                      minHeight: 6,
                      backgroundColor: const Color(0xFF1E2430),
                      color: const Color(0xFF2563EB),
                    ),
                  ),
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: () {
                        cancelled = true;
                        Navigator.pop(ctx);
                      },
                      icon: const Icon(Icons.close_rounded, size: 18),
                      label: const Text('بستن'),
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'بهترین راه‌های پیدا شده',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                  ),
                  const SizedBox(height: 8),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 280),
                    child: working.isEmpty
                        ? Center(
                            child: Padding(
                              padding: const EdgeInsets.all(20),
                              child: Text(
                                doneCount < sample.length
                                    ? 'در حال پیدا کردن سریع‌ترین سرور...'
                                    : 'سروری پاسخ نداد؛ دوباره تست کنید.',
                                style: TextStyle(color: Colors.grey.shade400),
                              ),
                            ),
                          )
                        : ListView.builder(
                            shrinkWrap: true,
                            itemCount: working.length,
                            itemBuilder: (_, i) {
                              final n = working[i];
                              return Card(
                                margin: const EdgeInsets.only(bottom: 8),
                                child: ListTile(
                                  leading: CircleAvatar(
                                    backgroundColor: const Color(0xFF1D4ED8)
                                        .withValues(alpha: 0.2),
                                    child: Text(
                                      n.protocol.substring(0, 1),
                                      style: const TextStyle(
                                          color: Color(0xFF60A5FA),
                                          fontWeight: FontWeight.bold),
                                    ),
                                  ),
                                  title: Text(n.name,
                                      style: const TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.bold)),
                                  subtitle: Text(
                                    '${n.pingMs} میلی‌ثانیه • ${n.protocol}',
                                    style: const TextStyle(
                                        color: Colors.greenAccent,
                                        fontSize: 12),
                                  ),
                                  trailing: FilledButton(
                                    onPressed: () async {
                                      cancelled = true;
                                      setState(() => _selectedNode = n);
                                      Navigator.pop(ctx);
                                      await _vpnEngine.connect(n.uri,
                                          remark: n.name);
                                    },
                                    child: const Text('اتصال'),
                                  ),
                                ),
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    ).whenComplete(() => cancelled = true);
  }

  void _openImportDialog() {
    final controller = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          backgroundColor: const Color(0xFF12151C),
          title: const Text('ورود کانفیگ یا لینک سابسکریپشن'),
          content: TextField(
            controller: controller,
            maxLines: 5,
            textDirection: TextDirection.ltr,
            decoration: const InputDecoration(
              hintText:
                  'لینک VLESS / VMess / Trojan / SS یا آدرس Subscription (مثل AVP VPN)...',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('انصراف'),
            ),
            FilledButton(
              onPressed: () async {
                final raw = controller.text.trim();
                if (raw.isEmpty) return;
                Navigator.pop(ctx);
                setState(() => _busy = true);
                try {
                  final imported = raw.startsWith('http://') ||
                          raw.startsWith('https://')
                      ? await _multiService.fetchFromUrl(
                          raw, _settings.brandName,
                          sourceTitle: 'ورودی دستی')
                      : _multiService.parseRawText(raw, _settings.brandName,
                          sourceTitle: 'ورودی دستی');
                  if (imported.isEmpty) {
                    throw Exception('کانفیگ معتبری پیدا نشد.');
                  }
                  setState(() {
                    _nodes = [...imported, ..._nodes];
                    _selectedNode = imported.first;
                  });
                  await _persistData();
                  _showSnack('${imported.length} کانفیگ با موفقیت اضافه شد!');
                } catch (e) {
                  _showSnack(e.toString().replaceFirst('Exception: ', ''),
                      isError: true);
                } finally {
                  if (mounted) setState(() => _busy = false);
                }
              },
              child: const Text('افزودن'),
            ),
          ],
        ),
      ),
    );
  }

  void _showQrModal(String title, String data) {
    showDialog(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: Dialog(
          backgroundColor: const Color(0xFF12151C),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(title,
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.bold)),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: QrImageView(
                    data: data,
                    version: QrVersions.auto,
                    size: 210,
                    backgroundColor: Colors.white,
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () {
                          _copyText(data, 'کپی شد');
                          Navigator.pop(ctx);
                        },
                        icon: const Icon(Icons.copy_rounded, size: 18),
                        label: const Text('کپی'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: () => Share.share(data, subject: title),
                        icon: const Icon(Icons.share_rounded, size: 18),
                        label: const Text('اشتراک'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF07090D),
        elevation: 0,
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: const Color(0xFF2563EB),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(Icons.bolt_rounded,
                  color: Colors.white, size: 20),
            ),
            const SizedBox(width: 10),
            Text(
              '${_settings.brandName.toUpperCase()} VPN',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'ورود کانفیگ / لینک ساب',
            onPressed: _openImportDialog,
            icon: const Icon(Icons.add_rounded, size: 28),
          ),
          const SizedBox(width: 6),
        ],
      ),
      body: Stack(
        children: [
          IndexedStack(
            index: _tabIndex,
            children: [
              _buildHomeTab(),
              _buildFreeSourcesTab(),
              _buildShareTab(),
              _buildSettingsTab(),
            ],
          ),
          // Floating Pill Bottom Navigation Bar (Bridge-style)
          Positioned(
            left: 24,
            right: 24,
            bottom: 16,
            child: Container(
              height: 62,
              decoration: BoxDecoration(
                color: const Color(0xFF141820),
                borderRadius: BorderRadius.circular(32),
                border: Border.all(color: const Color(0xFF252B38)),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.55),
                    blurRadius: 18,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _navPillItem(0, Icons.power_settings_new_rounded),
                  _navPillItem(1, Icons.card_giftcard_rounded),
                  _navPillItem(2, Icons.qr_code_2_rounded),
                  _navPillItem(3, Icons.settings_rounded),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _navPillItem(int idx, IconData icon) {
    final active = _tabIndex == idx;
    return InkWell(
      onTap: () => setState(() => _tabIndex = idx),
      borderRadius: BorderRadius.circular(24),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
        decoration: BoxDecoration(
          color: active ? const Color(0xFF1E3A8A) : Colors.transparent,
          borderRadius: BorderRadius.circular(24),
        ),
        child: Icon(
          icon,
          color: active ? const Color(0xFF60A5FA) : Colors.grey.shade400,
          size: 24,
        ),
      ),
    );
  }

  Widget _buildHomeTab() {
    final connected = _vpnEngine.isConnected;
    final st = _vpnEngine.currentStatus;

    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 20, 18, 100),
      children: [
        // Giant circular Power button
        Center(
          child: GestureDetector(
            onTap: _busy ? null : _smartAutoConnect,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 280),
              width: 170,
              height: 170,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: connected
                    ? const Color(0xFF064E3B)
                    : const Color(0xFF1A1E26),
                border: Border.all(
                  color: connected
                      ? Colors.greenAccent
                      : const Color(0xFF2D3546),
                  width: 3,
                ),
                boxShadow: [
                  BoxShadow(
                    color: (connected
                            ? Colors.greenAccent
                            : const Color(0xFF2563EB))
                        .withValues(alpha: connected ? 0.35 : 0.12),
                    blurRadius: 36,
                    spreadRadius: 4,
                  ),
                ],
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (_busy)
                    const CircularProgressIndicator(color: Color(0xFF60A5FA))
                  else
                    Icon(
                      Icons.power_settings_new_rounded,
                      size: 54,
                      color: connected ? Colors.greenAccent : Colors.white70,
                    ),
                  const SizedBox(height: 8),
                  Text(
                    _busy
                        ? 'در حال آماده...'
                        : (connected ? 'متصل است' : 'اتصال'),
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: connected ? Colors.greenAccent : Colors.white,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 28),

        // Status & Speed Card
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              children: [
                Row(
                  children: [
                    Icon(
                      connected
                          ? Icons.verified_user_rounded
                          : Icons.shield_outlined,
                      color: connected ? Colors.greenAccent : Colors.grey,
                      size: 28,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            connected ? 'متصل و ایمن' : 'وصل نیست',
                            style: const TextStyle(
                                fontSize: 17, fontWeight: FontWeight.bold),
                          ),
                          Text(
                            connected
                                ? (_vpnEngine.activeConfigName ?? 'Masoud VPN')
                                : 'برای اتصال دکمه بالا را بزنید',
                            style: TextStyle(
                                fontSize: 12.5, color: Colors.grey.shade400),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const Divider(height: 28, color: Color(0xFF1F2430)),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    _statCol('دانلود', connected ? '${st.downloadSpeed} B/s' : '-'),
                    _statCol('آپلود', connected ? '${st.uploadSpeed} B/s' : '-'),
                    _statCol('زمان', connected ? st.duration : '-'),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),

        // Active Profile Selector Card
        Card(
          child: ListTile(
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            leading: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFF1D4ED8).withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(14),
              ),
              child: const Icon(Icons.auto_awesome_rounded,
                  color: Color(0xFF60A5FA)),
            ),
            title: Text(
              _selectedNode?.name ?? 'اتصال هوشمند خودکار',
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
              overflow: TextOverflow.ellipsis,
            ),
            subtitle: Text(
              _selectedNode != null
                  ? '${_selectedNode!.protocol}${_selectedNode!.pingMs != null ? ' • ${_selectedNode!.pingMs}ms' : ''}'
                  : 'استخراج و انتخاب سریع‌ترین سرور',
              style: TextStyle(color: Colors.grey.shade400, fontSize: 12),
            ),
            trailing: TextButton(
              onPressed: _connectNextNode,
              child: const Text('سرور بعدی'),
            ),
          ),
        ),
      ],
    );
  }

  Widget _statCol(String label, String value) {
    return Column(
      children: [
        Text(label,
            style: TextStyle(color: Colors.grey.shade500, fontSize: 11.5)),
        const SizedBox(height: 4),
        Text(value,
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
      ],
    );
  }

  Widget _buildFreeSourcesTab() {
    final protocols = [
      ('VLESS', 'سریع‌ترین', Icons.flash_on_rounded, const Color(0xFF2563EB)),
      ('VMESS', 'پایدار', Icons.public_rounded, const Color(0xFF7C3AED)),
      ('TROJAN', 'ضد فیلتر', Icons.security_rounded, const Color(0xFF059669)),
      ('SS', 'سبک و سریع', Icons.bolt_rounded, const Color(0xFFD97706)),
      ('MASQUE', 'WARP رایگان', Icons.cloud_rounded, const Color(0xFFEA580C)),
      ('TOR', 'پل‌های Tor', Icons.shield_moon_rounded, const Color(0xFF9333EA)),
    ];

    final filtered = _selectedProtocol == 'ALL'
        ? _nodes
        : _nodes.where((n) => n.protocol == _selectedProtocol).toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
      children: [
        Card(
          child: ListTile(
            onTap: _smartAutoConnect,
            leading: const Icon(Icons.auto_awesome_rounded,
                color: Color(0xFF60A5FA)),
            title: const Text('اتصال خودکار',
                style: TextStyle(fontWeight: FontWeight.bold)),
            subtitle: const Text('استخراج خودکار و اتصال به بهترین سرور'),
            trailing: const Icon(Icons.chevron_left_rounded),
          ),
        ),
        const SizedBox(height: 10),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: 2.0,
          children: protocols.map((p) {
            final isSel = _selectedProtocol == p.$1;
            return InkWell(
              onTap: () {
                if (p.$1 == 'MASQUE') {
                  setState(() => _tabIndex = 2);
                } else if (p.$1 == 'TOR') {
                  _openExternalUrl('https://seyedng.github.io/TorBridges/');
                } else {
                  setState(() => _selectedProtocol = p.$1);
                }
              },
              borderRadius: BorderRadius.circular(18),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: const Color(0xFF12151C),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: isSel
                        ? const Color(0xFF2563EB)
                        : const Color(0xFF1F2430),
                    width: isSel ? 1.8 : 1,
                  ),
                ),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 17,
                      backgroundColor: p.$4.withValues(alpha: 0.2),
                      child: Icon(p.$3, color: p.$4, size: 19),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(p.$1,
                              style: const TextStyle(
                                  fontWeight: FontWeight.bold, fontSize: 13)),
                          Text(p.$2,
                              style: TextStyle(
                                  color: Colors.grey.shade400, fontSize: 11)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          }).toList(),
        ),
        const SizedBox(height: 12),
        // Full Test Card (Bridge-style)
        Card(
          child: ListTile(
            onTap: _openFullTestSheet,
            leading:
                const Icon(Icons.speed_rounded, color: Color(0xFF60A5FA)),
            title: const Text('تست کامل',
                style: TextStyle(fontWeight: FontWeight.bold)),
            subtitle: const Text(
                'همه سرورها را تست پینگ می‌گیرد و سریع‌ترین را نشان می‌دهد'),
            trailing: const Icon(Icons.chevron_left_rounded),
          ),
        ),
        if (filtered.isNotEmpty) ...[
          const SizedBox(height: 14),
          ...filtered.take(20).map((n) => Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  title: Text(n.name,
                      style: const TextStyle(
                          fontWeight: FontWeight.bold, fontSize: 13)),
                  subtitle: Text(
                    '${n.protocol}${n.pingMs != null ? ' • ${n.pingMs}ms' : ''}',
                    style: TextStyle(color: Colors.grey.shade400, fontSize: 11),
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        icon: const Icon(Icons.qr_code_rounded, size: 20),
                        onPressed: () => _showQrModal(n.name, n.uri),
                      ),
                      FilledButton(
                        onPressed: () async {
                          setState(() => _selectedNode = n);
                          try {
                            await _vpnEngine.connect(n.uri, remark: n.name);
                            setState(() => _tabIndex = 0);
                          } catch (e) {
                            _showSnack(
                                e.toString().replaceFirst('Exception: ', ''),
                                isError: true);
                          }
                        },
                        child: const Text('اتصال'),
                      ),
                    ],
                  ),
                ),
              )),
        ],
      ],
    );
  }

  Widget _buildShareTab() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('تولید و اشتراک‌گذاری WARP MASQUE',
                    style:
                        TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                const SizedBox(height: 10),
                TextField(
                  controller: _brandController,
                  decoration: const InputDecoration(
                    labelText: 'نام اختصاصی روی کانفیگ‌ها',
                    prefixIcon: Icon(Icons.badge_outlined),
                  ),
                  onChanged: (v) {
                    setState(() => _settings.brandName =
                        v.trim().isEmpty ? 'masoud' : v.trim());
                  },
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _busy
                        ? null
                        : () async {
                            setState(() => _busy = true);
                            try {
                              final key = await _masqueService.generateKey();
                              final list = _masqueService.generateConfigs(
                                  key, _settings);
                              setState(() {
                                _currentKey = key;
                                _masqueConfigs = [...list, ..._masqueConfigs];
                              });
                              await _persistData();
                              _showSnack(
                                  '${list.length} کانفیگ MASQUE با نام ${_settings.brandName} ساخته شد');
                            } catch (e) {
                              _showSnack(
                                  e.toString().replaceFirst('Exception: ', ''),
                                  isError: true);
                            } finally {
                              if (mounted) setState(() => _busy = false);
                            }
                          },
                    icon: const Icon(Icons.auto_awesome_rounded),
                    label: Text(
                        _busy ? 'در حال دریافت...' : 'دریافت کلید و ساخت MASQUE'),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        ..._masqueConfigs.map((c) => Card(
              margin: const EdgeInsets.only(bottom: 10),
              child: ListTile(
                title: Text(c.name,
                    style: const TextStyle(
                        fontWeight: FontWeight.bold, fontSize: 13)),
                subtitle: Text('${c.server}:${c.port}',
                    style: TextStyle(color: Colors.grey.shade400, fontSize: 11)),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      icon: const Icon(Icons.qr_code_rounded),
                      onPressed: () => _showQrModal(c.name, c.link),
                    ),
                    IconButton(
                      icon: const Icon(Icons.copy_rounded),
                      onPressed: () => _copyText(c.link, 'کپی شد'),
                    ),
                    IconButton(
                      icon: const Icon(Icons.share_rounded),
                      onPressed: () => Share.share(c.link, subject: c.name),
                    ),
                  ],
                ),
              ),
            )),
      ],
    );
  }

  Widget _buildSettingsTab() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('تنظیمات پیشرفته',
                    style:
                        TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('اشتراک‌گذاری VPN روی هات‌اسپات / وای‌فای'),
                  subtitle: const Text(
                    'باز کردن پورت محلی HTTP: 10809 و SOCKS5: 10808 روی 0.0.0.0',
                    style: TextStyle(fontSize: 11.5),
                  ),
                  value: _vpnEngine.allowLan,
                  onChanged: (v) {
                    setState(() => _vpnEngine.allowLan = v);
                    _persistData();
                  },
                ),
                const Divider(height: 20, color: Color(0xFF1F2430)),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: _checkingUpdate
                        ? null
                        : () => _checkForUpdate(silent: false),
                    icon: const Icon(Icons.system_update_rounded, size: 18),
                    label: Text(_checkingUpdate
                        ? 'در حال بررسی...'
                        : 'بررسی بروزرسانی (نسخه ${UpdateService.currentVersion})'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
