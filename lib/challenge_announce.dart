import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_lang.dart';
import 'feature_teaser.dart';
import 'fantasy_challenges.dart' show openChallengesPage;
import 'local_store.dart';

// ═════════════════════════════════════════════════════════════════════════
// Challenges rollout (owner, 2 Dec): features come out one by one after the launch.
// Switch `app_settings.challenges` = off | announce | on (via fantasy_app_config, read at app open):
//   off      → no ⚔️ anywhere (feed, ranking, leagues, My Fantasy), no result pop-up
//   announce → "coming soon": the announcement page + feed story / pinned card, buttons still hidden
//   on       → live; the feed story / pinned card + a "NEW" tag stay `challenges_new_days` days after
//              `challenges_on_since` (stamped by the dashboard when it is switched on)
// Every spot has its own switch in `challenges_ui` {popup, story, pinned, new_tag}.
// The big page shows once per stage (phone keys `ch_ann_pre` / `ch_ann_on_<since>`) for users who saved a squad.
// ═════════════════════════════════════════════════════════════════════════

class ChallengeUi {
  ChallengeUi._();
  /// default = old behaviour (on) until the config arrives
  static String state = 'on';
  static Map<String, dynamic> _ui = const {};
  static DateTime? onSince;
  static int newDays = 2;
  /// the user saved a squad at least once (from the server)
  static bool plays = false;
  static final changes = ValueNotifier<int>(0);

  static bool get on => state == 'on';
  static bool get off => state == 'off';
  static bool get announcing => state == 'announce';

  static bool spot(String k) => (_ui[k] as num? ?? 1) == 1;

  /// "new" window after the switch-on
  static bool get fresh {
    if (!on || onSince == null) return false;
    return DateTime.now().difference(onSince!) < Duration(days: newDays);
  }

  /// small "NEW" tag next to ⚔️
  static bool get newTag => fresh && spot('new_tag');
  /// feed story circle / pinned card
  static bool get showStory => (announcing || fresh) && spot('story');
  static bool get showPinned => (announcing || fresh) && spot('pinned');

  static Future<void> loadCached() async {
    try {
      final s = await LocalStore.getStr('ch_state');
      if (s != null && s.isNotEmpty) state = s;
    } catch (_) {}
  }

  static void apply(Map r) {
    final before = '$state|$_ui|$onSince|$newDays|$plays';
    final s = '${r['challenges'] ?? ''}';
    if (s == 'off' || s == 'announce' || s == 'on') state = s;
    _ui = r['challenges_ui'] is Map ? Map<String, dynamic>.from(r['challenges_ui'] as Map) : const {};
    onSince = DateTime.tryParse('${r['challenges_on_since'] ?? ''}');
    newDays = (r['challenges_new_days'] as num?)?.toInt() ?? 2;
    plays = r['plays'] == true;
    LocalStore.setStr('ch_state', state).catchError((_) {});
    if (before != '$state|$_ui|$onSince|$newDays|$plays') changes.value++;
  }

  static String get popupKey => on ? 'ch_ann_on_${onSince?.millisecondsSinceEpoch ?? 0}' : 'ch_ann_pre';
}


const _bg = Color(0xFF0B0B0E);
const _red = Color(0xFFE53935);
const _red2 = Color(0xFFFF1A1A);
const kChMascot = 'assets/mascot/badger_hoodie.webp';
const kChMascotFace = 'assets/mascot/badger_hoodie_face.webp';

/// opens the announcement page (announce or on)
Future<void> showChallengeAnnouncement(BuildContext context) async {
  if (ChallengeUi.off) return;
  try { await LocalStore.setFlag(ChallengeUi.popupKey); } catch (_) {}
  if (!context.mounted) return;
  if (!TeaserTexts.classic) {
    await showFeatureTeaser(context, challengeTeaserSpec());
    return;
  }
  await Navigator.of(context, rootNavigator: true).push(PageRouteBuilder<void>(
    opaque: true,
    transitionDuration: const Duration(milliseconds: 420),
    pageBuilder: (_, __, ___) => const _ChAnnouncePage(),
    transitionsBuilder: (_, a, __, c) => FadeTransition(opacity: a,
        child: SlideTransition(position: Tween(begin: const Offset(0, 0.04), end: Offset.zero)
            .animate(CurvedAnimation(parent: a, curve: Curves.easeOutCubic)), child: c)),
  ));
}

/// when the Fantasy tab opens: once per stage, only for users who already saved a squad. true = it showed.
Future<bool> maybeShowChallengeAnnouncement(BuildContext context) async {
  if (ChallengeUi.off || !ChallengeUi.spot('popup') || !ChallengeUi.plays) return false;
  if (ChallengeUi.on && !ChallengeUi.fresh) return false;
  try { if (await LocalStore.getFlag(ChallengeUi.popupKey)) return false; } catch (_) { return false; }
  if (!context.mounted) return false;
  await showChallengeAnnouncement(context);
  return true;
}

/// the new teaser page (owner, 3 Dec): texts + colour from the dashboard (TeaserTexts 'challenges')
TeaserSpec challengeTeaserSpec() {
  const f = 'challenges';
  final live = ChallengeUi.on;
  return TeaserSpec(
    accent: TeaserTexts.accent(f),
    lines: TeaserTexts.lines(f),
    kicker: TeaserTexts.s(f, 'kicker'),
    badge: TeaserTexts.opt(f, live ? 'badge_new' : 'badge_soon'),
    steps: TeaserTexts.steps(f),
    cta: TeaserTexts.s(f, live ? 'cta_on' : 'cta_soon'),
    later: live ? TeaserTexts.opt(f, 'later') : null,
    note: TeaserTexts.opt(f, 'note'),
    onCta: (page) async {
      final nav = Navigator.of(page);
      if (live) {
        nav.pop();
        await openChallengesPage(nav.context);
      } else {
        nav.maybePop();
      }
    },
  );
}

/// for render tests
Widget challengeAnnouncePreview() => const _ChAnnouncePage();

class _ChAnnouncePage extends StatefulWidget {
  const _ChAnnouncePage();
  @override
  State<_ChAnnouncePage> createState() => _ChAnnouncePageState();
}

class _ChAnnouncePageState extends State<_ChAnnouncePage> with TickerProviderStateMixin {
  late final AnimationController _in = AnimationController(vsync: this, duration: const Duration(milliseconds: 1500));
  late final AnimationController _float = AnimationController(vsync: this, duration: const Duration(milliseconds: 3000));

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (MediaQuery.of(context).disableAnimations) {
        _in.value = 1;
      } else {
        _in.forward();
        _float.repeat(reverse: true);
      }
      HapticFeedback.mediumImpact();
    });
  }

  @override
  void dispose() {
    _in.dispose();
    _float.dispose();
    super.dispose();
  }

  Widget _step(int i, Widget child) => AnimatedBuilder(
        animation: _in,
        builder: (_, c) {
          final v = Curves.easeOutCubic.transform((_in.value * 1.6 - i * 0.1).clamp(0.0, 1.0));
          return Opacity(opacity: v, child: Transform.translate(offset: Offset(0, (1 - v) * 22), child: c));
        },
        child: child,
      );

  @override
  Widget build(BuildContext context) {
    final ar = AppLang.isArabic;
    final live = ChallengeUi.on;
    return Directionality(
      textDirection: ar ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        backgroundColor: _bg,
        body: Stack(children: [
          Positioned.fill(child: DecoratedBox(decoration: BoxDecoration(gradient: RadialGradient(
            center: const Alignment(0, -0.6), radius: 0.95,
            colors: [_red.withValues(alpha: 0.32), const Color(0xFF2A0808).withValues(alpha: 0.6), _bg],
            stops: const [0, 0.45, 1])))),
          SafeArea(child: Column(children: [
            Padding(padding: const EdgeInsets.fromLTRB(8, 4, 8, 0), child: Row(children: [
              IconButton(onPressed: () => Navigator.of(context).maybePop(), icon: const Icon(Icons.close, color: Colors.white70)),
              const Spacer(),
              Image.asset('assets/badger_white.png', height: 18, cacheHeight: 60),
              const SizedBox(width: 6),
              const Text('BDGR', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, letterSpacing: 2, fontSize: 12.5)),
              const Spacer(),
              const SizedBox(width: 48),
            ])),
            Expanded(child: ListView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 12), children: [
              _step(0, SizedBox(height: 230, child: Stack(alignment: Alignment.center, children: [
                Container(width: 200, height: 200, decoration: BoxDecoration(shape: BoxShape.circle,
                    boxShadow: [BoxShadow(color: _red.withValues(alpha: 0.40), blurRadius: 80, spreadRadius: 6)])),
                AnimatedBuilder(animation: _float, builder: (_, c) => Transform.translate(
                    offset: Offset(0, -6 + 12 * Curves.easeInOut.transform(_float.value)), child: c),
                  child: Container(
                    decoration: BoxDecoration(borderRadius: BorderRadius.circular(28),
                        border: Border.all(color: _red2.withValues(alpha: 0.85), width: 2),
                        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.5), blurRadius: 24, offset: const Offset(0, 10))]),
                    child: ClipRRect(borderRadius: BorderRadius.circular(26),
                        child: Image.asset(kChMascot, height: 214, fit: BoxFit.cover, cacheHeight: 700)))),
                PositionedDirectional(top: 16, end: 22, child: Transform.rotate(angle: ar ? 0.12 : -0.12, child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(color: live ? _red : const Color(0xFF3A3C42), borderRadius: BorderRadius.circular(20),
                      boxShadow: [if (live) BoxShadow(color: _red.withValues(alpha: 0.5), blurRadius: 14)]),
                  child: Text(live ? AppLang.tr('challenges.ch_announce_page.new', 'NEW', 'جديد') : AppLang.tr('challenges.ch_announce_page.soon', 'SOON', 'قريب'),
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 12, letterSpacing: 1.5)),
                ))),
                const PositionedDirectional(bottom: 6, start: 28, child: _Swords()),
              ]))),
              _step(1, Column(children: [
                Text(AppLang.tr('challenges.ch_announce_page.challenges', 'CHALLENGES', 'التحديات'), textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.white, fontSize: ar ? 34 : 32, fontWeight: FontWeight.w900, letterSpacing: ar ? 0 : 2, height: 1.1)),
                const SizedBox(height: 8),
                Text(AppLang.tr('challenges.ch_announce_page.think_you_are_better', 'Think you are better? Prove it.', 'فاكر نفسك أحسن؟ ورّيني.'), textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white70, fontSize: 15.5, fontWeight: FontWeight.w700)),
                const SizedBox(height: 14),
                Center(child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                  decoration: BoxDecoration(color: _red.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(22),
                      border: Border.all(color: _red.withValues(alpha: 0.6))),
                  child: Text(live ? AppLang.tr('challenges.ch_announce_page.live_now_1_vs', '⚔️  Live now · 1 vs 1 with anyone', '⚔️  شغالة دلوقتي · واحد قصاد واحد مع أي حد')
                      : AppLang.tr('challenges.ch_announce_page.coming_soon', '⏳  Coming soon', '⏳  قريب جدًا'),
                      style: const TextStyle(color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.w900)),
                )),
              ])),
              const SizedBox(height: 22),
              _step(2, Text(AppLang.tr('challenges.ch_announce_page.how_it_works', 'HOW IT WORKS', 'ماشية إزاي'),
                  style: TextStyle(color: Colors.white.withValues(alpha: 0.55), fontSize: 11.5, letterSpacing: ar ? 0 : 2.5, fontWeight: FontWeight.w900))),
              const SizedBox(height: 10),
              for (final (i, e) in [
                ('🎯', AppLang.tr('challenges.ch_announce_page.pick_someone', 'Pick someone', 'اختار حد'),
                    AppLang.tr('challenges.ch_announce_page.tap_on_anyone_in', 'Tap ⚔️ on anyone in the ranking, your leagues or the feed.', 'دوس ⚔️ جنب أي حد في الترتيب أو الليجز أو الفيد.')),
                ('🤝', AppLang.tr('challenges.ch_announce_page.he_accepts', 'He accepts', 'يوافق'),
                    AppLang.tr('challenges.ch_announce_page.he_must_accept_before', 'He must accept before the gameweek deadline.', 'لازم يوافق قبل ديدلاين الجولة.')),
                ('⚽', AppLang.tr('challenges.ch_announce_page.play_the_gameweek', 'Play the gameweek', 'العبوا الجولة'),
                    AppLang.tr('challenges.ch_announce_page.each_of_you_plays', 'Each of you plays with his own team, as usual.', 'كل واحد بيلعب بتشكيلته عادي.')),
                ('🏆', AppLang.tr('challenges.ch_announce_page.most_points_wins', 'Most points wins', 'الأكتر نقط يكسب'),
                    AppLang.tr('challenges.ch_announce_page.the_win_goes_to', 'The win goes to your trophy cabinet and adds level points.', 'المكسب بيتحط في دولاب كاساتك وبيزوّد نقط مستواك.')),
              ].indexed)
                _step(3 + i, _howRow(i + 1, e.$1, e.$2, e.$3)),
              const SizedBox(height: 8),
              _step(7, Text(AppLang.tr('challenges.ch_announce_page.max_5_challenges_per', 'Max 5 challenges per arena each gameweek · Egypt and World are separate · beat someone twice and he becomes your customer 😎', 'أقصى حاجة 5 تحديات في كل أرينا في الجولة · مصر والعالم كل واحدة لوحدها · اغلب حد مرتين يبقى زبونك 😎'),
                  textAlign: TextAlign.center, style: const TextStyle(color: Colors.white38, fontSize: 11.5, height: 1.45))),
            ])),
            Container(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
              decoration: BoxDecoration(color: _bg, border: Border(top: BorderSide(color: Colors.white.withValues(alpha: 0.06)))),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                SizedBox(width: double.infinity, height: 52, child: ElevatedButton(
                  onPressed: () async {
                    HapticFeedback.selectionClick();
                    final nav = Navigator.of(context);
                    if (live) {
                      nav.pop();
                      await openChallengesPage(nav.context);
                    } else {
                      nav.maybePop();
                    }
                  },
                  style: ElevatedButton.styleFrom(backgroundColor: _red, foregroundColor: Colors.white, elevation: 0,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
                  child: Text(live ? AppLang.tr('challenges.ch_announce_page.challenge_someone_now', 'Challenge someone now ⚔️', 'اتحدى حد دلوقتي ⚔️') : AppLang.tr('challenges.ch_announce_page.got_it_i_ll', 'Got it · I\'ll be ready 👊', 'تمام · هكون جاهز 👊'),
                      style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15.5)),
                )),
                if (live) TextButton(onPressed: () => Navigator.of(context).maybePop(),
                    child: Text(AppLang.tr('challenges.ch_announce_page.later', 'Later', 'بعدين'), style: const TextStyle(color: Colors.white54, fontWeight: FontWeight.w700))),
              ]),
            ),
          ])),
        ]),
      ),
    );
  }

  Widget _howRow(int n, String icon, String title, String body) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.04), borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.white10)),
          child: Row(children: [
            Container(width: 40, height: 40, alignment: Alignment.center,
                decoration: BoxDecoration(shape: BoxShape.circle, color: _red.withValues(alpha: 0.12), border: Border.all(color: _red.withValues(alpha: 0.5))),
                child: Text(icon, style: const TextStyle(fontSize: 18))),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('$n · $title', style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w900)),
              const SizedBox(height: 2),
              Text(body, style: const TextStyle(color: Colors.white60, fontSize: 12.5, height: 1.35)),
            ])),
          ]),
        ),
      );
}

class _Swords extends StatelessWidget {
  const _Swords();
  @override
  Widget build(BuildContext context) => Transform.rotate(angle: -math.pi / 14, child: Container(
        width: 52, height: 52, alignment: Alignment.center,
        decoration: BoxDecoration(shape: BoxShape.circle, color: const Color(0xFF16171B),
            border: Border.all(color: _red2, width: 2), boxShadow: [BoxShadow(color: _red.withValues(alpha: 0.5), blurRadius: 16)]),
        child: const Text('⚔️', style: TextStyle(fontSize: 24)),
      ));
}

/// small red "NEW" pill (next to ⚔️ while ChallengeUi.newTag)
Widget chNewPill() => Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
      decoration: BoxDecoration(color: _red, borderRadius: BorderRadius.circular(7)),
      child: Text(AppLang.tr('challenges.swords.new', 'NEW', 'جديد'), style: const TextStyle(color: Colors.white, fontSize: 8.5, fontWeight: FontWeight.w900, height: 1.2)),
    );

/// pinned card in the feed: mascot face + "Challenges · NEW / SOON" → the announcement
class ChAnnounceCard extends StatelessWidget {
  const ChAnnounceCard({super.key, required this.onTap});
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final live = ChallengeUi.on;
    if (!TeaserTexts.classic) {
      const f = 'challenges';
      return TeaserCard(feature: f, title: TeaserTexts.s(f, 'kicker'), onTap: onTap,
          line: TeaserTexts.s(f, live ? 'card_on' : 'card_soon'), badge: TeaserTexts.s(f, live ? 'badge_new' : 'badge_soon'));
    }
    return GestureDetector(
      onTap: () { HapticFeedback.selectionClick(); onTap(); },
      child: Container(
        padding: const EdgeInsets.fromLTRB(10, 10, 12, 10),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight,
              colors: [Color(0xFF3A0B0B), Color(0xFF1C0C0C), Color(0xFF141217)]),
          border: Border.all(color: _red.withValues(alpha: 0.6)),
        ),
        child: Row(children: [
          ClipOval(child: Image.asset(kChMascotFace, width: 50, height: 50, fit: BoxFit.cover, cacheWidth: 160)),
          const SizedBox(width: 10),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Row(children: [
              Flexible(child: Text('⚔️ ${AppLang.tr('challenges.ch_announce_card.challenges', 'Challenges', 'التحديات')}', maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w900))),
              const SizedBox(width: 6),
              Container(padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                  decoration: BoxDecoration(color: live ? _red : const Color(0xFF3A3C42), borderRadius: BorderRadius.circular(8)),
                  child: Text(live ? AppLang.tr('challenges.ch_announce_card.new', 'NEW', 'جديد') : AppLang.tr('challenges.ch_announce_card.soon', 'SOON', 'قريب'),
                      style: const TextStyle(color: Colors.white, fontSize: 9.5, fontWeight: FontWeight.w900))),
            ]),
            const SizedBox(height: 2),
            Text(live ? AppLang.tr('challenges.ch_announce_card.1_vs_1_with', '1 vs 1 with anyone · most points wins', 'واحد قصاد واحد مع أي حد · الأكتر نقط يكسب')
                : AppLang.tr('challenges.ch_announce_card.coming_soon_get_ready', 'Coming soon · get ready', 'قريب جدًا · جهّز نفسك'),
                maxLines: 1, overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Color(0xFFFF8A80), fontSize: 12, fontWeight: FontWeight.w800)),
          ])),
          Text(AppLang.isArabic ? '‹' : '›', style: const TextStyle(color: Color(0xFFFF8A80), fontSize: 22, fontWeight: FontWeight.w900)),
        ]),
      ),
    );
  }
}

/// HIGHLIGHTS circle in the feed
class ChStoryCircle extends StatelessWidget {
  const ChStoryCircle({super.key, required this.onTap});
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => !TeaserTexts.classic
      ? TeaserStoryCircle(feature: 'challenges', onTap: onTap, label: AppLang.tr('challenges.ch_story_circle.challenges', 'Challenges', 'التحديات'),
          badge: TeaserTexts.s('challenges', ChallengeUi.on ? 'badge_new' : 'badge_soon'))
      : Padding(
        padding: const EdgeInsetsDirectional.only(end: 12),
        child: GestureDetector(
          onTap: () { HapticFeedback.selectionClick(); onTap(); },
          child: SizedBox(width: 78, child: Column(children: [
            Stack(clipBehavior: Clip.none, alignment: Alignment.bottomCenter, children: [
              Container(
                width: 74, height: 74, padding: const EdgeInsets.all(3),
                decoration: const BoxDecoration(shape: BoxShape.circle,
                    gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight,
                        colors: [Color(0xFFFF8A80), Color(0xFFE53935), Color(0xFF7A0E0E)])),
                child: Container(
                  decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: const Color(0xFF0B0B0D), width: 2.5)),
                  clipBehavior: Clip.antiAlias,
                  child: Image.asset(kChMascotFace, fit: BoxFit.cover, cacheWidth: 200),
                ),
              ),
              Positioned(bottom: -7, child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1.5),
                decoration: BoxDecoration(color: ChallengeUi.on ? _red : const Color(0xFF3A3C42), borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFF0B0B0D), width: 1.5)),
                child: Text(ChallengeUi.on ? AppLang.tr('challenges.ch_story_circle.new', 'NEW', 'جديد') : AppLang.tr('challenges.ch_story_circle.soon', 'SOON', 'قريب'),
                    style: const TextStyle(color: Colors.white, fontSize: 9.5, fontWeight: FontWeight.w900)),
              )),
            ]),
            const SizedBox(height: 10),
            Text(AppLang.tr('challenges.ch_story_circle.challenges', 'Challenges', 'التحديات'), maxLines: 2, textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white, fontSize: 11, height: 1.15)),
          ])),
        ),
      );
}
