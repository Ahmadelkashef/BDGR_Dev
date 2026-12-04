import 'package:flutter/material.dart';

import '../app_config.dart';
import '../lang_switch.dart';
import '../app_lang.dart';
import '../auth/video_preloader.dart';
import '../media_cache.dart';
import 'settings_ui.dart';

/// تفضيلات التطبيق: اللغة + مسح الملفات المؤقتة + رقم النسخة.
/// كل حاجة هنا خاصة بالموبايل ده (مش بتتحفظ في الحساب).
class AppPreferencesPage extends StatefulWidget {
  const AppPreferencesPage({super.key});

  @override
  State<AppPreferencesPage> createState() => _AppPreferencesPageState();
}

class _AppPreferencesPageState extends State<AppPreferencesPage> {
  bool _clearing = false;

  bool get _ar => AppLang.isArabic;

  Future<void> _setLang(String lang) async {
    if (lang == AppLang.code) return;
    await AppLang.set(lang);   // LANGUAGE: بيقلب التطبيق كله + بيتحفظ على الموبايل وفي الحساب
    if (mounted) setState(() {});
  }

  Future<void> _clearCache() async {
    final ok = await sInfo(context,
        title: AppLang.tr('settings.app_preferences_page.clear_temporary_files', 'Clear temporary files?', 'تمسح الملفات المؤقتة؟'),
        icon: Icons.cleaning_services_outlined,
        body: [AppLang.tr('settings.app_preferences_page.saved_images_and_videos', 'Saved images and videos on this phone will be removed. They download again when needed. Your account and data are not affected.', 'الصور والفيديوهات المتخزنة على الموبايل ده هتتمسح، وهتتحمّل تاني لما تحتاجها. حسابك وبياناتك مش هيتأثروا.')],
        confirm: AppLang.tr('settings.app_preferences_page.clear', 'Clear', 'امسح'));
    if (ok != true || !mounted) return;
    setState(() => _clearing = true);
    try {
      PaintingBinding.instance.imageCache.clear();
      PaintingBinding.instance.imageCache.clearLiveImages();
      await VideoPreloader.clearCache();
      await MediaCache.clear();
      if (mounted) sToast(context, AppLang.tr('settings.app_preferences_page.temporary_files_cleared', 'Temporary files cleared ✓', 'الملفات المؤقتة اتمسحت ✓'));
    } catch (e) {
      debugPrint('clear cache error: $e');
      if (mounted) sToast(context, AppLang.tr('settings.app_preferences_page.something_went_wrong_try', 'Something went wrong. Try again.', 'حصلت مشكلة. جرّب تاني.'));
    }
    if (mounted) setState(() => _clearing = false);
  }

  // LANGUAGE (3 Dec): اللغات من الداشبورد. لغتين = الاختيارين هنا، أكتر = زرار بقايمة (LangSwitch)
  // owner 4 Dec: الزرار الموحد 🌐 (lang_picker_style = menu). toggle = الخانة القديمة عربي | English
  Widget _langSeg() => AppLang.pickerMenu || AppLang.languages.length > 2
      ? LangSwitch(dense: true, onChanged: () { if (mounted) setState(() {}); })
      : Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(color: SC.chip, borderRadius: BorderRadius.circular(11)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          for (final o in [for (final l in AppLang.languages) (l.code, l.name)])
            GestureDetector(
              onTap: () => _setLang(o.$1),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                decoration: BoxDecoration(
                  color: o.$1 == AppLang.code ? SC.accent : Colors.transparent,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(o.$2, style: TextStyle(color: SC.text, fontSize: 12.5,
                    fontWeight: o.$1 == AppLang.code ? FontWeight.w800 : FontWeight.w600)),
              ),
            ),
        ]),
      );

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: _ar ? TextDirection.rtl : TextDirection.ltr,
        child: SPage(
          title: AppLang.tr('settings.app_preferences_page.app_preferences', 'App Preferences', 'تفضيلات التطبيق'),
          subtitle: AppLang.tr('settings.app_preferences_page.settings_for_the_app', 'Settings for the app on this phone.', 'إعدادات التطبيق على الموبايل ده.'),
          bottomText: 'BDGR · ${AppConfig.appVersion}',
          children: [
            SSection(
              icon: Icons.translate_rounded,
              title: AppLang.tr('settings.app_preferences_page.language', 'Language', 'اللغة'),
              children: [SCard(children: [
                SRow(title: AppLang.tr('settings.app_preferences_page.app_language', 'App language', 'لغة التطبيق'), trailing: _langSeg()),
              ])],
            ),
            SSection(
              icon: Icons.storage_rounded,
              title: AppLang.tr('settings.app_preferences_page.storage', 'Storage', 'المساحة'),
              children: [SCard(children: [
                SRow(
                  icon: Icons.cleaning_services_outlined,
                  title: AppLang.tr('settings.app_preferences_page.clear_temporary_files_2', 'Clear temporary files', 'امسح الملفات المؤقتة'),
                  desc: AppLang.tr('settings.app_preferences_page.frees_space_and_refreshes', 'Frees space and refreshes images that look outdated.', 'بيفضّي مساحة، وبيحدّث الصور اللي شكلها قديم.'),
                  trailing: _clearing
                      ? const SizedBox(width: 22, height: 22,
                          child: CircularProgressIndicator(color: SC.accent, strokeWidth: 2))
                      : SBtn(AppLang.tr('settings.app_preferences_page.clear', 'Clear', 'امسح'), onTap: _clearCache),
                ),
              ])],
            ),
            SSection(
              icon: Icons.info_outline_rounded,
              title: AppLang.tr('settings.app_preferences_page.about', 'About', 'عن التطبيق'),
              children: [SCard(children: [
                SRow(
                  title: AppLang.tr('settings.app_preferences_page.version', 'Version', 'النسخة'),
                  desc: AppLang.tr('settings.app_preferences_page.mention_it_when_you', 'Mention it when you report a problem.', 'اذكرها لما تبلّغ عن مشكلة.'),
                  trailing: Text(AppConfig.appVersion,
                      textDirection: TextDirection.ltr,
                      style: const TextStyle(color: SC.text, fontSize: 13.5, fontWeight: FontWeight.w700)),
                ),
              ])],
            ),
          ],
        ),
      );
}
