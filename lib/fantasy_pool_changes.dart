// Gameweek players changed (owner, 2 Dec 2026).
// The admin added / removed players of an OPEN round in the dashboard (لعيبة الجولة → حفظ).
// Server: pool_changes_pending() = unseen changes of rounds still open (merged per round),
//         pool_changes_ack(ids) = "فهمت" (recorded, the dashboard shows who saw it).
// The screen is MANDATORY: no ✕, no back, no tap outside — only "Got it".
// A removed player who was in my team → his spot is empty now → "Got it · complete my team".
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'app_lang.dart';
import 'media_cache.dart';
import 'safe_svg.dart';

class PoolChanges {
  PoolChanges._();
  /// bumped by a `pool_change` push (tap or in-app banner) → the Fantasy tab checks again
  static final ValueNotifier<int> check = ValueNotifier(0);
  static bool _open = false;
  static bool _busy = false;
}

/// shows the screen when something is waiting. [onDone] gets the arenas of the shown rounds and whether my team was hit.
Future<void> maybeShowPoolChanges(BuildContext context,
    {required void Function(String type, bool hit) onDone}) async {
  if (PoolChanges._open || PoolChanges._busy) return;
  final sb = Supabase.instance.client;
  if (sb.auth.currentUser == null) return;
  List rounds;
  PoolChanges._busy = true;
  try {
    final r = await sb.rpc('pool_changes_pending');
    rounds = r is List ? r : const [];
  } catch (_) { return; } finally { PoolChanges._busy = false; }
  if (rounds.isEmpty || !context.mounted || PoolChanges._open) return;
  PoolChanges._open = true;
  final list = [for (final x in rounds) Map<String, dynamic>.from(x as Map)];
  HapticFeedback.mediumImpact();
  try {
    await showGeneralDialog<void>(
      context: context, useRootNavigator: true, barrierDismissible: false,
      barrierColor: Colors.black.withOpacity(0.82),
      transitionDuration: const Duration(milliseconds: 260),
      transitionBuilder: (_, a, __, child) => FadeTransition(opacity: a,
        child: ScaleTransition(scale: Tween(begin: 0.94, end: 1.0).animate(CurvedAnimation(parent: a, curve: Curves.easeOutCubic)), child: child)),
      pageBuilder: (ctx, _, __) => _PoolChangesView(rounds: list),
    );
  } finally {
    PoolChanges._open = false;
  }
  for (final r in list) {
    onDone('${r['type']}', r['hit'] == true);
  }
}

class _PoolChangesView extends StatefulWidget {
  const _PoolChangesView({required this.rounds});
  final List<Map<String, dynamic>> rounds;
  @override
  State<_PoolChangesView> createState() => _PoolChangesViewState();
}

class _PoolChangesViewState extends State<_PoolChangesView> {
  bool _busy = false;
  bool get ar => AppLang.isArabic;
  String t(String en, String a) => ar ? a : en;
  bool get _hit => widget.rounds.any((r) => r['hit'] == true);

  Future<void> _ack() async {
    if (_busy) return;
    setState(() => _busy = true);
    final ids = <String>[for (final r in widget.rounds) for (final i in (r['ids'] as List? ?? const [])) '$i'];
    try {
      await Supabase.instance.client.rpc('pool_changes_ack', params: {'p_ids': ids});
    } catch (_) {
      // no network: keep the screen, he taps again
      if (mounted) {
        setState(() => _busy = false);
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(AppLang.tr('fantasy.pool_changes_view.no_connection_try_again', 'No connection, try again', 'مفيش نت، جرّب تاني'))));
      }
      return;
    }
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.of(context).padding;
    return PopScope(canPop: false, child: Directionality(
      textDirection: ar ? TextDirection.rtl : TextDirection.ltr,
      child: Material(color: Colors.transparent, child: Center(child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 460, maxHeight: MediaQuery.of(context).size.height - pad.top - pad.bottom - 40),
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(color: const Color(0xFF141518), borderRadius: BorderRadius.circular(22),
            border: Border.all(color: const Color(0xFFE53935).withOpacity(0.55)),
            boxShadow: [BoxShadow(color: const Color(0xFFE53935).withOpacity(0.18), blurRadius: 30)]),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            // header
            Padding(padding: const EdgeInsets.fromLTRB(18, 20, 18, 6), child: Column(children: [
              Container(width: 54, height: 54, alignment: Alignment.center,
                decoration: BoxDecoration(shape: BoxShape.circle, color: const Color(0xFFE53935).withOpacity(0.15),
                  border: Border.all(color: const Color(0xFFE53935).withOpacity(0.6))),
                child: const Icon(Icons.swap_horiz_rounded, color: Color(0xFFFF5C5C), size: 30)),
              const SizedBox(height: 12),
              Text(AppLang.tr('fantasy.pool_changes_view.gameweek_players_changed', 'Gameweek players changed', 'تعديل في لعيبة الجولة'), textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w900)),
              const SizedBox(height: 6),
              Text(_hit
                  ? AppLang.tr('fantasy.pool_changes_view.a_player_in_your', 'A player in your team is out of this gameweek. His spot is empty: pick someone before the deadline.', 'لعيب في فريقك اتشال من الجولة دي، ومكانه بقى فاضي. اختار حد مكانه قبل الديدلاين.')
                  : AppLang.tr('fantasy.pool_changes_view.here_is_what_changed', 'Here is what changed in the players you can pick.', 'ده اللي اتغيّر في اللعيبة اللي تقدر تختارهم.'),
                textAlign: TextAlign.center,
                style: TextStyle(color: _hit ? const Color(0xFFFF8A80) : Colors.white60, fontSize: 13, height: 1.45, fontWeight: FontWeight.w600)),
            ])),
            Flexible(child: ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(14, 8, 14, 8), children: [
              for (final r in widget.rounds) ..._round(r),
            ])),
            Padding(padding: const EdgeInsets.fromLTRB(16, 6, 16, 16), child: SizedBox(width: double.infinity, height: 52,
              child: ElevatedButton(
                onPressed: _busy ? null : _ack,
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFE53935), foregroundColor: Colors.white,
                  disabledBackgroundColor: const Color(0xFFE53935).withOpacity(0.5), elevation: 0,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
                child: _busy
                  ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white))
                  : Text(_hit ? AppLang.tr('fantasy.pool_changes_view.got_it_complete_my', 'Got it · complete my team', 'فهمت · كمّل فريقي') : AppLang.tr('fantasy.pool_changes_view.got_it', 'Got it ✓', 'فهمت ✓'),
                      style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15.5))))),
          ])))))));
  }

  List<Widget> _round(Map<String, dynamic> r) {
    final world = r['type'] == 'WORLD';
    final added = [for (final x in (r['added'] as List? ?? const [])) Map<String, dynamic>.from(x as Map)];
    final removed = [for (final x in (r['removed'] as List? ?? const [])) Map<String, dynamic>.from(x as Map)];
    removed.sort((a, b) => (b['in_my_squad'] == true ? 1 : 0) - (a['in_my_squad'] == true ? 1 : 0));
    return [
      Padding(padding: const EdgeInsets.fromLTRB(4, 8, 4, 6), child: Text(
        '${world ? '🌍' : '🇪🇬'} ${AppLang.tr('fantasy.pool_changes_view.current_gw', 'Current GW', 'الجولة الحالية')} · ${world ? AppLang.tr('fantasy.pool_changes_view.world', 'World', 'العالم') : AppLang.tr('fantasy.pool_changes_view.egypt', 'Egypt', 'مصر')}',
        style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w900))),
      if (removed.isNotEmpty) ...[
        _label('➖', AppLang.tr('fantasy.pool_changes_view.out_of_this_gameweek', 'Out of this gameweek ({length})', 'اتشالوا من الجولة ({length})', {'length': removed.length}), const Color(0xFFFF5C5C)),
        for (final p in removed) _row(p, out: true),
      ],
      if (added.isNotEmpty) ...[
        _label('➕', AppLang.tr('fantasy.pool_changes_view.new_in_this_gameweek', 'New in this gameweek ({length})', 'اتضافوا للجولة ({length})', {'length': added.length}), const Color(0xFF4CAF50)),
        for (final p in added) _row(p, out: false),
      ],
      const SizedBox(height: 6),
    ];
  }

  Widget _label(String ic, String text, Color c) => Padding(padding: const EdgeInsets.fromLTRB(4, 8, 4, 4),
    child: Text('$ic $text', style: TextStyle(color: c, fontSize: 12.5, fontWeight: FontWeight.w900)));

  Widget _row(Map<String, dynamic> p, {required bool out}) {
    final mine = p['in_my_squad'] == true;
    final team = p['team'] is Map ? Map<String, dynamic>.from(p['team'] as Map) : const <String, dynamic>{};
    final name = ar ? (p['name_ar'] ?? p['name_en']) : (p['name_en'] ?? p['name_ar']);
    final club = ar ? (team['name_ar'] ?? team['name_en']) : (team['name_en'] ?? team['name_ar']);
    final photo = p['photo']?.toString();
    final logo = team['logo']?.toString();
    return Container(
      margin: const EdgeInsets.only(top: 6),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: mine ? const Color(0xFFE53935).withOpacity(0.12) : const Color(0xFF1C1D21),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: mine ? const Color(0xFFE53935).withOpacity(0.7) : Colors.white10)),
      child: Row(children: [
        ClipRRect(borderRadius: BorderRadius.circular(9), child: Container(width: 40, height: 40, color: const Color(0xFF26282D),
          child: (photo != null && photo.startsWith('http'))
            ? Image(image: ResizeImage(MediaCache.image(photo), width: 120), fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => const Icon(Icons.person, color: Colors.white24))
            : const Icon(Icons.person, color: Colors.white24))),
        const SizedBox(width: 10),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('$name', maxLines: 1, overflow: TextOverflow.ellipsis,
            style: TextStyle(color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.w800,
              decoration: out ? TextDecoration.lineThrough : null, decorationColor: Colors.white38)),
          const SizedBox(height: 2),
          Row(children: [
            if (logo != null && logo.startsWith('http')) ...[
              SizedBox(width: 14, height: 14, child: logo.toLowerCase().contains('.svg')
                ? SafeSvgNet(logo, width: 14, height: 14)
                : Image(image: ResizeImage(MediaCache.image(logo), width: 48), errorBuilder: (_, __, ___) => const SizedBox())),
              const SizedBox(width: 5),
            ],
            Flexible(child: Text('${club ?? ''}${(p['exact_position'] ?? p['position']) != null ? ' · ${p['exact_position'] ?? p['position']}' : ''}',
              maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white54, fontSize: 11.5, fontWeight: FontWeight.w600))),
          ]),
        ])),
        if (mine) Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(color: const Color(0xFFE53935), borderRadius: BorderRadius.circular(8)),
          child: Text(AppLang.tr('fantasy.pool_changes_view.in_your_team', 'In your team', 'في فريقك'), style: const TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w900))),
      ]),
    );
  }
}
