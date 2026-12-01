import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../app_lang.dart';
import 'provider_api.dart';
import 'provider_page.dart';

String _t(String en, String ar) => AppLang.t(en, ar);

/// "عندك أكاديمية أو بتقدّم خدمة؟" — بتقرر تعرض إيه:
/// صفحاتي (لو اتوافق عليا) · حالة طلبي (لو مفتوح) · أو التعريف + "قدّم طلب".
class ProviderHubPage extends StatefulWidget {
  const ProviderHubPage({super.key});
  @override
  State<ProviderHubPage> createState() => _ProviderHubPageState();
}

class _ProviderHubPageState extends State<ProviderHubPage> {
  Map<String, dynamic>? _my;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final m = await ProviderApi.my();
      if (mounted) setState(() => _my = m);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  List<Map<String, dynamic>> get _pages =>
      ((_my?['pages'] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();

  Future<void> _cancel(String id) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: PC.card,
        title: Text(_t('Cancel the request?', 'تلغي الطلب؟'), style: const TextStyle(color: Colors.white, fontSize: 16)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(_t('No', 'لا'))),
          TextButton(onPressed: () => Navigator.pop(c, true), child: Text(_t('Cancel it', 'ألغيه'), style: const TextStyle(color: PC.red))),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ProviderApi.cancel(id);
      _load();
    } catch (e) {
      if (mounted) _toast(context, ProviderApi.err(e));
    }
  }

  List<Map<String, dynamic>> get _reqs =>
      ((_my?['requests'] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
  List<Map<String, dynamic>> get _open => _reqs.where((r) => r['status'] == 'new' || r['status'] == 'contacting').toList();

  Future<void> _applyNew() async {
    final sent = await Navigator.of(context).push<bool>(MaterialPageRoute(
        builder: (_) => ProviderApplyPage(blockedTypes: _open.map((r) => '${(r['type'] as Map?)?['key']}').toSet())));
    if (sent == true) _load();
  }

  @override
  Widget build(BuildContext context) {
    final open = _open;
    final rejected = _reqs.where((r) => r['status'] == 'rejected').take(1).toList();
    final onlyStatus = open.length == 1 && _pages.isEmpty;
    return Directionality(
      textDirection: AppLang.isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        backgroundColor: PC.bg,
        appBar: _bar(context, onlyStatus ? _t('Your request', 'طلبك') : _t('Providers', 'مقدّمي الخدمة')),
        body: _my == null
            ? Center(
                child: _error == null
                    ? const CircularProgressIndicator(color: PC.red)
                    : TextButton(onPressed: _load, child: Text(_t('Retry', 'جرّب تاني'))))
            : RefreshIndicator(
                color: PC.red,
                onRefresh: _load,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                  children: [
                    if (_pages.isNotEmpty) ...[
                      _cap(_t('MY PAGES', 'صفحاتي')),
                      for (final p in _pages) _pageTile(p),
                      const SizedBox(height: 18),
                    ],
                    if (onlyStatus) ...[
                      _status(open.first),
                      const SizedBox(height: 22),
                      TextButton(onPressed: _applyNew, child: Text('+ ${_t('Apply for another type', 'قدّم طلب لنوع تاني')}', style: const TextStyle(color: PC.red))),
                    ] else ...[
                      if (open.isNotEmpty) ...[
                        _cap(_t('UNDER REVIEW', 'طلبات بتتراجع')),
                        for (final r in open) _reqTile(r),
                        const SizedBox(height: 18),
                      ],
                      if (rejected.isNotEmpty && open.isEmpty && _pages.isEmpty) _rejected(rejected.first),
                      _intro(),
                    ],
                  ],
                ),
              ),
      ),
    );
  }

  Widget _reqTile(Map<String, dynamic> r) {
    final type = Map<String, dynamic>.from((r['type'] as Map?) ?? {});
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: PC.card, borderRadius: BorderRadius.circular(14)),
      child: Row(children: [
        Text(type['icon']?.toString() ?? '🏟️', style: const TextStyle(fontSize: 24)),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${r['name']}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
            Text(
                '${AppLang.isArabic ? type['name_ar'] : type['name_en']} · ${r['status'] == 'contacting' ? _t('we are in touch', 'بنكلمك') : _t('sent', 'اتبعت')}',
                style: const TextStyle(color: PC.muted, fontSize: 12)),
          ]),
        ),
        TextButton(onPressed: () => _cancel(r['id'].toString()), child: Text(_t('Cancel', 'إلغاء'), style: const TextStyle(color: PC.muted))),
      ]),
    );
  }

  Widget _pageTile(Map<String, dynamic> p) {
    final type = Map<String, dynamic>.from((p['type'] as Map?) ?? {});
    return GestureDetector(
      onTap: () => Navigator.of(context)
          .push(MaterialPageRoute(builder: (_) => ProviderPage(id: p['id'].toString())))
          .then((_) => _load()),
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: PC.card, borderRadius: BorderRadius.circular(14)),
        child: Row(children: [
          ProviderLogo(logoKey: p['logo_key']?.toString(), icon: type['icon']?.toString() ?? '🏟️', size: 44),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Flexible(
                    child: Text(p['name']?.toString() ?? '',
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 14))),
                const SizedBox(width: 4),
                const Icon(Icons.verified, color: PC.gold, size: 15),
              ]),
              Text(AppLang.isArabic ? '${type['name_ar']}' : '${type['name_en']}',
                  style: const TextStyle(color: PC.muted, fontSize: 12)),
            ]),
          ),
          if (p['status'] == 'hidden') _pill(_t('Hidden', 'مخفية'), PC.muted),
          const Icon(Icons.chevron_right, color: PC.muted),
        ]),
      ),
    );
  }

  Widget _intro() {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: const LinearGradient(colors: [Color(0xFF2A0D0F), PC.card], begin: Alignment.topLeft, end: Alignment.bottomRight, stops: [0, .7]),
        border: Border.all(color: const Color(0xFF4A1B1E)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(_t('Have an academy or offer a sports service?', 'عندك أكاديمية أو بتقدّم خدمة رياضية؟'),
            style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w800, height: 1.4)),
        const SizedBox(height: 6),
        Text(
            _t('Show yourself to thousands of players and parents in Cairo and Giza. Free.',
                'اعرض نفسك لآلاف اللعيبة وأولياء الأمور في القاهرة والجيزة. مجاناً.'),
            style: const TextStyle(color: Color(0xFFC9C9CF), fontSize: 13, height: 1.6)),
        const SizedBox(height: 12),
        const Text('🏟️  🧑‍🏫  💪  📊  🩺  🔭  🛍️', style: TextStyle(fontSize: 20)),
        const SizedBox(height: 16),
        _redBtn(_t('Apply ›', 'قدّم طلب ›'), _applyNew),
        const SizedBox(height: 10),
        Text(_t('We call you before your page goes live.', 'هنكلمك قبل ما صفحتك تتفعّل.'),
            style: const TextStyle(color: PC.muted, fontSize: 11)),
      ]),
    );
  }

  Widget _rejected(Map<String, dynamic> r) {
    final why = (r['reject_reason'] ?? '').toString();
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: PC.card, borderRadius: BorderRadius.circular(14), border: Border.all(color: PC.line)),
      child: Text(
        '${_t('Your last request was not accepted', 'طلبك اللي فات ما اتقبلش')}${why.isEmpty ? '' : ': $why'}',
        style: const TextStyle(color: Color(0xFFFF8A8A), fontSize: 13, height: 1.5),
      ),
    );
  }

  Widget _status(Map<String, dynamic> r) {
    final type = Map<String, dynamic>.from((r['type'] as Map?) ?? {});
    final contacting = r['status'] == 'contacting';
    final at = DateTime.tryParse(r['created_at']?.toString() ?? '')?.toLocal();
    final when = at == null ? '' : '${at.day}/${at.month} · ${at.hour.toString().padLeft(2, '0')}:${at.minute.toString().padLeft(2, '0')}';
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SizedBox(height: 18),
      const Center(child: Text('📨', style: TextStyle(fontSize: 52))),
      const SizedBox(height: 6),
      Center(
          child: Text(_t('We got your request', 'طلبك وصلنا'),
              style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800))),
      const SizedBox(height: 4),
      Text(
          _t('The BDGR team will contact you within 2 days to get to know you',
              'فريق BDGR هيتواصل معاك خلال يومين\nعشان نتعرّف عليك'),
          textAlign: TextAlign.center,
          style: const TextStyle(color: PC.muted, fontSize: 13, height: 1.7)),
      const SizedBox(height: 18),
      Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: PC.card, borderRadius: BorderRadius.circular(14)),
        child: Row(children: [
          Text(type['icon']?.toString() ?? '🏟️', style: const TextStyle(fontSize: 26)),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(r['name']?.toString() ?? '',
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 14)),
              Text(
                  [
                    AppLang.isArabic ? type['name_ar'] : type['name_en'],
                    _t('Football', 'كرة القدم'),
                    r['city'] ?? r['governorate'],
                  ].where((e) => e != null && '$e'.isNotEmpty).join(' · '),
                  style: const TextStyle(color: PC.muted, fontSize: 12)),
            ]),
          ),
        ]),
      ),
      const SizedBox(height: 20),
      _step(1, true, false, _t('Request sent', 'الطلب اتبعت'), when),
      _step(2, contacting, true, _t('We call you', 'هنكلمك'),
          contacting ? _t('We are in touch with you', 'بنتواصل معاك دلوقتي') : _t('We review and call you', 'بنراجع البيانات ونتصل بيك')),
      _step(3, false, false, _t('Your page goes live ✓', 'صفحتك تتفعّل ✓'),
          _t('You can edit it and post', 'تقدر تعدّلها وتنزّل بوستات')),
      const SizedBox(height: 24),
      _greyBtn(_t('Cancel request', 'إلغاء الطلب'), () => _cancel(r['id'].toString())),
    ]);
  }

  Widget _step(int n, bool done, bool now, String title, String sub) {
    final c = done && n == 1 ? PC.green : (n == 2 ? PC.gold : PC.line);
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 0, 6, 16),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          width: 24,
          height: 24,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: c, shape: BoxShape.circle),
          child: n == 1
              ? const Icon(Icons.check, size: 14, color: Colors.white)
              : Text('$n', style: TextStyle(color: n == 2 ? Colors.black : Colors.white70, fontSize: 11, fontWeight: FontWeight.w800)),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w700)),
            if (sub.isNotEmpty) Text(sub, style: const TextStyle(color: PC.muted, fontSize: 12)),
          ]),
        ),
      ]),
    );
  }
}

/// الفورم: خطوة 1 النوع · خطوة 2 البيانات
class ProviderApplyPage extends StatefulWidget {
  const ProviderApplyPage({super.key, this.blockedTypes = const {}});
  /// أنواع عندي فيها طلب مفتوح بالفعل
  final Set<String> blockedTypes;
  @override
  State<ProviderApplyPage> createState() => _ProviderApplyPageState();
}

class _ProviderApplyPageState extends State<ProviderApplyPage> {
  int _step = 0;
  List<Map<String, dynamic>> _types = const [];
  String? _type;
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _city = TextEditingController();
  final _links = TextEditingController();
  final _about = TextEditingController();
  String _gov = 'Cairo';
  final List<XFile> _photos = [];
  bool _sending = false;

  static const _govs = {'Cairo': 'القاهرة', 'Giza': 'الجيزة', 'Other': 'محافظة تانية'};

  @override
  void initState() {
    super.initState();
    ProviderApi.types().then((v) {
      if (mounted) setState(() => _types = v);
    }).catchError((_) {});
  }

  @override
  void dispose() {
    for (final c in [_name, _phone, _city, _links, _about]) {
      c.dispose();
    }
    super.dispose();
  }

  Map<String, dynamic>? get _typeRow => _types.where((t) => t['key'] == _type).firstOrNull;

  Future<void> _addPhoto() async {
    if (_photos.length >= ProviderApi.photosMax) return;
    final picked = await ImagePicker().pickMultiImage(maxWidth: 1080, maxHeight: 1080, imageQuality: 75);
    if (picked.isEmpty) return;
    setState(() => _photos.addAll(picked.take(ProviderApi.photosMax - _photos.length)));
  }

  Future<void> _send() async {
    if (_sending) return;
    final name = _name.text.trim();
    if (name.length < 2) return _toast(context, _t('Write the name', 'اكتب الاسم'));
    if (_phone.text.replaceAll(RegExp(r'\D'), '').length < 10) {
      return _toast(context, _t('Check the phone number', 'راجع رقم التليفون'));
    }
    setState(() => _sending = true);
    final keys = <String>[];
    try {
      for (final f in _photos) {
        keys.add(await ProviderApi.uploadRequestPhoto(f));
      }
      await ProviderApi.submit({
        'type': _type,
        'sport': 'football',
        'name': name,
        'phone': _phone.text.trim(),
        'governorate': _gov,
        'city': _city.text.trim(),
        'links': _links.text.trim(),
        'about': _about.text.trim(),
        'photos': keys,
      });
      HapticFeedback.mediumImpact();
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      await ProviderApi.removeFiles(keys);
      if (mounted) {
        setState(() => _sending = false);
        _toast(context, ProviderApi.err(e));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final academy = _type == 'academy';
    return Directionality(
      textDirection: AppLang.isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: PopScope(
        canPop: _step == 0,
        onPopInvokedWithResult: (did, _) {
          if (!did) setState(() => _step = 0);
        },
        child: Scaffold(
          backgroundColor: PC.bg,
          appBar: _bar(
              context,
              _step == 0
                  ? _t('Provider request', 'طلب مقدّم خدمة')
                  : (academy ? _t('Academy details', 'بيانات الأكاديمية') : _t('Your details', 'بياناتك'))),
          body: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Row(children: [
                for (var i = 0; i < 2; i++) ...[
                  Expanded(
                      child: Container(
                          height: 4,
                          decoration: BoxDecoration(
                              color: i <= _step ? PC.red : PC.line, borderRadius: BorderRadius.circular(4)))),
                  if (i == 0) const SizedBox(width: 6),
                ],
              ]),
            ),
            Expanded(child: _step == 0 ? _typesStep() : _detailsStep(academy)),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
                child: _step == 0
                    ? _redBtn(_t('Next', 'التالي'), _type == null ? null : () => setState(() => _step = 1))
                    : Column(mainAxisSize: MainAxisSize.min, children: [
                        _redBtn(_sending ? _t('Sending…', 'بيتبعت…') : _t('Send request', 'ابعت الطلب'),
                            _sending ? null : _send),
                        const SizedBox(height: 8),
                        Text(_t('We call this number before activating your page', 'هنكلمك على الرقم ده قبل ما نفعّل صفحتك'),
                            style: const TextStyle(color: PC.muted, fontSize: 11)),
                      ]),
              ),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _typesStep() {
    return ListView(padding: const EdgeInsets.symmetric(horizontal: 16), children: [
      Text(_t('What do you offer?', 'إنت بتقدّم إيه؟'),
          style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w800)),
      const SizedBox(height: 2),
      Text(_t('Pick one', 'اختار واحدة'), style: const TextStyle(color: PC.muted, fontSize: 12)),
      const SizedBox(height: 12),
      if (_types.isEmpty)
        const Padding(padding: EdgeInsets.all(30), child: Center(child: CircularProgressIndicator(color: PC.red)))
      else
        GridView.count(
          crossAxisCount: 3,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          childAspectRatio: .92,
          children: [
            for (final t in _types)
              GestureDetector(
                onTap: () {
                  if (widget.blockedTypes.contains(t['key'])) {
                    _toast(context, _t('You already have a request for this type', 'عندك طلب للنوع ده بيتراجع'));
                    return;
                  }
                  HapticFeedback.selectionClick();
                  setState(() => _type = t['key'].toString());
                },
                child: Opacity(
                 opacity: widget.blockedTypes.contains(t['key']) ? .35 : 1,
                 child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: _type == t['key'] ? const Color(0xFF2A1214) : PC.card,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: _type == t['key'] ? PC.red : PC.line, width: 1.2),
                  ),
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Text(t['icon']?.toString() ?? '', style: const TextStyle(fontSize: 26)),
                    const SizedBox(height: 6),
                    Text(AppLang.isArabic ? '${t['name_ar']}' : '${t['name_en']}',
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700, height: 1.3)),
                  ]),
                 ),
                ),
              ),
          ],
        ),
      const SizedBox(height: 16),
      _label(_t('Sport', 'الرياضة')),
      _box(Row(children: [
        Text('⚽  ${_t('Football', 'كرة القدم')}', style: const TextStyle(color: Colors.white, fontSize: 14)),
        const Spacer(),
        Text(_t('more soon', 'الباقي قريب'), style: const TextStyle(color: PC.muted, fontSize: 11)),
      ])),
    ]);
  }

  Widget _detailsStep(bool academy) {
    final t = _typeRow;
    return ListView(padding: const EdgeInsets.symmetric(horizontal: 16), children: [
      if (t != null)
        Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Text('${t['icon']}  ${AppLang.isArabic ? t['name_ar'] : t['name_en']} · ${_t('Football', 'كرة القدم')}',
              style: const TextStyle(color: PC.muted, fontSize: 12)),
        ),
      _label(academy ? _t('Academy name', 'اسم الأكاديمية') : _t('Name (as people know you)', 'الاسم (زي ما الناس تعرفك)')),
      _field(_name, max: 60),
      _label(_t('Contact number (WhatsApp)', 'رقم التواصل (واتساب)')),
      _field(_phone, keyboard: TextInputType.phone, ltr: true, hint: '01xxxxxxxxx', max: 20),
      _label(_t('Area', 'المنطقة')),
      _box(DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: _gov,
          isExpanded: true,
          dropdownColor: PC.card2,
          style: const TextStyle(color: Colors.white, fontSize: 14),
          items: [
            for (final e in _govs.entries)
              DropdownMenuItem(value: e.key, child: Text(AppLang.isArabic ? e.value : (e.key == 'Other' ? 'Other' : e.key))),
          ],
          onChanged: (v) => setState(() => _gov = v ?? 'Cairo'),
        ),
      ), pad: const EdgeInsets.symmetric(horizontal: 12)),
      const SizedBox(height: 8),
      _field(_city, hint: _t('District (e.g. Sheikh Zayed)', 'الحي (مثلاً الشيخ زايد)'), max: 60),
      _label(_t('Facebook / Instagram link', 'لينك فيسبوك / إنستجرام')),
      _field(_links, ltr: true, hint: 'facebook.com/…', max: 300),
      _label(_t('Photos (pitch, logo, any proof)', 'صور (الملعب، اللوجو، أي إثبات)')),
      SizedBox(
        height: 70,
        child: ListView(scrollDirection: Axis.horizontal, children: [
          for (var i = 0; i < _photos.length; i++)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 8),
              child: Stack(children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: FutureBuilder(
                    future: _photos[i].readAsBytes(),
                    builder: (_, s) => s.hasData
                        ? Image.memory(s.data!, width: 68, height: 68, fit: BoxFit.cover, cacheWidth: 200)
                        : Container(width: 68, height: 68, color: PC.card2),
                  ),
                ),
                Positioned(
                  top: 2,
                  right: 2,
                  child: GestureDetector(
                    onTap: () => setState(() => _photos.removeAt(i)),
                    child: const CircleAvatar(radius: 10, backgroundColor: Colors.black54, child: Icon(Icons.close, size: 12, color: Colors.white)),
                  ),
                ),
              ]),
            ),
          if (_photos.length < ProviderApi.photosMax)
            GestureDetector(
              onTap: _addPhoto,
              child: Container(
                width: 68,
                height: 68,
                decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFF444444), width: 1.4)),
                child: const Icon(Icons.add, color: PC.muted),
              ),
            ),
        ]),
      ),
      _label(_t('Short description (optional)', 'نبذة قصيرة (اختياري)')),
      _field(_about, lines: 3, max: 500, hint: academy ? _t('Ages, branches, what you offer…', 'الأعمار، الفروع، بتقدّموا إيه…') : null),
      const SizedBox(height: 12),
    ]);
  }

  Widget _label(String s) => Padding(
        padding: const EdgeInsets.only(top: 12, bottom: 5),
        child: Text(s, style: const TextStyle(color: PC.muted, fontSize: 12, fontWeight: FontWeight.w700)),
      );

  Widget _box(Widget child, {EdgeInsets pad = const EdgeInsets.symmetric(horizontal: 12, vertical: 12)}) => Container(
        padding: pad,
        decoration: BoxDecoration(color: PC.card, borderRadius: BorderRadius.circular(12), border: Border.all(color: PC.line)),
        child: child,
      );

  Widget _field(TextEditingController c,
      {String? hint, TextInputType? keyboard, bool ltr = false, int lines = 1, int max = 100}) {
    return TextField(
      controller: c,
      keyboardType: keyboard,
      maxLines: lines,
      maxLength: max,
      textDirection: ltr ? TextDirection.ltr : null,
      style: const TextStyle(color: Colors.white, fontSize: 14),
      decoration: InputDecoration(
        hintText: hint,
        counterText: '',
        hintStyle: const TextStyle(color: PC.muted, fontSize: 13),
        filled: true,
        fillColor: PC.card,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: PC.line)),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: PC.red)),
      ),
    );
  }
}

// ── shared bits ──────────────────────────────────────────────

PreferredSizeWidget _bar(BuildContext context, String title) => AppBar(
      backgroundColor: PC.bg,
      surfaceTintColor: PC.bg,
      elevation: 0,
      foregroundColor: Colors.white,
      title: Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
    );

Widget _cap(String s) => Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(s, style: const TextStyle(color: PC.muted, fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: .4)),
    );

Widget _pill(String s, Color c) => Container(
      margin: const EdgeInsetsDirectional.only(end: 6),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(color: PC.card2, borderRadius: BorderRadius.circular(20)),
      child: Text(s, style: TextStyle(color: c, fontSize: 11)),
    );

Widget _redBtn(String s, VoidCallback? onTap) => SizedBox(
      width: double.infinity,
      height: 48,
      child: ElevatedButton(
        onPressed: onTap,
        style: ElevatedButton.styleFrom(
          backgroundColor: PC.red,
          disabledBackgroundColor: PC.red.withValues(alpha: .35),
          foregroundColor: Colors.white,
          elevation: 0,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
        child: Text(s, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
      ),
    );

Widget _greyBtn(String s, VoidCallback onTap) => SizedBox(
      width: double.infinity,
      height: 46,
      child: TextButton(
        onPressed: onTap,
        style: TextButton.styleFrom(
            backgroundColor: PC.card2, foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
        child: Text(s, style: const TextStyle(fontWeight: FontWeight.w800)),
      ),
    );

void _toast(BuildContext context, String s) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(s), behavior: SnackBarBehavior.floating, backgroundColor: PC.card2));
}
