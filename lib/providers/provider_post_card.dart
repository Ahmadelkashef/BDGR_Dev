import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app_lang.dart';
import '../feed/feed_page.dart' show HypeButton;
import '../social/comments_sheet.dart' show PostActionBar;
import 'provider_api.dart';
import 'provider_feed.dart' show openProviderMediaViewer;
import 'provider_page.dart';

String _t(String en, String ar) => AppLang.t(en, ar);

String _ago(String? iso) {
  final d = DateTime.tryParse(iso ?? '')?.toLocal();
  if (d == null) return '';
  final s = DateTime.now().difference(d);
  if (s.inMinutes < 1) return _t('now', 'دلوقتي');
  if (s.inHours < 1) return _t('${s.inMinutes}m', '${s.inMinutes} د');
  if (s.inDays < 1) return _t('${s.inHours}h', '${s.inHours} س');
  if (s.inDays < 7) return _t('${s.inDays}d', '${s.inDays} يوم');
  return '${d.day}/${d.month}';
}

/// كارت بوست مقدّم خدمة — نفس شكل كارت الفيد العادي:
/// الحساب · الميديا (فيديو 4:5، صور 1:1، سحب بين الملفات) · الكلام · Hype · تواصل · الصفحة
class ProviderPostCard extends StatefulWidget {
  const ProviderPostCard({super.key, required this.post, this.onDeleted, this.canDelete = false});
  final Map<String, dynamic> post;
  final VoidCallback? onDeleted;
  final bool canDelete;
  @override
  State<ProviderPostCard> createState() => _ProviderPostCardState();
}

class _ProviderPostCardState extends State<ProviderPostCard> {
  int _i = 0;
  bool _expanded = false, _busy = false;
  late bool _mine = widget.post['my_hype'] == true;
  late int _hypes = (widget.post['hypes'] as num?)?.toInt() ?? 0;

  Map<String, dynamic> get post => widget.post;
  Map<String, dynamic> get _prov => Map<String, dynamic>.from((post['provider'] as Map?) ?? {});
  List<Map<String, dynamic>> get _media =>
      ((post['media'] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();

  void _openPage() {
    final id = (_prov['id'] ?? post['provider_id'])?.toString();
    if (id == null) return;
    Navigator.of(context, rootNavigator: true).push(MaterialPageRoute(builder: (_) => ProviderPage(id: id)));
  }

  Future<void> _hype() async {
    if (_busy) return;
    final on = !_mine;
    HapticFeedback.lightImpact();
    setState(() {
      _busy = true;
      _mine = on;
      _hypes += on ? 1 : -1;
    });
    try {
      final r = await ProviderApi.hype(post['id'].toString(), on);
      _hypes = (r['hypes'] as num?)?.toInt() ?? _hypes;
      post['hypes'] = _hypes;
      post['my_hype'] = on;
    } catch (_) {
      _mine = !on;
      _hypes += on ? -1 : 1;
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _contact() async {
    final n = (_prov['whatsapp'] ?? '').toString().replaceAll(RegExp(r'[^0-9]'), '');
    if (n.isEmpty) return _openPage();
    ProviderApi.contact(_prov['id'].toString(), 'whatsapp');
    final intlN = n.startsWith('0') ? '2$n' : n;
    await launchUrl(
        Uri.parse('https://wa.me/$intlN?text=${Uri.encodeComponent(_t('Hi, I found you on BDGR', 'أهلاً، لقيتكم على BDGR'))}'),
        mode: LaunchMode.externalApplication);
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: PC.card,
        title: Text(_t('Delete this post?', 'تمسح البوست ده؟'), style: const TextStyle(color: Colors.white, fontSize: 16)),
        content: Text(_t('Its space comes back to you.', 'مساحته هترجعلك.'), style: const TextStyle(color: PC.muted)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(_t('Cancel', 'لأ'))),
          TextButton(onPressed: () => Navigator.pop(c, true), child: Text(_t('Delete', 'امسح'), style: const TextStyle(color: PC.red))),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ProviderApi.postDelete(post['id'].toString());
      widget.onDeleted?.call();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(ProviderApi.err(e))));
    }
  }

  String _dur(num s) => '${s ~/ 60}:${(s.round() % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final type = Map<String, dynamic>.from((_prov['type'] as Map?) ?? {});
    final caption = (post['caption'] ?? '').toString();
    final area = providerAreaLabel(_prov['governorate']?.toString(), _prov['city']?.toString());
    final media = _media;
    final anyVideo = media.any((m) => m['type'] == 'video');
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 14),
      decoration: BoxDecoration(
        color: const Color(0xFF15161B),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFF26282F)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 11, 6, 10),
          child: Row(children: [
            GestureDetector(
              onTap: _openPage,
              child: ProviderLogo(logoKey: _prov['logo_key']?.toString(), icon: type['icon']?.toString() ?? '🏟️', size: 34),
            ),
            const SizedBox(width: 9),
            Expanded(
              child: GestureDetector(
                onTap: _openPage,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Flexible(
                        child: Text('${_prov['name'] ?? ''}',
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 14))),
                    if (_prov['verified'] == true) ...[
                      const SizedBox(width: 4),
                      const Icon(Icons.verified, color: PC.gold, size: 15),
                    ],
                  ]),
                  Text(
                      [AppLang.isArabic ? type['name_ar'] : type['name_en'], area, _ago(post['created_at']?.toString())]
                          .where((e) => e != null && '$e'.isNotEmpty)
                          .join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white38, fontSize: 11)),
                ]),
              ),
            ),
            if (widget.canDelete) IconButton(onPressed: _delete, icon: const Icon(Icons.more_horiz, color: Colors.white54)),
          ]),
        ),
        if (media.isNotEmpty)
          GestureDetector(
            onDoubleTap: _mine ? null : _hype,
            child: AspectRatio(
              aspectRatio: anyVideo ? 4 / 5 : 1,
              child: Stack(fit: StackFit.expand, children: [
                PageView.builder(
                  itemCount: media.length,
                  onPageChanged: (i) => setState(() => _i = i),
                  itemBuilder: (_, i) {
                    final m = media[i];
                    final video = m['type'] == 'video';
                    final key = (video ? (m['poster_key'] ?? m['key']) : m['key']).toString();
                    return GestureDetector(
                      onTap: () => openProviderMediaViewer(context, media, i),
                      child: Stack(fit: StackFit.expand, children: [
                        Image(
                          image: ResizeImage(ProviderApi.image(key), width: 1080),
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => const ColoredBox(color: Color(0xFF1E2027)),
                          frameBuilder: (_, child, frame, sync) =>
                              sync || frame != null ? child : const ColoredBox(color: Color(0xFF1E2027)),
                        ),
                        if (video) ...[
                          Center(
                            child: Container(
                              width: 56,
                              height: 56,
                              decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: .5),
                                  shape: BoxShape.circle,
                                  border: Border.all(color: Colors.white24)),
                              child: const Icon(Icons.play_arrow_rounded, color: Colors.white, size: 34),
                            ),
                          ),
                          if (m['duration_s'] is num)
                            PositionedDirectional(
                              bottom: 10,
                              end: 10,
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                                decoration:
                                    BoxDecoration(color: Colors.black.withValues(alpha: .6), borderRadius: BorderRadius.circular(8)),
                                child: Text(_dur(m['duration_s'] as num),
                                    style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w600)),
                              ),
                            ),
                        ],
                      ]),
                    );
                  },
                ),
                if (media.length > 1)
                  PositionedDirectional(
                    top: 10,
                    end: 10,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(color: Colors.black.withValues(alpha: .6), borderRadius: BorderRadius.circular(10)),
                      child: Text('${_i + 1}/${media.length}',
                          style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700)),
                    ),
                  ),
              ]),
            ),
          ),
        if (media.length > 1)
          Padding(
            padding: const EdgeInsets.only(top: 7),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              for (var i = 0; i < media.length; i++)
                AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  width: i == _i ? 14 : 5,
                  height: 5,
                  margin: const EdgeInsets.symmetric(horizontal: 2),
                  decoration: BoxDecoration(color: i == _i ? PC.red : const Color(0xFF3A3C44), borderRadius: BorderRadius.circular(3)),
                ),
            ]),
          ),
        if (caption.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(13, 10, 13, 0),
            child: GestureDetector(
              onTap: () => setState(() => _expanded = !_expanded),
              child: Text(caption,
                  maxLines: _expanded ? null : 3,
                  overflow: _expanded ? TextOverflow.visible : TextOverflow.ellipsis,
                  style: const TextStyle(color: Color(0xFFD5D7DE), fontSize: 13.5, height: 1.55)),
            ),
          ),
        PostActionBar(children: [
          HypeButton(active: _mine, count: _hypes, onTap: _hype),
          _ActionBtn(icon: Icons.chat_bubble_outline_rounded, label: _t('Contact', 'تواصل'), color: const Color(0xFF3DDC84), onTap: _contact),
          _ActionBtn(icon: Icons.storefront_outlined, label: _t('Page', 'الصفحة'), onTap: _openPage),
        ]),
      ]),
    );
  }
}

class _ActionBtn extends StatelessWidget {
  const _ActionBtn({required this.icon, required this.label, required this.onTap, this.color = const Color(0xFFC5C9D2)});
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color color;
  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 6),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 19, color: color),
            const SizedBox(width: 6),
            Text(label, style: TextStyle(color: color, fontSize: 12.5, fontWeight: FontWeight.w700)),
          ]),
        ),
      );
}
