import 'package:flutter/material.dart';

import 'app_lang.dart';

/// زرار اللغة الموحد في كل التطبيق (owner 4 Dec).
/// - الشكل الأساسي (سويتش lang_picker_style = menu): 🌐 + اللغة الحالية صغيرة (EN / ع)،
///   الدوسة بتفتح قايمة صغيرة تحت الزرار باللغات المتاحة (✓ جنب الحالية). اللغات من الداشبورد.
///   [circle] = دايرة 36 زي 👤 و ؟ في هيدر الفانتازي.
/// - الشكل القديم (lang_picker_style = toggle): بيل "EN | عربي" (لغتين) أو زرار باسم اللغة ▾ (أكتر).
/// أي اختيار بيقلب التطبيق كله (AppLang.set).
class LangSwitch extends StatelessWidget {
  final VoidCallback? onChanged;
  /// أصغر شوية (هيدرات / صفوف الإعدادات)
  final bool dense;
  /// دايرة 36×36 (هيدر الفانتازي)
  final bool circle;
  const LangSwitch({super.key, this.onChanged, this.dense = false, this.circle = false});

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
        if (AppLang.pickerMenu) return Builder(builder: (ctx) => circle ? _circle(ctx, langs) : _chip(ctx, langs));
        if (langs.length <= 2) return _pill(langs);
        return _menuButton(context, langs);
      },
    );
  }

  AppLangInfo _current(List<AppLangInfo> langs) {
    for (final l in langs) {
      if (l.code == AppLang.code) return l;
    }
    return langs.isNotEmpty ? langs.first : const AppLangInfo('en', 'English', false);
  }

  // ── الشكل الجديد: 🌐 EN ────────────────────────────────────────────────
  Widget _chip(BuildContext context, List<AppLangInfo> langs) {
    final cur = _current(langs);
    return Semantics(
      button: true,
      label: 'Language',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _openMenu(context, langs),
        child: Container(
          padding: EdgeInsets.symmetric(horizontal: dense ? 10 : 12, vertical: dense ? 5 : 6),
          decoration: _box,
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.language_rounded, color: Colors.white70, size: dense ? 14 : 15),
            const SizedBox(width: 5),
            Text(cur.short, style: TextStyle(color: Colors.white, fontSize: _fs, fontWeight: FontWeight.w800, height: 1.1)),
          ]),
        ),
      ),
    );
  }

  Widget _circle(BuildContext context, List<AppLangInfo> langs) {
    final cur = _current(langs);
    return Semantics(
      button: true,
      label: 'Language',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _openMenu(context, langs),
        child: Container(
          width: 36, height: 36,
          decoration: BoxDecoration(
            color: const Color(0xFF16161A), shape: BoxShape.circle,
            border: Border.all(color: const Color(0x22FFFFFF)),
          ),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            const Icon(Icons.language_rounded, color: Colors.white70, size: 14),
            Text(cur.short, style: const TextStyle(color: Colors.white, fontSize: 9.5, fontWeight: FontWeight.w900, height: 1.1)),
          ]),
        ),
      ),
    );
  }

  /// قايمة صغيرة هادية تحت الزرار نفسه
  Future<void> _openMenu(BuildContext context, List<AppLangInfo> langs) async {
    final box = context.findRenderObject() as RenderBox?;
    final overlay = Navigator.of(context, rootNavigator: true).overlay?.context.findRenderObject() as RenderBox?;
    if (box == null || overlay == null) return;
    final topLeft = box.localToGlobal(Offset(0, box.size.height + 6), ancestor: overlay);
    final bottomRight = box.localToGlobal(box.size.bottomRight(const Offset(0, 6)), ancestor: overlay);
    final picked = await showMenu<String>(
      context: context,
      useRootNavigator: true,
      position: RelativeRect.fromRect(Rect.fromPoints(topLeft, bottomRight), Offset.zero & overlay.size),
      color: const Color(0xFF16161A),
      elevation: 8,
      constraints: const BoxConstraints(minWidth: 150, maxWidth: 220),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: Color(0x22FFFFFF)),
      ),
      items: [
        for (final l in langs)
          PopupMenuItem<String>(
            value: l.code,
            height: 42,
            child: Row(children: [
              ..._flag(l),
              Expanded(
                child: Text(l.name,
                    textDirection: l.rtl ? TextDirection.rtl : TextDirection.ltr,
                    style: TextStyle(
                        color: l.code == AppLang.code ? Colors.white : Colors.white70,
                        fontSize: 14, fontWeight: l.code == AppLang.code ? FontWeight.w800 : FontWeight.w600)),
              ),
              if (l.code == AppLang.code) const Icon(Icons.check_rounded, color: Colors.white, size: 18),
            ]),
          ),
      ],
    );
    if (picked != null) await _choose(picked);
  }

  /// علم اللغة جوه القايمة بس (الزرار نفسه من غير علم). سويتش lang_menu_flags، واللغة اللي ملهاش علم بتظهر عادي
  List<Widget> _flag(AppLangInfo l) => (!AppLang.menuFlags || l.flag == null)
      ? const <Widget>[]
      : [Text(l.flag!, style: const TextStyle(fontSize: 18, height: 1.1)), const SizedBox(width: 10)];

  // ── الشكل القديم (lang_picker_style = toggle) ─────────────────────────────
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
    final cur = _current(langs);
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
                  leading: _flag(l).isEmpty ? null : _flag(l).first,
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
