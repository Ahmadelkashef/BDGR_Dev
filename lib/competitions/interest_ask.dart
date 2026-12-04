import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../app_lang.dart';
import '../media_cache.dart';
import '../motion_kit.dart' show Buzz;
import 'competition_sports.dart';

// ═════════════════════════════════════════════════════════════════════════
// Sport question after a squad save (owner, 2 Dec 2026): the SECOND save (the first one = first achievement).
// ONE sport only → a small confirm on top ("We'll tell you first when the first X tournament opens")
// with Edit / Confirm → Confirm saves it as the favorite (pick_order 1) via competition_set_interests.
// The Competitions page then shows it as the favorite; other sports stay optional there.
// Server: interest_prompt() = {show (switch interest_ask = show AND no interest yet), texts {title_ar…}}.
// "Later" or closing = nothing saved, the flow just continues.
// ═════════════════════════════════════════════════════════════════════════

const _bigSix = ['football', 'padel', 'basketball', 'boxing', 'table_tennis', 'swimming'];

/// Shows the question when the server says so (owner 2 Dec: on the 2nd squad save). Never throws; true = it was shown.
Future<bool> maybeAskInterest(BuildContext context) async {
  try {
    final r = await Supabase.instance.client.rpc('interest_prompt');
    if (r is! Map || r['show'] != true || !context.mounted) return false;
    final texts = r['texts'] is Map ? Map<String, dynamic>.from(r['texts'] as Map) : <String, dynamic>{};
    await showModalBottomSheet<String>(
      context: context,
      useRootNavigator: true,
      useSafeArea: true,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF17181D),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (_) => _InterestSheet(texts: texts),
    );
    return true;
  } catch (_) {
    return false;
  }
}

class _InterestSheet extends StatefulWidget {
  const _InterestSheet({required this.texts});
  final Map<String, dynamic> texts;
  @override
  State<_InterestSheet> createState() => _InterestSheetState();
}

class _InterestSheetState extends State<_InterestSheet> {
  bool _more = false;
  bool _saving = false;

  String _tx(String k, String en, String ar, [String? sport]) {
    final v = widget.texts['${k}_${AppLang.isArabic ? 'ar' : 'en'}'];
    final s = (v is String && v.trim().isNotEmpty) ? v : AppLang.t(en, ar);
    return sport == null ? s : s.replaceAll('{sport}', sport);
  }

  Future<void> _pick(CompSport s) async {
    if (_saving) return;
    Buzz.tap();
    final name = s.name(AppLang.isArabic);
    final ok = await showDialog<bool>(
      context: context,
      barrierColor: Colors.black87,
      builder: (dc) => Dialog(
        backgroundColor: const Color(0xFF1E1F25),
        insetPadding: const EdgeInsets.symmetric(horizontal: 34),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 20, 18, 14),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: SizedBox(width: 96, height: 96, child: _SportImage(s)),
            ),
            const SizedBox(height: 12),
            Text(name, style: const TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w900)),
            const SizedBox(height: 8),
            Text(_tx('confirm', "We'll tell you first when the first {sport} tournament opens 🔔",
                    'أول بطولة {sport} هنبلغك بيها 🔔', name),
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white70, fontSize: 14, height: 1.5)),
            const SizedBox(height: 16),
            Row(children: [
              Expanded(child: OutlinedButton(
                onPressed: () => Navigator.of(dc).pop(false),
                style: OutlinedButton.styleFrom(foregroundColor: Colors.white70, side: const BorderSide(color: Color(0xFF3A3B42)),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                child: Text(AppLang.tr('competitions.interest_sheet.edit', 'Edit', 'تعديل'), style: const TextStyle(fontWeight: FontWeight.w700)),
              )),
              const SizedBox(width: 10),
              Expanded(child: FilledButton(
                onPressed: () => Navigator.of(dc).pop(true),
                style: FilledButton.styleFrom(backgroundColor: const Color(0xFFFF1F1F), foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                child: Text(AppLang.tr('competitions.interest_sheet.confirm', 'Confirm', 'تأكيد'), style: const TextStyle(fontWeight: FontWeight.w900)),
              )),
            ]),
          ]),
        ),
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _saving = true);
    try {
      await Supabase.instance.client.rpc('competition_set_interests', params: {'p_sports': [s.id]});
      Buzz.medium();
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: const Color(0xFF12351F),
        duration: const Duration(seconds: 2),
        content: Text(_tx('done', 'Your spot in {sport} tournaments is saved ✓', 'حجزت مكانك في بطولات {sport} ✓', name),
            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
      ));
      Navigator.of(context).pop(s.id);
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(
          content: Text(AppLang.tr('competitions.interest_sheet.something_went_wrong_try', 'Something went wrong, try again', 'حصلت مشكلة، جرّب تاني'))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final big = [for (final id in _bigSix) ...kCompSports.where((s) => s.id == id)];
    final rest = kCompSports.where((s) => !_bigSix.contains(s.id)).toList();
    return Directionality(
      textDirection: AppLang.isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.86),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
            Center(child: Container(width: 40, height: 4,
                decoration: BoxDecoration(color: const Color(0xFF44454C), borderRadius: BorderRadius.circular(2)))),
            const SizedBox(height: 12),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(color: const Color(0xFF12351F), borderRadius: BorderRadius.circular(20)),
                child: Text(AppLang.tr('competitions.interest_sheet.your_team_is_saved', '✓ Your team is saved', '✓ فريقك اتحفظ'),
                    style: const TextStyle(color: Color(0xFF4ADE80), fontSize: 12, fontWeight: FontWeight.w700)),
              ),
            ),
            const SizedBox(height: 10),
            Text(_tx('title', "You're not just a coach… you're a player too 🔥", 'إنت مش بس مدرب… إنت لاعب كمان 🔥'),
                style: const TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w900, height: 1.3)),
            const SizedBox(height: 6),
            Text(_tx('sub', 'Real BDGR tournaments are coming soon. Which sport would you play?',
                    'BDGR هتعمل بطولات حقيقية قريب. نفسك تنزل الملعب في أنهي رياضة؟'),
                style: const TextStyle(color: Color(0xFF9A9CA3), fontSize: 13.5, height: 1.5)),
            const SizedBox(height: 14),
            _grid(big, 84),
            const SizedBox(height: 10),
            if (!_more)
              OutlinedButton(
                onPressed: () => setState(() => _more = true),
                style: OutlinedButton.styleFrom(foregroundColor: Colors.white70, side: const BorderSide(color: Color(0xFF33343A)),
                    padding: const EdgeInsets.symmetric(vertical: 11),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                child: Text(AppLang.tr('competitions.interest_sheet.other_sports', 'Other sports ▾', 'رياضات تانية ▾')),
              )
            else
              _grid(rest, 70),
            const SizedBox(height: 6),
            TextButton(
              onPressed: _saving ? null : () => Navigator.of(context).pop(),
              child: Text(AppLang.tr('competitions.interest_sheet.later', 'Later', 'بعدين'), style: const TextStyle(color: Colors.white38)),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _grid(List<CompSport> list, double h) => GridView.count(
        crossAxisCount: 3,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        mainAxisSpacing: 9,
        crossAxisSpacing: 9,
        childAspectRatio: 1 / (h / 100),
        children: [
          for (final s in list)
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => _pick(s),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: Stack(fit: StackFit.expand, children: [
                  _SportImage(s),
                  const DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(
                      begin: Alignment.topCenter, end: Alignment.bottomCenter,
                      colors: [Color(0x22000000), Color(0x33000000), Color(0xCC000000)]))),
                  Align(
                    alignment: Alignment.bottomCenter,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(4, 0, 4, 7),
                      child: Text(s.name(AppLang.isArabic), maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w800)),
                    ),
                  ),
                ]),
              ),
            ),
        ],
      );
}

class _SportImage extends StatelessWidget {
  const _SportImage(this.s);
  final CompSport s;
  @override
  Widget build(BuildContext context) => Image(
        image: ResizeImage(MediaCache.image(s.imageUrl), width: 260),
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => Container(
          color: const Color(0xFF24262D),
          alignment: Alignment.center,
          child: Icon(s.icon, color: Colors.white54, size: 30),
        ),
      );
}
