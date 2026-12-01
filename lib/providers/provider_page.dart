import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app_lang.dart';
import 'provider_api.dart';
import 'provider_composer.dart';
import 'provider_edit.dart';
import 'provider_feed.dart';
import 'provider_plans.dart';

String _t(String en, String ar) => AppLang.t(en, ar);

String providerAreaLabel(String? gov, String? city) {
  const ar = {'Cairo': 'القاهرة', 'Giza': 'الجيزة', 'Other': ''};
  final g = gov == null ? '' : (AppLang.isArabic ? (ar[gov] ?? gov) : (gov == 'Other' ? '' : gov));
  return [city, g].where((e) => e != null && e.trim().isNotEmpty).join(' · ');
}

/// لوجو مقدّم الخدمة (أو أيقونة النوع لو مفيش لوجو)
class ProviderLogo extends StatelessWidget {
  const ProviderLogo({super.key, this.logoKey, required this.icon, this.size = 78, this.border = 0});
  final String? logoKey;
  final String icon;
  final double size;
  final double border;

  @override
  Widget build(BuildContext context) {
    final r = BorderRadius.circular(size * .26);
    return Container(
      width: size + border * 2,
      height: size + border * 2,
      padding: EdgeInsets.all(border),
      decoration: BoxDecoration(color: PC.bg, borderRadius: BorderRadius.circular(size * .26 + border)),
      child: ClipRRect(
        borderRadius: r,
        child: (logoKey == null || logoKey!.isEmpty)
            ? Container(
                color: PC.card2,
                alignment: Alignment.center,
                child: Text(icon, style: TextStyle(fontSize: size * .42)),
              )
            : Image(
                image: ResizeImage(ProviderApi.image(logoKey!), width: 240),
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) =>
                    Container(color: PC.card2, alignment: Alignment.center, child: Text(icon, style: TextStyle(fontSize: size * .42))),
              ),
      ),
    );
  }
}

/// صفحة مقدّم الخدمة (أكاديمية / مدرب / …)
class ProviderPage extends StatefulWidget {
  const ProviderPage({super.key, required this.id, this.embedded = false, this.topInset});
  final String id;
  /// جوه البروفايل (سويتش يوزر / بروفايدر): من غير زرار رجوع
  final bool embedded;
  final double? topInset;
  @override
  State<ProviderPage> createState() => _ProviderPageState();
}

class _ProviderPageState extends State<ProviderPage> {
  Map<String, dynamic>? _p;
  Object? _error;
  int _tab = 0;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  List<Map<String, dynamic>>? _posts;

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final p = await ProviderApi.get(widget.id);
      if (mounted) setState(() => _p = p);
      _loadPosts();
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _loadPosts() async {
    try {
      final r = await ProviderApi.posts(widget.id);
      if (mounted) setState(() => _posts = r);
    } catch (_) {
      if (mounted) setState(() => _posts = const []);
    }
  }

  Future<void> _newPost() async {
    final ok = await openProviderComposer(context, providerId: widget.id, quota: _p?['quota'] == null ? null : Map<String, dynamic>.from(_p!['quota'] as Map));
    if (ok == true) {
      setState(() => _tab = 3);
      _load();
    }
  }

  Future<void> _edit() async {
    final ok = await openProviderEdit(context, _p!);
    if (ok == true) _load();
  }

  void _plans(int tab) => openProviderPlans(context,
          providerId: widget.id,
          plan: (_p?['plan'] ?? 'free').toString(),
          quota: _p?['quota'] == null ? null : Map<String, dynamic>.from(_p!['quota'] as Map),
          tab: tab)
      .then((_) => _load());

  Map<String, dynamic> get _me => Map<String, dynamic>.from((_p?['me'] as Map?) ?? {});
  Map<String, dynamic> get _counts => Map<String, dynamic>.from((_p?['counts'] as Map?) ?? {});
  Map<String, dynamic> get _type => Map<String, dynamic>.from((_p?['type'] as Map?) ?? {});
  List<Map<String, dynamic>> get _branches =>
      ((_p?['branches'] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();

  Future<void> _follow() async {
    if (_busy || _me['manager'] == true) return;
    final on = _me['following'] != true;
    HapticFeedback.lightImpact();
    setState(() => _busy = true);
    try {
      final r = await ProviderApi.follow(widget.id, on);
      setState(() {
        _p!['me'] = {..._me, 'following': r['following']};
        _p!['counts'] = {..._counts, 'followers': r['followers']};
      });
    } catch (e) {
      _snack(ProviderApi.err(e));
    }
    if (mounted) setState(() => _busy = false);
  }

  String _digits(String s) => s.replaceAll(RegExp(r'[^0-9]'), '');

  Future<void> _whatsapp() async {
    final n = _digits((_p?['whatsapp'] ?? _p?['phone'] ?? '').toString());
    if (n.isEmpty) return _snack(_t('No WhatsApp number yet', 'مفيش رقم واتساب لسه'));
    ProviderApi.contact(widget.id, 'whatsapp');
    final intlN = n.startsWith('0') ? '2$n' : n;
    final text = Uri.encodeComponent(_t('Hi, I found you on BDGR', 'أهلاً، لقيتكم على BDGR'));
    await launchUrl(Uri.parse('https://wa.me/$intlN?text=$text'), mode: LaunchMode.externalApplication);
  }

  Future<void> _call() async {
    final n = (_p?['phone'] ?? '').toString();
    if (_digits(n).isEmpty) return _snack(_t('No phone number yet', 'مفيش رقم لسه'));
    ProviderApi.contact(widget.id, 'call');
    await launchUrl(Uri.parse('tel:$n'));
  }

  void _snack(String s) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(s), behavior: SnackBarBehavior.floating, backgroundColor: PC.card2));
  }

  @override
  Widget build(BuildContext context) {
    final top = widget.topInset ?? MediaQuery.of(context).padding.top;
    return Directionality(
      textDirection: AppLang.isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        backgroundColor: PC.bg,
        body: _p == null
            ? Stack(children: [
                Center(
                    child: _error == null
                        ? const CircularProgressIndicator(color: PC.red)
                        : Column(mainAxisSize: MainAxisSize.min, children: [
                            Text(ProviderApi.err(_error!), style: const TextStyle(color: PC.muted)),
                            TextButton(onPressed: _load, child: Text(_t('Retry', 'جرّب تاني'))),
                          ])),
                if (!widget.embedded) Positioned(top: top + 6, left: 8, child: const BackButton(color: Colors.white)),
              ])
            : RefreshIndicator(
                color: PC.red,
                onRefresh: _load,
                child: ListView(padding: EdgeInsets.zero, children: [
                  _header(top),
                  const SizedBox(height: 10),
                  _stats(),
                  _actions(),
                  if (_me['manager'] == true) _managerNote(),
                  _tabs(),
                  _tabBody(),
                  const SizedBox(height: 40),
                ]),
              ),
      ),
    );
  }

  Widget _header(double top) {
    final p = _p!;
    final cover = p['cover_key']?.toString();
    final ages = (p['age_from'] != null && p['age_to'] != null)
        ? '${p['age_from']} – ${p['age_to']} ${_t('yrs', 'سنة')}'
        : null;
    final area = providerAreaLabel(p['governorate']?.toString(), p['city']?.toString());
    return Column(children: [
      SizedBox(
        height: 170 + top,
        child: Stack(fit: StackFit.expand, children: [
          if (cover != null && cover.isNotEmpty)
            Image(image: ResizeImage(ProviderApi.image(cover), width: 1080), fit: BoxFit.cover, errorBuilder: (_, __, ___) => _pitch())
          else
            _pitch(),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.transparent, PC.bg], stops: [.45, 1]),
            ),
          ),
          if (!widget.embedded)
            Positioned(
              top: top + 4,
              left: 6,
              child: const BackButton(color: Colors.white),
            ),
        ]),
      ),
      Transform.translate(
        offset: const Offset(0, -46),
        child: ProviderLogo(logoKey: p['logo_key']?.toString(), icon: _type['icon']?.toString() ?? '🏟️', size: 78, border: 3),
      ),
      Transform.translate(
        offset: const Offset(0, -38),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(children: [
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Flexible(
                child: Text(
                  AppLang.isArabic || (p['name_en'] ?? '').toString().isEmpty ? '${p['name']}' : '${p['name_en']}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800),
                ),
              ),
              if (p['verified'] == true) ...[
                const SizedBox(width: 5),
                const Icon(Icons.verified, color: PC.gold, size: 18),
              ],
            ]),
            const SizedBox(height: 8),
            Wrap(alignment: WrapAlignment.center, spacing: 6, runSpacing: 6, children: [
              _pill('${_type['icon'] ?? ''} ${AppLang.isArabic ? _type['name_ar'] : _type['name_en']}', red: true),
              _pill('⚽ ${_t('Football', 'كرة القدم')}'),
              if (area.isNotEmpty) _pill('📍 $area'),
              if (ages != null) _pill(ages),
            ]),
          ]),
        ),
      ),
    ]);
  }

  Widget _pitch() => Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(colors: [Color(0xFF2F7A3E), Color(0xFF235E30)], begin: Alignment.topCenter, end: Alignment.bottomCenter),
        ),
        child: Opacity(opacity: .08, child: Center(child: Text(_type['icon']?.toString() ?? '🏟️', style: const TextStyle(fontSize: 90)))),
      );

  Widget _pill(String s, {bool red = false}) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(color: red ? const Color(0xFF3A1416) : PC.card2, borderRadius: BorderRadius.circular(20)),
        child: Text(s, style: TextStyle(color: red ? const Color(0xFFFF8A8A) : const Color(0xFFCFD0D6), fontSize: 12)),
      );

  Widget _stats() {
    final p = _p!;
    String k(num n) => n >= 1000 ? '${(n / 1000).toStringAsFixed(n >= 10000 ? 0 : 1)}K' : '$n';
    final items = <(String, String)>[
      if (p['since_year'] != null) ('${p['since_year']}', _t('Since', 'من سنة')),
      ('${_counts['branches'] ?? 0}', _t('Branches', 'فروع')),
      if ((_counts['coaches'] ?? 0) != 0) ('${_counts['coaches']}', _t('Coaches', 'مدرب')),
      (k((_counts['followers'] as num?) ?? 0), _t('Followers', 'متابع')),
    ];
    return Transform.translate(
      offset: const Offset(0, -28),
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 16),
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(color: PC.card, borderRadius: BorderRadius.circular(14)),
        child: Row(children: [
          for (final it in items)
            Expanded(
              child: Column(children: [
                Text(it.$1, style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w800)),
                Text(it.$2, style: const TextStyle(color: PC.muted, fontSize: 11)),
              ]),
            ),
        ]),
      ),
    );
  }

  Widget _actions() {
    final following = _me['following'] == true;
    final manager = _me['manager'] == true;
    Widget b(String s, Color bg, VoidCallback? onTap, {Color fg = Colors.white}) => Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: SizedBox(
              height: 42,
              child: TextButton(
                onPressed: onTap,
                style: TextButton.styleFrom(
                    backgroundColor: bg, foregroundColor: fg, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                child: Text(s, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
              ),
            ),
          ),
        );
    return Transform.translate(
      offset: const Offset(0, -18),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Row(children: [
          b(_t('WhatsApp', 'واتساب'), PC.wa, _whatsapp),
          b('📞 ${_t('Call', 'اتصل')}', PC.card2, _call),
          if (!manager)
            b(following ? _t('Following', 'متابَع ✓') : '+ ${_t('Follow', 'تابع')}', following ? PC.card2 : PC.red, _follow),
        ]),
      ),
    );
  }

  Widget _managerNote() {
    final q = _p?['quota'] == null ? null : Map<String, dynamic>.from(_p!['quota'] as Map);
    final used = (q?['used'] as num?) ?? 0, limit = (q?['limit'] as num?) ?? 1;
    final planName = {'free': _t('Free', 'مجاني'), 'pro': 'Pro', 'elite': 'Elite'}[_p?['plan']] ?? '${_p?['plan']}';
    Widget tool(IconData i, String s, VoidCallback onTap, {bool red = false}) => Expanded(
          child: GestureDetector(
            onTap: onTap,
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 3),
              padding: const EdgeInsets.symmetric(vertical: 10),
              decoration: BoxDecoration(color: red ? PC.red : PC.card2, borderRadius: BorderRadius.circular(12)),
              child: Column(children: [
                Icon(i, color: Colors.white, size: 19),
                const SizedBox(height: 3),
                Text(s, style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700)),
              ]),
            ),
          ),
        );
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(color: PC.card, borderRadius: BorderRadius.circular(14), border: Border.all(color: const Color(0xFF3A3214))),
      child: Column(children: [
        Row(children: [
          Text('👑 ${_t('Your page', 'صفحتك')}', style: const TextStyle(color: PC.gold, fontSize: 12, fontWeight: FontWeight.w800)),
          const Spacer(),
          Text('$planName · ${ProviderApi.mb(used)} / ${ProviderApi.mb(limit)}', style: const TextStyle(color: PC.muted, fontSize: 11)),
        ]),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(3),
          child: LinearProgressIndicator(
              value: (used / limit).clamp(0.0, 1.0).toDouble(), minHeight: 4, backgroundColor: PC.card2, color: used / limit > .9 ? PC.red : PC.gold),
        ),
        const SizedBox(height: 10),
        Row(children: [
          tool(Icons.add_box_outlined, _t('Post', 'بوست'), _newPost, red: true),
          tool(Icons.edit_outlined, _t('Edit', 'تعديل'), _edit),
          tool(Icons.workspace_premium_outlined, _t('Plan', 'الباقة'), () => _plans(0)),
          tool(Icons.campaign_outlined, _t('Advertise', 'اعلن'), () => _plans(1)),
        ]),
      ]),
    );
  }

  Widget _tabs() {
    final names = [
      _t('About', 'عن الصفحة'),
      _t('Branches', 'الفروع'),
      _t('Coaches', 'المدربين'),
      '${_t('Posts', 'بوستات')}${((_counts['posts'] as num?) ?? 0) > 0 ? ' ${_counts['posts']}' : ''}',
    ];
    return Container(
      decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: PC.line))),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Row(children: [
          for (var i = 0; i < names.length; i++)
            GestureDetector(
              onTap: () => setState(() => _tab = i),
              child: Container(
                padding: const EdgeInsets.fromLTRB(8, 8, 8, 10),
                margin: const EdgeInsets.symmetric(horizontal: 4),
                decoration: BoxDecoration(
                    border: Border(bottom: BorderSide(color: _tab == i ? PC.red : Colors.transparent, width: 2))),
                child: Text(names[i],
                    style: TextStyle(
                        color: _tab == i ? Colors.white : PC.muted, fontSize: 13, fontWeight: _tab == i ? FontWeight.w800 : FontWeight.w500)),
              ),
            ),
        ]),
      ),
    );
  }

  Widget _tabBody() {
    final p = _p!;
    switch (_tab) {
      case 0:
        final about = (p['about'] ?? '').toString();
        final links = (p['links'] ?? '').toString();
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(about.isEmpty ? _t('No description yet.', 'لسه مفيش نبذة.') : about,
                style: TextStyle(color: about.isEmpty ? PC.muted : const Color(0xFFDDDDE2), fontSize: 14, height: 1.7)),
            if (links.isNotEmpty) ...[
              const SizedBox(height: 12),
              GestureDetector(
                onTap: () {
                  final u = links.split(RegExp(r'\s+')).first;
                  ProviderApi.contact(widget.id, 'link');
                  launchUrl(Uri.parse(u.startsWith('http') ? u : 'https://$u'), mode: LaunchMode.externalApplication);
                },
                child: Text('🔗 $links', style: const TextStyle(color: Color(0xFF7FB2FF), fontSize: 13)),
              ),
            ],
            if (_branches.isNotEmpty) ...[
              const SizedBox(height: 14),
              _branchCard(_branches.first),
            ],
          ]),
        );
      case 1:
        if (_branches.isEmpty) return _soon(_t('No branches added yet', 'لسه مفيش فروع'));
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: Column(children: [for (final b in _branches) _branchCard(b)]),
        );
      case 2:
        return _soon(_t('Coach profiles are coming soon', 'بروفايلات المدربين قريب'));
      default:
        final posts = _posts;
        if (posts == null) {
          return const Padding(padding: EdgeInsets.all(30), child: Center(child: CircularProgressIndicator(color: PC.red, strokeWidth: 2)));
        }
        if (posts.isEmpty) {
          return _me['manager'] == true
              ? Padding(
                  padding: const EdgeInsets.fromLTRB(16, 24, 16, 0),
                  child: Column(children: [
                    Text(_t('Your first post: photos of the pitch, a training video, your timetable',
                            'أول بوست ليك: صور الملعب، فيديو تمرين، المواعيد'),
                        textAlign: TextAlign.center, style: const TextStyle(color: PC.muted, fontSize: 13, height: 1.6)),
                    const SizedBox(height: 12),
                    TextButton(
                      onPressed: _newPost,
                      style: TextButton.styleFrom(backgroundColor: PC.red, foregroundColor: Colors.white),
                      child: Text('+ ${_t('New post', 'بوست جديد')}', style: const TextStyle(fontWeight: FontWeight.w800)),
                    ),
                  ]),
                )
              : _soon(_t('No posts yet', 'لسه مفيش بوستات'));
        }
        return Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Column(children: [
            for (final x in posts)
              ProviderPostCard(
                key: ValueKey(x['id']),
                post: {...x, 'provider': {'id': widget.id, 'name': p['name'], 'type': p['type'], 'logo_key': p['logo_key'], 'verified': p['verified'], 'city': p['city'], 'governorate': p['governorate'], 'whatsapp': p['whatsapp'] ?? p['phone']}},
                showHeader: true,
                canDelete: _me['manager'] == true,
                onDeleted: () => _load(),
              ),
          ]),
        );
    }
  }

  Widget _branchCard(Map<String, dynamic> b) {
    final area = providerAreaLabel(b['governorate']?.toString(), b['city']?.toString());
    final sub = [area, b['address'], b['schedule']].where((e) => e != null && '$e'.trim().isNotEmpty).join(' · ');
    final map = (b['map_url'] ?? '').toString();
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: PC.card, borderRadius: BorderRadius.circular(14)),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('📍 ${b['name']}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 14)),
            if (sub.isNotEmpty) ...[
              const SizedBox(height: 3),
              Text(sub, style: const TextStyle(color: PC.muted, fontSize: 12, height: 1.5)),
            ],
          ]),
        ),
        if (map.startsWith('http'))
          IconButton(
            onPressed: () => launchUrl(Uri.parse(map), mode: LaunchMode.externalApplication),
            icon: const Icon(Icons.map_outlined, color: PC.muted),
          ),
      ]),
    );
  }

  Widget _soon(String s) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 30, 16, 0),
        child: Center(child: Text(s, style: const TextStyle(color: PC.muted, fontSize: 13))),
      );
}
