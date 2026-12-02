import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'app_config.dart';

/// بيسجّل إن اليوزر فتح التطبيق ده (user_apps + user_active_days في الداتابيز = أرقام الداشبورد).
/// بيتنادى من MainShell، مرة واحدة لكل يوزر في كل تشغيل.
/// 2 Dec 2026 (owner): كمان لما التطبيق يرجع من الخلفية بعد [_awayMin] أو أكتر = فتحة جديدة
/// (عشان "مرات الفتح" تبقى صح). رجوع سريع (اختيار صورة، شاشة إذن، نص دقيقة) مش بيتحسب.
/// لازم يفضل متنادي من الشِل الحقيقي لما يتبدل.
class AppUsage with WidgetsBindingObserver {
  AppUsage._();
  static final AppUsage _i = AppUsage._();

  static const Duration _awayMin = Duration(seconds: 30);
  static String? _trackedFor;
  static bool _watching = false;
  static DateTime? _leftAt;

  static Future<void> trackOpen() async {
    if (!_watching) {
      _watching = true;
      WidgetsBinding.instance.addObserver(_i);
    }
    final uid = supa.auth.currentUser?.id;
    if (uid == null || _trackedFor == uid) return;
    _trackedFor = uid;
    await _send();
  }

  static Future<void> _send() async {
    try {
      await supa.rpc('track_app_open', params: {'p_app_id': AppConfig.appId});
    } catch (e) {
      _trackedFor = null; // نحاول تاني المرة الجاية
      debugPrint('track_app_open error: $e');
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden) {
      _leftAt ??= DateTime.now();
    } else if (state == AppLifecycleState.resumed) {
      final left = _leftAt;
      _leftAt = null;
      if (left == null || DateTime.now().difference(left) < _awayMin) return;
      if (supa.auth.currentUser == null) return;
      _send();
    }
  }
}
