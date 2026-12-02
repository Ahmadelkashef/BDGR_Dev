import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'app_lang.dart';
import 'local_store.dart';

// ═════════════════════════════════════════════════════════════════════════
// Feature teaser (owner, 3 Dec): one calm, premium announcement page for any new feature
// (Challenges, Badger League, …). Idea from the owner's 2 reference videos:
// black page, ONE accent colour, a big two-line headline, and a small charm (the BDGR badger face)
// swinging on a thin string. When the charm passes over the headline it wipes the line away:
// a question ("Think you're better?") turns into the answer ("Prove it."), then the next question…
// Code only (no video) = zero egress; still on "remove animations".
// ═════════════════════════════════════════════════════════════════════════

class TeaserLine {
  const TeaserLine(this.top, this.bottom);
  final String top;     // white
  final String bottom;  // accent
}

class TeaserSpec {
  const TeaserSpec({
    required this.accent,
    required this.lines,
    required this.kicker,
    required this.steps,
    required this.cta,
    this.badge,
    this.note,
    this.onCta,
    this.later,
    this.cta2,
    this.onCta2,
    this.ctaDone = false,
    this.cta2Done = false,
  });
  final Color accent;
  /// question, answer, question, answer … (the charm wipes from one to the next)
  final List<TeaserLine> lines;
  /// small line above the steps, e.g. "CHALLENGES · 1 vs 1"
  final String kicker;
  /// 3 short words, e.g. "Pick · Challenge · Win"
  final List<String> steps;
  final String cta;
  /// "NEW" / "SOON" next to the kicker
  final String? badge;
  /// one small line under the button (rules in short)
  final String? note;
  /// gets the page's own context (to pop it / push from it)
  final void Function(BuildContext page)? onCta;
  final String? later;
  /// optional second button (Badger League: World team)
  final String? cta2;
  final void Function(BuildContext page)? onCta2;
  /// ✓ = already done (e.g. already has a team in that arena) → outlined button
  final bool ctaDone, cta2Done;
}

const kTeaserCharm = 'assets/mascot/badger_jersey_face.webp';

class FeatureTeaserPage extends StatefulWidget {
  const FeatureTeaserPage({super.key, required this.spec, this.frozenT});
  final TeaserSpec spec;
  /// for render tests: draw the page at this time (seconds) instead of running
  final double? frozenT;
  @override
  State<FeatureTeaserPage> createState() => _FeatureTeaserPageState();
}

class _FeatureTeaserPageState extends State<FeatureTeaserPage> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(hours: 1));
  bool _calm = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || widget.frozenT != null) return;
      _calm = MediaQuery.of(context).disableAnimations;
      if (!_calm) _c.forward();
      setState(() {});
      HapticFeedback.lightImpact();
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.spec;
    final ar = AppLang.isArabic;
    return Directionality(
      textDirection: ar ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        backgroundColor: const Color(0xFF070708),
        body: Stack(children: [
          // one soft accent glow in the top corner (like a stage light), nothing else
          Positioned.fill(child: DecoratedBox(decoration: BoxDecoration(gradient: RadialGradient(
            center: const Alignment(0.9, -1.05), radius: 1.1,
            colors: [s.accent.withValues(alpha: 0.30), s.accent.withValues(alpha: 0.06), Colors.transparent],
            stops: const [0, 0.45, 1])))),
          SafeArea(child: Column(children: [
            Padding(padding: const EdgeInsets.fromLTRB(20, 10, 8, 0), child: Row(children: [
              Image.asset('assets/logo_white.png', height: 16, cacheHeight: 64),
              const Spacer(),
              IconButton(onPressed: () => Navigator.of(context).maybePop(),
                  icon: const Icon(Icons.close_rounded, color: Colors.white54, size: 22)),
            ])),
            Expanded(child: LayoutBuilder(builder: (_, box) => AnimatedBuilder(
              animation: _c,
              builder: (_, __) {
                final t = widget.frozenT ?? (_calm ? null : _c.value * 3600);
                return _Stage(spec: s, size: box.biggest, t: t);
              },
            ))),
            // bottom: kicker · 3 steps · button · note
            Padding(padding: const EdgeInsets.fromLTRB(24, 0, 24, 10), child: Column(children: [
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                Text(s.kicker, style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 13, fontWeight: FontWeight.w800,
                    letterSpacing: ar ? 0 : 1.6)),
                if (s.badge != null) ...[
                  const SizedBox(width: 8),
                  Container(padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(borderRadius: BorderRadius.circular(6), border: Border.all(color: s.accent.withValues(alpha: 0.8))),
                      child: Text(s.badge!, style: TextStyle(color: s.accent, fontSize: 10.5, fontWeight: FontWeight.w900, letterSpacing: ar ? 0 : 1.2))),
                ],
              ]),
              const SizedBox(height: 10),
              Text(s.steps.join('   ·   '), textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white.withValues(alpha: 0.45), fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: ar ? 0 : 1.4)),
              const SizedBox(height: 22),
              if (s.cta2 == null || s.cta2!.isEmpty)
                SizedBox(width: double.infinity, child: _btn(context, s.cta, s.ctaDone, s.onCta))
              else
                Row(children: [
                  Expanded(child: _btn(context, s.cta, s.ctaDone, s.onCta)),
                  const SizedBox(width: 10),
                  Expanded(child: _btn(context, s.cta2!, s.cta2Done, s.onCta2)),
                ]),
              if (s.later != null) TextButton(onPressed: () => Navigator.of(context).maybePop(),
                  child: Text(s.later!, style: const TextStyle(color: Colors.white38, fontWeight: FontWeight.w700, fontSize: 13))),
              if (s.note != null) Padding(padding: const EdgeInsets.only(top: 4), child: Text(s.note!, textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white30, fontSize: 11, height: 1.45))),
            ])),
          ])),
        ]),
      ),
    );
  }
}

Widget _btn(BuildContext context, String label, bool done, void Function(BuildContext)? onTap) => SizedBox(
      height: 52,
      child: TextButton(
        onPressed: () { HapticFeedback.selectionClick(); if (onTap != null) { onTap(context); } else { Navigator.of(context).maybePop(); } },
        style: TextButton.styleFrom(
            backgroundColor: done ? Colors.transparent : Colors.white, foregroundColor: done ? Colors.white : Colors.black,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26),
                side: done ? const BorderSide(color: Colors.white24) : BorderSide.none)),
        child: FittedBox(child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (done) const Padding(padding: EdgeInsetsDirectional.only(end: 6), child: Icon(Icons.check_rounded, size: 18)),
          Text(label, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15.5)),
        ])),
      ),
    );

/// the headline + the swinging charm
class _Stage extends StatelessWidget {
  const _Stage({required this.spec, required this.size, required this.t});
  final TeaserSpec spec;
  final Size size;
  /// seconds since start; null = still (remove animations): show the first answer
  final double? t;

  static const _half = 1.6;      // seconds for one swing (extreme → extreme)
  static const _hold = 0.9;      // pause at each extreme (slow, like the reference)

  @override
  Widget build(BuildContext context) {
    final w = size.width, h = size.height;
    final pivot = Offset(w * 0.5, -h * 0.55);
    final len = h * 1.12;                        // string length: charm hangs under the headline
    final amp = math.asin(((w * 0.37) / len).clamp(0.0, 0.9));
    final textY = h * 0.32;

    // phase: hold at an extreme, then swing to the other one (eased like a pendulum)
    final n = spec.lines.length;
    int idx; double angle; double? wipeX; bool goingLeft;
    if (t == null) {
      idx = math.min(1, n - 1); angle = -amp; wipeX = null; goingLeft = false;
    } else {
      final cycle = _half + _hold;
      final k = (t! / cycle).floor();
      final p = ((t! - k * cycle) - _hold) / _half;          // < 0 = holding
      final fromRight = k.isEven;
      final dirSign = fromRight ? 1.0 : -1.0;                // start angle sign
      final e = p <= 0 ? 0.0 : (1 - math.cos(math.pi * p.clamp(0.0, 1.0))) / 2;
      angle = dirSign * amp * (1 - 2 * e);
      goingLeft = fromRight;
      idx = k % n;                                          // line shown before this swing
      wipeX = p <= 0 || p >= 1 ? null : pivot.dx + len * math.sin(angle);
      if (p >= 1) idx = (k + 1) % n;
    }
    final charm = Offset(pivot.dx + len * math.sin(angle), pivot.dy + len * math.cos(angle));
    final cur = spec.lines[idx];
    final next = spec.lines[(idx + 1) % n];

    Widget headline(TeaserLine l) => SizedBox(width: w, child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(l.top, textAlign: TextAlign.center, maxLines: 1,
              style: const TextStyle(color: Colors.white, fontSize: 40, fontWeight: FontWeight.w900, height: 1.12, letterSpacing: -0.5)),
          Text(l.bottom, textAlign: TextAlign.center, maxLines: 1,
              style: TextStyle(color: spec.accent, fontSize: 40, fontWeight: FontWeight.w900, height: 1.12, letterSpacing: -0.5)),
        ]));

    return Stack(clipBehavior: Clip.hardEdge, children: [
      // headline: the charm is the wipe edge. Behind it (where it has passed) = the next line.
      Positioned(left: 0, right: 0, top: textY, child: wipeX == null
          ? headline(cur)
          : Stack(children: [
              ClipRect(clipper: _Side(wipeX, keepLeft: goingLeft), child: headline(cur)),
              ClipRect(clipper: _Side(wipeX, keepLeft: !goingLeft), child: headline(next)),
            ])),
      // string
      Positioned.fill(child: IgnorePointer(child: CustomPaint(painter: _String(pivot, charm, spec.accent)))),
      // charm: small rounded tag with the badger face
      Positioned(left: charm.dx - 27, top: charm.dy - 4, child: Transform.rotate(
        angle: -angle * 0.6, alignment: Alignment.topCenter,
        child: Container(
          width: 54, height: 54, padding: const EdgeInsets.all(2.5),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), color: const Color(0xFF111114),
              border: Border.all(color: spec.accent.withValues(alpha: 0.9), width: 1.4),
              boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.6), blurRadius: 18, offset: const Offset(0, 8)),
                BoxShadow(color: spec.accent.withValues(alpha: 0.25), blurRadius: 16)]),
          child: ClipRRect(borderRadius: BorderRadius.circular(13), child: Image.asset(kTeaserCharm, fit: BoxFit.cover, cacheWidth: 160)),
        ),
      )),
    ]);
  }
}

class _Side extends CustomClipper<Rect> {
  _Side(this.x, {required this.keepLeft});
  final double x;
  final bool keepLeft;
  @override
  Rect getClip(Size s) => keepLeft ? Rect.fromLTRB(0, -40, x.clamp(0, s.width), s.height + 40)
      : Rect.fromLTRB(x.clamp(0, s.width), -40, s.width, s.height + 40);
  @override
  bool shouldReclip(_Side o) => o.x != x || o.keepLeft != keepLeft;
}

class _String extends CustomPainter {
  _String(this.a, this.b, this.c);
  final Offset a, b;
  final Color c;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawLine(a, b, Paint()..color = c.withValues(alpha: 0.75)..strokeWidth = 1.1..isAntiAlias = true);
  }
  @override
  bool shouldRepaint(_String o) => o.a != a || o.b != b;
}

/// opens a teaser page
Future<void> showFeatureTeaser(BuildContext context, TeaserSpec spec) =>
    Navigator.of(context, rootNavigator: true).push(PageRouteBuilder<void>(
      opaque: true,
      transitionDuration: const Duration(milliseconds: 500),
      pageBuilder: (_, __, ___) => FeatureTeaserPage(spec: spec),
      transitionsBuilder: (_, a, __, c) => FadeTransition(opacity: CurvedAnimation(parent: a, curve: Curves.easeOut), child: c),
    ));

// ═════════════════════════════════════════════════════════════════════════
// Texts from the server (owner, 3 Dec): every sentence is edited in the dashboard
// (⚽ الفانتازي → التحديات / دوري بادجر → "✍️ نصوص الإعلان") → table feature_teasers →
// feature_teaser_get() (defaults merged with edits). Kept on the phone (`teaser_json`).
// The same defaults live here so the page is right even before the first call.
// `style` = app_settings.announce_style: teaser (this page) | classic (the old mascot pages).
// ═════════════════════════════════════════════════════════════════════════

class TeaserTexts {
  TeaserTexts._();
  static Map<String, dynamic> _data = const {};
  static String style = 'teaser';
  static bool get classic => style == 'classic';
  static Future<void>? _loading;
  static DateTime? _at;

  static const _defaults = <String, Map<String, dynamic>>{
    'challenges': {
      'accent': '#E53935',
      'ar': {
        'lines': [['فاكر نفسك', 'أحسن منه؟'], ['اتحداه', 'وورّيه.'], ['صاحبك بيتريق', 'عليك؟'], ['ردّ عليه', 'بالنقط.']],
        'kicker': 'التحديات', 'badge_soon': 'قريب', 'badge_new': 'جديد',
        'steps': ['اختار حد', 'اتحداه', 'الأكتر نقط يكسب'],
        'cta_soon': 'تمام · هكون جاهز', 'cta_on': 'اتحدى حد دلوقتي', 'cta2': '', 'later': 'بعدين',
        'note': '5 تحديات في كل أرينا في الجولة · مصر والعالم كل واحدة لوحدها',
        'card_soon': 'قريب جدًا · جهّز نفسك', 'card_on': 'واحد قصاد واحد مع أي حد · الأكتر نقط يكسب',
      },
      'en': {
        'lines': [["Think you're", 'better?'], ['Challenge him.', 'Prove it.'], ['Your friend', 'talks big?'], ['Answer him', 'with points.']],
        'kicker': 'CHALLENGES', 'badge_soon': 'SOON', 'badge_new': 'NEW',
        'steps': ['Pick someone', 'Challenge', 'Most points wins'],
        'cta_soon': "Got it · I'll be ready", 'cta_on': 'Challenge someone now', 'cta2': '', 'later': 'Later',
        'note': '5 challenges per arena each gameweek · Egypt and World are separate',
        'card_soon': 'Coming soon · get ready', 'card_on': '1 vs 1 with anyone · most points wins',
      },
    },
    'badger_league': {
      'accent': '#C2A878',
      'ar': {
        'lines': [['لوحدك', 'صعب؟'], ['اعمل فريق', 'مع صحابك.'], ['عايز', '1,000 جنيه؟'], ['ليك', 'ولكل صاحب.']],
        'kicker': 'دوري بادجر', 'badge_soon': 'قريب', 'badge_new': 'جديد',
        'steps': ['اعمل فريق', 'العبوا كل جولة', 'اكسبوا سوا'],
        'cta_soon': 'فريق مصر', 'cta_on': 'فريق مصر', 'cta2': 'فريق العالم', 'later': 'بعدين',
        'note': 'فريق من 2 لـ 5 · مصر والعالم كل واحد لوحده · 1,000 جنيه لكل عضو في الفريق الأول',
        'card_soon': 'صحابك. فريق واحد. شهر كامل.', 'card_on': 'اعمل فريقك مع صحابك',
      },
      'en': {
        'lines': [['Alone', 'is hard?'], ['Make a team', 'with friends.'], ['Want', '1,000 EGP?'], ['For you', 'and every friend.']],
        'kicker': 'BADGER LEAGUE', 'badge_soon': 'SOON', 'badge_new': 'NEW',
        'steps': ['Make a team', 'Play every GW', 'Win together'],
        'cta_soon': 'Egypt team', 'cta_on': 'Egypt team', 'cta2': 'World team', 'later': 'Later',
        'note': 'Teams of 2 to 5 · Egypt and World are separate · 1,000 EGP for every member of the #1 team',
        'card_soon': 'Your friends. One team. One month.', 'card_on': 'Make your team with your friends',
      },
    },
  };

  static Future<void> loadCached() async {
    try {
      final s = await LocalStore.getStr('teaser_json');
      if (s != null && s.isNotEmpty) _set(jsonDecode(s));
    } catch (_) {}
  }

  /// from the server (max once per 30 s); used at app open and when the switches are re-read
  static Future<void> load({bool force = false}) {
    if (!force && _at != null && DateTime.now().difference(_at!) < const Duration(seconds: 30)) return Future.value();
    return _loading ??= () async {
      try {
        final r = await Supabase.instance.client.rpc('feature_teaser_get');
        if (r is Map) {
          _set(r);
          _at = DateTime.now();
          LocalStore.setStr('teaser_json', jsonEncode(r)).catchError((_) {});
        }
      } catch (_) {} finally { _loading = null; }
    }();
  }

  static void _set(dynamic r) {
    if (r is! Map) return;
    _data = Map<String, dynamic>.from(r);
    final st = '${r['style'] ?? ''}';
    if (st == 'teaser' || st == 'classic') style = st;
  }

  static Map _lang(String f) {
    final l = AppLang.isArabic ? 'ar' : 'en';
    final d = _defaults[f]![l] as Map;
    final s = (_data[f] is Map && (_data[f] as Map)[l] is Map) ? (_data[f] as Map)[l] as Map : const {};
    return {...d, ...s};
  }

  static String s(String f, String k) => '${_lang(f)[k] ?? ''}'.trim();

  static List<String> steps(String f) {
    final v = _lang(f)['steps'];
    return v is List ? [for (final e in v) '$e'.trim()].where((e) => e.isNotEmpty).toList() : const [];
  }

  static List<TeaserLine> lines(String f) {
    final v = _lang(f)['lines'];
    final out = <TeaserLine>[];
    if (v is List) {
      for (final e in v) {
        if (e is List && e.length == 2) out.add(TeaserLine('${e[0]}', '${e[1]}'));
      }
    }
    if (out.length < 2) {
      final d = _defaults[f]![AppLang.isArabic ? 'ar' : 'en']!['lines'] as List;
      return [for (final e in d) TeaserLine('${(e as List)[0]}', '${e[1]}')];
    }
    return out;
  }

  static Color accent(String f) {
    final raw = (_data[f] is Map ? '${(_data[f] as Map)['accent'] ?? ''}' : '');
    final hex = RegExp(r'^#[0-9A-Fa-f]{6}$').hasMatch(raw) ? raw : _defaults[f]!['accent'] as String;
    return Color(int.parse('FF${hex.substring(1)}', radix: 16));
  }

  /// null when empty (so the dashboard can hide a line by clearing it)
  static String? opt(String f, String k) { final v = s(f, k); return v.isEmpty ? null : v; }
}

/// the small charm (badger face on a dark rounded tag), used by the feed card / story
class TeaserCharm extends StatelessWidget {
  const TeaserCharm({super.key, required this.accent, this.size = 44, this.round = false});
  final Color accent;
  final double size;
  final bool round;
  @override
  Widget build(BuildContext context) => Container(
        width: size, height: size, padding: EdgeInsets.all(size * 0.05),
        decoration: BoxDecoration(
            shape: round ? BoxShape.circle : BoxShape.rectangle,
            borderRadius: round ? null : BorderRadius.circular(size * 0.3),
            color: const Color(0xFF111114),
            border: Border.all(color: accent.withValues(alpha: 0.9), width: 1.3)),
        child: round
            ? ClipOval(child: Image.asset(kTeaserCharm, fit: BoxFit.cover, cacheWidth: 200))
            : ClipRRect(borderRadius: BorderRadius.circular(size * 0.25), child: Image.asset(kTeaserCharm, fit: BoxFit.cover, cacheWidth: 160)),
      );
}

/// pinned feed / home card in the teaser look: black, thin accent line, small charm
class TeaserCard extends StatelessWidget {
  const TeaserCard({super.key, required this.feature, required this.title, required this.line, required this.badge, required this.onTap, this.compact = false});
  final String feature, title, line, badge;
  final VoidCallback onTap;
  final bool compact;
  @override
  Widget build(BuildContext context) {
    final a = TeaserTexts.accent(feature);
    return GestureDetector(
      onTap: () { HapticFeedback.selectionClick(); onTap(); },
      child: Container(
        padding: EdgeInsets.fromLTRB(10, compact ? 8 : 10, 12, compact ? 8 : 10),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          color: const Color(0xFF0C0C0F),
          gradient: RadialGradient(center: AlignmentDirectional.topStart.resolve(Directionality.of(context)), radius: 1.8,
              colors: [a.withValues(alpha: 0.12), const Color(0xFF0C0C0F)]),
          border: Border.all(color: a.withValues(alpha: 0.35)),
        ),
        child: Row(children: [
          TeaserCharm(accent: a, size: compact ? 38 : 44),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Row(children: [
              Flexible(child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white, fontSize: 14.5, fontWeight: FontWeight.w900))),
              if (badge.isNotEmpty) ...[
                const SizedBox(width: 7),
                Container(padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                    decoration: BoxDecoration(borderRadius: BorderRadius.circular(6), border: Border.all(color: a.withValues(alpha: 0.8))),
                    child: Text(badge, style: TextStyle(color: a, fontSize: 9.5, fontWeight: FontWeight.w900))),
              ],
            ]),
            const SizedBox(height: 3),
            Text(line, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: TextStyle(color: Colors.white.withValues(alpha: 0.6), fontSize: 12, fontWeight: FontWeight.w700)),
          ])),
          Icon(Icons.chevron_right_rounded, color: a, size: 22) /* flips itself in Arabic */,
        ]),
      ),
    );
  }
}

/// HIGHLIGHTS circle in the teaser look
class TeaserStoryCircle extends StatelessWidget {
  const TeaserStoryCircle({super.key, required this.feature, required this.label, required this.badge, required this.onTap});
  final String feature, label, badge;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final a = TeaserTexts.accent(feature);
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: 12),
      child: GestureDetector(
        onTap: () { HapticFeedback.selectionClick(); onTap(); },
        child: SizedBox(width: 78, child: Column(children: [
          Stack(clipBehavior: Clip.none, alignment: Alignment.bottomCenter, children: [
            Container(
              width: 74, height: 74, padding: const EdgeInsets.all(2),
              decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: a, width: 2)),
              child: Container(
                decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0xFF0C0C0F)),
                alignment: Alignment.center,
                child: TeaserCharm(accent: a, size: 40),
              ),
            ),
            if (badge.isNotEmpty) Positioned(bottom: -7, child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1.5),
              decoration: BoxDecoration(color: const Color(0xFF0C0C0F), borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: a, width: 1.2)),
              child: Text(badge, style: TextStyle(color: a, fontSize: 9.5, fontWeight: FontWeight.w900)),
            )),
          ]),
          const SizedBox(height: 10),
          Text(label, maxLines: 2, textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white, fontSize: 11, height: 1.15)),
        ])),
      ),
    );
  }
}
