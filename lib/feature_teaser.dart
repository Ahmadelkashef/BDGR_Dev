import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_lang.dart';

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
  final VoidCallback? onCta;
  final String? later;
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
              SizedBox(width: double.infinity, height: 52, child: TextButton(
                onPressed: () { HapticFeedback.selectionClick(); s.onCta?.call(); },
                style: TextButton.styleFrom(backgroundColor: Colors.white, foregroundColor: Colors.black,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26))),
                child: Text(s.cta, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15.5)),
              )),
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
