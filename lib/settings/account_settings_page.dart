import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../lang_switch.dart';
import '../app_lang.dart';
import '../auth/landing_screen.dart';
import '../profile/profile_page.dart' show captureVerifiedLocation;
import 'login_security_page.dart';
import 'settings_ui.dart';
import '../push/push_service.dart';

/// إعدادات الحساب: متوصلة بالداتابيز (account_settings_get / account_settings_save).
/// المكان من الـ GPS بس. مسح الحساب = طلب بيتنفذ بعد 30 يوم، ويتلغي لو اليوزر دخل تاني.
class AccountSettingsPage extends StatefulWidget {
  const AccountSettingsPage({super.key});

  @override
  State<AccountSettingsPage> createState() => _AccountSettingsPageState();
}

class _AccountSettingsPageState extends State<AccountSettingsPage> {
  final _sb = Supabase.instance.client;
  Map<String, dynamic>? _d;
  bool _loading = true;
  bool _failed = false;
  bool _locBusy = false;

  bool get _ar => AppLang.isArabic;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() { _loading = _d == null; _failed = false; });
    try {
      final res = await _sb.rpc('account_settings_get');
      if (!mounted) return;
      setState(() {
        _d = res is Map ? Map<String, dynamic>.from(res) : null;
        _loading = false;
        _failed = _d == null;
      });
    } catch (e) {
      debugPrint('account_settings_get error: $e');
      if (mounted) setState(() { _loading = false; _failed = true; });
    }
  }

  String? _s(String k) {
    final v = _d?[k]?.toString().trim() ?? '';
    return v.isEmpty ? null : v;
  }

  String _err(Object e) {
    final m = e.toString();
    if (m.contains('username_taken')) return AppLang.tr('settings.account_settings_page.this_username_is_taken', 'This username is taken.', 'اليوزرنيم ده مستخدم.');
    if (m.contains('username_invalid')) {
      return AppLang.tr('settings.account_settings_page.username_3_30_small', 'Username: 3–30 small English letters, numbers, . or _', 'اليوزرنيم: من 3 لـ 30 حرف إنجليزي صغير أو أرقام أو . _');
    }
    if (m.contains('display_name_required')) return AppLang.tr('settings.account_settings_page.enter_a_display_name', 'Enter a display name.', 'اكتب اسم العرض.');
    if (m.contains('birth_date_invalid')) return AppLang.tr('settings.account_settings_page.check_the_birth_date', 'Check the birth date.', 'راجع تاريخ الميلاد.');
    if (m.contains('admin_account')) {
      return AppLang.tr('settings.account_settings_page.admin_accounts_can_t', 'Admin accounts can\'t be deleted from the app.', 'حسابات الأدمن مينفعش تتمسح من التطبيق.');
    }
    return AppLang.tr('settings.account_settings_page.something_went_wrong_try', 'Something went wrong. Try again.', 'حصلت مشكلة. جرّب تاني.');
  }

  Future<bool> _save(Map<String, dynamic> patch) async {
    try {
      final res = await _sb.rpc('account_settings_save', params: {'p': patch});
      if (!mounted) return false;
      setState(() => _d = res is Map ? Map<String, dynamic>.from(res) : _d);
      sToast(context, AppLang.tr('settings.account_settings_page.saved', 'Saved ✓', 'اتحفظ ✓'));
      return true;
    } catch (e) {
      debugPrint('account_settings_save error: $e');
      if (mounted) sToast(context, _err(e));
      return false;
    }
  }

  // ── تعديل خانة نص ──────────────────────────────────────────────────────────
  Future<void> _editText(String key, String title, {int max = 50, String? hint, bool ltr = false}) async {
    final ctrl = TextEditingController(text: _s(key) ?? '');
    final ok = await _sheet(title, [
      TextField(
        controller: ctrl,
        autofocus: true,
        maxLength: max,
        textDirection: ltr ? TextDirection.ltr : null,
        style: const TextStyle(color: SC.text, fontSize: 14),
        decoration: _input(hint),
      ),
    ]);
    if (ok != true) return;
    var v = ctrl.text.trim();
    if (key == 'username') v = v.toLowerCase();
    if (v == (_s(key) ?? '')) return;
    await _save({key: v});
  }

  InputDecoration _input(String? hint) => InputDecoration(
        counterText: '',
        hintText: hint,
        hintStyle: const TextStyle(color: Color(0xFF777D8A)),
        filled: true,
        fillColor: SC.chip,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Color(0xFF41444F))),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: SC.accent)),
      );

  Future<bool?> _sheet(String title, List<Widget> body, {String? saveLabel}) => showModalBottomSheet<bool>(
        context: context,
        isScrollControlled: true,
        backgroundColor: SC.card,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
        builder: (ctx) => Directionality(
          textDirection: _ar ? TextDirection.rtl : TextDirection.ltr,
          child: Padding(
            padding: EdgeInsets.fromLTRB(18, 16, 18,
                18 + MediaQuery.of(ctx).viewInsets.bottom + MediaQuery.of(ctx).padding.bottom),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(title, style: const TextStyle(color: SC.text, fontSize: 16, fontWeight: FontWeight.w800)),
              const SizedBox(height: 14),
              ...body,
              const SizedBox(height: 14),
              Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                SBtn(AppLang.tr('settings.account_settings_page.cancel', 'Cancel', 'إلغاء'), onTap: () => Navigator.of(ctx).pop(false)),
                const SizedBox(width: 10),
                SBtn(saveLabel ?? AppLang.tr('settings.account_settings_page.save', 'Save', 'حفظ'), primary: true, onTap: () => Navigator.of(ctx).pop(true)),
              ]),
            ]),
          ),
        ),
      );

  // ── تاريخ الميلاد ──────────────────────────────────────────────────────────
  Future<void> _editBirth() async {
    final now = DateTime.now();
    final cur = DateTime.tryParse(_s('birth_date') ?? '');
    final last = DateTime(now.year - 13, now.month, now.day);
    final picked = await showDatePicker(
      context: context,
      initialDate: cur ?? DateTime(now.year - 20),
      firstDate: DateTime(1920),
      lastDate: last,
      builder: (ctx, child) => Theme(
        data: ThemeData.dark().copyWith(
          colorScheme: const ColorScheme.dark(primary: SC.accent, surface: SC.card),
        ),
        child: child!,
      ),
    );
    if (picked == null) return;
    final v = '${picked.year.toString().padLeft(4, '0')}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}';
    await _save({'birth_date': v});
  }

  // ── النوع ──────────────────────────────────────────────────────────────────
  Future<void> _editGender() async {
    var g = _s('gender') ?? '';
    final ok = await _sheet(AppLang.tr('settings.account_settings_page.gender', 'Gender', 'النوع'), [
      StatefulBuilder(builder: (ctx, setS) => Row(children: [
        for (final o in [('male', AppLang.tr('settings.account_settings_page.male', 'Male', 'ذكر')), ('female', AppLang.tr('settings.account_settings_page.female', 'Female', 'أنثى'))]) ...[
          Expanded(child: GestureDetector(
            onTap: () => setS(() => g = o.$1),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              padding: const EdgeInsets.symmetric(vertical: 14),
              decoration: BoxDecoration(
                color: g == o.$1 ? SC.accent.withOpacity(0.12) : SC.chip,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: g == o.$1 ? SC.accent : const Color(0xFF41444F)),
              ),
              child: Text(o.$2, textAlign: TextAlign.center,
                  style: TextStyle(color: SC.text, fontSize: 14,
                      fontWeight: g == o.$1 ? FontWeight.w800 : FontWeight.w600)),
            ),
          )),
          if (o.$1 == 'male') const SizedBox(width: 10),
        ],
      ])),
    ]);
    if (ok == true && g.isNotEmpty && g != (_s('gender') ?? '')) await _save({'gender': g});
  }

  // ── المكان بالـ GPS ────────────────────────────────────────────────────────
  Future<void> _updateLocation() async {
    setState(() => _locBusy = true);
    final r = await captureVerifiedLocation(context);
    if (!mounted) return;
    setState(() => _locBusy = false);
    if (r != null) {
      await _load();
      if (mounted) sToast(context, AppLang.tr('settings.account_settings_page.location_updated', 'Location updated ✓', 'مكانك اتحدّث ✓'));
    }
  }

  // ── اللغة ──────────────────────────────────────────────────────────────────
  Future<void> _setLang(String lang) async {
    if (lang == AppLang.code) return;
    await AppLang.set(lang);   // LANGUAGE: بيقلب التطبيق كله + بيتحفظ على الموبايل وفي الحساب
    if (mounted) setState(() {});
  }

  // ── مسح الحساب ─────────────────────────────────────────────────────────────
  // المرحلة 4: النصوص من AppLang.tr (بتتعدّل من الداشبورد)
  static List<(String, String)> get _reasons => [
    ('not_using', AppLang.tr('settings.delete_reason.not_using', 'I don\'t use the app', 'مش بستخدم التطبيق')),
    ('privacy', AppLang.tr('settings.delete_reason.privacy', 'Privacy concerns', 'قلقان على خصوصيتي')),
    ('another_account', AppLang.tr('settings.delete_reason.another_account', 'I have another account', 'عندي حساب تاني')),
    ('other', AppLang.tr('settings.delete_reason.other', 'Another reason', 'سبب تاني')),
  ];

  Future<void> _deleteAccount() async {
    String? reason;
    final ok = await _sheet(AppLang.tr('settings.account_settings_page.delete_your_account', 'Delete your account?', 'تمسح حسابك؟'), [
      SBullets([
        AppLang.tr('settings.account_settings_page.your_account_will_be', 'Your account will be deleted permanently after 30 days.', 'حسابك هيتمسح نهائي بعد 30 يوم.'),
        AppLang.tr('settings.account_settings_page.this_includes_your_profile', 'This includes your profile, photos, moments, fantasy squads and points.', 'ده يشمل البروفايل والصور والمومنتس وتشكيلات الفانتازي والنقط.'),
        AppLang.tr('settings.account_settings_page.changed_your_mind_just', 'Changed your mind? Just log in again within 30 days and the request is cancelled.', 'غيّرت رأيك؟ ادخل تاني في خلال الـ 30 يوم والطلب هيتلغي.'),
      ], color: const Color(0xFFD4D7DF), size: 13),
      const SizedBox(height: 14),
      Text(AppLang.tr('settings.account_settings_page.why_are_you_leaving', 'Why are you leaving? (optional)', 'ليه عايز تمشي؟ (اختياري)'),
          style: const TextStyle(color: SC.muted, fontSize: 12)),
      const SizedBox(height: 8),
      StatefulBuilder(builder: (ctx, setS) => Wrap(spacing: 8, runSpacing: 8, children: [
        for (final r in _reasons)
          GestureDetector(
            onTap: () => setS(() => reason = reason == r.$1 ? null : r.$1),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: reason == r.$1 ? SC.danger.withOpacity(0.14) : SC.chip,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: reason == r.$1 ? SC.danger : const Color(0xFF41444F)),
              ),
              child: Text(r.$2, style: const TextStyle(color: SC.text, fontSize: 12.5)),
            ),
          ),
      ])),
    ], saveLabel: AppLang.tr('settings.account_settings_page.continue', 'Continue', 'كمّل'));
    if (ok != true || !mounted) return;

    final sure = await sInfo(context,
        title: AppLang.tr('settings.account_settings_page.are_you_sure', 'Are you sure?', 'متأكد؟'),
        icon: Icons.delete_outline_rounded,
        body: [AppLang.tr('settings.account_settings_page.you_will_be_logged', 'You will be logged out now. Your account will be deleted after 30 days unless you log in again.', 'هيتعمل لك تسجيل خروج دلوقتي، وحسابك هيتمسح بعد 30 يوم إلا لو دخلت تاني.')],
        confirm: AppLang.tr('settings.account_settings_page.delete_my_account', 'Delete my account', 'امسح حسابي'),
        danger: true);
    if (sure != true || !mounted) return;

    try {
      await _sb.rpc('account_request_deletion', params: {'p_reason': reason});
    } catch (e) {
      debugPrint('account_request_deletion error: $e');
      if (mounted) sToast(context, _err(e));
      return;
    }
    await PushService.unregister();
    try {
      await _sb.auth.signOut();
    } catch (e) {
      debugPrint('signOut error: $e');
    }
    if (!mounted) return;
    Navigator.of(context, rootNavigator: true).pushAndRemoveUntil<void>(
      MaterialPageRoute<void>(builder: (_) => const LandingScreen()),
      (route) => false,
    );
  }

  Future<void> _cancelDeletion() async {
    try {
      await _sb.rpc('account_cancel_deletion');
      await _load();
      if (mounted) sToast(context, AppLang.tr('settings.account_settings_page.deletion_cancelled', 'Deletion cancelled ✓', 'طلب المسح اتلغى ✓'));
    } catch (e) {
      if (mounted) sToast(context, _err(e));
    }
  }

  // ── عرض ────────────────────────────────────────────────────────────────────
  String _date(String? iso) {
    final d = DateTime.tryParse(iso ?? '')?.toLocal();
    if (d == null) return '—';
    return '${d.day} ${AppLang.month(d.month)} ${d.year}';   // المرحلة 4: الشهور من مكان واحد
  }

  Widget _row(String title, String? value, {VoidCallback? onEdit, String? button}) => SRow(
        title: title,
        value: value ?? AppLang.tr('settings.account_settings_page.not_set', 'Not set', 'مش متحدد'),
        valueMuted: value == null,
        trailing: onEdit == null ? null : SBtn(button ?? AppLang.tr('settings.account_settings_page.edit', 'Edit', 'تعديل'), onTap: onEdit),
        onTap: onEdit,
      );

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
        child: _loading
            ? const Scaffold(backgroundColor: SC.bg,
                body: Center(child: CircularProgressIndicator(color: SC.accent, strokeWidth: 2)))
            : _failed
                ? Scaffold(
                    backgroundColor: SC.bg,
                    appBar: AppBar(backgroundColor: SC.bg, foregroundColor: SC.text, elevation: 0),
                    body: Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Text(AppLang.tr('settings.account_settings_page.couldn_t_load_your', 'Couldn\'t load your account.', 'مقدرناش نحمّل بيانات حسابك.'),
                          style: const TextStyle(color: SC.muted, fontSize: 14)),
                      const SizedBox(height: 12),
                      SBtn(AppLang.tr('settings.account_settings_page.try_again', 'Try again', 'جرّب تاني'), onTap: _load),
                    ])))
                : _page(),
      );

  Widget _page() {
    final gender = _s('gender');
    final place = [_s('city'), _s('governorate')].whereType<String>().join('، ');
    final deletion = _d?['deletion'] is Map ? Map<String, dynamic>.from(_d!['deletion'] as Map) : null;
    final email = _s('email');
    final phone = _s('phone');

    return SPage(
      title: AppLang.tr('settings.account_settings_page.account_settings', 'Account Settings', 'إعدادات الحساب'),
      subtitle: AppLang.tr('settings.account_settings_page.your_account_information_and', 'Your account information and preferences.', 'بيانات حسابك وتفضيلاتك.'),
      bottomText: 'BDGR · ${AppLang.tr('settings.account_settings_page.account_settings', 'Account Settings', 'إعدادات الحساب')}',
      children: [
        if (deletion != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 20),
            child: SNotice(
              color: SC.danger,
              icon: Icons.schedule_rounded,
              title: AppLang.tr('settings.account_settings_page.your_account_is_scheduled', 'Your account is scheduled for deletion', 'حسابك هيتمسح'),
              text: AppLang.tr('settings.account_settings_page.on_cancel_if_you', 'On {a1}. Cancel if you want to keep it.', 'يوم {a1}. الغي الطلب لو عايز تحتفظ بيه.', {'a1': _date(deletion['delete_after']?.toString())}),
            ),
          ),
        SSection(
          icon: Icons.person_outline_rounded,
          title: AppLang.tr('settings.account_settings_page.account_information', 'Account Information', 'معلومات الحساب'),
          children: [SCard(children: [
            _row(AppLang.tr('settings.account_settings_page.full_name', 'Full Name', 'الاسم الكامل'), _s('full_name'),
                onEdit: () => _editText('full_name', AppLang.tr('settings.account_settings_page.full_name', 'Full Name', 'الاسم الكامل'), max: 100)),
            _row(AppLang.tr('settings.account_settings_page.display_name', 'Display Name', 'اسم العرض'), _s('display_name'),
                onEdit: () => _editText('display_name', AppLang.tr('settings.account_settings_page.display_name', 'Display Name', 'اسم العرض'))),
            _row(AppLang.tr('settings.account_settings_page.username', 'Username', 'اليوزرنيم'), _s('username') == null ? null : '@${_s('username')}',
                onEdit: () => _editText('username', AppLang.tr('settings.account_settings_page.username', 'Username', 'اليوزرنيم'), max: 30, hint: 'username', ltr: true)),
            _row(AppLang.tr('settings.account_settings_page.phone_number', 'Phone Number', 'رقم الموبايل'), phone,
                button: AppLang.tr('settings.account_settings_page.manage', 'Manage', 'إدارة'),
                onEdit: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const LoginSecurityPage()))),
            if (email != null) _row(AppLang.tr('settings.account_settings_page.email', 'Email', 'الإيميل'), email),
          ])],
        ),
        SSection(
          icon: Icons.calendar_month_outlined,
          title: AppLang.tr('settings.account_settings_page.personal_details', 'Personal Details', 'بيانات شخصية'),
          children: [SCard(children: [
            _row(AppLang.tr('settings.account_settings_page.date_of_birth', 'Date of Birth', 'تاريخ الميلاد'), _s('birth_date') == null ? null : _date(_s('birth_date')),
                onEdit: _editBirth),
            _row(AppLang.tr('settings.account_settings_page.gender', 'Gender', 'النوع'),
                gender == null ? null : gender == 'male' ? AppLang.tr('settings.account_settings_page.male', 'Male', 'ذكر') : AppLang.tr('settings.account_settings_page.female', 'Female', 'أنثى'),
                onEdit: _editGender),
          ])],
        ),
        SSection(
          icon: Icons.location_on_outlined,
          title: AppLang.tr('settings.account_settings_page.your_location', 'Your Location', 'مكانك'),
          description: AppLang.tr('settings.account_settings_page.taken_from_your_phone', 'Taken from your phone GPS only. Used for your governorate and city rankings.', 'بيتاخد من الـ GPS بتاع موبايلك بس، وبيتحسب بيه ترتيب محافظتك ومدينتك.'),
          children: [SCard(children: [
            SRow(
              title: AppLang.tr('settings.account_settings_page.governorate_city', 'Governorate / City', 'المحافظة / المدينة'),
              value: place.isEmpty ? AppLang.tr('settings.account_settings_page.not_set_yet', 'Not set yet', 'لسه مش متحدد') : place,
              valueMuted: place.isEmpty,
              trailing: _locBusy
                  ? const SizedBox(width: 22, height: 22,
                      child: CircularProgressIndicator(color: SC.accent, strokeWidth: 2))
                  : SBtn(AppLang.tr('settings.account_settings_page.update', 'Update', 'حدّث'), icon: Icons.my_location_rounded, onTap: _updateLocation),
            ),
          ])],
        ),
        SSection(
          icon: Icons.translate_rounded,
          title: AppLang.tr('settings.account_settings_page.language', 'Language', 'اللغة'),
          children: [SCard(children: [
            SRow(title: AppLang.tr('settings.account_settings_page.app_language', 'App language', 'لغة التطبيق'), trailing: _langSeg()),
          ])],
        ),
        SSection(
          icon: Icons.verified_user_outlined,
          title: AppLang.tr('settings.account_settings_page.account_status', 'Account Status', 'حالة الحساب'),
          children: [SCard(children: [
            SRow(
              title: AppLang.tr('settings.account_settings_page.status', 'Status', 'الحالة'),
              below: Align(
                alignment: AlignmentDirectional.centerStart,
                child: deletion == null
                    ? SPill(AppLang.tr('settings.account_settings_page.active', 'Active', 'نشط'), color: SC.success)
                    : SPill(AppLang.tr('settings.account_settings_page.deletion_requested', 'Deletion requested', 'مطلوب مسحه'), color: SC.danger),
              ),
              trailing: deletion == null ? null : SBtn(AppLang.tr('settings.account_settings_page.cancel_request', 'Cancel request', 'الغي الطلب'), onTap: _cancelDeletion),
            ),
            _row(AppLang.tr('settings.account_settings_page.member_since', 'Member Since', 'عضو من'), _date(_s('member_since'))),
          ])],
        ),
        if (deletion == null)
          SSection(
            icon: Icons.delete_outline_rounded,
            title: AppLang.tr('settings.account_settings_page.delete_account', 'Delete Account', 'مسح الحساب'),
            children: [SCard(children: [
              SRow(
                title: AppLang.tr('settings.account_settings_page.delete_my_account', 'Delete my account', 'امسح حسابي'),
                desc: AppLang.tr('settings.account_settings_page.deleted_after_30_days', 'Deleted after 30 days. Log in again within 30 days to cancel.', 'بيتمسح بعد 30 يوم. لو دخلت تاني في خلالهم الطلب بيتلغي.'),
                trailing: SBtn(AppLang.tr('settings.account_settings_page.delete', 'Delete', 'مسح'), danger: true, onTap: _deleteAccount),
              ),
            ])],
          ),
      ],
    );
  }
}
