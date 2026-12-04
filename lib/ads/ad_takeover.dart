import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../app_lang.dart';
import 'ad_widgets.dart';
import '../media_cache.dart';


/// الإعلان الكبير في 5 أماكن (الأونر 4 ديسمبر): تاب 0 الهوم · 1 الفانتازي (بعد الأنيميشن) · 2 الفيد · 3 المسابقات · 4 البروفايل.
/// إعلان واحد بس على الشاشة: لو فيه واحد مفتوح، التاني بيستنى لحد ما يتقفل (وبيظهر بس لو تابه لسه قدام اليوزر).
/// مفيش حملة على المكان = مفيش حاجة خالص.
class TabTakeovers {
  static const places = ['home_takeover', 'fantasy_takeover', 'feed_takeover', 'competitions_takeover', 'profile_takeover'];
  /// true وإعلان كبير على الشاشة (الفيد بيوقف فيديوهاته تحته)
  static final ValueNotifier<bool> open = ValueNotifier<bool>(false);
  static final Set<String> _pending = {};
  static Future<void> _chain = Future.value();

  /// [isCurrent]: التاب ده لسه هو اللي قدام اليوزر؟ · [waitReady]: يستنى حاجة الأول (أنيميشن الفانتازي)
  static void onTab(BuildContext context, int tab, bool Function() isCurrent, {Future<void> Function()? waitReady}) {
    if (tab < 0 || tab >= places.length) return;
    final place = places[tab];
    if (!_pending.add(place)) return;
    _chain = _chain.then((_) async {
      try {
        if (waitReady != null) await waitReady();
        // لو فيه نافذة مفتوحة (الشروط، الإشعارات، الترحيب…) نستنى لحد ما تتقفل
        for (var i = 0; i < 20; i++) {
          await AdsRouteGuard.waitClear();
          await Future<void>.delayed(const Duration(milliseconds: 500));
          if (AdsRouteGuard.clear) break;
        }
        if (!context.mounted || !isCurrent() || !AdsRouteGuard.clear) return;
        final ad = await Ads.takeoverFor(place);
        if (ad == null || !context.mounted || !isCurrent()) return;
        open.value = true;
        await _push(context, ad);
      } catch (e) {
        debugPrint('Takeover failed: $e');
      } finally {
        open.value = false;
        _pending.remove(place);
      }
    });
  }

  static Future<void> _push(BuildContext context, AdItem ad) =>
      Navigator.of(context, rootNavigator: true).push(PageRouteBuilder<void>(
        opaque: false,
        barrierColor: Colors.black.withOpacity(0.72),
        transitionDuration: const Duration(milliseconds: 320),
        reverseTransitionDuration: const Duration(milliseconds: 450),
        pageBuilder: (_, __, ___) => _TakeoverPage(ad: ad, dock: false),
        transitionsBuilder: (_, a, __, child) => FadeTransition(
          opacity: a,
          child: ScaleTransition(scale: Tween(begin: 0.94, end: 1.0).animate(CurvedAnimation(parent: a, curve: Curves.easeOutCubic)), child: child),
        ),
      ));
}

String takeoverHeroTag(AdItem ad) => 'ad-dock-${ad.id}';

/// شكل الإعلان وهو بيطير من الكارت الكبير لمكان البانر
Widget takeoverShuttle(BuildContext _, Animation<double> anim, HeroFlightDirection __, BuildContext from, BuildContext to) {
  final hero = (to.widget is Hero ? to.widget : from.widget) as Hero;
  return AnimatedBuilder(
    animation: anim,
    builder: (_, child) => ClipRRect(borderRadius: BorderRadius.circular(14 + 10 * (1 - anim.value)), child: child),
    child: hero.child is AdMedia ? hero.child : const ColoredBox(color: Color(0xFF15151B)),
  );
}

/// نفس كارت الـ Takeover (كام ثانية وبيتقفل لوحده) بس من دوسة على بانر في أي مكان.
/// مش بينزل في الهوم (مفيش dock) — بيتقفل ويرجع اليوزر مكانه والبانر زي ما هو.
Future<void> showAdModal(BuildContext context, AdItem ad) {
  Ads.click(ad);
  return Navigator.of(context, rootNavigator: true).push(PageRouteBuilder<void>(
    opaque: false,
    barrierColor: Colors.black.withOpacity(0.72),
    transitionDuration: const Duration(milliseconds: 320),
    reverseTransitionDuration: const Duration(milliseconds: 280),
    pageBuilder: (_, __, ___) => _TakeoverPage(ad: ad, dock: false),
    transitionsBuilder: (_, a, __, child) => FadeTransition(
      opacity: a,
      child: ScaleTransition(scale: Tween(begin: 0.94, end: 1.0).animate(CurvedAnimation(parent: a, curve: Curves.easeOutCubic)), child: child),
    ),
  ));
}

/// دوسة على بانر: لينك برّه (موقع / تطبيق) → يفتحه على طول؛ غير كده (مفيش لينك، أو صفحة جوه التطبيق) → الكارت الكبير
void onAdBannerTap(BuildContext context, AdItem ad) {
  if (ad.hasLink && ad.linkType != 'deeplink' && ad.details == null) {
    Ads.open(ad);
  } else {
    showAdModal(context, ad);
  }
}

/// البانر اللي بيفضل في الهوم بعد ما الـ Takeover يتقفل
class DockedTakeoverBanner extends StatelessWidget {
  const DockedTakeoverBanner(this.ad, {super.key, this.height});
  final AdItem ad;
  /// ارتفاع ثابت (الهوم بيحسبه عشان كله يبان من غير سكرول)؛ null = نسبة 3.2
  final double? height;
  @override
  Widget build(BuildContext context) => AdImpression(
        ad: ad,
        child: GestureDetector(
          onTap: () => openTakeoverDetails(context, ad),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: _box(
              Stack(fit: StackFit.expand, children: [
                Hero(tag: takeoverHeroTag(ad), flightShuttleBuilder: takeoverShuttle, child: AdMedia(ad)),
                const DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(
                    begin: Alignment.topCenter, end: Alignment.bottomCenter,
                    colors: [Color(0x00000000), Color(0xAA000000)]))),
                PositionedDirectional(top: 8, end: 8, child: AdLabel(demo: ad.demo)),
                if (ad.title != null)
                  PositionedDirectional(start: 12, end: 12, bottom: 9, child: Text(ad.title!, maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: ad.fg ?? Colors.white, fontSize: 13.5, fontWeight: FontWeight.w800))),
              ]),
            ),
          ),
        ),
      );

  Widget _box(Widget child) =>
      height == null ? AspectRatio(aspectRatio: 3.2, child: child) : SizedBox(height: height, child: child);
}

/// "اعرف أكتر": لو فيه تفاصيل (بريميوم) → صفحة جوه التطبيق، وإلا → اللينك على طول
void openTakeoverDetails(BuildContext context, AdItem ad) {
  if (ad.details == null) {
    Ads.open(ad);
    return;
  }
  Ads.click(ad);
  Navigator.of(context, rootNavigator: true).push(MaterialPageRoute<void>(builder: (_) => _TakeoverDetails(ad: ad)));
}

class _TakeoverPage extends StatefulWidget {
  const _TakeoverPage({required this.ad, this.dock = true});
  final AdItem ad;
  /// true = Takeover الهوم (بينزل مكانه كبانر)؛ false = من دوسة على بانر (بيتقفل وبس)
  final bool dock;
  @override
  State<_TakeoverPage> createState() => _TakeoverPageState();
}

class _TakeoverPageState extends State<_TakeoverPage> with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _p;
  Timer? _closeTimer;
  bool _canClose = false, _closing = false, _counted = false;
  /// ب / ج: تقدّم الفيديو الحقيقي (الشريط) + الفيديو خلص (شاشة النهاية)
  final ValueNotifier<double> _vp = ValueNotifier<double>(0);
  bool _ended = false;

  @override
  void initState() {
    super.initState();
    // 3 أوضاع من الداشبورد (الأونر 4 ديسمبر):
    //  auto    = بيقعد 2–5 ثواني ويتقفل لوحده، والفيديو بيتقطع عندها
    //  x       = بيفضل لحد ✕ (ظاهرة على طول)، الفيديو بيكمّل لآخره ويقف على آخر لقطة
    //  x_after = الثواني = إمتى ✕ تظهر بس، والفيديو بيكمّل لآخره ويقف على آخر لقطة
    final mode = _mode;
    final secs = mode == 'auto' ? (widget.ad.durationS ?? 3).clamp(2, 5).toInt() : (widget.ad.durationS ?? 3).clamp(1, 15).toInt();
    _p = AnimationController(vsync: this, duration: Duration(seconds: secs))
      ..addStatusListener((s) {
        if (s != AnimationStatus.completed) return;
        if (mode == 'auto') {
          _close();
        } else if (!_canClose && mounted) {
          setState(() => _canClose = true);
        }
      })
      // المشاهدة بتتحسب بس بعد ثانية فعلية والإعلان ظاهر (مش وهو مستخبي تحت نافذة)
      ..addListener(() {
        if (!_counted && _p.value * secs >= 1) { _counted = true; Ads.impression(widget.ad); }
      })
      ..forward();
    // العدّاد بيقف لو نافذة طلعت فوق الإعلان أو التطبيق راح الخلفية، وبيكمّل لما ترجع
    AdsRouteGuard.popups.addListener(_sync);
    WidgetsBinding.instance.addObserver(this);
    final after = (widget.ad.closeAfterS ?? 0).clamp(0, 10).toInt();
    if (mode == 'x_after') {
      _canClose = false;   // ✕ بتظهر لما العدّاد يخلص (بيقف لو نافذة فوقه أو التطبيق في الخلفية)
    } else if (mode == 'x' || after == 0) {
      _canClose = true;
    } else {
      _closeTimer = Timer(Duration(seconds: after), () { if (mounted) setState(() => _canClose = true); });
    }
  }

  String get _mode => const {'x', 'x_after'}.contains(widget.ad.closeMode) ? widget.ad.closeMode! : 'auto';

  /// الصورة / الفيديو حسب الوضع
  Widget _media(AdItem ad) => _mode == 'auto'
      ? AdMedia(ad, videoMax: _p.duration?.inSeconds)
      : AdMedia(ad, videoLoop: false, useDurationCap: false, videoProgress: _vp, onVideoEnded: _onVideoEnded);

  /// ب / ج: الفيديو خلص → يتقفل لوحده، أو شاشة النهاية (صورة النهاية أو اللوجو) لحد ✕
  void _onVideoEnded() {
    if (!mounted || _closing) return;
    _vp.value = 1;
    if (widget.ad.endAction == 'close') {
      _close();
    } else {
      setState(() { _ended = true; _canClose = true; });
    }
  }

  /// شاشة النهاية: مش سودا أبداً
  Widget _endScreen(AdItem ad) {
    final img = ad.endMedia;
    if (img != null) {
      return Image(image: MediaCache.image(img), fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => _logoEnd(ad));
    }
    return _logoEnd(ad);
  }

  Widget _logoEnd(AdItem ad) => DecoratedBox(
        decoration: BoxDecoration(gradient: LinearGradient(
            begin: Alignment.topCenter, end: Alignment.bottomCenter,
            colors: [ad.bg ?? const Color(0xFF1B1C24), const Color(0xFF0D0E12)])),
        child: Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
          AdLogo(ad, size: 96),
          const SizedBox(height: 14),
          Text(ad.sponsorName ?? '', textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w900)),
        ])),
      );

  /// الشريط: أ = الثواني · ب / ج فيديو = تقدّم الفيديو الحقيقي · ج صورة = لحد ما ✕ تظهر · ب صورة = مفيش
  Widget _bar() {
    Widget line(double v) => ClipRRect(
          borderRadius: BorderRadius.circular(2),
          child: LinearProgressIndicator(value: v, minHeight: 2.5,
              backgroundColor: Colors.white24, valueColor: const AlwaysStoppedAnimation(Colors.white)));
    if (_mode == 'auto') return AnimatedBuilder(animation: _p, builder: (_, __) => line(_p.value));
    if (widget.ad.isVideo) return ValueListenableBuilder<double>(valueListenable: _vp, builder: (_, v, __) => line(v));
    if (_mode == 'x_after' && !_canClose) return AnimatedBuilder(animation: _p, builder: (_, __) => line(_p.value));
    return const SizedBox(height: 2.5);
  }

  bool _foreground = true;
  void _sync() {
    if (_closing || !mounted) return;
    final run = AdsRouteGuard.clear && _foreground;
    if (run && !_p.isAnimating && !_p.isCompleted) {
      _p.forward();
    } else if (!run && _p.isAnimating) {
      _p.stop();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    _sync();
  }

  @override
  void dispose() {
    AdsRouteGuard.popups.removeListener(_sync);
    WidgetsBinding.instance.removeObserver(this);
    _p.dispose();
    // _vp مش بيتعمله dispose: الفيديو ممكن يبعت آخر تقدّم وهو بيتقفل (خفيف ومفيش listeners بعد القفل)
    _closeTimer?.cancel();
    super.dispose();
  }

  /// يقفل وينزل مكانه في الهوم (البانر لازم يبقى موجود قبل الـ pop عشان الـ Hero يطير له)
  Future<void> _close({bool thenDetails = false}) async {
    if (_closing || !mounted) return;
    _closing = true;
    _p.stop();
    if (widget.dock) {
      Ads.docked.value = widget.ad;
      await WidgetsBinding.instance.endOfFrame;
    }
    if (!mounted) return;
    final nav = Navigator.of(context);
    final ctx = nav.context;
    nav.pop();
    if (thenDetails) {
      await Future<void>.delayed(const Duration(milliseconds: 480));
      if (ctx.mounted) openTakeoverDetails(ctx, widget.ad);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ad = widget.ad;
    final size = MediaQuery.of(context).size;
    final w = math.min(size.width * 0.88, 420.0);
    final h = math.min(size.height * 0.68, 640.0);
    // زرار الرجوع بيقفل زي الـ ✕ بالظبط (مش قبل ما تظهر)
    return PopScope(
      canPop: _canClose || _closing,
      child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () { if (_canClose) _close(); },   // دوسة برّه الكارت = قفل (لما الـ ✕ تبقى ظاهرة)
      child: Center(
        child: GestureDetector(
          onTap: () {},   // جوه الكارت مش بيقفل
          child: SizedBox(
            width: w, height: h,
            child: Material(
              color: Colors.transparent,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(24),
                child: Stack(fit: StackFit.expand, children: [
                  if (widget.dock)
                    Hero(tag: takeoverHeroTag(ad), flightShuttleBuilder: takeoverShuttle, child: _media(ad))
                  else
                    _media(ad),
                  if (_ended) _endScreen(ad),
                  const DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(
                      begin: Alignment.topCenter, end: Alignment.bottomCenter, stops: [0, 0.2, 0.55, 1],
                      colors: [Color(0x99000000), Color(0x00000000), Color(0x00000000), Color(0xDD000000)]))),
                  Positioned(left: 12, right: 12, top: 10, child: Column(children: [
                    _bar(),
                    const SizedBox(height: 8),
                    Row(children: [
                      AdLogo(ad, size: 28),
                      const SizedBox(width: 8),
                      Expanded(child: Text(ad.sponsorName ?? '', maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.w800))),
                      AdLabel(demo: ad.demo),
                      const SizedBox(width: 4),
                      AnimatedOpacity(
                        opacity: _canClose ? 1 : 0, duration: const Duration(milliseconds: 200),
                        child: IconButton(
                          tooltip: AppLang.tr('ads.takeover_page.close', 'Close', 'قفل'),
                          onPressed: _canClose ? () => _close() : null,
                          icon: const Icon(Icons.close_rounded, color: Colors.white),
                        ),
                      ),
                    ]),
                  ])),
                  Positioned(left: 16, right: 16, bottom: 16, child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                    if (ad.title != null)
                      Text(ad.title!, style: TextStyle(color: ad.fg ?? Colors.white, fontSize: 20, fontWeight: FontWeight.w900, height: 1.25)),
                    if (ad.body != null && !_ended) ...[
                      const SizedBox(height: 6),
                      Text(ad.body!, maxLines: 3, overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.white70, fontSize: 13, height: 1.45)),
                    ],
                    // شاشة النهاية: الزرار بس لو فيه لينك (من غير لينك = إعلان انتشار من غير زرار)
                    if (_ended ? ad.hasLink : (ad.hasLink || ad.details != null)) ...[
                      const SizedBox(height: 14),
                      SizedBox(width: double.infinity, height: 46, child: ElevatedButton(
                        onPressed: () => _close(thenDetails: true),
                        style: ElevatedButton.styleFrom(backgroundColor: Colors.white, foregroundColor: Colors.black, elevation: 0,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                        child: Text(ad.cta ?? AppLang.tr('ads.takeover_page.learn_more', 'Learn more', 'اعرف أكتر'), style: const TextStyle(fontWeight: FontWeight.w800)),
                      )),
                    ],
                  ])),
                ]),
              ),
            ),
          ),
        ),
      ),
    ),
    );
  }
}

/// صفحة تفاصيل الراعي جوه التطبيق (الباقة البريميوم)
class _TakeoverDetails extends StatelessWidget {
  const _TakeoverDetails({required this.ad});
  final AdItem ad;
  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.of(context).padding;
    return Directionality(
      textDirection: AppLang.isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        backgroundColor: const Color(0xFF0B0B0F),
        body: ListView(padding: EdgeInsets.only(bottom: pad.bottom + 24), children: [
          Stack(children: [
            AspectRatio(aspectRatio: 4 / 3, child: AdMedia(ad)),
            Positioned(top: pad.top + 6, left: 8, right: 8, child: Row(children: [
              IconButton(onPressed: () => Navigator.of(context).maybePop(),
                  icon: const Icon(Icons.close_rounded, color: Colors.white)),
              const Spacer(),
              Padding(padding: const EdgeInsets.all(8), child: AdLabel(demo: ad.demo)),
            ])),
          ]),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 0),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                AdLogo(ad, size: 34),
                const SizedBox(width: 10),
                Expanded(child: Text(ad.sponsorName ?? '', style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w800))),
              ]),
              if (ad.title != null) ...[
                const SizedBox(height: 14),
                Text(ad.title!, style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w900, height: 1.3)),
              ],
              const SizedBox(height: 10),
              Text(ad.details ?? ad.body ?? '', style: const TextStyle(color: Colors.white70, fontSize: 14.5, height: 1.65)),
              if (ad.hasLink) ...[
                const SizedBox(height: 22),
                SizedBox(width: double.infinity, height: 50, child: ElevatedButton(
                  onPressed: () {
                    // صفحة جوه التطبيق: نقفل التفاصيل الأول عشان التاب يبان
                    if (ad.linkType == 'deeplink') Navigator.of(context).maybePop();
                    Ads.open(ad);
                  },
                  style: ElevatedButton.styleFrom(backgroundColor: Colors.white, foregroundColor: Colors.black, elevation: 0,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                  child: Text(ad.cta ?? AppLang.tr('ads.takeover_details.learn_more', 'Learn more', 'اعرف أكتر'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                )),
              ],
            ]),
          ),
        ]),
      ),
    );
  }
}
