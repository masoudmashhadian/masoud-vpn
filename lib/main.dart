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
    const bg = Color(0xFF0A0D12);
    const card = Color(0xFF131924);
    const accent = Color(0xFF00E5FF);
    const secondary = Color(0xFF6366F1);

    return MaterialApp(
      title: 'Masoud VPN',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: bg,
        colorScheme: const ColorScheme.dark(
          primary: accent,
          secondary: secondary,
          surface: card,
        ),
        useMaterial3: true,
        cardTheme: CardThemeData(
          color: card,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: const BorderSide(color: Color(0xFF1F2A3C)),
          ),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: const Color(0xFF0E131D),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: Color(0xFF243045)),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: Color(0xFF243045)),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: accent, width: 1.5),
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
  final MasqueService _service = MasqueService();
  final MultiSourceService _multiService = MultiSourceService();
  final UpdateService _updateService = UpdateService();
  final MasqueSettings _settings = MasqueSettings();
  final TextEditingController _brandController =
      TextEditingController(text: 'masoud');
  final TextEditingController _customConfigController = TextEditingController();
  late final VpnEngineService _vpnEngine;

  int _tabIndex = 0;
  bool _loadingKey = false;
  bool _checkingUpdate = false;
  String? _loadingSourceId;
  MasqueKey? _currentKey;
  List<String> _apiStates = ['idle', 'idle', 'idle', 'idle'];
  String _statusMessage = 'آماده استخراج کلید جدید WARP MASQUE';
  bool _statusIsError = false;
  List<GeneratedConfig> _configs = [];
  List<FetchedNode> _fetchedNodes = [];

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
              backgroundColor: const Color(0xFF131924),
              title: Row(
                children: [
                  const Icon(Icons.system_update_rounded,
                      color: Color(0xFF00E5FF)),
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
        _showSnack('شما از آخرین نسخه (${UpdateService.currentVersion}) استفاده می‌کنید.');
      }
    } catch (_) {
      if (!silent) {
        _showSnack('خطا در بررسی بروزرسانی', isError: true);
      }
    } finally {
      if (mounted) setState(() => _checkingUpdate = false);
    }
  }

  Future<void> _loadSavedData() async {
    final prefs = await SharedPreferences.getInstance();
    final savedBrand = prefs.getString('brand_name') ?? 'masoud';
    final savedConfigsRaw = prefs.getString('saved_configs');
    final savedKeyRaw = prefs.getString('saved_key');

    setState(() {
      _settings.brandName = savedBrand;
      _brandController.text = savedBrand;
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
          _configs = list
              .map((e) => GeneratedConfig.fromJson(e as Map<String, dynamic>))
              .toList();
        } catch (_) {}
      }
    });
  }

  Future<void> _persistData() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('brand_name', _settings.brandName);
    await prefs.setString(
      'saved_configs',
      jsonEncode(_configs.map((e) => e.toJson()).toList()),
    );
    if (_currentKey != null) {
      await prefs.setString('saved_key', jsonEncode(_currentKey!.toJson()));
    }
  }

  Future<void> _fetchNewKey() async {
    setState(() {
      _loadingKey = true;
      _apiStates = ['idle', 'idle', 'idle', 'idle'];
      _statusMessage = 'در حال اتصال به سرورهای استخراج کلید...';
      _statusIsError = false;
    });

    try {
      final key = await _service.generateKey(
        onApiStatus: (idx, state) {
          if (!mounted) return;
          setState(() {
            _apiStates[idx] = state;
          });
        },
      );
      setState(() {
        _currentKey = key;
        _statusMessage = 'کلید جدید با موفقیت از ${key.sourceApi} دریافت شد!';
        _statusIsError = false;
      });
      await _persistData();
      _showSnack('کلید WARP MASQUE با موفقیت استخراج شد');
    } catch (e) {
      setState(() {
        _statusMessage = e.toString().replaceFirst('Exception: ', '');
        _statusIsError = true;
      });
      _showSnack(_statusMessage, isError: true);
    } finally {
      if (mounted) setState(() => _loadingKey = false);
    }
  }

  void _openManualJsonDialog() {
    final controller = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          backgroundColor: const Color(0xFF131924),
          title: const Text('ورود دستی کلید JSON'),
          content: TextField(
            controller: controller,
            maxLines: 6,
            textDirection: TextDirection.ltr,
            decoration: const InputDecoration(
              hintText: '{"private_key": "...", "endpoint_pub_key": "...", "ipv4": "..."}',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('انصراف'),
            ),
            FilledButton(
              onPressed: () {
                try {
                  final map = jsonDecode(controller.text.trim())
                      as Map<String, dynamic>;
                  final key = MasqueKey.fromJson(map, source: 'ورود دستی');
                  if (!key.isValid) {
                    throw Exception('فیلدهای کلید ناقص هستند');
                  }
                  setState(() {
                    _currentKey = key;
                    _statusMessage = 'کلید دستی با موفقیت وارد شد!';
                    _statusIsError = false;
                  });
                  _persistData();
                  Navigator.pop(ctx);
                  _showSnack('کلید با موفقیت ثبت شد');
                } catch (e) {
                  _showSnack('فرمت JSON نامعتبر است', isError: true);
                }
              },
              child: const Text('ثبت کلید'),
            ),
          ],
        ),
      ),
    );
  }

  void _generateConfigs() {
    if (_currentKey == null || !_currentKey!.isValid) {
      _showSnack('ابتدا یک کلید WARP MASQUE دریافت کنید', isError: true);
      return;
    }

    final brand = _brandController.text.trim();
    _settings.brandName = brand.isEmpty ? 'masoud' : brand;
    final generated = _service.generateConfigs(_currentKey!, _settings);

    setState(() {
      _configs = [...generated, ..._configs];
      _tabIndex = 2;
    });
    _persistData();
    _showSnack('${generated.length} کانفیگ با نام ${_settings.brandName} ساخته شد!');
  }

  Future<void> _fetchExternalSource(ExternalSource source) async {
    setState(() => _loadingSourceId = source.id);
    try {
      final nodes = await _multiService.fetchFromSource(
        source,
        _brandController.text.trim().isEmpty
            ? 'masoud'
            : _brandController.text.trim(),
      );
      setState(() {
        _fetchedNodes = [
          ...nodes,
          ..._fetchedNodes.where((n) => n.sourceTitle != source.title),
        ];
      });
      _showSnack('${nodes.length} کانفیگ از ${source.title} استخراج شد');
    } catch (e) {
      _showSnack(e.toString().replaceFirst('Exception: ', ''), isError: true);
    } finally {
      if (mounted) setState(() => _loadingSourceId = null);
    }
  }

  Future<void> _connectWithVpnClient(String uri, String name) async {
    if (VpnEngineService.supportsBuiltInCore(uri)) {
      try {
        await _vpnEngine.connect(uri, remark: name);
        _showSnack('در حال اتصال به «$name» از داخل خود اپ...');
        return;
      } catch (e) {
        _showSnack(e.toString().replaceFirst('Exception: ', ''), isError: true);
        return;
      }
    }

    await Clipboard.setData(ClipboardData(text: uri));
    final parsed = Uri.tryParse(uri);
    if (parsed != null && uri.contains('://')) {
      try {
        final ok = await launchUrl(parsed, mode: LaunchMode.externalApplication);
        if (ok) return;
      } catch (_) {}
    }
    _showSnack('لینک «$name» کپی شد؛ در v2rayNG / MahsaNG / Hiddify ایمپورت و متصل شوید.');
  }

  Future<void> _openExternalUrl(String url) async {
    final uri = Uri.parse(url);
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

  void _showSnack(String text, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Directionality(
          textDirection: TextDirection.rtl,
          child: Text(text),
        ),
        backgroundColor:
            isError ? const Color(0xFFB91C1C) : const Color(0xFF0F766E),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  void _showQrModal(GeneratedConfig cfg) {
    final data = _settings.clientFormat == 'json' ? cfg.xrayJson : cfg.link;
    showDialog(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: Dialog(
          backgroundColor: const Color(0xFF131924),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  cfg.name,
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.bold),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: QrImageView(
                    data: data.length > 2200 ? cfg.link : data,
                    version: QrVersions.auto,
                    size: 220,
                    backgroundColor: Colors.white,
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  'اسکن با v2rayNG / MahsaNG / Hiddify / Happ',
                  style: TextStyle(color: Colors.grey.shade400, fontSize: 12),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () {
                          _copyText(cfg.link, 'لینک کانفیگ کپی شد');
                          Navigator.pop(ctx);
                        },
                        icon: const Icon(Icons.copy_rounded, size: 18),
                        label: const Text('کپی لینک'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: () {
                          Share.share(cfg.link, subject: cfg.name);
                        },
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
        backgroundColor: const Color(0xFF0A0D12),
        elevation: 0,
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF00E5FF), Color(0xFF6366F1)],
                ),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(Icons.shield_rounded,
                  color: Colors.black, size: 20),
            ),
            const SizedBox(width: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${_settings.brandName.toUpperCase()} VPN',
                  style: const TextStyle(
                      fontSize: 17, fontWeight: FontWeight.w800),
                ),
                const Text(
                  'MASQUE Generator & Share Hub',
                  style: TextStyle(fontSize: 11, color: Colors.grey),
                ),
              ],
            ),
          ],
        ),
      ),
      body: IndexedStack(
        index: _tabIndex,
        children: [
          _buildGeneratorTab(),
          _buildSourcesTab(),
          _buildConfigsTab(),
          _buildSettingsTab(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        backgroundColor: const Color(0xFF0E131D),
        selectedIndex: _tabIndex,
        onDestinationSelected: (i) => setState(() => _tabIndex = i),
        destinations: [
          const NavigationDestination(
            icon: Icon(Icons.bolt_outlined),
            selectedIcon: Icon(Icons.bolt_rounded),
            label: 'MASQUE',
          ),
          NavigationDestination(
            icon: Badge(
              isLabelVisible: _fetchedNodes.isNotEmpty,
              label: Text('${_fetchedNodes.length}'),
              child: const Icon(Icons.public_outlined),
            ),
            selectedIcon: Badge(
              isLabelVisible: _fetchedNodes.isNotEmpty,
              label: Text('${_fetchedNodes.length}'),
              child: const Icon(Icons.public_rounded),
            ),
            label: 'منابع آماده',
          ),
          NavigationDestination(
            icon: Badge(
              isLabelVisible: _configs.isNotEmpty,
              label: Text('${_configs.length}'),
              child: const Icon(Icons.qr_code_2_outlined),
            ),
            selectedIcon: Badge(
              isLabelVisible: _configs.isNotEmpty,
              label: Text('${_configs.length}'),
              child: const Icon(Icons.qr_code_2_rounded),
            ),
            label: 'کانفیگ‌ها',
          ),
          const NavigationDestination(
            icon: Icon(Icons.tune_outlined),
            selectedIcon: Icon(Icons.tune_rounded),
            label: 'تنظیمات',
          ),
        ],
      ),
    );
  }

  Widget _buildGeneratorTab() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // Step 1: API Key Card
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.vpn_key_rounded,
                        color: Color(0xFF00E5FF), size: 20),
                    SizedBox(width: 8),
                    Text(
                      'مرحله ۱: استخراج کلید WARP MASQUE',
                      style:
                          TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: List.generate(4, (i) {
                    final st = _apiStates[i];
                    Color border = const Color(0xFF243045);
                    Color text = Colors.grey;
                    if (st == 'loading') {
                      border = Colors.amber;
                      text = Colors.amber;
                    } else if (st == 'ok') {
                      border = Colors.greenAccent;
                      text = Colors.greenAccent;
                    } else if (st == 'fail') {
                      border = Colors.redAccent;
                      text = Colors.redAccent;
                    }
                    return Expanded(
                      child: Container(
                        margin: const EdgeInsets.symmetric(horizontal: 3),
                        padding: const EdgeInsets.symmetric(vertical: 7),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: border),
                          color: const Color(0xFF0E131D),
                        ),
                        child: Text(
                          'API ${i + 1}',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: text),
                        ),
                      ),
                    );
                  }),
                ),
                const SizedBox(height: 12),
                Text(
                  _statusMessage,
                  style: TextStyle(
                    fontSize: 12,
                    color: _statusIsError
                        ? Colors.redAccent
                        : (_currentKey != null
                            ? Colors.greenAccent
                            : Colors.grey.shade400),
                  ),
                ),
                if (_currentKey != null) ...[
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0E131D),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('IPv4: ${_currentKey!.ipv4}',
                            style: const TextStyle(
                                fontSize: 11, fontFamily: 'monospace'),
                            textDirection: TextDirection.ltr),
                        if (_currentKey!.ipv6.isNotEmpty)
                          Text('IPv6: ${_currentKey!.ipv6}',
                              style: const TextStyle(
                                  fontSize: 11, fontFamily: 'monospace'),
                              textDirection: TextDirection.ltr),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      flex: 2,
                      child: FilledButton.icon(
                        onPressed: _loadingKey ? null : _fetchNewKey,
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFF00E5FF),
                          foregroundColor: Colors.black,
                          padding: const EdgeInsets.symmetric(vertical: 13),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(13)),
                        ),
                        icon: _loadingKey
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                    strokeWidth: 2, color: Colors.black),
                              )
                            : const Icon(Icons.auto_awesome_rounded),
                        label: Text(
                            _loadingKey ? 'در حال دریافت...' : 'دریافت کلید جدید'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: _openManualJsonDialog,
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 13),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(13)),
                        ),
                        child: const Text('ورود دستی'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),

        // Step 2: Settings Card
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.settings_suggest_rounded,
                        color: Color(0xFF6366F1), size: 20),
                    SizedBox(width: 8),
                    Text(
                      'مرحله ۲: شخصی‌سازی و برندینگ کانفیگ',
                      style:
                          TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _brandController,
                  decoration: const InputDecoration(
                    labelText: 'نام اختصاصی روی کانفیگ‌ها',
                    prefixIcon: Icon(Icons.badge_outlined),
                  ),
                  onChanged: (v) {
                    setState(() {
                      _settings.brandName =
                          v.trim().isEmpty ? 'masoud' : v.trim();
                    });
                  },
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: _choiceChipButton(
                        'H2 (TCP + TLS)',
                        _settings.transport == 'h2',
                        () => setState(() => _settings.transport = 'h2'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _choiceChipButton(
                        'H3 (QUIC)',
                        _settings.transport == 'h3',
                        () => setState(() => _settings.transport = 'h3'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                DropdownButtonFormField<String>(
                  initialValue: _settings.endpointMode,
                  decoration: const InputDecoration(labelText: 'اندپوینت / کشور'),
                  items: MasqueService.endpointOptions.entries
                      .map((e) => DropdownMenuItem(
                            value: e.key,
                            child: Text(
                                '${e.value['flag']} ${e.value['label']}'),
                          ))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setState(() => _settings.endpointMode = v);
                  },
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: _settings.portMode,
                        decoration: const InputDecoration(labelText: 'پورت'),
                        items: [
                          const DropdownMenuItem(
                              value: 'all', child: Text('همه پورت‌ها')),
                          ...MasqueService.defaultPorts.map((p) =>
                              DropdownMenuItem(value: '$p', child: Text('$p'))),
                        ],
                        onChanged: (v) {
                          if (v != null) setState(() => _settings.portMode = v);
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: _settings.sni,
                        decoration: const InputDecoration(labelText: 'SNI'),
                        items: MasqueService.sniList
                            .map((s) => DropdownMenuItem(
                                  value: s,
                                  child: Text(s,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(fontSize: 13)),
                                ))
                            .toList(),
                        onChanged: (v) {
                          if (v != null) setState(() => _settings.sni = v);
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    const Text('تعداد کانفیگ:',
                        style: TextStyle(fontWeight: FontWeight.w600)),
                    Expanded(
                      child: Slider(
                        value: _settings.count.toDouble(),
                        min: 1,
                        max: 10,
                        divisions: 9,
                        label: '${_settings.count}',
                        onChanged: (v) =>
                            setState(() => _settings.count = v.round()),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: const Color(0xFF0E131D),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text('${_settings.count}',
                          style: const TextStyle(fontWeight: FontWeight.bold)),
                    ),
                  ],
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('تغییر تصادفی SNI برای هر نود'),
                  value: _settings.randomSni,
                  onChanged: (v) => setState(() => _settings.randomSni = v),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _generateConfigs,
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF6366F1),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 15),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14)),
                    ),
                    icon: const Icon(Icons.rocket_launch_rounded),
                    label: Text(
                      'ساخت ${_settings.count} کانفیگ با نام ${_settings.brandName}',
                      style: const TextStyle(
                          fontSize: 15, fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _choiceChipButton(String label, bool active, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 11),
        decoration: BoxDecoration(
          color: active ? const Color(0xFF00E5FF) : const Color(0xFF0E131D),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: active ? const Color(0xFF00E5FF) : const Color(0xFF243045),
          ),
        ),
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 13,
            color: active ? Colors.black : Colors.grey.shade300,
          ),
        ),
      ),
    );
  }

  Widget _buildConfigsTab() {
    if (_configs.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.qr_code_2_rounded,
                size: 72, color: Colors.grey.shade700),
            const SizedBox(height: 12),
            const Text('هنوز کانفیگی ساخته نشده است',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            const SizedBox(height: 6),
            Text('از تب تولید، اولین کانفیگ خود را بسازید',
                style: TextStyle(color: Colors.grey.shade400)),
          ],
        ),
      );
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
          child: Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: () {
                    final all = _configs.map((e) => e.link).join('\n');
                    _copyText(all, 'همه ${_configs.length} کانفیگ کپی شدند');
                  },
                  icon: const Icon(Icons.copy_all_rounded, size: 18),
                  label: const Text('کپی همه'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () {
                    final sub = _settings.toSubscriptionBase64(_configs);
                    Share.share(sub, subject: '${_settings.brandName} Sub');
                  },
                  icon: const Icon(Icons.share_rounded, size: 18),
                  label: const Text('اشتراک Base64'),
                ),
              ),
              IconButton(
                tooltip: 'پاک کردن همه',
                onPressed: () {
                  setState(() => _configs.clear());
                  _persistData();
                },
                icon: const Icon(Icons.delete_outline_rounded,
                    color: Colors.redAccent),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: _configs.length,
            itemBuilder: (ctx, i) {
              final cfg = _configs[i];
              return Card(
                margin: const EdgeInsets.only(bottom: 12),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: const Color(0xFF00E5FF)
                                  .withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              cfg.transport.toUpperCase(),
                              style: const TextStyle(
                                color: Color(0xFF00E5FF),
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              cfg.name,
                              style: const TextStyle(
                                  fontWeight: FontWeight.bold, fontSize: 14),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.close_rounded,
                                size: 18, color: Colors.grey),
                            onPressed: () {
                              setState(() => _configs.removeAt(i));
                              _persistData();
                            },
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '${cfg.server}:${cfg.port}  •  SNI: ${cfg.sni}',
                        style: TextStyle(
                            fontSize: 11.5,
                            color: Colors.grey.shade400,
                            fontFamily: 'monospace'),
                        textDirection: TextDirection.ltr,
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: () => _showQrModal(cfg),
                              icon: const Icon(Icons.qr_code_rounded, size: 18),
                              label: const Text('کیوآرکد'),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: () => _copyText(
                                _settings.clientFormat == 'json'
                                    ? cfg.xrayJson
                                    : cfg.link,
                                'کانفیگ ${cfg.name} کپی شد',
                              ),
                              icon: const Icon(Icons.copy_rounded, size: 18),
                              label: const Text('کپی'),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: FilledButton.icon(
                              onPressed: () => Share.share(
                                _settings.clientFormat == 'json'
                                    ? cfg.xrayJson
                                    : cfg.link,
                                subject: cfg.name,
                              ),
                              icon: const Icon(Icons.share_rounded, size: 18),
                              label: const Text('اشتراک'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildSettingsTab() {
    return ListView(
      padding: const EdgeInsets.all(16),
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
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: _settings.clientFormat,
                  decoration:
                      const InputDecoration(labelText: 'فرمت پیش‌فرض خروجی'),
                  items: const [
                    DropdownMenuItem(
                        value: 'link',
                        child: Text('لینک masque:// (پیشنهادی)')),
                    DropdownMenuItem(
                        value: 'json', child: Text('فایل JSON (Xray/v2rayNG)')),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => _settings.clientFormat = v);
                  },
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: _settings.dnsPreset,
                  decoration: const InputDecoration(labelText: 'DNS پیش‌فرض'),
                  items: MasqueService.dnsOptions.entries
                      .map((e) =>
                          DropdownMenuItem(value: e.key, child: Text(e.value)))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setState(() => _settings.dnsPreset = v);
                  },
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('شامل آدرس تونل IPv6'),
                  value: _settings.includeIpv6,
                  onChanged: (v) => setState(() => _settings.includeIpv6 = v),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('فعال‌سازی Fragment Masking'),
                  value: _settings.fragmentMasking,
                  onChanged: (v) =>
                      setState(() => _settings.fragmentMasking = v),
                ),
                const Divider(height: 20),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('اشتراک‌گذاری VPN روی هات‌اسپات / وای‌فای'),
                  subtitle: const Text(
                    'باز کردن پورت‌های محلی (HTTP: 10809 / SOCKS5: 10808) روی 0.0.0.0 تا دستگاه‌های متصل به هات‌اسپات بدون نصب VPN متصل شوند.',
                    style: TextStyle(fontSize: 11.5),
                  ),
                  value: _vpnEngine.allowLan,
                  onChanged: (v) => setState(() => _vpnEngine.allowLan = v),
                ),
                const SizedBox(height: 8),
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
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('درباره Masoud VPN',
                    style:
                        TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                const SizedBox(height: 8),
                Text(
                  'این اپلیکیشن کلیدهای WARP MASQUE را مستقیماً از استخر API مربوط به Masque-Generator استخراج می‌کند و کانفیگ‌ها را با نام اختصاصی شما (${_settings.brandName}) تولید و آماده اشتراک‌گذاری با QR Code و لینک Subscription می‌کند.',
                  style: TextStyle(color: Colors.grey.shade300, height: 1.6),
                ),
                const SizedBox(height: 10),
                Text(
                  'کلاینت‌های سازگار: v2rayNG • MahsaNG • Hiddify • Happ • Shadowrocket • V2Box',
                  style: TextStyle(color: Colors.grey.shade400, fontSize: 12),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSourcesTab() {
    final isConnected = _vpnEngine.isConnected;
    final status = _vpnEngine.currentStatus;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // Live Built-in Xray VPN Card
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      isConnected
                          ? Icons.verified_user_rounded
                          : Icons.shield_outlined,
                      color: isConnected
                          ? Colors.greenAccent
                          : const Color(0xFF00E5FF),
                      size: 22,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        isConnected
                            ? 'متصل (${_vpnEngine.activeConfigName ?? "Masoud VPN"})'
                            : 'اتصال مستقیم VPN (هسته داخلی Xray)',
                        style: const TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 15),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: (isConnected ? Colors.green : Colors.grey)
                            .withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        isConnected ? status.duration : 'قطع',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: isConnected ? Colors.greenAccent : Colors.grey,
                        ),
                      ),
                    ),
                  ],
                ),
                if (isConnected) ...[
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      Text('دانلود: ${status.downloadSpeed} B/s',
                          style: const TextStyle(fontSize: 12)),
                      Text('آپلود: ${status.uploadSpeed} B/s',
                          style: const TextStyle(fontSize: 12)),
                    ],
                  ),
                ],
                const SizedBox(height: 12),
                TextField(
                  controller: _customConfigController,
                  textDirection: TextDirection.ltr,
                  decoration: const InputDecoration(
                    hintText: 'هر لینک VLESS / VMess / Trojan / SS را پیست کنید...',
                    prefixIcon: Icon(Icons.link_rounded),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: () async {
                          if (isConnected) {
                            await _vpnEngine.disconnect();
                            _showSnack('اتصال VPN قطع شد');
                          } else {
                            final raw = _customConfigController.text.trim();
                            if (raw.isEmpty) {
                              _showSnack(
                                  'ابتدا یک لینک کانفیگ وارد یا از پایین انتخاب کنید',
                                  isError: true);
                              return;
                            }
                            await _connectWithVpnClient(raw, 'Masoud Custom');
                          }
                        },
                        style: FilledButton.styleFrom(
                          backgroundColor: isConnected
                              ? Colors.redAccent
                              : const Color(0xFF00E5FF),
                          foregroundColor:
                              isConnected ? Colors.white : Colors.black,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                        ),
                        icon: Icon(isConnected
                            ? Icons.stop_rounded
                            : Icons.power_settings_new_rounded),
                        label: Text(isConnected ? 'قطع اتصال' : 'اتصال مستقیم'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    OutlinedButton.icon(
                      onPressed: () async {
                        final data = await Clipboard.getData('text/plain');
                        if (data?.text != null && data!.text!.isNotEmpty) {
                          _customConfigController.text = data.text!.trim();
                        }
                      },
                      icon: const Icon(Icons.paste_rounded, size: 18),
                      label: const Text('پیست'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.public_rounded,
                        color: Color(0xFF00E5FF), size: 22),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'منابع پرسرعت (ضد فیلتر ایران)',
                        style: TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 15),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  'از هر منبع مستقیم کانفیگ استخراج کنید، با نام ${_settings.brandName} برندینگ کنید و با یک کلیک متصل یا به دیگران ارسال کنید.',
                  style: TextStyle(fontSize: 12, color: Colors.grey.shade400),
                ),
                const SizedBox(height: 12),
                ...MultiSourceService.sources.map((src) {
                  final isLoading = _loadingSourceId == src.id;
                  return Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0E131D),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0xFF243045)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: const Color(0xFF6366F1)
                                    .withValues(alpha: 0.2),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                src.badge,
                                style: const TextStyle(
                                  color: Color(0xFF818CF8),
                                  fontWeight: FontWeight.bold,
                                  fontSize: 11,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                src.title,
                                style: const TextStyle(
                                    fontWeight: FontWeight.bold, fontSize: 14),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          src.subtitle,
                          style: TextStyle(
                              fontSize: 11.5, color: Colors.grey.shade400),
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: FilledButton.icon(
                                onPressed: isLoading
                                    ? null
                                    : () => _fetchExternalSource(src),
                                icon: isLoading
                                    ? const SizedBox(
                                        width: 14,
                                        height: 14,
                                        child: CircularProgressIndicator(
                                            strokeWidth: 2),
                                      )
                                    : const Icon(Icons.download_rounded,
                                        size: 16),
                                label: Text(isLoading
                                    ? 'در حال دریافت...'
                                    : 'استخراج'),
                              ),
                            ),
                            const SizedBox(width: 8),
                            OutlinedButton.icon(
                              onPressed: () => _openExternalUrl(src.url),
                              icon: const Icon(Icons.open_in_new_rounded,
                                  size: 16),
                              label: const Text('باز کردن'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  );
                }),
              ],
            ),
          ),
        ),
        if (_fetchedNodes.isNotEmpty) ...[
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: () {
                    final all = _fetchedNodes.map((n) => n.uri).join('\n');
                    _copyText(
                        all, 'همه ${_fetchedNodes.length} کانفیگ کپی شدند');
                  },
                  icon: const Icon(Icons.copy_all_rounded, size: 18),
                  label: Text('کپی همه (${_fetchedNodes.length})'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () {
                    final b64 = base64Encode(utf8.encode(
                        _fetchedNodes.map((n) => n.uri).join('\n')));
                    Share.share(b64, subject: '${_settings.brandName} Sub');
                  },
                  icon: const Icon(Icons.share_rounded, size: 18),
                  label: const Text('اشتراک Base64'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ..._fetchedNodes.take(40).map((node) => Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 7, vertical: 3),
                            decoration: BoxDecoration(
                              color: const Color(0xFF00E5FF)
                                  .withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(7),
                            ),
                            child: Text(
                              node.protocol,
                              style: const TextStyle(
                                color: Color(0xFF00E5FF),
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              node.name,
                              style: const TextStyle(
                                  fontWeight: FontWeight.bold, fontSize: 13),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: FilledButton.icon(
                              onPressed: () =>
                                  _connectWithVpnClient(node.uri, node.name),
                              style: FilledButton.styleFrom(
                                backgroundColor: const Color(0xFF00E5FF),
                                foregroundColor: Colors.black,
                                padding:
                                    const EdgeInsets.symmetric(vertical: 8),
                              ),
                              icon: const Icon(Icons.power_settings_new_rounded,
                                  size: 16),
                              label: const Text('اتصال',
                                  style: TextStyle(fontSize: 12)),
                            ),
                          ),
                          const SizedBox(width: 6),
                          IconButton(
                            tooltip: 'کیوآرکد',
                            onPressed: () => _showQrModal(GeneratedConfig(
                              id: node.name,
                              name: node.name,
                              server: node.sourceTitle,
                              port: 0,
                              sni: '',
                              transport: node.protocol,
                              ipVersion: '',
                              link: node.uri,
                              xrayJson: node.uri,
                            )),
                            icon: const Icon(Icons.qr_code_rounded, size: 20),
                          ),
                          IconButton(
                            tooltip: 'کپی',
                            onPressed: () =>
                                _copyText(node.uri, 'لینک ${node.name} کپی شد'),
                            icon: const Icon(Icons.copy_rounded, size: 20),
                          ),
                          IconButton(
                            tooltip: 'اشتراک',
                            onPressed: () =>
                                Share.share(node.uri, subject: node.name),
                            icon: const Icon(Icons.share_rounded, size: 20),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              )),
        ],
      ],
    );
  }
}
