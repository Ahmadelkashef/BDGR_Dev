import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app_config.dart';
import 'local_store.dart';

/// ملفات التطبيق (فيديوهات اللوجين، الترحيب، صور الفانتازي، المسابقات، الهوم، الصور الافتراضية).
/// كل ملف موجود في مكانين بنفس المسار بالظبط:
///   Hugging Face  Meekkii/IPLAY  → Assets/<path>
///   Supabase Storage  bucket Assets → <path>
/// والسويتش app_settings.assets_source (hf | supabase) هو اللي بيحدد التطبيق يقرا منين.
/// (نفس سويتش صور اللعيبة والأندية.)
class AppAssets {
  AppAssets._();

  static const String hfRoot = 'https://huggingface.co/datasets/Meekkii/IPLAY/resolve/main';
  static String get supabaseRoot => '${AppConfig.supabaseUrl}/storage/v1/object/public';

  static String _source = 'hf';
  static String get source => _source;

  /// لينك الملف حسب المصدر الحالي. path زي 'app/login/background.mp4'.
  static String url(String path) =>
      '${_source == 'supabase' ? supabaseRoot : hfRoot}/Assets/$path';

  /// نفس الملف من المكان التاني (للـ fallback بعدين).
  static String otherUrl(String path) =>
      '${_source == 'supabase' ? hfRoot : supabaseRoot}/Assets/$path';

  /// بيقرا آخر مصدر محفوظ على الموبايل على طول، وبعدين يسأل السيرفر في الخلفية.
  static Future<void> load() async {
    try {
      final saved = await LocalStore.getStr('assets_source');
      if (saved == 'hf' || saved == 'supabase') _source = saved!;
    } catch (_) {}
    unawaited(_refresh());
  }

  static Future<void> _refresh() async {
    try {
      final v = await Supabase.instance.client
          .rpc('app_assets_source')
          .timeout(const Duration(seconds: 8));
      if (v == 'hf' || v == 'supabase') {
        _source = v as String;
        await LocalStore.setStr('assets_source', _source);
      }
    } catch (e) {
      debugPrint('AppAssets refresh failed: $e');
    }
  }
}
