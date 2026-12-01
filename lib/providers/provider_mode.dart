import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app_lang.dart';
import '../local_store.dart';
import 'provider_api.dart';
import 'provider_page.dart';

String _t(String en, String ar) => AppLang.t(en, ar);

/// سويتش "أنا / صفحتي" فوق بروفايلي: بيظهر بس لو عندي صفحة مقدّم خدمة متوافق عليها
/// و `providers_profile_switch` = show. وضع "صفحتي" بيعرض صفحة البروفايدر مكان البروفايل.
class ProviderModeGate extends StatefulWidget {
  const ProviderModeGate({super.key, required this.enabled, required this.child});
  final bool enabled;
  final Widget child;
  @override
  State<ProviderModeGate> createState() => _ProviderModeGateState();
}

class _ProviderModeGateState extends State<ProviderModeGate> {
  List<Map<String, dynamic>> _pages = const [];
  String? _sel; // null = أنا
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    ProviderApi.uiVersion.addListener(_onUi);
    _load();
  }

  @override
  void dispose() {
    ProviderApi.uiVersion.removeListener(_onUi);
    super.dispose();
  }

  void _onUi() {
    if (mounted) setState(() {});
  }

  Future<void> _load() async {
    if (!widget.enabled) return;
    try {
      final m = await ProviderApi.my();
      final pages = ((m['pages'] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      final saved = await LocalStore.getStr('prov_mode');
      if (!mounted) return;
      setState(() {
        _pages = pages;
        _sel = pages.any((p) => p['id'] == saved) ? saved : null;
        _ready = true;
      });
    } catch (_) {}
  }

  void _set(String? id) {
    HapticFeedback.selectionClick();
    setState(() => _sel = id);
    LocalStore.setStr('prov_mode', id ?? '');
  }

  Future<void> _pickPage() async {
    if (_pages.length == 1) return _set(_pages.first['id'].toString());
    final id = await showModalBottomSheet<String>(
      context: context,
      useRootNavigator: true,
      backgroundColor: PC.card,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const SizedBox(height: 10),
          Text(_t('Which page?', 'أنهي صفحة؟'), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
          for (final p in _pages)
            ListTile(
              leading: ProviderLogo(
                  logoKey: p['logo_key']?.toString(), icon: (p['type'] as Map?)?['icon']?.toString() ?? '🏟️', size: 36),
              title: Text('${p['name']}', style: const TextStyle(color: Colors.white)),
              subtitle: Text(
                  AppLang.isArabic ? '${(p['type'] as Map?)?['name_ar'] ?? ''}' : '${(p['type'] as Map?)?['name_en'] ?? ''}',
                  style: const TextStyle(color: PC.muted, fontSize: 12)),
              onTap: () => Navigator.pop(c, p['id'].toString()),
            ),
        ]),
      ),
    );
    if (id != null) _set(id);
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled || !_ready || _pages.isEmpty || !ProviderApi.profileSwitch) return widget.child;
    final top = MediaQuery.of(context).padding.top;
    final provider = _sel != null;
    final page = _pages.where((p) => p['id'] == _sel).firstOrNull;
    return Stack(children: [
      Positioned.fill(
        child: provider
            ? ProviderPage(key: ValueKey('pm-$_sel'), id: _sel!, embedded: true, topInset: top + 44)
            : widget.child,
      ),
      Positioned(
        top: top + 8,
        left: 0,
        right: 0,
        child: Center(
          child: Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: .55),
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: Colors.white24),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              _seg(_t('Me', 'أنا'), !provider, () => _set(null)),
              _seg(
                  page == null
                      ? '${_t('My page', 'صفحتي')}${_pages.length > 1 ? ' ▾' : ''}'
                      : '${(page['type'] as Map?)?['icon'] ?? ''} ${_short('${page['name']}')}${_pages.length > 1 ? ' ▾' : ''}',
                  provider,
                  _pickPage),
            ]),
          ),
        ),
      ),
    ]);
  }

  String _short(String s) => s.length > 16 ? '${s.substring(0, 15)}…' : s;

  Widget _seg(String s, bool on, VoidCallback onTap) => GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          decoration: BoxDecoration(color: on ? PC.red : Colors.transparent, borderRadius: BorderRadius.circular(19)),
          child: Text(s, style: TextStyle(color: on ? Colors.white : Colors.white70, fontSize: 12.5, fontWeight: FontWeight.w800)),
        ),
      );
}
