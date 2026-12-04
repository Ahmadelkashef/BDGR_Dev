import 'dart:async';
import 'dart:io' show File;

import 'package:flutter/foundation.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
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

  /// نفس الملف من المكان التاني.
  static String otherUrl(String path) =>
      '${_source == 'supabase' ? hfRoot : supabaseRoot}/Assets/$path';

  // ── الـ fallback التلقائي ────────────────────────────────────────────────
  // أي لينك لملف من ملفاتنا (Hugging Face أو Supabase، تحت /Assets/) ليه نسخة
  // بنفس المسار في المكان التاني. لو مكان ما ردّش، بنجيبه من التاني، وبنفتكر إن
  // المكان ده واقع 10 دقايق علشان الملفات الجاية تروح للتاني على طول.

  static String get _hfA => '$hfRoot/Assets/';
  static String get _sbA => '$supabaseRoot/Assets/';
  static final Map<String, DateTime> _downUntil = {};

  /// نفس الملف من المكان التاني، أو null لو اللينك مش من ملفاتنا.
  static String? altOf(String url) {
    if (url.startsWith(_hfA)) return _sbA + url.substring(_hfA.length);
    if (url.startsWith(_sbA)) return _hfA + url.substring(_sbA.length);
    return null;
  }

  static String _rootOf(String url) => url.startsWith(_hfA) ? 'hf' : (url.startsWith(_sbA) ? 'sb' : 'other');
  static bool _isDown(String url) {
    final t = _downUntil[_rootOf(url)];
    return t != null && t.isAfter(DateTime.now());
  }
  static void _markDown(String url) {
    final r = _rootOf(url);
    if (r != 'other') _downUntil[r] = DateTime.now().add(const Duration(minutes: 10));
  }
  static void _markUp(String url) => _downUntil.remove(_rootOf(url));

  /// الترتيب اللي هنجرّب بيه: الأساسي الأول، إلا لو مكانه واقع.
  static List<String> order(String url) {
    final alt = altOf(url);
    if (alt == null) return [url];
    return _isDown(url) && !_isDown(alt) ? [alt, url] : [url, alt];
  }

  /// أول لينك نشغّل منه (لـ VideoPlayerController.networkUrl لو الملف مش متحمّل).
  static String best(String url) => order(url).first;

  /// يجيب الملف من الموبايل لو متحمّل قبل كده (من أي مكان من الاتنين)،
  /// وإلا ينزله من الأساسي، ولو فشل من التاني. لو الاتنين فشلوا: يرمي error
  /// (والشاشة بتعرض الشكل الهادي البديل بتاعها).
  static Future<File> fetch(String url, {BaseCacheManager? cache, Duration timeout = const Duration(seconds: 15)}) async {
    final c = cache ?? DefaultCacheManager();
    final urls = order(url);
    for (final u in urls) {
      try {
        final hit = await c.getFileFromCache(u);
        if (hit != null) return hit.file;
      } catch (_) {}
    }
    Object? last;
    for (final u in urls) {
      try {
        final f = await c.getSingleFile(u).timeout(timeout);
        _markUp(u);
        return f;
      } catch (e) {
        last = e;
        _markDown(u);
        debugPrint('AppAssets: $u failed ($e)${urls.length > 1 ? ', trying the other place' : ''}');
      }
    }
    throw last ?? StateError('file not found: $url');
  }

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
