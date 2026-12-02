import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../app_lang.dart';
import '../local_store.dart';
import '../motion_kit.dart';
import '../push/push_ask.dart' show PushRemindButton;
import 'level_looks.dart' show ConfettiBit, ConfettiPainter;
import 'profile_trophies.dart';
import 'profile_page.dart' show captureVerifiedLocation;
import 'trophy_cabinet.dart' show debutTrophyArt, profileTrophyArt, ArenaLevel, levelName;

// ═════════════════════════════════════════════════════════════════════════
// First achievement (owner, 28 Nov): the very first squad a user ever saves →
// a celebration ("your first achievement: First round +2 pts") → "See my cabinet" takes him to his profile,
// scrolls to the cabinet, the First round trophy drops onto its shelf, and a card shows the points,
// New n/34 and the glowing "Complete profile" next step (+30 → almost Rookie).
// That first time the complete-profile sheet is NOT shown after the save; from the 2nd save it is (once per round).
// Only once per phone (key first_achv_done); old users (more than one saved round) never see it. Switch profile_first_achv.
// ═════════════════════════════════════════════════════════════════════════

/// The profile page listens: 'first' = scroll to the cabinet and play the first-achievement landing.
class ProfileFocus {
  ProfileFocus._();
  static final ValueNotifier<String?> pending = ValueNotifier<String?>(null);
}

/// After a squad save. Returns true when the first-achievement moment ran (the caller then skips the profile sheet).
/// [beforeShow] runs first when the moment WILL show (owner 2 Dec: the sport question comes right before it).
Future<bool> maybeFirstAchievement(BuildContext context, {VoidCallback? onSeeCabinet, Future<void> Function()? beforeShow}) async {
  try {
    if (await LocalStore.getStr('first_achv_done') != null) return false;
    final sb = Supabase.instance.client;
    final id = await sb.rpc('get_my_iplay_user_id');
    final uid = id is num ? id.toInt() : int.tryParse('$id');
    if (uid == null) return false;
    final t = await ProfileTrophies.load(uid);
    if (t == null) return false;
    final saved = t.savedRounds('LOCAL') + t.savedRounds('WORLD');
    // only the very first saved round; anyone with more history never gets it
    await LocalStore.setStr('first_achv_done', '1');
    if (saved != 1 || !ProfileUi.firstAchv || !context.mounted) return false;
    if (beforeShow != null) {
      await beforeShow();
      if (!context.mounted) return true;
    }
    final go = await showGeneralDialog<bool>(
      context: context,
      useRootNavigator: true,
      barrierDismissible: false,
      barrierLabel: 'first',
      barrierColor: Colors.black.withOpacity(0.9),
      transitionDuration: const Duration(milliseconds: 240),
      pageBuilder: (_, __, ___) => _FirstView(t: t, uid: uid),
    );
    if (go == true) {
      ProfileFocus.pending.value = 'first';
      onSeeCabinet?.call();
    }
    return true;
  } catch (_) {
    return false;
  }
}

class _FirstView extends StatefulWidget {
  const _FirstView({required this.t, required this.uid});
  final ProfileTrophies t;
  final int uid;
  @override
  State<_FirstView> createState() => _FirstViewState();
}

// owner 2 Dec: celebration on top (GW1 ticket, "First round"), and right under it ONE form: "What do your friends
// call you?" · birthday (day / month / year) · governorate by GPS ("Choose my governorate" → country + governorate
// shown locked; the city / district stay on the server only). One save = "Let's go 🔥 · +30". The username is NOT
// asked (stays newbadgerNNNNNNN; server switch profile_complete_username = no). After the save: the shelf
// (GW1 + Complete profile lit), New → Rookie bar and "save next gameweek's team → Rookie". No page jump.
class _FirstViewState extends State<_FirstView> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 2200));
  late final List<ConfettiBit> _bits = List.generate(70, (_) => ConfettiBit(math.Random()));
  late ProfileTrophies _t = widget.t;
  Set<String>? _missing;        // null = loading
  final _name = TextEditingController();
  int? _d, _m, _y;
  String? _gender;              // male | female (asked only when not set yet)
  bool _needGender = false;
  String? _country, _gov;
  bool _govBusy = false, _busy = false, _justDone = false;
  String? _err;

  static const _defaults = {'', 'BDGR Athlete', 'New Badger'};

  @override
  void initState() {
    super.initState();
    _name.addListener(() => setState(() {}));
    _loadMissing();
    Future.delayed(const Duration(milliseconds: 150), () {
      if (!mounted) return;
      _c.forward();
      Buzz.medium();
      Future.delayed(const Duration(milliseconds: 160), Buzz.medium);
    });
  }

  Future<void> _loadMissing() async {
    try {
      final r = await Supabase.instance.client.rpc('my_profile_completeness');
      if (r is Map) {
        final n = '${r['display_name'] ?? ''}'.trim();
        if (!_defaults.contains(n)) _name.text = n;
        _missing = {...((r['missing'] as List?) ?? const []).map((e) => '$e')}..remove('username');
        final g = '${r['gender'] ?? ''}';
        _needGender = g != 'male' && g != 'female';
      }
    } catch (_) {}
    _missing ??= <String>{};
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _c.dispose();
    _name.dispose();
    super.dispose();
  }

  ArenaLevel get _lv {
    final a = ArenaLevel.of(_t, 'LOCAL'), b = ArenaLevel.of(_t, 'WORLD');
    return a.points >= b.points ? a : b;
  }

  bool get _needName => _missing?.contains('name') ?? false;
  bool get _needBirth => _missing?.contains('birth_date') ?? false;
  bool get _needGov => _missing?.contains('governorate') ?? false;
  bool get _formOn => (_missing?.isNotEmpty ?? false) && !_justDone;

  DateTime? get _birth {
    if (_d == null || _m == null || _y == null) return null;
    final dt = DateTime(_y!, _m!, _d!);
    return dt.month == _m ? dt : null;   // 31 Feb → invalid
  }

  bool get _ready =>
      (!_needName || _name.text.trim().isNotEmpty) && (!_needGender || _gender != null) && (!_needBirth || _birth != null) && (!_needGov || _gov != null);

  Future<void> _pickGov() async {
    if (_govBusy) return;
    setState(() { _govBusy = true; _err = null; });
    final r = await captureVerifiedLocation(context);
    if (!mounted) return;
    setState(() {
      _govBusy = false;
      if (r != null && r['governorate'] != null) {
        _gov = '${r['governorate']}';
        final c = '${r['country'] ?? ''}'.trim();
        _country = c.isEmpty ? null : c;
        Buzz.light();
      }
    });
  }

  Future<void> _save() async {
    if (_busy || !_ready) return;
    final p = <String, dynamic>{};
    if (_needName) p['display_name'] = _name.text.trim();
    if (_needGender && _gender != null) p['gender'] = _gender;
    final b = _birth;
    if (_needBirth && b != null) {
      p['birth_date'] = '${b.year.toString().padLeft(4, '0')}-${b.month.toString().padLeft(2, '0')}-${b.day.toString().padLeft(2, '0')}';
    }
    setState(() { _busy = true; _err = null; });
    try {
      if (p.isNotEmpty) await Supabase.instance.client.rpc('account_settings_save', params: {'p': p});
      final n = await ProfileTrophies.load(widget.uid);
      if (!mounted) return;
      if (n != null) _t = n;
      _justDone = true;
      Buzz.medium();
      Future.delayed(const Duration(milliseconds: 140), Buzz.medium);
      setState(() => _busy = false);
    } catch (e) {
      if (!mounted) return;
      final s = e.toString();
      setState(() {
        _busy = false;
        _err = s.contains('birth_date_invalid') ? AppLang.t('You must be 13 or older', 'لازم يكون سنك 13 سنة أو أكتر')
            : s.contains('display_name_too_long') ? AppLang.t('Name is too long (max 50)', 'الاسم طويل (أقصى حاجة 50)')
            : AppLang.t('Could not save, try again', 'ما اتحفظش، جرّب تاني');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final calm = calmMotion(context);
    return Material(
      type: MaterialType.transparency,
      child: Directionality(
        textDirection: AppLang.isArabic ? TextDirection.rtl : TextDirection.ltr,
        child: Stack(children: [
          if (!calm) Positioned.fill(child: IgnorePointer(child: AnimatedBuilder(animation: _c,
              builder: (_, __) => CustomPaint(painter: ConfettiPainter(_bits, ((_c.value - 0.2) / 0.8).clamp(0.0, 1.0).toDouble(),
                  const [Color(0xFFFFD27A), Color(0xFFFF3B3B), Colors.white, Color(0xFFC97B45)]))))),
          SafeArea(child: Center(child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(20, 18, 20, 18 + MediaQuery.of(context).viewInsets.bottom),
            child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 400), child: Column(mainAxisSize: MainAxisSize.min, children: [
              _hero(calm),
              const SizedBox(height: 16),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 350),
                child: _missing == null
                    ? const SizedBox(height: 60, child: Center(child: SizedBox(width: 20, height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white38))))
                    : _formOn ? _form() : _after(),
              ),
            ])),
          ))),
        ]),
      ),
    );
  }

  Widget _hero(bool calm) => Column(children: [
        AnimatedBuilder(
          animation: _c,
          builder: (_, child) {
            final v = calm ? 1.0 : Curves.elasticOut.transform((_c.value / 0.6).clamp(0.0, 1.0).toDouble());
            final glow = calm ? 0.6 : _c.value.clamp(0.0, 1.0).toDouble();
            return Stack(alignment: Alignment.center, children: [
              Container(width: 170, height: 170, decoration: BoxDecoration(shape: BoxShape.circle, gradient: RadialGradient(
                  colors: [const Color(0xFFFFD27A).withValues(alpha: 0.33 * glow), const Color(0x00FFD27A)]))),
              Transform.scale(scale: 0.3 + 0.7 * v, child: child),
            ]);
          },
          child: debutTrophyArt(84),
        ),
        Text(_justDone ? '+${ProfileUi.levelPts['profile'] ?? 30} POINTS' : AppLang.t('YOUR FIRST ACHIEVEMENT', 'أول إنجاز ليك'),
            style: const TextStyle(color: Color(0xFFFFD27A), fontSize: 11.5, letterSpacing: 3, fontWeight: FontWeight.w800)),
        const SizedBox(height: 4),
        Text(_justDone ? AppLang.t('Your profile lit up ✨', 'البروفايل نوّر ✨') : 'First round 🎉',
            style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w900)),
      ]);

  // ── the form ──────────────────────────────────────────────────────────────
  Widget _form() {
    final prof = ProfileUi.levelPts['profile'] ?? 30;
    return Container(
      key: const ValueKey('form'),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      decoration: BoxDecoration(color: const Color(0xFF17181D), borderRadius: BorderRadius.circular(22),
          border: Border.all(color: const Color(0xFF26272D))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (_needName) ...[
          _label(AppLang.t('What do people call you? 😎', 'بتحب الناس تندهلك بإيه؟ 😎')),
          TextField(
            controller: _name, maxLength: 50, textInputAction: TextInputAction.done,
            style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w700),
            decoration: _deco(AppLang.t('The name your friends call you', 'الاسم اللي صحابك بيندهولك بيه'), focus: true),
          ),
          const SizedBox(height: 12),
        ],
        if (_needGender) ...[
          Row(children: [
            Expanded(child: _genderPill('male', AppLang.t('Boy', 'ولد'))),
            const SizedBox(width: 8),
            Expanded(child: _genderPill('female', AppLang.t('Girl', 'بنت'))),
          ]),
          const SizedBox(height: 14),
        ],
        if (_needBirth) ...[
          _label(AppLang.t('Your birthday 🎂', 'عيد ميلادك 🎂')),
          Row(children: [
            Expanded(flex: 3, child: _drop<int>(AppLang.t('Day', 'اليوم'), _d, [for (var i = 1; i <= 31; i++) i], (v) => '$v',
                (v) => setState(() => _d = v))),
            const SizedBox(width: 7),
            Expanded(flex: 4, child: _drop<int>(AppLang.t('Month', 'الشهر'), _m, [for (var i = 1; i <= 12; i++) i], _monthName,
                (v) => setState(() => _m = v))),
            const SizedBox(width: 7),
            Expanded(flex: 3, child: _drop<int>(AppLang.t('Year', 'السنة'), _y,
                [for (var y = DateTime.now().year - 13; y >= 1930; y--) y], (v) => '$v', (v) => setState(() => _y = v))),
          ]),
          const SizedBox(height: 14),
        ],
        if (_needGov) ...[
          _label(AppLang.t('Your governorate 📍', 'محافظتك 📍')),
          if (_gov == null)
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _pickGov,
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 14),
                decoration: BoxDecoration(color: const Color(0xFF1E1F25), borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xAAFFD27A), width: 1.4)),
                child: Center(child: _govBusy
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFFFFD27A)))
                    : Text(AppLang.t('📍 Choose my governorate', '📍 اختار محافظتي'),
                        style: const TextStyle(color: Color(0xFFFFD27A), fontSize: 15, fontWeight: FontWeight.w800))),
              ),
            )
          else ...[
            Row(children: [
              Expanded(child: _locked(AppLang.t('Country', 'البلد'), _countryLabel(_country))),
              const SizedBox(width: 7),
              Expanded(child: _locked(AppLang.t('Governorate', 'المحافظة'), _gov!)),
            ]),
            const SizedBox(height: 5),
            Text(AppLang.t('Set by GPS so the ranking stays fair', 'اتحددت بالـ GPS علشان الترتيب يبقى عادل'),
                style: const TextStyle(color: Colors.white38, fontSize: 11.5)),
          ],
          const SizedBox(height: 14),
        ],
        if (_err != null) Padding(padding: const EdgeInsets.only(bottom: 8),
            child: Text(_err!, style: const TextStyle(color: Color(0xFFFF6B6B), fontSize: 13))),
        AnimatedOpacity(
          duration: const Duration(milliseconds: 200),
          opacity: _ready ? 1 : 0.4,
          child: FilledButton(
            onPressed: _ready && !_busy ? _save : null,
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFFFF1F1F), foregroundColor: Colors.white,
                disabledBackgroundColor: const Color(0xFFFF1F1F), disabledForegroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13))),
            child: _busy
                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                : Text(AppLang.t("Let's go 🔥 · +$prof points", 'يلا 🔥 · +$prof نقطة'),
                    style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
          ),
        ),
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(false),
          child: Text(AppLang.t('Later', 'بعدين'), style: const TextStyle(color: Colors.white38)),
        ),
      ]),
    );
  }

  Widget _genderPill(String v, String label) {
    final on = _gender == v;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () { Buzz.tap(); setState(() => _gender = v); },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: on ? const Color(0xFF3A1414) : const Color(0xFF1E1F25),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: on ? const Color(0xFFFF3B3B) : const Color(0xFF33343B), width: 1.4),
        ),
        child: Center(child: Text(label, style: TextStyle(color: on ? Colors.white : Colors.white60,
            fontSize: 15, fontWeight: FontWeight.w800))),
      ),
    );
  }

  String _monthName(int m) => AppLang.isArabic
      ? const ['يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو', 'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر'][m - 1]
      : const ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'][m - 1];

  String _countryLabel(String? c) {
    if (c == null || c.toLowerCase() == 'egypt') return AppLang.t('🇪🇬 Egypt', '🇪🇬 مصر');
    return c;
  }

  Widget _label(String s) => Padding(padding: const EdgeInsets.only(bottom: 7),
      child: Text(s, style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w800)));

  InputDecoration _deco(String hint, {bool focus = false}) => InputDecoration(
        hintText: hint, counterText: '',
        hintStyle: const TextStyle(color: Colors.white30, fontSize: 13.5, fontWeight: FontWeight.w500),
        filled: true, fillColor: const Color(0xFF1E1F25), isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: Color(0xFF33343B), width: 1.4)),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: Color(0xFFFF3B3B), width: 1.5)),
      );

  Widget _drop<T>(String hint, T? value, List<T> items, String Function(T) label, ValueChanged<T?> onChanged) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(color: const Color(0xFF1E1F25), borderRadius: BorderRadius.circular(12),
            border: Border.all(color: value != null ? const Color(0x88FFFFFF) : const Color(0xFF33343B), width: 1.2)),
        child: DropdownButtonHideUnderline(child: DropdownButton<T>(
          value: value, isExpanded: true, isDense: false, menuMaxHeight: 320,
          dropdownColor: const Color(0xFF202127), iconSize: 18, iconEnabledColor: Colors.white38,
          hint: Center(child: Text(hint, style: const TextStyle(color: Colors.white38, fontSize: 13.5))),
          style: const TextStyle(color: Colors.white, fontSize: 14.5, fontWeight: FontWeight.w700),
          items: [for (final i in items) DropdownMenuItem<T>(value: i, child: Center(child: Text(label(i))))],
          onChanged: onChanged,
        )),
      );

  Widget _locked(String label, String value) => Container(
        padding: const EdgeInsets.fromLTRB(11, 8, 11, 9),
        decoration: BoxDecoration(color: const Color(0xFF16261C), borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0x552ECC71))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('🔒 $label', style: const TextStyle(color: Color(0xFF7FBF95), fontSize: 10.5)),
          const SizedBox(height: 2),
          Text(value, maxLines: 1, overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Colors.white, fontSize: 14.5, fontWeight: FontWeight.w800)),
        ]),
      );

  // ── after the save (or a profile that was already complete) ─────────────────
  Widget _after() {
    final pts = ProfileUi.levelPts['round'] ?? 2;
    final prof = ProfileUi.levelPts['profile'] ?? 30;
    final done = _t.profileComplete;
    final lv = _lv;
    final next = lv.next;
    final nextName = levelName(lv.level + 1);
    final frac = next == null ? 1.0 : ((lv.points - lv.floor) / (next - lv.floor)).clamp(0.0, 1.0).toDouble();
    String hint = '';
    if (next != null) {
      final need = next - lv.points;
      hint = need <= pts
          ? AppLang.t("Save next gameweek's team → you become $nextName 🔥", 'احفظ فريق الجولة الجاية ← تبقى $nextName 🔥')
          : AppLang.t('$need pts to $nextName · save your team every gameweek 🔥', 'فاضل $need نقطة لـ $nextName · احفظ فريقك كل جولة 🔥');
    }
    return Column(key: const ValueKey('after'), crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(
        padding: const EdgeInsets.fromLTRB(10, 12, 10, 10),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFF2E2F36)),
          gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter,
              colors: [Color(0xFF22232A), Color(0xFF18191E)]),
        ),
        child: Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
          _item(debutTrophyArt(58), 'First round', '+$pts ✓', true),
          _item(TweenAnimationBuilder<double>(
            tween: Tween(begin: _justDone ? 0.3 : 1, end: 1), duration: const Duration(milliseconds: 900), curve: Curves.elasticOut,
            builder: (_, v, child) => Transform.scale(scale: v, child: child),
            child: profileTrophyArt(58, lit: done),
          ), AppLang.t('Complete profile', 'بروفايل كامل'), done ? '+$prof ✓' : '+$prof 🔒', done),
        ]),
      ),
      const SizedBox(height: 10),
      Container(
        padding: const EdgeInsets.fromLTRB(12, 11, 12, 11),
        decoration: BoxDecoration(color: const Color(0xFF1C1D23), borderRadius: BorderRadius.circular(14)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Text(lv.name, style: const TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.w800)),
            const Spacer(),
            if (next != null) Text('${lv.points} / $next → $nextName',
                style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w800)),
          ]),
          const SizedBox(height: 7),
          ClipRRect(borderRadius: BorderRadius.circular(5), child: SizedBox(height: 9,
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: _justDone ? 0.05 : 0, end: frac), duration: const Duration(milliseconds: 1400), curve: Curves.easeOutCubic,
              builder: (_, f, __) => Stack(children: [
                Container(color: Colors.white10),
                FractionallySizedBox(widthFactor: f, child: Container(decoration: const BoxDecoration(
                    gradient: LinearGradient(colors: [Color(0xFFFF3B3B), Color(0xFFFFD27A)])))),
              ]),
            ))),
          if (hint.isNotEmpty) ...[
            const SizedBox(height: 7),
            Text(hint, style: const TextStyle(color: Color(0xFFFFD27A), fontSize: 12.5, fontWeight: FontWeight.w700, height: 1.35)),
          ],
        ]),
      ),
      const SizedBox(height: 16),
      FilledButton(
        onPressed: () => Navigator.of(context).pop(false),
        style: FilledButton.styleFrom(backgroundColor: const Color(0xFFFF1F1F), foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 14),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13))),
        child: Text(AppLang.t('Great 💪', 'تمام 💪'), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
      ),
      const SizedBox(height: 8),
      OutlinedButton(
        onPressed: () => Navigator.of(context).pop(true),
        style: OutlinedButton.styleFrom(foregroundColor: Colors.white70, side: const BorderSide(color: Color(0xFF3A3B42)),
            padding: const EdgeInsets.symmetric(vertical: 12),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13))),
        child: Text(AppLang.t('See my profile', 'شوف بروفايلي')),
      ),
      // owner 28 Nov: the notification permission is offered here (first save), not at app open
      const PushRemindButton(),
    ]);
  }

  Widget _item(Widget art, String label, String pts, bool lit) => SizedBox(width: 110, child: Column(children: [
        SizedBox(height: 80, child: Center(child: art)),
        const SizedBox(height: 4),
        Text(label, textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis,
            style: TextStyle(color: lit ? Colors.white : Colors.white54, fontSize: 12, fontWeight: FontWeight.w700)),
        Text(pts, style: TextStyle(color: lit ? const Color(0xFFFFD27A) : Colors.white38, fontSize: 12, fontWeight: FontWeight.w800)),
      ]));
}

/// The card above the cabinet on that first visit: points, New n/34 bar, and the next step (complete profile +30).
class FirstAchievementCard extends StatelessWidget {
  const FirstAchievementCard({super.key, required this.t, this.onCompleteProfile, this.onClose});
  final ProfileTrophies t;
  final VoidCallback? onCompleteProfile;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final a = ArenaLevel.of(t, 'LOCAL'), b = ArenaLevel.of(t, 'WORLD');
    final lv = a.points >= b.points ? a : b;
    final next = lv.next;
    final prof = ProfileUi.levelPts['profile'] ?? 30;
    final rnd = ProfileUi.levelPts['round'] ?? 2;
    final after = lv.points + (t.profileComplete ? 0 : prof);
    final frac = next == null ? 1.0 : ((lv.points - lv.floor) / (next - lv.floor)).clamp(0.0, 1.0).toDouble();
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0x88FFD27A)),
        gradient: const LinearGradient(colors: [Color(0xFF2A2210), Color(0xF016171B)]),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          const Text('🎉', style: TextStyle(fontSize: 18)),
          const SizedBox(width: 8),
          Expanded(child: Text(AppLang.t('First round · +$rnd points', 'First round · +$rnd نقطة'),
              style: const TextStyle(color: Colors.white, fontSize: 14.5, fontWeight: FontWeight.w900))),
          if (onClose != null) GestureDetector(onTap: onClose, child: const Icon(Icons.close, color: Colors.white38, size: 18)),
        ]),
        const SizedBox(height: 10),
        Row(children: [
          Text(lv.name, style: const TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.w800)),
          const SizedBox(width: 8),
          Expanded(child: ClipRRect(borderRadius: BorderRadius.circular(4), child: SizedBox(height: 7,
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: frac), duration: const Duration(milliseconds: 1400), curve: Curves.easeOutCubic,
              builder: (_, f, __) => Stack(children: [
                Container(color: Colors.white10),
                FractionallySizedBox(widthFactor: f, child: Container(decoration: const BoxDecoration(
                    gradient: LinearGradient(colors: [Color(0xFFC97B45), Color(0xFFFFD27A)])))),
              ]),
            )))),
          const SizedBox(width: 8),
          if (next != null) Text('${lv.points}/$next', style: const TextStyle(color: Colors.white54, fontSize: 12, fontWeight: FontWeight.w800)),
        ]),
        if (!t.profileComplete && next != null && onCompleteProfile != null) ...[
          const SizedBox(height: 12),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onCompleteProfile,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(color: const Color(0x22FFD27A), borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xAAFFD27A))),
              child: Row(children: [
                const Text('🎯', style: TextStyle(fontSize: 16)),
                const SizedBox(width: 8),
                Expanded(child: Text(after >= next
                    ? AppLang.t('Complete your profile: +$prof → you become ${levelName(lv.level + 1)}!',
                        'كمّل بروفايلك: +$prof ← هتبقى ${levelName(lv.level + 1)}!')
                    : AppLang.t('Complete your profile: +$prof → $after/$next, almost ${levelName(lv.level + 1)}',
                        'كمّل بروفايلك: +$prof ← $after/$next، قربت جداً من ${levelName(lv.level + 1)}'),
                    style: const TextStyle(color: Color(0xFFFFD27A), fontSize: 12.5, fontWeight: FontWeight.w800, height: 1.3))),
                const Icon(Icons.chevron_right, color: Color(0xFFFFD27A)),
              ]),
            ),
          ),
        ],
      ]),
    );
  }
}
