import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../app_config.dart';
import '../app_lang.dart';
import '../local_store.dart';
import '../media_cache.dart';

/// مقدّمي الخدمة (أكاديميات، مدربين، علاج طبيعي، متاجر…) — branch provider-test.
/// كل حاجة من RPCs على السيرفر (provider_*). الصور في bucket خاص `providers`:
///   r/<auth uid>/<uuid>.jpg  = صور الطلب (صاحبها + الأدمن بس)
///   p/<provider id>/...     = صور الصفحة (أي حد عامل لوجن)
class ProviderApi {
  ProviderApi._();
  static SupabaseClient get _sb => Supabase.instance.client;

  /// سويتش `app_settings.providers_apply` (show | hide). محفوظ على الموبايل عشان القايمة تظهر على طول.
  static final ValueNotifier<bool> applyOn = ValueNotifier<bool>(false);
  static int photosMax = 4;

  static Future<void> loadUi() async {
    try {
      final cached = await LocalStore.getStr('prov_apply');
      if (cached != null) applyOn.value = cached == 'show';
      final r = Map<String, dynamic>.from(await _sb.rpc('provider_ui') as Map);
      final v = (r['apply'] ?? 'hide').toString();
      applyOn.value = v == 'show';
      photosMax = (r['photos_max'] as num?)?.toInt() ?? 4;
      await LocalStore.setStr('prov_apply', v);
    } catch (_) {}
  }

  static String url(String key) {
    final enc = key.split('/').map(Uri.encodeComponent).join('/');
    return '${AppConfig.supabaseUrl}/storage/v1/object/authenticated/providers/$enc';
  }

  static Map<String, String> get headers => {
        'Authorization': 'Bearer ${_sb.auth.currentSession?.accessToken ?? ''}',
        'apikey': AppConfig.supabaseKey,
      };

  static ImageProvider image(String key) =>
      MediaCache.image(url(key), headers: headers, cacheKey: 'prov/$key');

  static Future<Map<String, dynamic>> my() async =>
      Map<String, dynamic>.from(await _sb.rpc('provider_my') as Map);

  static Future<List<Map<String, dynamic>>> types() async {
    final r = await _sb.rpc('provider_types_list');
    return (r as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  static Future<String> submit(Map<String, dynamic> p) async {
    final r = await _sb.rpc('provider_request_submit', params: {'p': p});
    return (r as Map)['id'].toString();
  }

  static Future<void> cancel(String id) => _sb.rpc('provider_request_cancel', params: {'p_id': id});

  static Future<Map<String, dynamic>> get(String id) async =>
      Map<String, dynamic>.from(await _sb.rpc('provider_get', params: {'p_id': id}) as Map);

  static Future<Map<String, dynamic>> follow(String id, bool on) async =>
      Map<String, dynamic>.from(await _sb.rpc('provider_follow', params: {'p_id': id, 'p_on': on}) as Map);

  static Future<void> contact(String id, String kind) async {
    try {
      await _sb.rpc('provider_contact', params: {'p_id': id, 'p_kind': kind});
    } catch (_) {}
  }

  /// بيرفع صورة طلب (متصغّرة قبلها بـ image_picker) وبيرجع الـ key
  static Future<String> uploadRequestPhoto(XFile f) async {
    final uid = _sb.auth.currentUser?.id;
    if (uid == null) throw Exception('not_logged_in');
    final name = f.name.toLowerCase();
    final ext = name.endsWith('.png') ? 'png' : name.endsWith('.webp') ? 'webp' : 'jpg';
    final key = 'r/$uid/${const Uuid().v4()}.$ext';
    await _sb.storage.from('providers').uploadBinary(key, await f.readAsBytes(),
        fileOptions: FileOptions(contentType: ext == 'jpg' ? 'image/jpeg' : 'image/$ext', upsert: false));
    return key;
  }

  static Future<void> removeFiles(List<String> keys) async {
    if (keys.isEmpty) return;
    try {
      await _sb.storage.from('providers').remove(keys);
    } catch (_) {}
  }

  static String err(Object e) {
    final s = e.toString();
    String t(String en, String ar) => AppLang.t(en, ar);
    if (s.contains('already_open')) return t('You already have a request under review', 'عندك طلب لسه بيتراجع');
    if (s.contains('too_many_photos')) return t('Too many photos', 'صور كتير');
    if (s.contains('too_many')) return t('Too many requests this week', 'طلبات كتير الأسبوع ده');
    if (s.contains('invalid_name')) return t('Name must be 2–60 letters', 'الاسم لازم من 2 لـ 60 حرف');
    if (s.contains('invalid_phone')) return t('Check the phone number', 'راجع رقم التليفون');
    if (s.contains('invalid_type')) return t('Pick what you offer', 'اختار إنت بتقدّم إيه');
    if (s.contains('invalid_photo')) return t('A photo did not upload, try again', 'صورة ما اترفعتش، جرّب تاني');
    if (s.contains('too_long')) return t('Text is too long', 'الكلام طويل');
    if (s.contains('closed')) return t('Requests are closed now', 'الطلبات مقفولة دلوقتي');
    if (s.contains('not_found')) return t('Not found', 'مش موجود');
    return t('Something went wrong, try again', 'حصلت مشكلة، جرّب تاني');
  }
}

/// ألوان صفحات مقدّمي الخدمة (نفس روح الأبلكيشن)
class PC {
  PC._();
  static const bg = Color(0xFF0E0F12);
  static const card = Color(0xFF17181D);
  static const card2 = Color(0xFF1F2026);
  static const line = Color(0xFF2A2B32);
  static const muted = Color(0xFF8D8F99);
  static const red = Color(0xFFFF2D2D);
  static const gold = Color(0xFFE9C46A);
  static const green = Color(0xFF2ECC71);
  static const wa = Color(0xFF1F8F4E);
}
