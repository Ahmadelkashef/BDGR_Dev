import 'dart:async';
import 'dart:convert';
import 'dart:ui' show PlatformDispatcher, TextDirection;

import 'package:flutter/foundation.dart';
import 'challenge_announce.dart' show ChallengeUi;
import 'feature_teaser.dart' show TeaserTexts;

import 'package:supabase_flutter/supabase_flutter.dart';

import 'local_store.dart';

/// لغة من الداشبورد (جدول app_languages): الكود + اسمها بلغتها + يمين لشمال ولا لأ
class AppLangInfo {
  final String code;
  final String name;
  final bool rtl;
  /// علم اللغة (emoji) من الداشبورد — بيظهر جوه قايمة اللغات بس (سويتش lang_menu_flags). null = من غير علم
  final String? flag;
  const AppLangInfo(this.code, this.name, this.rtl, [this.flag]);
  /// اللي بيتكتب على الزرار: EN للإنجليزي، والباقي اسمه بلغته (عربي، Français…)
  String get label => code == 'en' ? 'EN' : name;
  /// الحروف الصغيرة على زرار 🌐: EN / ع / FR …
  String get short => code == 'en' ? 'EN' : code == 'ar' ? 'ع' : code.toUpperCase();
  Map<String, Object> toJson() => {'code': code, 'name': name, 'rtl': rtl, if (flag != null) 'flag': flag!};
  static AppLangInfo? fromJson(Object? j) {
    if (j is! Map) return null;
    final c = '${j['code'] ?? ''}';
    if (c.isEmpty) return null;
    final f = '${j['flag'] ?? ''}'.trim();
    return AppLangInfo(c, '${j['name'] ?? c}', j['rtl'] == true, f.isEmpty ? null : f);
  }
}

/// ValueNotifier اللي بيبلّغ كمان لما النصوص نفسها تتغير (من غير ما اللغة تتغير)
class LangNotifier extends ValueNotifier<bool> {
  LangNotifier() : super(false);
  void ping() => notifyListeners();
}

/// لغة التطبيق في مكان واحد (LANGUAGE.md).
/// - لغة واحدة للتطبيق كله: AppLang.set(code) من أي زرار (الدخول / الهوم / الإعدادات).
/// - النصوص من الداشبورد (app_texts) ومتخزنة على الموبايل؛ بتتحمل تاني بس لما رقم النسخة يتغير.
/// - AppLang.tr('page.block.name', 'English', 'عربي'): لغة اليوزر من الداتابيز ← نص الكود بنفس اللغة
///   ← الإنجليزي من الداتابيز ← الإنجليزي اللي في الكود. الشاشة عمرها ما تفضى.
/// - AppLang.t('English', 'عربي') القديمة لسه شغالة (لحد ما كل الشاشات تتحول).
class AppLang {
  AppLang._();

  /// كود اللغة الحالية (ar / en / fr …)
  static String code = 'en';
  static bool isArabic = false;

  /// بيتغير مع كل تغيير لغة أو نصوص، عشان الصفحات المفتوحة تتحدث على طول
  static final LangNotifier changes = LangNotifier();

  static const List<AppLangInfo> _defaultLangs = [AppLangInfo('ar', 'عربي', true), AppLangInfo('en', 'English', false)];
  /// اللغات المفعّلة من الداشبورد (أول مرة: عربي + إنجليزي)
  static List<AppLangInfo> languages = _defaultLangs;
  /// زرار اللغة فوق في الهوم (سويتش app_lang_home_button = show | hide)
  static bool homeButton = true;
  /// زرار اللغة جوه الفانتازي (شيت "فانتازي بتاعي" + شيت المساعدة) — سويتش fantasy_lang_button = show | hide
  static bool fantasyButton = true;
  /// شكل زرار اللغة في كل التطبيق — سويتش lang_picker_style: menu (🌐 EN ▾ قايمة، الأساسي) | toggle (القديم EN | عربي)
  static bool pickerMenu = true;
  /// دايرة 🌐 تالتة في هيدر الفانتازي جنب 👤 و ؟ — سويتش fantasy_lang_icon = show | hide
  static bool fantasyIcon = true;
  /// أعلام جنب أسماء اللغات جوه القايمة — سويتش lang_menu_flags = show | hide
  static bool menuFlags = true;
  /// سويتش الطوارئ app_texts_source: db = نصوص الداشبورد، code = نصوص الكود بس
  static bool _useDb = true;

  static Map<String, String> _texts = const {};
  static Map<String, String> _fallback = const {};
  static int _version = 0;

  static bool get isRtl => (_info(code)?.rtl) ?? code == 'ar';
  static TextDirection get dir => isRtl ? TextDirection.rtl : TextDirection.ltr;
  static AppLangInfo? _info(String c) {
    for (final l in languages) { if (l.code == c) return l; }
    return null;
  }

  static Future<void> load() async {
    await _loadMeta();
    final saved = await LocalStore.getLangOrNull();
    // أول فتحة: لغة الموبايل لو مفعّلة عندنا (النهارده عربي)، غير كده إنجليزي
    code = saved ?? _deviceLang();
    isArabic = code == 'ar';
    await _loadCache(code);
    changes.value = isArabic;
    unawaited(refresh());
    unawaited(syncProfile());
  }

  static String _deviceLang() {
    try {
      final c = PlatformDispatcher.instance.locale.languageCode.toLowerCase();
      if (c != 'en' && _info(c) != null) return c;
    } catch (_) {}
    return 'en';
  }

  /// اختيار لغة من أي زرار: بيقلب التطبيق كله + بيتحفظ على الموبايل وفي الحساب
  static Future<void> set(String lang) async {
    final next = RegExp(r'^[a-z]{2,3}$').hasMatch(lang) ? lang : 'en';
    final changed = next != code;
    code = next;
    isArabic = code == 'ar';
    if (changed) {
      _texts = const {};
      _fallback = const {};
      _version = 0;
    }
    if (changes.value != isArabic) { changes.value = isArabic; } else { changes.ping(); }
    await LocalStore.setLang(code);
    if (!changed) return;
    await _loadCache(code);
    changes.ping();
    unawaited(refresh());
    unawaited(syncProfile());
  }

  static String t(String en, String ar) => isArabic ? ar : en;

  /// نص من النظام المركزي. args بتملا {n} / {name} في النص.
  // ── الأيام والشهور: مكان واحد لكل التطبيق (owner 4 Dec, المرحلة 4). بتتعدّل من الداشبورد زي أي نص ──
  static List<String> get _days => [
        AppLang.tr('common.day.mon', 'Mon', 'الاتنين'),
        AppLang.tr('common.day.tue', 'Tue', 'التلات'),
        AppLang.tr('common.day.wed', 'Wed', 'الأربع'),
        AppLang.tr('common.day.thu', 'Thu', 'الخميس'),
        AppLang.tr('common.day.fri', 'Fri', 'الجمعة'),
        AppLang.tr('common.day.sat', 'Sat', 'السبت'),
        AppLang.tr('common.day.sun', 'Sun', 'الحد'),
  ];
  static List<String> get _daysLong => [
        AppLang.tr('common.day_long.mon', 'Monday', 'الاثنين'),
        AppLang.tr('common.day_long.tue', 'Tuesday', 'الثلاثاء'),
        AppLang.tr('common.day_long.wed', 'Wednesday', 'الأربعاء'),
        AppLang.tr('common.day_long.thu', 'Thursday', 'الخميس'),
        AppLang.tr('common.day_long.fri', 'Friday', 'الجمعة'),
        AppLang.tr('common.day_long.sat', 'Saturday', 'السبت'),
        AppLang.tr('common.day_long.sun', 'Sunday', 'الأحد'),
  ];
  static List<String> get _months => [
        AppLang.tr('common.month.jan', 'Jan', 'يناير'),
        AppLang.tr('common.month.feb', 'Feb', 'فبراير'),
        AppLang.tr('common.month.mar', 'Mar', 'مارس'),
        AppLang.tr('common.month.apr', 'Apr', 'أبريل'),
        AppLang.tr('common.month.may', 'May', 'مايو'),
        AppLang.tr('common.month.jun', 'Jun', 'يونيو'),
        AppLang.tr('common.month.jul', 'Jul', 'يوليو'),
        AppLang.tr('common.month.aug', 'Aug', 'أغسطس'),
        AppLang.tr('common.month.sep', 'Sep', 'سبتمبر'),
        AppLang.tr('common.month.oct', 'Oct', 'أكتوبر'),
        AppLang.tr('common.month.nov', 'Nov', 'نوفمبر'),
        AppLang.tr('common.month.dec', 'Dec', 'ديسمبر'),
  ];
  static List<String> get _monthsLong => [
        AppLang.tr('common.month_long.jan', 'January', 'يناير'),
        AppLang.tr('common.month_long.feb', 'February', 'فبراير'),
        AppLang.tr('common.month_long.mar', 'March', 'مارس'),
        AppLang.tr('common.month_long.apr', 'April', 'أبريل'),
        AppLang.tr('common.month_long.may', 'May', 'مايو'),
        AppLang.tr('common.month_long.jun', 'June', 'يونيو'),
        AppLang.tr('common.month_long.jul', 'July', 'يوليو'),
        AppLang.tr('common.month_long.aug', 'August', 'أغسطس'),
        AppLang.tr('common.month_long.sep', 'September', 'سبتمبر'),
        AppLang.tr('common.month_long.oct', 'October', 'أكتوبر'),
        AppLang.tr('common.month_long.nov', 'November', 'نوفمبر'),
        AppLang.tr('common.month_long.dec', 'December', 'ديسمبر'),
  ];

  static List<String> get _monthsTiny => [
        AppLang.tr('common.month_tiny.jan', 'Jan', 'ينا'),
        AppLang.tr('common.month_tiny.feb', 'Feb', 'فبر'),
        AppLang.tr('common.month_tiny.mar', 'Mar', 'مارس'),
        AppLang.tr('common.month_tiny.apr', 'Apr', 'أبر'),
        AppLang.tr('common.month_tiny.may', 'May', 'مايو'),
        AppLang.tr('common.month_tiny.jun', 'Jun', 'يون'),
        AppLang.tr('common.month_tiny.jul', 'Jul', 'يول'),
        AppLang.tr('common.month_tiny.aug', 'Aug', 'أغس'),
        AppLang.tr('common.month_tiny.sep', 'Sep', 'سبت'),
        AppLang.tr('common.month_tiny.oct', 'Oct', 'أكت'),
        AppLang.tr('common.month_tiny.nov', 'Nov', 'نوف'),
        AppLang.tr('common.month_tiny.dec', 'Dec', 'ديس'),
  ];

  /// اسم اليوم باللغة الحالية. [weekday] زي DateTime.weekday (1 = الاتنين … 7 = الحد).
  /// short: Mon / الاتنين · long: Monday / الاثنين
  static String weekday(int weekday, {bool long = false}) =>
      (long ? _daysLong : _days)[((weekday - 1) % 7 + 7) % 7];

  /// اسم الشهر باللغة الحالية. [month] من 1 لـ 12. short: Jan / يناير · long: January / يناير · tiny (رسومات): Jan / ينا
  static String month(int month, {bool long = false, bool tiny = false}) =>
      (tiny ? _monthsTiny : long ? _monthsLong : _months)[((month - 1) % 12 + 12) % 12];

  /// owner 4 Dec: مبلغ الجايزة بنفس الشكل في كل اللغات (1000 جنيه → 1,000 جنيه).
  /// بيلمس بس الرقم اللي جنبه عملة (جنيه / EGP / LE / ج.م) — السنين والتليفونات وأي رقم تاني زي ما هم.
  static final RegExp _moneyAfter = RegExp(r'(?<![\d.,])(\d{4,})(?=\s*(?:جنيه|ج\.م|EGP|LE\b|L\.E))', caseSensitive: false);
  static final RegExp _moneyBefore = RegExp(r'((?:EGP|LE|L\.E\.?)\s*)(\d{4,})(?![\d.,])', caseSensitive: false);
  static String _commas(String d) => d.replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');
  static String prizeText(String text) => text
      .replaceAllMapped(_moneyAfter, (m) => _commas(m[1]!))
      .replaceAllMapped(_moneyBefore, (m) => '${m[1]}${_commas(m[2]!)}');

  static String tr(String key, String en, String ar, [Map<String, Object?> args = const {}]) {
    String? s;
    if (_useDb) {
      s = _texts[key];
      if (s == null && code != 'ar' && code != 'en') s = _fallback[key];
    }
    s ??= isArabic ? ar : en;
    if (args.isNotEmpty) {
      args.forEach((k, v) => s = s!.replaceAll('{$k}', '${v ?? ''}'));
    }
    return s!;
  }

  // ── التحميل من السيرفر (مرة عند الفتح، والنصوص بس لو النسخة اتغيرت) ─────────
  static bool _refreshing = false;
  static Future<void> refresh() async {
    if (_refreshing) return;
    _refreshing = true;
    final want = code;
    try {
      final r = await Supabase.instance.client
          .rpc('app_texts_get', params: {'p_lang': want, 'p_have_version': _version})
          .timeout(const Duration(seconds: 12));
      if (r is! Map) return;
      _applyMeta(r);
      await LocalStore.setStr('texts_meta', jsonEncode({
        'languages': languages.map((l) => l.toJson()).toList(),
        'source': _useDb ? 'db' : 'code',
        'home_button': homeButton ? 'show' : 'hide',
        'fantasy_button': fantasyButton ? 'show' : 'hide',
        'picker_style': pickerMenu ? 'menu' : 'toggle',
        'fantasy_icon': fantasyIcon ? 'show' : 'hide',
        'menu_flags': menuFlags ? 'show' : 'hide',
      }));
      if (want != code) return; // اليوزر غيّر اللغة في النص
      final got = '${r['lang'] ?? want}';
      if (got != want) { // اللغة اتقفلت من الداشبورد → إنجليزي
        _refreshing = false;
        await set(got);
        return;
      }
      if (r['texts'] is Map) {
        _texts = _strMap(r['texts']);
        _fallback = _strMap(r['fallback']);
        _version = (r['version'] as num?)?.toInt() ?? 0;
        await LocalStore.setStr('texts_$want', jsonEncode({'v': _version, 't': _texts, 'f': _fallback}));
      }
      changes.ping();
    } catch (e) {
      debugPrint('app texts refresh: $e');
    } finally {
      _refreshing = false;
    }
  }

  static Map<String, String> _strMap(Object? m) =>
      m is Map ? m.map((k, v) => MapEntry('$k', '$v')) : const <String, String>{};

  static void _applyMeta(Map r) {
    final ls = r['languages'];
    if (ls is List) {
      final list = ls.map(AppLangInfo.fromJson).whereType<AppLangInfo>().toList();
      if (list.isNotEmpty) languages = list;
    }
    if (r['source'] != null) _useDb = '${r['source']}' != 'code';
    if (r['home_button'] != null) homeButton = '${r['home_button']}' != 'hide';
    if (r['fantasy_button'] != null) fantasyButton = '${r['fantasy_button']}' != 'hide';
    if (r['picker_style'] != null) pickerMenu = '${r['picker_style']}' != 'toggle';
    if (r['fantasy_icon'] != null) fantasyIcon = '${r['fantasy_icon']}' != 'hide';
    if (r['menu_flags'] != null) menuFlags = '${r['menu_flags']}' != 'hide';
  }

  static Future<void> _loadMeta() async {
    try {
      final raw = await LocalStore.getStr('texts_meta');
      if (raw != null) _applyMeta(jsonDecode(raw) as Map);
    } catch (_) {}
  }

  static Future<void> _loadCache(String c) async {
    try {
      final raw = await LocalStore.getStr('texts_$c');
      if (raw == null) return;
      final j = jsonDecode(raw) as Map;
      _texts = _strMap(j['t']);
      _fallback = _strMap(j['f']);
      _version = (j['v'] as num?)?.toInt() ?? 0;
    } catch (_) {}
  }

  /// لغة اليوزر في حسابه (user_profile.preferred_lang) — عشان الإشعارات بعدين.
  /// بتتبعت مرة لكل يوزر + لغة (مش كل فتحة).
  static Future<void> syncProfile() async {
    try {
      final uid = Supabase.instance.client.auth.currentUser?.id;
      if (uid == null) return;
      final mark = '$uid:$code';
      if (await LocalStore.getStr('lang_profile') == mark) return;
      await Supabase.instance.client.rpc('set_my_lang', params: {'p_lang': code});
      await LocalStore.setStr('lang_profile', mark);
    } catch (e) {
      debugPrint('set_my_lang: $e');
    }
  }

  /// owner 28 Nov: the language buttons live in Settings only (switch `app_lang_toggles` = settings | everywhere).
  /// false = hide the quick buttons (home, fantasy, competitions, my stats, profile). Default hidden.
  static bool togglesEverywhere = false;
  /// owner 28 Nov: feed comments (switch `feed_comments`, default hide); copied into CommentsUi at app open
  static bool feedComments = false;
  /// owner 28 Nov: feed top = badger logo + HIGHLIGHTS (`feed_header` = logo | text) and one story per winner
  /// after the big highlights (`feed_people_stories` = show | hide).
  static bool feedHeaderLogo = true;
  static bool feedPeopleStories = true;
  static Future<void> loadUi() async {
    try {
      togglesEverywhere = await LocalStore.getStr('lang_toggles') == 'everywhere';
      await ChallengeUi.loadCached();
      await TeaserTexts.loadCached();
      TeaserTexts.load(); // announcement texts (dashboard-edited), in the background
      final r = await Supabase.instance.client.rpc('fantasy_app_config');
      if (r is Map) ChallengeUi.apply(r);
      if (r is Map) feedComments = r['feed_comments']?.toString() == 'show';
      if (r is Map) feedHeaderLogo = r['feed_header']?.toString() != 'text';
      if (r is Map) feedPeopleStories = r['feed_people_stories']?.toString() != 'hide';
      if (r is Map && r['lang_toggles'] != null) {
        final v = '${r['lang_toggles']}';
        await LocalStore.setStr('lang_toggles', v);
        togglesEverywhere = v == 'everywhere';
      }
    } catch (_) {}
  }
}
