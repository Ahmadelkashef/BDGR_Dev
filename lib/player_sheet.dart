// Player sheet v2 ("fade", owner 2 Dec 2026): the same sheet wherever a player is tapped.
// Club colour background, the player picture fading into it, big name behind, 3 numbers.
// In the picker: "Pick ✓" + "Details"; everywhere else: "Details" only.
// Details = a full page (pick %, points per round, season stats, round by round, next match, value).
// Switch: app_settings.fantasy_player_sheet = old | fade (via fantasy_app_config.player_sheet).
// Data: fantasy_player_card(player) — one call, cached per app run (5 min).
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'app_lang.dart';
import 'media_cache.dart';
import 'safe_svg.dart';
import 'team_initials_crest.dart';

class PlayerSheet {
  static bool on = false;
  static final Map<String, (DateTime, Map<String, dynamic>)> _cache = {};

  static Future<Map<String, dynamic>?> load(String id) async {
    final c = _cache[id];
    if (c != null && DateTime.now().difference(c.$1).inMinutes < 5) return c.$2;
    try {
      final r = await Supabase.instance.client.rpc('fantasy_player_card', params: {'p_player': id});
      if (r is Map) {
        final m = Map<String, dynamic>.from(r);
        _cache[id] = (DateTime.now(), m);
        return m;
      }
    } catch (_) {}
    return null;
  }
}

String _t(String en, String ar) => AppLang.isArabic ? ar : en;
const _red = Color(0xFFE53935);
const _pageBg = Color(0xFF0D0E12);

Color? _hex(Object? v) {
  final s = (v as String?)?.replaceAll('#', '');
  if (s == null || s.length != 6) return null;
  final n = int.tryParse(s, radix: 16);
  return n == null ? null : Color(0xFF000000 | n);
}

class _Look {
  final Color base;
  final bool light;
  _Look(Color? c) : base = c ?? const Color(0xFF2A2C33), light = (c ?? const Color(0xFF2A2C33)).computeLuminance() > 0.6;
  Color get fg => light ? const Color(0xFF121318) : Colors.white;
  Color get mid => light ? Color.lerp(base, Colors.black, 0.12)! : Color.lerp(base, Colors.black, 0.35)!;
  Color get deep => light ? Color.lerp(base, Colors.black, 0.25)! : Color.lerp(base, Colors.black, 0.72)!;
  Gradient get bg => RadialGradient(center: const Alignment(0, -0.35), radius: 1.1, colors: [base, mid, deep], stops: const [0, 0.55, 1]);
}

/// Shows the fade sheet. [fallback] = what to draw when there is no picture (the club shirt).
Future<void> showPlayerSheet(BuildContext context, {
  required String playerId, required String nameEn, required String nameAr,
  String? teamEn, String? teamAr, String? posLabel, String? imageUrl, Widget? fallback,
  VoidCallback? onPick, String? pickLabel,
}) {
  HapticFeedback.selectionClick();
  return showModalBottomSheet<void>(
    context: context, useRootNavigator: true, isScrollControlled: true, useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => FractionallySizedBox(heightFactor: 0.92, child: _PlayerFadeSheet(
      id: playerId, nameEn: nameEn, nameAr: nameAr, teamEn: teamEn, teamAr: teamAr, posLabel: posLabel,
      imageUrl: imageUrl, fallback: fallback, onPick: onPick, pickLabel: pickLabel)));
}

String _surname(String n) {
  final w = n.trim().split(RegExp(r'\s+'));
  return (w.length > 1 ? w.sublist(1).join(' ') : w.first).toUpperCase();
}

String _eur(num v) {
  if (v >= 1e6) { final m = v / 1e6; return '€${m == m.roundToDouble() ? m.toStringAsFixed(0) : m.toStringAsFixed(1)}M'; }
  return '€${(v / 1e3).round()}K';
}

String _egp(num v) {
  if (v >= 1e9) return AppLang.tr('player.look.b_egp', '≈ {a1}B EGP', '≈ {a1} مليار جنيه', {'a1': (v / 1e9).toStringAsFixed(1)});
  if (v >= 1e6) return AppLang.tr('player.look.m_egp', '≈ {a1}M EGP', '≈ {a1} مليون جنيه', {'a1': (v / 1e6).round()});
  return AppLang.tr('player.look.k_egp', '≈ {a1}K EGP', '≈ {a1} ألف جنيه', {'a1': (v / 1e3).round()});
}

String _pct(num? v) => v == null ? '—' : '${v == v.roundToDouble() ? v.toInt() : v.toStringAsFixed(1)}%';

/// numbers computed from fantasy_player_card
class _Stats {
  final Map<String, dynamic> d;
  _Stats(this.d);
  List<Map<String, dynamic>> get rounds => [for (final r in (d['rounds'] as List? ?? const [])) Map<String, dynamic>.from(r as Map)];
  List<Map<String, dynamic>> get done => rounds.where((r) => r['finished'] == true).toList();
  Map<String, dynamic>? get cur => rounds.isEmpty ? null : rounds.last;
  Map<String, dynamic>? get prev => rounds.length < 2 ? null : rounds[rounds.length - 2];
  List<Map<String, dynamic>> get matches => [for (final r in done) for (final m in (r['matches'] as List? ?? const [])) if ((m as Map)['finished'] == true) Map<String, dynamic>.from(m)];
  int sumOf(String k) => matches.fold(0, (a, m) => a + (m[k] is bool ? ((m[k] as bool) ? 1 : 0) : ((m[k] as num?)?.toInt() ?? 0)));
  int get points => done.fold(0, (a, r) => a + ((r['pts'] as num?)?.toInt() ?? 0));
  int get best => done.fold(0, (a, r) => ((r['pts'] as num?)?.toInt() ?? 0) > a ? (r['pts'] as num).toInt() : a);
  int get playedMatches => matches.where((m) => m['played'] == true).length;
  Map<String, dynamic> get player => Map<String, dynamic>.from(d['player'] as Map? ?? const {});
  Map<String, dynamic>? get team => d['team'] == null ? null : Map<String, dynamic>.from(d['team'] as Map);
}

Widget _crest(Map? t, {double size = 30}) {
  final logo = t?['logo'] as String?;
  final name = t?['name_en'] as String?;
  Widget ini() => TeamInitialsCrest(name: name, size: size);
  if (logo == null || logo.isEmpty) return ini();
  if (logo.toLowerCase().contains('.svg')) return SizedBox(width: size, height: size, child: SafeSvgNet(logo, width: size, height: size, placeholder: ini()));
  return SizedBox(width: size, height: size, child: Image(image: MediaCache.image(logo), fit: BoxFit.contain, errorBuilder: (_, __, ___) => ini()));
}

Widget _fadeImage(String? url, Widget? fallback, {Alignment align = const Alignment(0, -0.7)}) {
  if (url == null || url.isEmpty) return Align(alignment: const Alignment(0, -0.2), child: FractionallySizedBox(widthFactor: 0.6, child: fallback ?? const SizedBox()));
  return ShaderMask(
    blendMode: BlendMode.dstIn,
    shaderCallback: (r) => const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter,
      colors: [Colors.white, Colors.white, Colors.transparent], stops: [0, 0.45, 0.9]).createShader(r),
    child: ShaderMask(
      blendMode: BlendMode.dstIn,
      shaderCallback: (r) => const LinearGradient(colors: [Colors.transparent, Colors.white, Colors.white, Colors.transparent],
        stops: [0, 0.2, 0.8, 1]).createShader(r),
      child: SizedBox.expand(child: Image(image: ResizeImage(MediaCache.image(url), width: 900), fit: BoxFit.cover, alignment: align,
        errorBuilder: (_, __, ___) => Align(alignment: const Alignment(0, -0.2), child: FractionallySizedBox(widthFactor: 0.6, child: fallback ?? const SizedBox()))))));
}

class _PlayerFadeSheet extends StatefulWidget {
  final String id, nameEn, nameAr;
  final String? teamEn, teamAr, posLabel, imageUrl, pickLabel;
  final Widget? fallback;
  final VoidCallback? onPick;
  const _PlayerFadeSheet({required this.id, required this.nameEn, required this.nameAr, this.teamEn, this.teamAr,
    this.posLabel, this.imageUrl, this.fallback, this.onPick, this.pickLabel});
  @override
  State<_PlayerFadeSheet> createState() => _PlayerFadeSheetState();
}

class _PlayerFadeSheetState extends State<_PlayerFadeSheet> {
  Map<String, dynamic>? _d;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    PlayerSheet.load(widget.id).then((d) { if (mounted) setState(() { _d = d; _failed = d == null; }); });
  }

  @override
  Widget build(BuildContext context) {
    final s = _d == null ? null : _Stats(_d!);
    final look = _Look(_hex(s?.team?['color']));
    final fg = look.fg;
    final img = (s?.player['image'] as String?) ?? (s?.player['headshot'] as String?) ?? widget.imageUrl;
    final name = AppLang.isArabic ? widget.nameAr : widget.nameEn;
    final team = AppLang.isArabic ? (s?.team?['name_ar'] ?? widget.teamAr) : (s?.team?['name_en'] ?? widget.teamEn);
    final age = s?.player['age'];
    final mv = s?.player['market_value_euro'] as num?;
    final sub = [if (widget.posLabel != null) widget.posLabel!, if (team != null) team as String, if (age != null) AppLang.tr('player.player_fade_sheet.yrs', '{age} yrs', '{age} سنة', {'age': age})].join(' · ');
    Widget stat(String v, String l) => Expanded(child: Column(children: [
      Text(v, textDirection: TextDirection.ltr, style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w900)),
      const SizedBox(height: 2),
      Text(l, textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white60, fontSize: 11)),
    ]));
    return ClipRRect(borderRadius: const BorderRadius.vertical(top: Radius.circular(28)), child: AnimatedContainer(
      duration: const Duration(milliseconds: 350),
      decoration: BoxDecoration(gradient: look.bg),
      child: Stack(children: [
        // big surname behind
        Positioned(top: 70, left: 0, right: 0, child: FittedBox(fit: BoxFit.scaleDown, child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Text(_surname(widget.nameEn), maxLines: 1,
            style: TextStyle(color: (look.light ? const Color(0xFFD0122A) : Colors.white).withOpacity(look.light ? 0.12 : 0.10),
              fontSize: 96, fontWeight: FontWeight.w900, letterSpacing: -2, height: 1))))),
        Positioned.fill(bottom: 170, child: _fadeImage(img, widget.fallback)),
        // close
        Positioned(top: 12, left: 0, right: 0, child: Center(child: Container(width: 40, height: 4,
          decoration: BoxDecoration(color: fg.withOpacity(0.35), borderRadius: BorderRadius.circular(2))))),
        PositionedDirectional(top: 18, end: 16, child: GestureDetector(onTap: () => Navigator.of(context).pop(),
          child: Container(width: 38, height: 38, decoration: BoxDecoration(color: Colors.black.withOpacity(0.3), borderRadius: BorderRadius.circular(13)),
            child: const Icon(Icons.close_rounded, color: Colors.white, size: 20)))),
        // info card
        Positioned(left: 12, right: 12, bottom: 14, child: SafeArea(top: false, child: Container(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
          decoration: BoxDecoration(color: const Color(0xE60B0B0F), borderRadius: BorderRadius.circular(26),
            border: Border.all(color: Colors.white.withOpacity(0.1))),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Row(children: [
              if (s?.team != null) Padding(padding: const EdgeInsetsDirectional.only(end: 10), child: _crest(s!.team, size: 34)),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(name, maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w900, height: 1.15)),
                if (sub.isNotEmpty) Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white60, fontSize: 12)),
              ])),
            ]),
            Container(margin: const EdgeInsets.symmetric(vertical: 12), padding: const EdgeInsets.symmetric(vertical: 10),
              decoration: BoxDecoration(border: Border.symmetric(horizontal: BorderSide(color: Colors.white.withOpacity(0.1)))),
              child: s == null
                ? SizedBox(height: 40, child: Center(child: _failed
                    ? Text(AppLang.tr('player.player_fade_sheet.couldn_t_load_the', 'Couldn\'t load the numbers', 'مقدرناش نحمّل الأرقام'), style: const TextStyle(color: Colors.white54, fontSize: 12))
                    : const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white54))))
                : Row(children: [
                    stat('${s.points}', AppLang.tr('player.player_fade_sheet.season_pts', 'Season pts', 'نقطه الموسم')),
                    stat(mv == null ? '—' : _eur(mv), AppLang.tr('player.player_fade_sheet.market_value', 'Market value', 'القيمة السوقية')),
                    stat(_pct(s.cur?['pick_pct'] as num?), AppLang.tr('player.player_fade_sheet.picked_him', 'Picked him', 'اختاروه')),
                  ])),
            Row(children: [
              if (widget.onPick != null) ...[
                Expanded(flex: 16, child: SizedBox(height: 50, child: ElevatedButton(
                  onPressed: () { Navigator.of(context).pop(); widget.onPick!(); },
                  style: ElevatedButton.styleFrom(backgroundColor: _red, foregroundColor: Colors.white, elevation: 0,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
                  child: Text(widget.pickLabel ?? AppLang.tr('player.player_fade_sheet.pick_him', 'Pick him ✓', 'اختاره ✓'), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16))))),
                const SizedBox(width: 10),
              ],
              Expanded(flex: 10, child: SizedBox(height: 50, child: OutlinedButton(
                onPressed: s == null ? null : () => Navigator.of(context, rootNavigator: true).push(MaterialPageRoute(
                  builder: (_) => PlayerDetailsPage(data: _d!, nameEn: widget.nameEn, nameAr: widget.nameAr, posLabel: widget.posLabel,
                    fallback: widget.fallback, onPick: widget.onPick == null ? null : () {
                      Navigator.of(context).pop();
                      widget.onPick!();
                    }, pickLabel: widget.pickLabel))),
                style: OutlinedButton.styleFrom(foregroundColor: Colors.white, side: BorderSide(color: Colors.white.withOpacity(0.25)),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
                child: Text(AppLang.tr('player.player_fade_sheet.details', 'Details ↑', 'تفاصيل ↑'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14))))),
            ]),
          ])))),
      ])));
  }
}

/// Full details page.
class PlayerDetailsPage extends StatelessWidget {
  final Map<String, dynamic> data;
  final String nameEn, nameAr;
  final String? posLabel, pickLabel;
  final Widget? fallback;
  final VoidCallback? onPick;
  const PlayerDetailsPage({super.key, required this.data, required this.nameEn, required this.nameAr,
    this.posLabel, this.fallback, this.onPick, this.pickLabel});

  static const _card = Color(0x0FFFFFFF);
  static const _line = Color(0x1FFFFFFF);

  Widget _box(Widget child, {EdgeInsets pad = const EdgeInsets.fromLTRB(16, 14, 16, 14)}) => Container(
    width: double.infinity, padding: pad,
    decoration: BoxDecoration(color: _card, borderRadius: BorderRadius.circular(22), border: Border.all(color: _line)),
    child: child);

  Widget _lbl(String s) => Padding(padding: const EdgeInsets.only(bottom: 6),
    child: Text(s, style: const TextStyle(color: Colors.white54, fontSize: 12, fontWeight: FontWeight.w700)));

  @override
  Widget build(BuildContext context) {
    final s = _Stats(data);
    final look = _Look(_hex(s.team?['color']));
    final p = s.player;
    final img = (p['image'] as String?) ?? (p['headshot'] as String?);
    final mv = p['market_value_euro'] as num?;
    final rate = (p['eur_egp'] as num?) ?? 55;
    final gk = p['position'] == 'GK';
    final def = p['position'] == 'DEF';
    final cur = s.cur, prev = s.prev;
    final curPct = cur?['pick_pct'] as num?, prevPct = prev?['pick_pct'] as num?;
    final diff = curPct != null && prevPct != null ? (curPct - prevPct) : null;
    final teamName = AppLang.isArabic ? (s.team?['name_ar']) : (s.team?['name_en']);
    final pctRounds = s.rounds.where((r) => r['pick_pct'] != null).toList();

    // ── hero
    final hero = SizedBox(height: 440, child: Stack(children: [
      Positioned.fill(child: DecoratedBox(decoration: BoxDecoration(gradient: look.bg))),
      Positioned.fill(child: _fadeImage(img, fallback, align: const Alignment(0, -0.8))),
      Positioned(left: 0, right: 0, bottom: 0, height: 130, child: const DecoratedBox(decoration: BoxDecoration(
        gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.transparent, _pageBg])))),
      PositionedDirectional(top: MediaQuery.of(context).padding.top + 10, start: 16, child: GestureDetector(
        onTap: () => Navigator.of(context).pop(),
        child: Container(width: 40, height: 40, decoration: BoxDecoration(color: Colors.black.withOpacity(0.35), borderRadius: BorderRadius.circular(14)),
          child: const Icon(Icons.arrow_back_rounded, color: Colors.white, size: 20)))),
      Positioned(left: 20, right: 20, bottom: 18, child: Directionality(textDirection: TextDirection.ltr, child: Row(
        crossAxisAlignment: CrossAxisAlignment.end, children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text([p['exact_position'] ?? p['position'], s.team?['name_en'], p['nationality']].where((x) => x != null).join(' · ').toUpperCase(),
              maxLines: 1, overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Colors.white70, fontSize: 11.5, letterSpacing: 2.5, fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            Text(nameEn.toUpperCase().replaceFirst(' ', '\n'), maxLines: 3,
              style: const TextStyle(color: Colors.white, fontSize: 40, fontWeight: FontWeight.w900, height: 0.95, letterSpacing: -1,
                shadows: [Shadow(color: Colors.black54, blurRadius: 24)])),
          ])),
          if (AppLang.isArabic) Column(crossAxisAlignment: CrossAxisAlignment.end, mainAxisSize: MainAxisSize.min, children: [
            Text(nameAr, style: const TextStyle(color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.w800)),
            Text([if (posLabel != null) posLabel!, if (p['age'] != null) '${p['age']} سنة'].join(' · '),
              style: const TextStyle(color: Colors.white70, fontSize: 12)),
          ]),
        ]))),
    ]));

    // ── pick %
    final pickBox = _box(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _lbl(AppLang.tr('player.player_details_page.picked_him_this_gameweek', 'Picked him this gameweek', 'اختاروه في الجولة دي')),
      Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(_pct(curPct), textDirection: TextDirection.ltr, style: const TextStyle(color: Colors.white, fontSize: 42, fontWeight: FontWeight.w900, height: 1.05)),
          if (diff != null && diff != 0) Text(
            diff > 0 ? AppLang.tr('player.player_details_page.vs_last_gameweek', '▲ {a1} vs last gameweek', '▲ {a1} عن الجولة اللي فاتت', {'a1': _pct(diff)})
                     : AppLang.tr('player.player_details_page.vs_last_gameweek_2', '▼ {a1} vs last gameweek', '▼ {a1} عن الجولة اللي فاتت', {'a1': _pct(-diff)}),
            style: TextStyle(color: diff > 0 ? const Color(0xFF3DDC84) : const Color(0xFFFF6B6B), fontSize: 12.5, fontWeight: FontWeight.w900)),
          if (cur?['squads'] != null) Text(AppLang.tr('player.player_details_page.of_teams', '{a1} of {a2} teams', '{a3} من {a2} فريق', {'a1': cur!['picks'], 'a2': cur['squads'], 'a3': cur['picks']}),
            style: const TextStyle(color: Colors.white54, fontSize: 12)),
        ])),
        if (pctRounds.length >= 2) SizedBox(width: 140, height: 74, child: CustomPaint(painter: _Spark(
          [for (final r in pctRounds) ((r['pick_pct'] as num).toDouble())], [for (final r in pctRounds) AppLang.tr('player.player_details_page.gw', 'GW{a1}', 'ج{a1}', {'a1': r['round_no']})]))),
      ]),
    ]));

    // ── points
    final maxPts = s.rounds.fold<int>(1, (a, r) => ((r['pts'] as num?)?.toInt() ?? 0) > a ? (r['pts'] as num).toInt() : a);
    final ptsBox = _box(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _lbl(AppLang.tr('player.player_details_page.season_points', 'Season points', 'نقط الموسم')),
          Text('${s.points}', style: const TextStyle(color: Colors.white, fontSize: 42, fontWeight: FontWeight.w900, height: 1.05)),
        ])),
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text(AppLang.tr('player.player_details_page.avg_gw', 'Avg / GW', 'متوسط الجولة'), style: const TextStyle(color: Colors.white54, fontSize: 11.5)),
          Text(s.done.isEmpty ? '—' : (s.points / s.done.length).toStringAsFixed(s.points % s.done.length == 0 ? 0 : 1),
            style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w900)),
          const SizedBox(height: 4),
          Text(AppLang.tr('player.player_details_page.best_gw', 'Best GW', 'أحسن جولة'), style: const TextStyle(color: Colors.white54, fontSize: 11.5)),
          Text(s.done.isEmpty ? '—' : '${s.best}', style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w900)),
        ]),
      ]),
      const SizedBox(height: 10),
      SizedBox(height: 128, child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        for (final r in s.rounds.length > 8 ? s.rounds.sublist(s.rounds.length - 8) : s.rounds) Padding(
          padding: const EdgeInsetsDirectional.only(end: 16),
          child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
            Text(r['finished'] == true ? '${(r['pts'] as num?)?.toInt() ?? 0}' : '؟',
              style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w900)),
            const SizedBox(height: 4),
            Container(width: 32, height: r['finished'] == true ? (6 + 68 * (((r['pts'] as num?)?.toInt() ?? 0).clamp(0, maxPts) / maxPts)).toDouble() : 40,
              decoration: BoxDecoration(
                borderRadius: const BorderRadius.vertical(top: Radius.circular(9), bottom: Radius.circular(4)),
                gradient: r['finished'] == true ? const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFFF5A5A), Color(0xFFB5121A)]) : null,
                color: r['finished'] == true ? null : Colors.white.withOpacity(0.06),
                border: r['finished'] == true ? null : Border.all(color: Colors.white24))),
            const SizedBox(height: 4),
            Text(AppLang.tr('player.player_details_page.gw', 'GW{a1}', 'ج{a1}', {'a1': r['round_no']}), style: const TextStyle(color: Colors.white60, fontSize: 11)),
          ])),
      ])),
    ]));

    // ── season stats (the 3 that matter for his position first, highlighted)
    final played = s.playedMatches, total = s.matches.length;
    final all = <(String, String, bool)>[
      ('$played/$total', AppLang.tr('player.player_details_page.matches_played', 'Matches played', 'ماتشات لعبها'), true),
      if (gk || def) ('${s.sumOf('cs')}', AppLang.tr('player.player_details_page.clean_sheets', 'Clean sheets', 'كلين شيت'), true),
      if (gk) ('${s.sumOf('pen_saved')}', AppLang.tr('player.player_details_page.penalties_saved', 'Penalties saved', 'ضربات جزا صدّها'), true),
      if (!gk) ('${s.sumOf('goals')}', AppLang.tr('player.player_details_page.goals', 'Goals', 'أهداف'), !def),
      if (!gk) ('${s.sumOf('assists')}', AppLang.tr('player.player_details_page.assists', 'Assists', 'أسيست'), !def),
      if (gk || def) ('${s.matches.where((m) => m['played'] == true).fold<int>(0, (a, m) => a + ((m['conceded'] as num?)?.toInt() ?? 0))}', AppLang.tr('player.player_details_page.goals_conceded', 'Goals conceded', 'أهداف دخلت فيه'), false),
      if (gk) ('${s.sumOf('goals')} · ${s.sumOf('assists')}', AppLang.tr('player.player_details_page.goals_assists', 'Goals · Assists', 'أهداف · أسيست'), false),
      if (!gk && !def) ('${s.sumOf('cs')}', AppLang.tr('player.player_details_page.clean_sheets', 'Clean sheets', 'كلين شيت'), false),
      ('${s.sumOf('yellow')} · ${s.sumOf('red')}', AppLang.tr('player.player_details_page.yellow_red', 'Yellow · Red', 'صفرا · حمرا'), false),
      if (!gk) ('${s.sumOf('pen_miss')}', AppLang.tr('player.player_details_page.penalties_missed', 'Penalties missed', 'جزا ضيّعها'), false),
      ('${s.sumOf('own_goals')}', AppLang.tr('player.player_details_page.own_goals', 'Own goals', 'في مرماه'), false),
    ];
    Widget tile((String, String, bool) x) => Container(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
      decoration: BoxDecoration(
        color: x.$3 ? _red.withOpacity(0.10) : _card, borderRadius: BorderRadius.circular(18),
        border: Border.all(color: x.$3 ? _red.withOpacity(0.35) : _line)),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Text(x.$1, textDirection: TextDirection.ltr, style: const TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w900)),
        const SizedBox(height: 2),
        Text(x.$2, textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white60, fontSize: 11)),
      ]));
    final grid = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(padding: const EdgeInsetsDirectional.only(start: 4), child: _lbl(AppLang.tr('player.player_details_page.season_stats', 'Season stats', 'إحصائيات الموسم'))),
      for (var i = 0; i < all.length; i += 3) Padding(padding: const EdgeInsets.only(bottom: 8), child: Row(children: [
        for (var j = i; j < i + 3; j++) ...[
          if (j > i) const SizedBox(width: 8),
          Expanded(child: j < all.length ? tile(all[j]) : const SizedBox()),
        ],
      ])),
    ]);

    // ── round by round
    String teamN(Map? t) => (AppLang.isArabic ? (t?['name_ar']) : (t?['name_en'])) as String? ?? '';
    List<String> chips(Map m) {
      final c = <String>[];
      if (m['played'] == true) c.add(AppLang.tr('player.player_details_page.played_1', 'Played +1', 'شارك +1'));
      if (m['played'] != true) c.add(AppLang.tr('player.player_details_page.didn_t_play', 'Didn\'t play', 'ملعبش'));
      void add(String k, String en, String ar) { final n = (m[k] is bool) ? ((m[k] as bool) ? 1 : 0) : ((m[k] as num?)?.toInt() ?? 0); if (n > 0) c.add(n > 1 ? '$n× ${_t(en, ar)}' : _t(en, ar)); }
      add('goals', 'Goal', 'جون'); add('assists', 'Assist', 'أسيست'); add('cs', 'Clean sheet', 'كلين شيت');
      add('pen_saved', 'Penalty saved', 'صد جزا'); add('pen_miss', 'Penalty missed', 'ضيّع جزا');
      add('yellow', 'Yellow', 'صفرا'); add('red', 'Red', 'حمرا'); add('own_goals', 'Own goal', 'في مرماه');
      return c;
    }
    final roundsBox = s.done.isEmpty ? null : _box(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _lbl(AppLang.tr('player.player_details_page.round_by_round', 'Round by round', 'جولة بجولة')),
      for (final r in s.done.reversed) for (final m in (r['matches'] as List? ?? const [])) Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: const BoxDecoration(border: Border(top: BorderSide(color: Color(0x14FFFFFF)))),
        child: Row(children: [
          Container(width: 46, padding: const EdgeInsets.symmetric(vertical: 5), alignment: Alignment.center,
            decoration: BoxDecoration(color: _red.withOpacity(0.16), borderRadius: BorderRadius.circular(12)),
            child: Text('${((m as Map)['pts'] as num?)?.toInt() ?? 0}', style: const TextStyle(color: Color(0xFFFF6B6B), fontSize: 18, fontWeight: FontWeight.w900))),
          const SizedBox(width: 10),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${teamN(m['home'] as Map?)} ${m['home_score'] ?? ''} - ${m['away_score'] ?? ''} ${teamN(m['away'] as Map?)}',
              maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Wrap(spacing: 4, runSpacing: 4, children: [for (final c in chips(m)) Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(color: Colors.white.withOpacity(0.08), borderRadius: BorderRadius.circular(8)),
              child: Text(c, style: const TextStyle(color: Colors.white70, fontSize: 11)))]),
          ])),
          Text(AppLang.tr('player.player_details_page.gw', 'GW{a1}', 'ج{a1}', {'a1': r['round_no']}), style: const TextStyle(color: Colors.white54, fontSize: 12)),
        ])),
    ]));

    // ── next match
    final nx = data['next'] == null ? null : Map<String, dynamic>.from(data['next'] as Map);
    Widget? nextBox;
    if (nx != null) {
      final at = DateTime.tryParse(nx['at'] as String? ?? '')?.toLocal();
      final comp = nx['comp'] as Map?;
      final compTxt = [AppLang.isArabic ? (comp?['ar']) : (comp?['en']), AppLang.isArabic ? (comp?['stage_ar']) : (comp?['stage_en'])].where((x) => x != null && '$x'.isNotEmpty).join(' · ');
      String hm(DateTime d) { final h = d.hour % 12 == 0 ? 12 : d.hour % 12; final mm = d.minute.toString().padLeft(2, '0');
        return AppLang.isArabic ? '$h:$mm ${d.hour < 12 ? 'ص' : 'م'}' : '$h:$mm ${d.hour < 12 ? 'AM' : 'PM'}'; }
      Widget side(Map? t) => Expanded(child: Column(children: [_crest(t, size: 34), const SizedBox(height: 4),
        Text(teamN(t), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w800))]));
      nextBox = _box(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _lbl([AppLang.tr('player.player_details_page.next_match', 'Next match', 'الماتش الجاي'), if (compTxt.isNotEmpty) compTxt].join(' · ')),
        Directionality(textDirection: TextDirection.ltr, child: Row(children: [
          side(nx['home'] as Map?),
          Expanded(child: Column(children: [
            Text(at == null ? '' : '${AppLang.weekday(at.weekday)} ${at.day}/${at.month}',
              style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w900)),
            Text(at == null ? '' : hm(at), style: const TextStyle(color: Colors.white54, fontSize: 12)),
          ])),
          side(nx['away'] as Map?),
        ])),
      ]));
    }

    final valueBox = mv == null ? null : _box(Row(children: [
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _lbl(AppLang.tr('player.player_details_page.market_value', 'Market value', 'القيمة السوقية')),
        Text(_eur(mv), textDirection: TextDirection.ltr, style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w900)),
      ])),
      Text(_egp(mv * rate), style: const TextStyle(color: Colors.white54, fontSize: 12.5)),
    ]));

    return Scaffold(
      backgroundColor: _pageBg,
      body: Stack(children: [
        ListView(padding: EdgeInsets.only(bottom: onPick != null ? 100 : 30), children: [
          hero,
          for (final w in [if (cur != null) pickBox, ptsBox, grid, if (roundsBox != null) roundsBox, if (nextBox != null) nextBox, if (valueBox != null) valueBox])
            Padding(padding: const EdgeInsets.fromLTRB(16, 12, 16, 0), child: w),
          if (teamName != null) const SizedBox(height: 4),
        ]),
        if (onPick != null) Positioned(left: 0, right: 0, bottom: 0, child: Container(
          padding: EdgeInsets.fromLTRB(16, 14, 16, 14 + MediaQuery.of(context).padding.bottom),
          decoration: const BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter,
            colors: [Color(0x000D0E12), _pageBg], stops: [0, 0.35])),
          child: SizedBox(height: 52, child: ElevatedButton(
            onPressed: () { Navigator.of(context).pop(); onPick!(); },
            style: ElevatedButton.styleFrom(backgroundColor: _red, foregroundColor: Colors.white, elevation: 0,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
            child: Text(pickLabel ?? AppLang.tr('player.player_details_page.pick_him', 'Pick him ✓', 'اختاره ✓'), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)))))),
      ]));
  }
}

class _Spark extends CustomPainter {
  final List<double> v;
  final List<String> labels;
  _Spark(this.v, this.labels);
  @override
  void paint(Canvas c, Size s) {
    final mx = v.reduce((a, b) => a > b ? a : b), mn = v.reduce((a, b) => a < b ? a : b);
    final span = (mx - mn) == 0 ? 1.0 : (mx - mn);
    Offset pt(int i) => Offset(12 + (s.width - 24) * (v.length == 1 ? 0.5 : i / (v.length - 1)), 10 + (s.height - 30) * (1 - (v[i] - mn) / span));
    final path = Path()..moveTo(pt(0).dx, pt(0).dy);
    for (var i = 1; i < v.length; i++) { path.lineTo(pt(i).dx, pt(i).dy); }
    c.drawPath(path, Paint()..color = const Color(0xFF3DDC84)..style = PaintingStyle.stroke..strokeWidth = 3..strokeCap = StrokeCap.round..strokeJoin = StrokeJoin.round);
    for (var i = 0; i < v.length; i++) {
      c.drawCircle(pt(i), i == v.length - 1 ? 5 : 4, Paint()..color = i == v.length - 1 ? Colors.white : const Color(0xFF3DDC84));
      final tp = TextPainter(text: TextSpan(text: labels[i], style: const TextStyle(color: Colors.white60, fontSize: 9.5)), textDirection: TextDirection.ltr)..layout();
      tp.paint(c, Offset((pt(i).dx - tp.width / 2).clamp(0, s.width - tp.width).toDouble(), s.height - tp.height));
    }
  }
  @override
  bool shouldRepaint(covariant _Spark o) => o.v != v;
}
