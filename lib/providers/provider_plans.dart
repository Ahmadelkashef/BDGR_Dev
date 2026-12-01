import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app_lang.dart';
import 'provider_api.dart';

String _t(String en, String ar) => AppLang.t(en, ar);

/// الباقة (Upgrade) + اعلن — tab 0 = الباقة، 1 = اعلن
Future<void> openProviderPlans(BuildContext context,
    {required String providerId, required String plan, Map<String, dynamic>? quota, int tab = 0}) {
  return Navigator.of(context, rootNavigator: true).push(MaterialPageRoute(
      builder: (_) => _PlansPage(providerId: providerId, plan: plan, quota: quota, tab: tab)));
}

class _PlansPage extends StatefulWidget {
  const _PlansPage({required this.providerId, required this.plan, this.quota, required this.tab});
  final String providerId, plan;
  final Map<String, dynamic>? quota;
  final int tab;
  @override
  State<_PlansPage> createState() => _PlansPageState();
}

class _PlansPageState extends State<_PlansPage> {
  late int _tab = widget.tab;
  List<Map<String, dynamic>> _plans = const [], _ads = const [], _mine = const [];
  bool _loading = true;
  String? _ad;
  int _days = 7;
  final _areas = TextEditingController();
  final _note = TextEditingController();
  bool _sending = false;

  static const _st = {
    'new': ['Sent', 'اتبعت'],
    'contacting': ['We are in touch', 'بنكلمك'],
    'done': ['Done ✓', 'اتعمل ✓'],
    'rejected': ['Not accepted', 'اترفض'],
    'cancelled': ['Cancelled', 'اتلغى'],
  };

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _areas.dispose();
    _note.dispose();
    super.dispose();
  }

  List<Map<String, dynamic>> _l(dynamic v) => ((v as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();

  Future<void> _load() async {
    try {
      final r = await ProviderApi.plans();
      final mine = await ProviderApi.upgradeMy(widget.providerId);
      if (!mounted) return;
      setState(() {
        _plans = _l(r['plans']);
        _ads = _l(r['ads']);
        _mine = mine;
        _ad ??= _ads.isEmpty ? null : _ads.first['key'].toString();
        final o = _opt;
        if (o != null) _days = _days.clamp((o['min_days'] as num).toInt(), (o['max_days'] as num).toInt()).toInt();
        _loading = false;
      });
    } catch (e) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Map<String, dynamic>? get _opt => _ads.where((a) => a['key'] == _ad).firstOrNull;

  String _name(Map<String, dynamic> m) => AppLang.isArabic ? '${m['name_ar']}' : '${m['name_en']}';

  Future<void> _send(Map<String, dynamic> body, String what) async {
    if (_sending) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: PC.card,
        title: Text(_t('Send the request?', 'تبعت الطلب؟'), style: const TextStyle(color: Colors.white, fontSize: 16)),
        content: Text(
            '$what\n\n${_t('We call you to agree on payment. Nothing is charged in the app now.', 'هنكلمك نتفق على الدفع. مفيش أي دفع من الأبلكيشن دلوقتي.')}',
            style: const TextStyle(color: PC.muted, height: 1.6)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(_t('Not now', 'مش دلوقتي'))),
          TextButton(onPressed: () => Navigator.pop(c, true), child: Text(_t('Send', 'ابعت'), style: const TextStyle(color: PC.red))),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _sending = true);
    try {
      await ProviderApi.upgradeRequest({'provider_id': widget.providerId, ...body});
      HapticFeedback.mediumImpact();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(_t('Request sent — we will call you', 'الطلب اتبعت، هنكلمك')),
            behavior: SnackBarBehavior.floating,
            backgroundColor: PC.card2));
      }
      await _load();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(ProviderApi.err(e))));
    }
    if (mounted) setState(() => _sending = false);
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: AppLang.isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        backgroundColor: PC.bg,
        appBar: AppBar(
          backgroundColor: PC.bg,
          surfaceTintColor: PC.bg,
          foregroundColor: Colors.white,
          title: Text(_tab == 0 ? _t('Your plan', 'الباقة') : _t('Advertise', 'اعلن'),
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator(color: PC.red))
            : ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 40), children: [
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(color: PC.card, borderRadius: BorderRadius.circular(12)),
                  child: Row(children: [
                    for (var i = 0; i < 2; i++)
                      Expanded(
                        child: GestureDetector(
                          onTap: () => setState(() => _tab = i),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 180),
                            padding: const EdgeInsets.symmetric(vertical: 9),
                            decoration: BoxDecoration(color: _tab == i ? PC.red : Colors.transparent, borderRadius: BorderRadius.circular(9)),
                            alignment: Alignment.center,
                            child: Text(i == 0 ? '⭐ ${_t('Plan', 'الباقة')}' : '📣 ${_t('Advertise', 'اعلن')}',
                                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 13)),
                          ),
                        ),
                      ),
                  ]),
                ),
                const SizedBox(height: 16),
                if (_tab == 0) ..._planTab() else ..._adTab(),
                if (_mine.isNotEmpty) ...[
                  const SizedBox(height: 22),
                  Text(_t('MY REQUESTS', 'طلباتي'), style: const TextStyle(color: PC.muted, fontSize: 11, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 6),
                  for (final r in _mine)
                    Container(
                      margin: const EdgeInsets.only(bottom: 6),
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(color: PC.card, borderRadius: BorderRadius.circular(10)),
                      child: Row(children: [
                        Expanded(
                          child: Text(
                              r['kind'] == 'plan'
                                  ? '⭐ ${_nameOf(_plans, r['plan'])}'
                                  : '📣 ${_nameOf(_ads, r['ad_option'])} · ${r['days']} ${_t('days', 'يوم')}',
                              style: const TextStyle(color: Colors.white, fontSize: 13)),
                        ),
                        Text('${r['price_egp'] ?? ''} ${_t('EGP', 'ج')}', style: const TextStyle(color: PC.gold, fontSize: 12)),
                        const SizedBox(width: 8),
                        Text(AppLang.isArabic ? (_st[r['status']]?[1] ?? '') : (_st[r['status']]?[0] ?? ''),
                            style: const TextStyle(color: PC.muted, fontSize: 11)),
                      ]),
                    ),
                ],
              ]),
      ),
    );
  }

  String _nameOf(List<Map<String, dynamic>> list, dynamic key) {
    final m = list.where((x) => x['key'] == key).firstOrNull;
    return m == null ? '$key' : _name(m);
  }

  List<Widget> _planTab() {
    final used = (widget.quota?['used'] as num?) ?? 0;
    final limit = (widget.quota?['limit'] as num?) ?? 0;
    return [
      if (limit > 0)
        Container(
          padding: const EdgeInsets.all(12),
          margin: const EdgeInsets.only(bottom: 14),
          decoration: BoxDecoration(color: PC.card, borderRadius: BorderRadius.circular(12)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${_t('Space used', 'المساحة المستخدمة')}: ${ProviderApi.mb(used)} / ${ProviderApi.mb(limit)}',
                style: const TextStyle(color: Colors.white, fontSize: 13)),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                  value: (used / limit).clamp(0.0, 1.0).toDouble(), minHeight: 6, backgroundColor: PC.card2, color: PC.gold),
            ),
          ]),
        ),
      for (final p in _plans) _planCard(p),
    ];
  }

  Widget _planCard(Map<String, dynamic> p) {
    final current = p['key'] == widget.plan;
    final price = (p['price_egp'] as num?)?.toInt() ?? 0;
    final perks = (AppLang.isArabic ? p['perks_ar'] : p['perks_en'])?.toString() ?? '';
    final pending = _mine.any((r) => r['kind'] == 'plan' && r['plan'] == p['key'] && (r['status'] == 'new' || r['status'] == 'contacting'));
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: PC.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: current ? PC.gold : PC.line, width: current ? 1.4 : 1),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Text(_name(p), style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w800)),
          const SizedBox(width: 8),
          if (current)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(color: const Color(0xFF3A3214), borderRadius: BorderRadius.circular(20)),
              child: Text(_t('Your plan', 'باقتك'), style: const TextStyle(color: PC.gold, fontSize: 11, fontWeight: FontWeight.w800)),
            ),
          const Spacer(),
          Text(price == 0 ? _t('Free', 'مجاني') : '$price ${_t('EGP / month', 'ج / شهر')}',
              style: const TextStyle(color: PC.gold, fontSize: 14, fontWeight: FontWeight.w800)),
        ]),
        const SizedBox(height: 6),
        for (final line in perks.split('·').map((e) => e.trim()).where((e) => e.isNotEmpty))
          Padding(
            padding: const EdgeInsets.only(top: 3),
            child: Text('✓ $line', style: const TextStyle(color: Color(0xFFCFD0D6), fontSize: 13)),
          ),
        if (!current && price > 0) ...[
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            height: 40,
            child: TextButton(
              onPressed: pending || _sending ? null : () => _send({'kind': 'plan', 'plan': p['key']}, '⭐ ${_name(p)} · $price ${_t('EGP / month', 'ج / شهر')}'),
              style: TextButton.styleFrom(
                  backgroundColor: PC.red, foregroundColor: Colors.white, disabledBackgroundColor: PC.card2,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
              child: Text(pending ? _t('Request sent', 'الطلب اتبعت') : _t('Upgrade', 'كبّر الباقة'),
                  style: const TextStyle(fontWeight: FontWeight.w800)),
            ),
          ),
        ],
      ]),
    );
  }

  List<Widget> _adTab() {
    final o = _opt;
    final per = (o?['price_egp_day'] as num?)?.toInt() ?? 0;
    final minD = (o?['min_days'] as num?)?.toInt() ?? 1;
    final maxD = (o?['max_days'] as num?)?.toInt() ?? 30;
    return [
      for (final a in _ads)
        GestureDetector(
          onTap: () => setState(() {
            _ad = a['key'].toString();
            _days = _days.clamp((a['min_days'] as num).toInt(), (a['max_days'] as num).toInt()).toInt();
          }),
          child: Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: _ad == a['key'] ? const Color(0xFF2A1214) : PC.card,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: _ad == a['key'] ? PC.red : PC.line),
            ),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(_name(a), style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 3),
                  Text((AppLang.isArabic ? a['desc_ar'] : a['desc_en'])?.toString() ?? '',
                      style: const TextStyle(color: PC.muted, fontSize: 12, height: 1.5)),
                ]),
              ),
              const SizedBox(width: 8),
              Text('${a['price_egp_day']} ${_t('EGP / day', 'ج / يوم')}',
                  style: const TextStyle(color: PC.gold, fontSize: 12, fontWeight: FontWeight.w800)),
            ]),
          ),
        ),
      if (o != null) ...[
        const SizedBox(height: 8),
        Text('${_t('Days', 'عدد الأيام')}: $_days', style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w700)),
        Slider(
          value: _days.toDouble(),
          min: minD.toDouble(),
          max: maxD.toDouble(),
          divisions: (maxD - minD) > 0 ? maxD - minD : null,
          activeColor: PC.red,
          onChanged: (v) => setState(() => _days = v.round()),
        ),
        if (_ad == 'area') ...[
          TextField(
            controller: _areas,
            maxLength: 150,
            style: const TextStyle(color: Colors.white, fontSize: 13),
            decoration: _dec(_t('Which areas? (e.g. Sheikh Zayed, October)', 'مناطق إيه؟ (مثلاً الشيخ زايد، أكتوبر)')),
          ),
        ],
        TextField(
          controller: _note,
          maxLength: 200,
          style: const TextStyle(color: Colors.white, fontSize: 13),
          decoration: _dec(_t('Anything to add? (optional)', 'عايز تضيف حاجة؟ (اختياري)')),
        ),
        const SizedBox(height: 6),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: PC.card, borderRadius: BorderRadius.circular(12)),
          child: Row(children: [
            Text(_t('Total', 'الإجمالي'), style: const TextStyle(color: PC.muted, fontSize: 13)),
            const Spacer(),
            Text('${per * _days} ${_t('EGP', 'جنيه')}', style: const TextStyle(color: PC.gold, fontSize: 18, fontWeight: FontWeight.w900)),
          ]),
        ),
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          height: 46,
          child: TextButton(
            onPressed: _sending
                ? null
                : () => _send({'kind': 'ad', 'ad_option': _ad, 'days': _days, 'areas': _areas.text.trim(), 'note': _note.text.trim()},
                    '📣 ${_name(o)} · $_days ${_t('days', 'يوم')} · ${per * _days} ${_t('EGP', 'جنيه')}'),
            style: TextButton.styleFrom(backgroundColor: PC.red, foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
            child: Text(_t('Request this ad', 'اطلب الإعلان'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
          ),
        ),
      ],
    ];
  }

  InputDecoration _dec(String hint) => InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(color: PC.muted, fontSize: 12.5),
        counterText: '',
        filled: true,
        fillColor: PC.card,
        isDense: true,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
      );
}
