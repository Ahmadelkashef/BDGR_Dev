import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../app_lang.dart';
import '../local_store.dart';
import '../motion_kit.dart';
import '../push/push_ask.dart' show PushRemindButton;
import 'level_looks.dart' show ConfettiBit, ConfettiPainter;
import 'profile_trophies.dart';
import 'complete_profile.dart' show showCompleteProfileSheet;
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

// owner 2 Dec: the moment shows a small cabinet shelf (GW1 ticket lit, "Complete profile" still dim) + the
// New → Rookie bar; "Complete my profile (+30)" opens the sheet right here; when it is done the medal lights up,
// the bar grows and the next step is "save next gameweek's team → Rookie". He stays in the fantasy (no page jump).
class _FirstViewState extends State<_FirstView> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 2200));
  late final List<ConfettiBit> _bits = List.generate(70, (_) => ConfettiBit(math.Random()));
  late ProfileTrophies _t = widget.t;
  bool _justDone = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    Future.delayed(const Duration(milliseconds: 150), () {
      if (!mounted) return;
      _c.forward();
      Buzz.medium();
      Future.delayed(const Duration(milliseconds: 160), Buzz.medium);
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  ArenaLevel get _lv {
    final a = ArenaLevel.of(_t, 'LOCAL'), b = ArenaLevel.of(_t, 'WORLD');
    return a.points >= b.points ? a : b;
  }

  Future<void> _complete() async {
    if (_busy) return;
    setState(() => _busy = true);
    final ok = await showCompleteProfileSheet(context);
    if (!mounted) return;
    if (ok) {
      final n = await ProfileTrophies.load(widget.uid);
      if (!mounted) return;
      if (n != null) _t = n;
      _justDone = true;
      Buzz.medium();
    }
    setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final calm = calmMotion(context);
    final pts = ProfileUi.levelPts['round'] ?? 2;
    final prof = ProfileUi.levelPts['profile'] ?? 30;
    final done = _t.profileComplete;
    final lv = _lv;
    final next = lv.next;
    final nextName = levelName(lv.level + 1);
    final frac = next == null ? 1.0 : ((lv.points - lv.floor) / (next - lv.floor)).clamp(0.0, 1.0).toDouble();
    final after = lv.points + (done ? 0 : prof);
    final ghost = (next == null || done) ? 0.0
        : ((after - lv.floor) / (next - lv.floor)).clamp(0.0, 1.0).toDouble();
    String hint;
    if (next == null) {
      hint = '';
    } else if (!done) {
      hint = after >= next
          ? AppLang.t('Complete your profile: +$prof → you become $nextName!', 'كمّل بروفايلك: +$prof ← هتبقى $nextName!')
          : AppLang.t('Complete your profile = $after / $next · almost $nextName', 'كمّل بروفايلك = $after / $next · قربت جداً من $nextName');
    } else {
      final need = next - lv.points;
      hint = need <= pts
          ? AppLang.t("Save next gameweek's team → you become $nextName 🔥", 'احفظ فريق الجولة الجاية ← تبقى $nextName 🔥')
          : AppLang.t('$need pts to $nextName · keep saving your team every gameweek 🔥', 'فاضل $need نقطة لـ $nextName · احفظ فريقك كل جولة 🔥');
    }
    return Material(
      type: MaterialType.transparency,
      child: Stack(children: [
        if (!calm) Positioned.fill(child: IgnorePointer(child: AnimatedBuilder(animation: _c,
            builder: (_, __) => CustomPaint(painter: ConfettiPainter(_bits, ((_c.value - 0.2) / 0.8).clamp(0.0, 1.0).toDouble(),
                const [Color(0xFFFFD27A), Color(0xFFFF3B3B), Colors.white, Color(0xFFC97B45)]))))),
        Center(child: SingleChildScrollView(padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 24),
          child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 380), child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(_justDone ? '+$prof POINTS' : AppLang.t('YOUR FIRST ACHIEVEMENT', 'أول إنجاز ليك'),
              style: const TextStyle(color: Color(0xFFFFD27A), fontSize: 12, letterSpacing: 3, fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          Text(_justDone ? AppLang.t('Your profile lit up ✨', 'البروفايل نوّر ✨') : AppLang.t('First round 🎉', 'First round 🎉'),
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w900)),
          const SizedBox(height: 4),
          Text(_justDone ? AppLang.t('One step left', 'فاضل خطوة واحدة')
                  : AppLang.t('+$pts points · your cabinet lit its first trophy', '+$pts نقطة · الدولاب بتاعك نوّر أول حاجة'),
              textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70, fontSize: 14)),
          const SizedBox(height: 16),
          // the mini cabinet shelf
          Container(
            padding: const EdgeInsets.fromLTRB(10, 14, 10, 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFF2E2F36)),
              gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter,
                  colors: [Color(0xFF22232A), Color(0xFF18191E)]),
            ),
            child: Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
              _item(AnimatedBuilder(
                animation: _c,
                builder: (_, child) {
                  final v = calm ? 1.0 : Curves.elasticOut.transform((_c.value / 0.6).clamp(0.0, 1.0).toDouble());
                  return Transform.scale(scale: 0.3 + 0.7 * v, child: child);
                },
                child: debutTrophyArt(66),
              ), 'First round', '+$pts ✓', true),
              _item(AnimatedSwitcher(
                duration: const Duration(milliseconds: 500),
                transitionBuilder: (c, a) => ScaleTransition(scale: CurvedAnimation(parent: a, curve: Curves.elasticOut), child: c),
                child: KeyedSubtree(key: ValueKey(done), child: profileTrophyArt(66, lit: done)),
              ), AppLang.t('Complete profile', 'كمّل بروفايلك'), done ? '+$prof ✓' : '+$prof 🔒', done),
            ]),
          ),
          const SizedBox(height: 10),
          // the level bar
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
                  tween: Tween(begin: 0, end: frac), duration: const Duration(milliseconds: 1400), curve: Curves.easeOutCubic,
                  builder: (_, f, __) => Stack(children: [
                    Container(color: Colors.white10),
                    if (ghost > f) FractionallySizedBox(widthFactor: ghost, child: Container(color: const Color(0x33FFD27A))),
                    FractionallySizedBox(widthFactor: f, child: Container(decoration: const BoxDecoration(
                        gradient: LinearGradient(colors: [Color(0xFFFF3B3B), Color(0xFFFFD27A)])))),
                  ]),
                ))),
              if (hint.isNotEmpty) ...[
                const SizedBox(height: 7),
                Text(hint, style: const TextStyle(color: Color(0xFFFFD27A), fontSize: 12, fontWeight: FontWeight.w700, height: 1.35)),
              ],
            ]),
          ),
          const SizedBox(height: 16),
          SizedBox(width: double.infinity, child: FilledButton(
            onPressed: _busy ? null : (done ? () => Navigator.of(context).pop(false) : _complete),
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFFFF1F1F), foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13))),
            child: Text(done ? AppLang.t('Great 💪', 'تمام 💪') : AppLang.t('Complete my profile (+$prof)', 'كمّل بروفايلي (+$prof)'),
                style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
          )),
          const SizedBox(height: 8),
          SizedBox(width: double.infinity, child: OutlinedButton(
            onPressed: () => Navigator.of(context).pop(done),
            style: OutlinedButton.styleFrom(foregroundColor: Colors.white70, side: const BorderSide(color: Color(0xFF3A3B42)),
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13))),
            child: Text(done ? AppLang.t('See my profile', 'شوف بروفايلي') : AppLang.t('Later', 'بعدين')),
          )),
          // owner 28 Nov: the notification permission is offered here (first save), not at app open
          const PushRemindButton(),
        ])))),
      ]),
    );
  }

  Widget _item(Widget art, String label, String pts, bool lit) => SizedBox(width: 110, child: Column(children: [
        SizedBox(height: 90, child: Center(child: art)),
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
