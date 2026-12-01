import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../app_lang.dart';
import 'provider_api.dart';
import 'provider_page.dart';

String _t(String en, String ar) => AppLang.t(en, ar);

/// تعديل الصفحة من صاحبها: اللوجو، الغلاف، البيانات، الفروع. بيرجع true لو اتغيّر حاجة.
Future<bool?> openProviderEdit(BuildContext context, Map<String, dynamic> page) {
  return Navigator.of(context, rootNavigator: true)
      .push<bool>(MaterialPageRoute(builder: (_) => _EditPage(page: page)));
}

class _EditPage extends StatefulWidget {
  const _EditPage({required this.page});
  final Map<String, dynamic> page;
  @override
  State<_EditPage> createState() => _EditPageState();
}

class _EditPageState extends State<_EditPage> {
  late Map<String, dynamic> _p = Map<String, dynamic>.from(widget.page);
  late final _name = TextEditingController(text: '${_p['name'] ?? ''}');
  late final _nameEn = TextEditingController(text: '${_p['name_en'] ?? ''}');
  late final _phone = TextEditingController(text: '${_p['phone'] ?? ''}');
  late final _wa = TextEditingController(text: '${_p['whatsapp'] ?? ''}');
  late final _city = TextEditingController(text: '${_p['city'] ?? ''}');
  late final _since = TextEditingController(text: '${_p['since_year'] ?? ''}');
  late final _af = TextEditingController(text: '${_p['age_from'] ?? ''}');
  late final _at = TextEditingController(text: '${_p['age_to'] ?? ''}');
  late final _about = TextEditingController(text: '${_p['about'] ?? ''}');
  late final _links = TextEditingController(text: '${_p['links'] ?? ''}');
  late String _gov = (_p['governorate'] ?? 'Cairo').toString();
  bool _busy = false, _changed = false;

  String get _id => _p['id'].toString();
  List<Map<String, dynamic>> get _branches =>
      ((_p['branches'] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();

  @override
  void dispose() {
    for (final c in [_name, _nameEn, _phone, _wa, _city, _since, _af, _at, _about, _links]) {
      c.dispose();
    }
    super.dispose();
  }

  void _snack(String s) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(s), behavior: SnackBarBehavior.floating, backgroundColor: PC.card2));

  Future<void> _apply(Map<String, dynamic> patch) async {
    final r = await ProviderApi.update({'id': _id, ...patch});
    await ProviderApi.removeFiles(((r['remove_keys'] as List?) ?? const []).map((e) => '$e').toList());
    _p = Map<String, dynamic>.from(r['page'] as Map);
    _changed = true;
  }

  Future<void> _image(String kind) async {
    if (_busy) return;
    final x = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: kind == 'logo' ? 400 : 1280,
        maxHeight: kind == 'logo' ? 400 : 1280,
        imageQuality: 80);
    if (x == null) return;
    setState(() => _busy = true);
    String? key;
    try {
      key = await ProviderApi.uploadPageImage(_id, kind, x);
      await _apply({'${kind}_key': key});
    } catch (e) {
      if (key != null) await ProviderApi.removeFiles([key]);
      _snack(ProviderApi.err(e));
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _save() async {
    if (_busy) return;
    if (_name.text.trim().length < 2) return _snack(_t('Write the name', 'اكتب الاسم'));
    setState(() => _busy = true);
    try {
      await _apply({
        'name': _name.text.trim(),
        'name_en': _nameEn.text.trim(),
        'phone': _phone.text.trim(),
        'whatsapp': _wa.text.trim(),
        'governorate': _gov,
        'city': _city.text.trim(),
        'since_year': _since.text.trim(),
        'age_from': _af.text.trim(),
        'age_to': _at.text.trim(),
        'about': _about.text.trim(),
        'links': _links.text.trim(),
      });
      if (mounted) Navigator.of(context).pop(true);
      return;
    } catch (e) {
      _snack(ProviderApi.err(e));
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _branch(Map<String, dynamic>? b) async {
    final name = TextEditingController(text: '${b?['name'] ?? ''}');
    final city = TextEditingController(text: '${b?['city'] ?? ''}');
    final address = TextEditingController(text: '${b?['address'] ?? ''}');
    final schedule = TextEditingController(text: '${b?['schedule'] ?? ''}');
    final map = TextEditingController(text: '${b?['map_url'] ?? ''}');
    final ok = await showModalBottomSheet<bool>(
      context: context,
      useRootNavigator: true,
      useSafeArea: true,
      isScrollControlled: true,
      backgroundColor: PC.bg,
      builder: (c) => Directionality(
        textDirection: AppLang.isArabic ? TextDirection.rtl : TextDirection.ltr,
        child: Padding(
          padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.of(c).viewInsets.bottom),
          child: SingleChildScrollView(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
              Text(b == null ? _t('New branch', 'فرع جديد') : _t('Edit branch', 'تعديل الفرع'),
                  style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w800)),
              _lbl(_t('Branch name', 'اسم الفرع')),
              _fld(name, max: 60),
              _lbl(_t('District', 'الحي')),
              _fld(city, max: 60),
              _lbl(_t('Address or pitch name', 'العنوان أو اسم الملعب')),
              _fld(address, max: 150),
              _lbl(_t('Training times', 'المواعيد')),
              _fld(schedule, max: 150, hint: _t('e.g. Sat/Mon/Wed 4–7 pm', 'مثلاً سبت/اتنين/أربع 4–7 م')),
              _lbl(_t('Google Maps link (optional)', 'لينك جوجل ماب (اختياري)')),
              _fld(map, max: 300, ltr: true, hint: 'https://maps.app.goo.gl/…'),
              const SizedBox(height: 14),
              Row(children: [
                if (b != null)
                  TextButton(
                    onPressed: () async {
                      try {
                        await ProviderApi.branchSave({'id': b['id'], 'active': false});
                        if (c.mounted) Navigator.pop(c, true);
                      } catch (e) {
                        _snack(ProviderApi.err(e));
                      }
                    },
                    child: Text(_t('Remove', 'شيل الفرع'), style: const TextStyle(color: PC.red)),
                  ),
                const Spacer(),
                TextButton(
                  onPressed: () async {
                    if (name.text.trim().isEmpty) return;
                    try {
                      await ProviderApi.branchSave({
                        if (b != null) 'id': b['id'],
                        'provider_id': _id,
                        'name': name.text.trim(),
                        'governorate': _gov,
                        'city': city.text.trim(),
                        'address': address.text.trim(),
                        'schedule': schedule.text.trim(),
                        'map_url': map.text.trim(),
                      });
                      if (c.mounted) Navigator.pop(c, true);
                    } catch (e) {
                      _snack(ProviderApi.err(e));
                    }
                  },
                  style: TextButton.styleFrom(backgroundColor: PC.red, foregroundColor: Colors.white),
                  child: Text(_t('Save', 'احفظ'), style: const TextStyle(fontWeight: FontWeight.w800)),
                ),
              ]),
            ]),
          ),
        ),
      ),
    );
    for (final t in [name, city, address, schedule, map]) {
      t.dispose();
    }
    if (ok == true) {
      _changed = true;
      try {
        final p = await ProviderApi.get(_id);
        if (mounted) setState(() => _p = p);
      } catch (_) {}
    }
  }

  @override
  Widget build(BuildContext context) {
    final type = Map<String, dynamic>.from((_p['type'] as Map?) ?? {});
    return Directionality(
      textDirection: AppLang.isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: PopScope(
        canPop: false,
        onPopInvokedWithResult: (did, _) {
          if (!did) Navigator.of(context).pop(_changed);
        },
        child: Scaffold(
          backgroundColor: PC.bg,
          appBar: AppBar(
            backgroundColor: PC.bg,
            surfaceTintColor: PC.bg,
            foregroundColor: Colors.white,
            title: Text(_t('Edit page', 'تعديل الصفحة'), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
            actions: [
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 10),
                child: TextButton(
                  onPressed: _busy ? null : _save,
                  style: TextButton.styleFrom(backgroundColor: PC.red, foregroundColor: Colors.white),
                  child: Text(_t('Save', 'احفظ'), style: const TextStyle(fontWeight: FontWeight.w800)),
                ),
              ),
            ],
          ),
          body: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 40), children: [
            if (_busy) const LinearProgressIndicator(color: PC.red, backgroundColor: PC.card2),
            const SizedBox(height: 8),
            Row(children: [
              GestureDetector(
                onTap: () => _image('logo'),
                child: Stack(children: [
                  ProviderLogo(logoKey: _p['logo_key']?.toString(), icon: type['icon']?.toString() ?? '🏟️', size: 72),
                  const Positioned(bottom: 0, right: 0, child: CircleAvatar(radius: 12, backgroundColor: PC.red, child: Icon(Icons.camera_alt, size: 13, color: Colors.white))),
                ]),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: GestureDetector(
                  onTap: () => _image('cover'),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: SizedBox(
                      height: 72,
                      child: Stack(fit: StackFit.expand, children: [
                        if ((_p['cover_key'] ?? '').toString().isNotEmpty)
                          Image(image: ResizeImage(ProviderApi.image(_p['cover_key'].toString()), width: 600), fit: BoxFit.cover)
                        else
                          const ColoredBox(color: Color(0xFF235E30)),
                        Container(
                          color: Colors.black38,
                          alignment: Alignment.center,
                          child: Text('📷 ${_t('Cover (pitch photo)', 'الغلاف (صورة الملعب)')}',
                              style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700)),
                        ),
                      ]),
                    ),
                  ),
                ),
              ),
            ]),
            _lbl(_t('Name', 'الاسم')),
            _fld(_name, max: 60),
            _lbl(_t('Name in English (optional)', 'الاسم بالإنجليزي (اختياري)')),
            _fld(_nameEn, max: 60, ltr: true),
            _lbl(_t('Phone', 'التليفون')),
            _fld(_phone, max: 20, ltr: true, keyboard: TextInputType.phone),
            _lbl(_t('WhatsApp', 'واتساب')),
            _fld(_wa, max: 20, ltr: true, keyboard: TextInputType.phone),
            _lbl(_t('Area', 'المنطقة')),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(color: PC.card, borderRadius: BorderRadius.circular(12), border: Border.all(color: PC.line)),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  value: const ['Cairo', 'Giza', 'Other'].contains(_gov) ? _gov : 'Other',
                  isExpanded: true,
                  dropdownColor: PC.card2,
                  style: const TextStyle(color: Colors.white, fontSize: 14),
                  items: [
                    DropdownMenuItem(value: 'Cairo', child: Text(_t('Cairo', 'القاهرة'))),
                    DropdownMenuItem(value: 'Giza', child: Text(_t('Giza', 'الجيزة'))),
                    DropdownMenuItem(value: 'Other', child: Text(_t('Other', 'محافظة تانية'))),
                  ],
                  onChanged: (v) => setState(() => _gov = v ?? 'Cairo'),
                ),
              ),
            ),
            const SizedBox(height: 8),
            _fld(_city, max: 60, hint: _t('District', 'الحي')),
            _lbl(_t('Open since (year)', 'فاتحين من سنة')),
            _fld(_since, max: 4, ltr: true, keyboard: TextInputType.number),
            _lbl(_t('Ages from / to', 'الأعمار من / لحد')),
            Row(children: [
              Expanded(child: _fld(_af, max: 2, ltr: true, keyboard: TextInputType.number)),
              const SizedBox(width: 8),
              Expanded(child: _fld(_at, max: 2, ltr: true, keyboard: TextInputType.number)),
            ]),
            _lbl(_t('About', 'نبذة')),
            _fld(_about, max: 1000, lines: 4),
            _lbl(_t('Facebook / Instagram link', 'لينك فيسبوك / إنستجرام')),
            _fld(_links, max: 300, ltr: true),
            const SizedBox(height: 18),
            Row(children: [
              Text('📍 ${_t('Branches', 'الفروع')}', style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w800)),
              const Spacer(),
              TextButton(onPressed: () => _branch(null), child: Text('+ ${_t('Branch', 'فرع')}', style: const TextStyle(color: PC.red))),
            ]),
            for (final b in _branches)
              GestureDetector(
                onTap: () => _branch(b),
                child: Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: PC.card, borderRadius: BorderRadius.circular(12)),
                  child: Row(children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('${b['name']}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                        Text([b['city'], b['address'], b['schedule']].where((e) => e != null && '$e'.isNotEmpty).join(' · '),
                            style: const TextStyle(color: PC.muted, fontSize: 12)),
                      ]),
                    ),
                    const Icon(Icons.edit_outlined, color: PC.muted, size: 18),
                  ]),
                ),
              ),
            if (_branches.isEmpty) Text(_t('No branches yet', 'لسه مفيش فروع'), style: const TextStyle(color: PC.muted, fontSize: 12)),
          ]),
        ),
      ),
    );
  }

  Widget _lbl(String s) => Padding(
        padding: const EdgeInsets.only(top: 12, bottom: 5),
        child: Text(s, style: const TextStyle(color: PC.muted, fontSize: 12, fontWeight: FontWeight.w700)),
      );

  Widget _fld(TextEditingController c, {String? hint, int max = 100, int lines = 1, bool ltr = false, TextInputType? keyboard}) =>
      TextField(
        controller: c,
        maxLength: max,
        maxLines: lines,
        keyboardType: keyboard,
        textDirection: ltr ? TextDirection.ltr : null,
        style: const TextStyle(color: Colors.white, fontSize: 14),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: const TextStyle(color: PC.muted, fontSize: 13),
          counterText: '',
          filled: true,
          fillColor: PC.card,
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: PC.line)),
          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: PC.red)),
        ),
      );
}
