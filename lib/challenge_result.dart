import 'dart:ui' show ImageByteFormat;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import 'app_lang.dart';
import 'brand.dart';
import 'media_cache.dart';

// ═════════════════════════════════════════════════════════════════════════
// Challenge result card (owner, 1 Dec): after a challenge is settled the user gets a pop-up with a card
// (BDGR logo, both photos (no photo → badger mascot), score, a title + a line) and Share / Revenge.
// The share = the SAME card as a PNG + a text. Every text comes from the DB (`fantasy_challenge_texts`,
// returned by challenge_list → `texts`), 5 kinds: win · loss · draw · taunt_win · taunt_loss (taunt = the same
// winner beat the same person twice in a row or twice within 4 gameweeks). Placeholders: {me} {him}
// {winner} {loser} {my_pts} {his_pts} {arena} {gw}; `<kind>_f` rows = the other person is a girl. The dashboard page "نصوص التحديات" draws the same card.
// ═════════════════════════════════════════════════════════════════════════

const _gold = Color(0xFFFFD27A);
const _red = Color(0xFFFF1A1A);
const kChMascot = 'assets/mascot/badger_jersey_face.webp';

String chKind(Map<String, dynamic> x) {
  final r = '${x['result']}';
  final t = x['taunt'] == true;
  if (r == 'win') return t ? 'taunt_win' : 'win';
  if (r == 'loss') return t ? 'taunt_loss' : 'loss';
  return 'draw';
}

/// the texts row to use: `<kind>_f` when the other person is a girl (owner 1 Dec), else `<kind>`
String chKindFor(Map<String, dynamic> x, Map<String, dynamic> texts) {
  final k = chKind(x);
  final g = (x['other'] as Map?)?['gender'];
  return g == 'female' && texts.containsKey('${k}_f') ? '${k}_f' : k;
}

String _num(dynamic v) {
  final d = (v as num?)?.toDouble() ?? 0;
  return d == d.roundToDouble() ? d.toInt().toString() : d.toStringAsFixed(1);
}

/// fill {placeholders} with this challenge's values (Arabic or English)
String chFill(String s, Map<String, dynamic> x, Map<String, dynamic> me, bool ar) {
  final o = Map<String, dynamic>.from(x['other'] as Map? ?? {});
  final myN = '${me['name'] ?? '—'}', hisN = '${o['name'] ?? '—'}';
  final won = x['result'] == 'win';
  final ev = x['event'] is Map ? x['event'] as Map : const {};
  final v = {
    'me': myN, 'him': hisN,
    'winner': won ? myN : hisN, 'loser': won ? hisN : myN,
    'my_pts': _num(x['my_pts']), 'his_pts': _num(x['his_pts']),
    'arena': x['arena'] == 'WORLD' ? (AppLang.tr('challenges.main.world', 'World 🌍', 'العالم 🌍')) : (AppLang.tr('challenges.main.egypt', 'Egypt 🇪🇬', 'مصر 🇪🇬')),
    'gw': '${ar ? (ev['name_ar'] ?? ev['name_en'] ?? '') : (ev['name_en'] ?? '')}',
  };
  v.forEach((k, val) => s = s.replaceAll('{$k}', val));
  return s;
}

/// the pop-up; [onRevenge] = send a new challenge to him
Future<void> showChallengeResult(BuildContext context,
    {required Map<String, dynamic> item, required Map<String, dynamic> me, required Map<String, dynamic> texts, VoidCallback? onRevenge}) {
  return showGeneralDialog(
    context: context,
    useRootNavigator: true,
    barrierDismissible: true,
    barrierLabel: 'close',
    barrierColor: Colors.black.withValues(alpha: 0.82),
    transitionDuration: const Duration(milliseconds: 320),
    transitionBuilder: (_, a, __, child) => FadeTransition(opacity: a,
        child: ScaleTransition(scale: Tween(begin: 0.88, end: 1.0).animate(CurvedAnimation(parent: a, curve: Curves.easeOutBack)), child: child)),
    pageBuilder: (ctx, _, __) => _ResultView(item: item, me: me, texts: texts, onRevenge: onRevenge),
  );
}

class _ResultView extends StatefulWidget {
  const _ResultView({required this.item, required this.me, required this.texts, this.onRevenge});
  final Map<String, dynamic> item, me, texts;
  final VoidCallback? onRevenge;
  @override
  State<_ResultView> createState() => _ResultViewState();
}

class _ResultViewState extends State<_ResultView> {
  final _key = GlobalKey();
  bool _sharing = false;

  String get _kind => chKind(widget.item);
  String get _row => chKindFor(widget.item, widget.texts);
  Map<String, dynamic> get _t => Map<String, dynamic>.from(widget.texts[_row] as Map? ?? {});
  String _txt(String f) {
    final ar = AppLang.isArabic;
    return chFill('${_t['${f}_${ar ? 'ar' : 'en'}'] ?? ''}', widget.item, widget.me, ar);
  }

  Future<void> _share() async {
    if (_sharing) return;
    setState(() => _sharing = true);
    HapticFeedback.lightImpact();
    try {
      final b = _key.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      final img = await b?.toImage(pixelRatio: 3.6);
      final data = await img?.toByteData(format: ImageByteFormat.png);
      final text = '${_txt('share')}\n${Brand.shareLinkBase}';
      if (data == null) {
        await Share.share(text);
      } else {
        await Share.shareXFiles([XFile.fromData(data.buffer.asUint8List(), mimeType: 'image/png', name: 'bdgr_challenge.png')], text: text);
      }
    } catch (e) {
      debugPrint('challenge share error: $e');
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final k = _kind;
    final lost = k == 'loss' || k == 'taunt_loss';
    final w = MediaQuery.sizeOf(context).width;
    final cw = (w - 48).clamp(260.0, 340.0).toDouble();
    Widget btn(String t, Color bg, Color fg, VoidCallback? f) => SizedBox(height: 46, child: FilledButton(
        style: FilledButton.styleFrom(backgroundColor: bg, foregroundColor: fg, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
        onPressed: f, child: Text(t, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14.5))));
    return Directionality(
      textDirection: AppLang.isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: Material(type: MaterialType.transparency, child: Center(child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          RepaintBoundary(key: _key, child: ChallengeCard(width: cw, kind: k,
              title: _txt('title'), line: _txt('line'),
              me: widget.me, other: Map<String, dynamic>.from(widget.item['other'] as Map? ?? {}),
              myPts: _num(widget.item['my_pts']), hisPts: _num(widget.item['his_pts']),
              arena: '${widget.item['arena']}',
              gw: AppLang.t('${(widget.item['event'] as Map?)?['name_en'] ?? ''}', '${(widget.item['event'] as Map?)?['name_ar'] ?? ''}'))),
          const SizedBox(height: 16),
          SizedBox(width: cw, child: Column(children: [
            if (lost && widget.onRevenge != null) ...[
              SizedBox(width: double.infinity, child: btn(AppLang.tr('challenges.result_view.revenge', 'Revenge ⚔️', 'خد حقك ⚔️'), _red, Colors.white,
                  () { Navigator.of(context).pop(); widget.onRevenge!(); })),
              const SizedBox(height: 8),
            ],
            SizedBox(width: double.infinity, child: btn(
                _sharing ? '…' : (lost ? AppLang.tr('challenges.result_view.share', 'Share', 'شيّر') : AppLang.tr('challenges.result_view.share_2', 'Share 😎', 'شيّرها 😎')),
                lost ? Colors.white12 : _gold, lost ? Colors.white : Colors.black, _share)),
            TextButton(onPressed: () => Navigator.of(context).pop(),
                child: Text(AppLang.tr('challenges.result_view.close', 'Close', 'قفل'), style: const TextStyle(color: Colors.white54))),
          ])),
        ]),
      ))),
    );
  }
}

/// the card itself (also the shared PNG). Portrait 4:5.
class ChallengeCard extends StatelessWidget {
  const ChallengeCard({super.key, required this.width, required this.kind, required this.title, required this.line,
      required this.me, required this.other, required this.myPts, required this.hisPts, required this.arena, required this.gw});
  final double width;
  final String kind, title, line, myPts, hisPts, arena, gw;
  final Map<String, dynamic> me, other;

  @override
  Widget build(BuildContext context) {
    final win = kind == 'win' || kind == 'taunt_win';
    final draw = kind == 'draw';
    final taunt = kind.startsWith('taunt');
    final glow = draw ? const Color(0xFF8A8F99) : win ? _gold : _red;
    final s = width / 300;
    Widget side(Map<String, dynamic> u, String pts, bool winner) {
      final a = '${u['avatar'] ?? ''}';
      final size = 84 * s;
      final pic = a.isEmpty ? Image.asset(kChMascot, fit: BoxFit.cover)
          : Image(image: ResizeImage(MediaCache.image(a), width: 300), fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => Image.asset(kChMascot, fit: BoxFit.cover));
      return Expanded(child: Column(children: [
        SizedBox(height: 18 * s, child: winner && !draw ? Text('👑', style: TextStyle(fontSize: 16 * s)) : null),
        Opacity(opacity: winner || draw ? 1 : 0.55, child: Container(
          width: size, height: size, padding: EdgeInsets.all(3 * s),
          decoration: BoxDecoration(shape: BoxShape.circle,
              gradient: winner && !draw ? const LinearGradient(colors: [Color(0xFFFFE7A8), _gold, Color(0xFFB8862B)])
                  : const LinearGradient(colors: [Color(0xFF55585F), Color(0xFF3A3D42), Color(0xFF2A2C31)]),
              boxShadow: winner && !draw ? [BoxShadow(color: _gold.withValues(alpha: 0.45), blurRadius: 18 * s)] : null),
          child: ClipOval(child: Container(color: const Color(0xFF8A4A20), child: pic)),
        )),
        SizedBox(height: 8 * s),
        Text('${u['name'] ?? '—'}', maxLines: 1, overflow: TextOverflow.ellipsis,
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 13 * s)),
        Text(pts, style: TextStyle(color: winner && !draw ? _gold : Colors.white70, fontWeight: FontWeight.w900, fontSize: 26 * s, height: 1.15)),
        Text(AppLang.tr('challenges.challenge_card.pts', 'pts', 'نقطة'), style: TextStyle(color: Colors.white38, fontSize: 10 * s)),
      ]));
    }

    return Container(
      width: width, height: width * 1.25,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22 * s),
        border: Border.all(color: glow.withValues(alpha: taunt ? 0.9 : 0.45), width: taunt ? 2 : 1.2),
        gradient: RadialGradient(center: const Alignment(0, -0.35), radius: 1.05,
            colors: [glow.withValues(alpha: taunt ? 0.34 : 0.22), const Color(0xFF15161A), const Color(0xFF0B0B0D)], stops: const [0, 0.55, 1]),
      ),
      padding: EdgeInsets.fromLTRB(16 * s, 16 * s, 16 * s, 14 * s),
      child: Column(children: [
        Row(children: [
          Image.asset('assets/logo_white.png', height: 20 * s),
          const Spacer(),
          Container(
            padding: EdgeInsets.symmetric(horizontal: 9 * s, vertical: 4 * s),
            decoration: BoxDecoration(color: Colors.white10, borderRadius: BorderRadius.circular(20)),
            child: Text('⚔️ ${AppLang.tr('challenges.challenge_card.challenge', 'CHALLENGE', 'تحدي')} · ${arena == 'WORLD' ? '🌍' : '🇪🇬'}',
                style: TextStyle(color: Colors.white, fontSize: 10.5 * s, fontWeight: FontWeight.w800, letterSpacing: 0.4)),
          ),
        ]),
        if (gw.isNotEmpty) Padding(padding: EdgeInsets.only(top: 6 * s),
            child: Align(alignment: AlignmentDirectional.centerStart,
                child: Text(gw, style: TextStyle(color: Colors.white38, fontSize: 10.5 * s)))),
        const Spacer(),
        Directionality(textDirection: TextDirection.ltr, child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          side(me, myPts, win),
          Padding(padding: EdgeInsets.only(top: 52 * s),
              child: Text('VS', style: TextStyle(color: Colors.white30, fontWeight: FontWeight.w900, fontSize: 16 * s, letterSpacing: 1))),
          side(other, hisPts, !win && !draw),
        ])),
        const Spacer(),
        Text(title, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis,
            style: TextStyle(color: draw ? Colors.white : win ? _gold : Colors.white, fontWeight: FontWeight.w900, fontSize: 22 * s, height: 1.2)),
        SizedBox(height: 6 * s),
        Text(line, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis,
            style: TextStyle(color: Colors.white70, fontSize: 13 * s, height: 1.3)),
        const Spacer(),
        Text('BDGR FANTASY', style: TextStyle(color: Colors.white30, fontSize: 9.5 * s, fontWeight: FontWeight.w800, letterSpacing: 2.5)),
      ]),
    );
  }
}
