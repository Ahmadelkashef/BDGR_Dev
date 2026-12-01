import 'dart:convert';
import 'dart:io';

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

  /// سويتشات تانية من نفس الـ RPC (provider_ui)
  static final ValueNotifier<int> uiVersion = ValueNotifier<int>(0);
  static bool profileSwitch = false; // providers_profile_switch = show
  static bool feedWorlds = false; // feed_worlds = both
  static Map<String, dynamic> worldNames = const {};
  static int postMaxFiles = 10;
  static int videoMaxS = 60;

  static String worldName(String key, String en, String ar) {
    final v = worldNames[key];
    if (v is List && v.length >= 2) return AppLang.isArabic ? '${v[1]}' : '${v[0]}';
    return AppLang.t(en, ar);
  }

  static void _applyUi(Map<String, dynamic> r) {
    applyOn.value = (r['apply'] ?? 'hide').toString() == 'show';
    photosMax = (r['photos_max'] as num?)?.toInt() ?? 4;
    profileSwitch = r['profile_switch'] == 'show';
    feedWorlds = r['feed_worlds'] == 'both';
    worldNames = r['feed_world_names'] is Map ? Map<String, dynamic>.from(r['feed_world_names'] as Map) : const {};
    postMaxFiles = (r['post_max_files'] as num?)?.toInt() ?? 10;
    videoMaxS = (r['video_max_s'] as num?)?.toInt() ?? 60;
    uiVersion.value++;
  }

  static Future<void> loadUi() async {
    try {
      final cached = await LocalStore.getStr('prov_ui');
      if (cached != null) _applyUi(Map<String, dynamic>.from(jsonDecode(cached) as Map));
      final r = Map<String, dynamic>.from(await _sb.rpc('provider_ui') as Map);
      _applyUi(r);
      await LocalStore.setStr('prov_ui', jsonEncode(r));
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


  // ── صاحب الصفحة ──────────────────────────────────────────

  /// بيرجع {page, remove_keys}
  static Future<Map<String, dynamic>> update(Map<String, dynamic> p) async =>
      Map<String, dynamic>.from(await _sb.rpc('provider_update', params: {'p': p}) as Map);

  static Future<void> branchSave(Map<String, dynamic> p) => _sb.rpc('provider_branch_save', params: {'p': p});

  /// لوجو أو غلاف → p/<id>/(logo|cover)/<uuid>.jpg
  static Future<String> uploadPageImage(String providerId, String kind, XFile f) async {
    final key = 'p/$providerId/$kind/${const Uuid().v4()}.jpg';
    await _sb.storage.from('providers').uploadBinary(key, await f.readAsBytes(),
        fileOptions: const FileOptions(contentType: 'image/jpeg', upsert: false));
    return key;
  }

  static Future<void> uploadFile(String key, File f, String contentType) =>
      _sb.storage.from('providers').upload(key, f, fileOptions: FileOptions(contentType: contentType, upsert: false));

  static Future<Map<String, dynamic>> postCreate(Map<String, dynamic> p) async =>
      Map<String, dynamic>.from(await _sb.rpc('provider_post_create', params: {'p': p}) as Map);

  static Future<void> postDelete(String id) async {
    final r = Map<String, dynamic>.from(await _sb.rpc('provider_post_delete', params: {'p_id': id}) as Map);
    await removeFiles(((r['remove_keys'] as List?) ?? const []).map((e) => '$e').toList());
  }

  static List<Map<String, dynamic>> _list(dynamic r) =>
      ((r as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();

  static Future<List<Map<String, dynamic>>> posts(String providerId, {String? before}) async =>
      _list(await _sb.rpc('provider_posts', params: {'p_pid': providerId, 'p_before': before, 'p_limit': 18}));

  static Future<List<Map<String, dynamic>>> feed({String? before}) async =>
      _list(await _sb.rpc('provider_feed', params: {'p_before': before, 'p_limit': 10}));

  static Future<Map<String, dynamic>> hype(String postId, bool on) async =>
      Map<String, dynamic>.from(await _sb.rpc('provider_post_hype', params: {'p_id': postId, 'p_on': on}) as Map);

  static Future<Map<String, dynamic>> plans() async =>
      Map<String, dynamic>.from(await _sb.rpc('provider_plans_list') as Map);

  static Future<Map<String, dynamic>> upgradeRequest(Map<String, dynamic> p) async =>
      Map<String, dynamic>.from(await _sb.rpc('provider_upgrade_request', params: {'p': p}) as Map);

  static Future<List<Map<String, dynamic>>> upgradeMy(String providerId) async =>
      _list(await _sb.rpc('provider_upgrade_my', params: {'p_pid': providerId}));

  static String mb(num bytes) {
    final m = bytes / 1048576;
    if (m >= 1024) return '${(m / 1024).toStringAsFixed(1)} GB';
    return '${m < 10 ? m.toStringAsFixed(1) : m.toStringAsFixed(0)} MB';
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
    if (s.contains('quota_full')) return t('Your space is full — delete a post or upgrade', 'المساحة خلصت، امسح بوست أو كبّر الباقة');
    if (s.contains('video_too_long')) return t('Video is too long', 'الفيديو طويل');
    if (s.contains('missing_file') || s.contains('invalid_media')) return t('A file did not upload, try again', 'ملف ما اترفعش، جرّب تاني');
    if (s.contains('page_hidden')) return t('Your page is hidden now', 'صفحتك مخفية دلوقتي');
    if (s.contains('invalid_days')) return t('Check the number of days', 'راجع عدد الأيام');
    if (s.contains('invalid_link')) return t('The map link must start with https://', 'لينك الخريطة لازم يبدأ بـ https://');
    if (s.contains('forbidden')) return t('Only the page managers can do this', 'ده لمديرين الصفحة بس');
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
