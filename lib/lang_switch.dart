import 'package:flutter/material.dart';

import 'app_lang.dart';

/// زرار اللغة الموحد (الدخول / فوق في الهوم / الإعدادات) — نفس شكل سويتش شاشة START.
/// لغتين = بيل "EN | عربي" (الدوسة بتقلب). أكتر من لغتين = زرار باسم اللغة ▾ بيفتح قايمة.
/// أي اختيار بيقلب التطبيق كله (AppLang.set).
class LangSwitch extends StatelessWidget {
  final VoidCallback? onChanged;
  /// على خلفية فاتحة (الإعدادات) الألوان بتتعكس شوية
  final bool dense;
  const LangSwitch({super.key, this.onChanged, this.dense = false});

  Future<void> _choose(String code) async {
    if (code == AppLang.code) return;
    await AppLang.set(code);
    onChanged?.call();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: AppLang.changes,
      builder: (context, _, __) {
        final langs = AppLang.languages;
        if (langs.length <= 2) return _pill(langs);
        return _menuButton(context, langs);
      },
    );
  }

  BoxDecoration get _box => BoxDecoration(
        color: Colors.black.withOpacity(0.5),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withOpacity(0.18)),
      );

  double get _fs => dense ? 11.5 : 12.5;
  EdgeInsets get _pad => EdgeInsets.symmetric(horizontal: dense ? 11 : 14, vertical: dense ? 5 : 6);

  Widget _pill(List<AppLangInfo> langs) {
    // الإنجليزي على الشمال زي شاشة START
    final order = [...langs]..sort((a, b) => a.code == 'en' ? -1 : (b.code == 'en' ? 1 : 0));
    Widget side(AppLangInfo l) {
      final on = l.code == AppLang.code;
      return Container(
        padding: _pad,
        color: on ? Colors.white : Colors.transparent,
        child: Text(l.label,
            style: TextStyle(color: on ? Colors.black : Colors.white, fontSize: _fs, fontWeight: FontWeight.w800)),
      );
    }

    return Semantics(
      button: true,
      label: 'Language',
      child: GestureDetector(
        onTap: () {
          if (order.length < 2) return;
          final other = order.firstWhere((l) => l.code != AppLang.code, orElse: () => order.first);
          _choose(other.code);
        },
        child: ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: Container(
            decoration: _box,
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: Row(mainAxisSize: MainAxisSize.min, children: [for (final l in order) side(l)]),
            ),
          ),
        ),
      ),
    );
  }

  Widget _menuButton(BuildContext context, List<AppLangInfo> langs) {
    AppLangInfo cur = langs.first;
    for (final l in langs) {
      if (l.code == AppLang.code) cur = l;
    }
    return Semantics(
      button: true,
      label: 'Language',
      child: GestureDetector(
        onTap: () => _openList(context, langs),
        child: Container(
          padding: _pad,
          decoration: _box,
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.language_rounded, color: Colors.white70, size: 14),
            const SizedBox(width: 6),
            Text(cur.name, style: TextStyle(color: Colors.white, fontSize: _fs, fontWeight: FontWeight.w800)),
            const SizedBox(width: 2),
            const Icon(Icons.keyboard_arrow_down_rounded, color: Colors.white70, size: 16),
          ]),
        ),
      ),
    );
  }

  Future<void> _openList(BuildContext context, List<AppLangInfo> langs) async {
    final picked = await showModalBottomSheet<String>(
      context: context,
      useRootNavigator: true,
      useSafeArea: true,
      backgroundColor: const Color(0xFF111114),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const SizedBox(height: 10),
          Container(width: 38, height: 4,
              decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(4))),
          const SizedBox(height: 8),
          Flexible(
            child: ListView(shrinkWrap: true, children: [
              for (final l in langs)
                ListTile(
                  onTap: () => Navigator.of(ctx).pop(l.code),
                  title: Text(l.name,
                      textDirection: l.rtl ? TextDirection.rtl : TextDirection.ltr,
                      style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w700)),
                  trailing: l.code == AppLang.code
                      ? const Icon(Icons.check_rounded, color: Colors.white, size: 20)
                      : null,
                ),
            ]),
          ),
          const SizedBox(height: 8),
        ]),
      ),
    );
    if (picked != null) await _choose(picked);
  }
}
