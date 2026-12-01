import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:video_player/video_player.dart';

import '../app_lang.dart';
import '../media_cache.dart';
import 'provider_api.dart';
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

/// عالم "رياضة" في الفيد: بوستات مقدّمي الخدمة (أحدث الأول)
class ProviderFeedView extends StatefulWidget {
  const ProviderFeedView({super.key, this.header});
  final Widget? header;
  @override
  State<ProviderFeedView> createState() => _ProviderFeedViewState();
}

class _ProviderFeedViewState extends State<ProviderFeedView> {
  final List<Map<String, dynamic>> _items = [];
  bool _loading = true, _more = false, _end = false, _failed = false;
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _load();
    _scroll.addListener(() {
      if (_scroll.position.pixels > _scroll.position.maxScrollExtent - 600) _loadMore();
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final r = await ProviderApi.feed();
      _items
        ..clear()
        ..addAll(r);
      _end = r.length < 10;
    } catch (_) {
      _failed = true;
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _loadMore() async {
    if (_more || _end || _loading || _items.isEmpty) return;
    setState(() => _more = true);
    try {
      final r = await ProviderApi.feed(before: _items.last['created_at']?.toString());
      _items.addAll(r);
      _end = r.length < 10;
    } catch (_) {}
    if (mounted) setState(() => _more = false);
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      color: PC.red,
      onRefresh: _load,
      child: ListView(
        controller: _scroll,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(bottom: 120),
        children: [
          if (widget.header != null) widget.header!,
          if (_loading)
            const Padding(padding: EdgeInsets.all(60), child: Center(child: CircularProgressIndicator(color: PC.red, strokeWidth: 2)))
          else if (_failed)
            Padding(
              padding: const EdgeInsets.all(40),
              child: Center(child: TextButton(onPressed: _load, child: Text(_t('Try again', 'جرّب تاني')))),
            )
          else if (_items.isEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(30, 60, 30, 0),
              child: Column(children: [
                const Text('🏟️', style: TextStyle(fontSize: 46)),
                const SizedBox(height: 10),
                Text(_t('Academies, coaches and sports services will post here', 'الأكاديميات والمدربين ومقدّمي الخدمة هينزّلوا هنا'),
                    textAlign: TextAlign.center, style: const TextStyle(color: PC.muted, fontSize: 13, height: 1.6)),
              ]),
            )
          else ...[
            for (final p in _items)
              ProviderPostCard(
                key: ValueKey(p['id']),
                post: p,
                onDeleted: () => setState(() => _items.remove(p)),
              ),
            if (_more) const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator(color: PC.red, strokeWidth: 2))),
          ],
        ],
      ),
    );
  }
}

/// كارت بوست مقدّم خدمة (في الفيد)
class ProviderPostCard extends StatelessWidget {
  const ProviderPostCard({super.key, required this.post, this.onDeleted, this.showHeader = true, this.canDelete = false});
  final Map<String, dynamic> post;
  final VoidCallback? onDeleted;
  final bool showHeader;
  final bool canDelete;

  Map<String, dynamic> get _prov => Map<String, dynamic>.from((post['provider'] as Map?) ?? {});
  List<Map<String, dynamic>> get _media =>
      ((post['media'] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();

  void _openPage(BuildContext context) {
    final id = (_prov['id'] ?? post['provider_id'])?.toString();
    if (id == null) return;
    Navigator.of(context, rootNavigator: true).push(MaterialPageRoute(builder: (_) => ProviderPage(id: id)));
  }

  Future<void> _whatsapp() async {
    final n = (_prov['whatsapp'] ?? '').toString().replaceAll(RegExp(r'[^0-9]'), '');
    if (n.isEmpty) return;
    ProviderApi.contact(_prov['id'].toString(), 'whatsapp');
    final intlN = n.startsWith('0') ? '2$n' : n;
    await launchUrl(Uri.parse('https://wa.me/$intlN?text=${Uri.encodeComponent(_t('Hi, I found you on BDGR', 'أهلاً، لقيتكم على BDGR'))}'),
        mode: LaunchMode.externalApplication);
  }

  Future<void> _delete(BuildContext context) async {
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
      onDeleted?.call();
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(ProviderApi.err(e))));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final type = Map<String, dynamic>.from((_prov['type'] as Map?) ?? {});
    final caption = (post['caption'] ?? '').toString();
    final area = providerAreaLabel(_prov['governorate']?.toString(), _prov['city']?.toString());
    final media = _media;
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: PC.line, width: .6))),
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (showHeader)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 6, 8, 8),
            child: Row(children: [
              GestureDetector(
                onTap: () => _openPage(context),
                child: ProviderLogo(logoKey: _prov['logo_key']?.toString(), icon: type['icon']?.toString() ?? '🏟️', size: 40),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: GestureDetector(
                  onTap: () => _openPage(context),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Flexible(
                          child: Text('${_prov['name'] ?? ''}',
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 14))),
                      if (_prov['verified'] == true) ...[
                        const SizedBox(width: 4),
                        const Icon(Icons.verified, color: PC.gold, size: 14),
                      ],
                    ]),
                    Text(
                        [AppLang.isArabic ? type['name_ar'] : type['name_en'], area, _ago(post['created_at']?.toString())]
                            .where((e) => e != null && '$e'.isNotEmpty)
                            .join(' · '),
                        style: const TextStyle(color: PC.muted, fontSize: 11.5)),
                  ]),
                ),
              ),
              if (canDelete)
                IconButton(onPressed: () => _delete(context), icon: const Icon(Icons.delete_outline, color: PC.muted, size: 20)),
            ]),
          ),
        if (caption.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
            child: Text(caption, style: const TextStyle(color: Color(0xFFE4E4E8), fontSize: 14, height: 1.55)),
          ),
        if (media.isNotEmpty) _MediaStrip(media: media),
        if (showHeader)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
            child: Row(children: [
              _btn('💬 ${_t('WhatsApp', 'واتساب')}', const Color(0xFF1F8F4E), _whatsapp),
              const SizedBox(width: 8),
              _btn(_t('See page ›', 'شوف الصفحة ›'), PC.card2, () => _openPage(context)),
            ]),
          ),
      ]),
    );
  }

  Widget _btn(String s, Color bg, VoidCallback onTap) => Expanded(
        child: SizedBox(
          height: 38,
          child: TextButton(
            onPressed: onTap,
            style: TextButton.styleFrom(backgroundColor: bg, foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
            child: Text(s, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5)),
          ),
        ),
      );
}

class _MediaStrip extends StatefulWidget {
  const _MediaStrip({required this.media});
  final List<Map<String, dynamic>> media;
  @override
  State<_MediaStrip> createState() => _MediaStripState();
}

class _MediaStripState extends State<_MediaStrip> {
  int _i = 0;

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.of(context).size.width;
    return Column(children: [
      SizedBox(
        height: w * 1.0,
        child: PageView.builder(
          itemCount: widget.media.length,
          onPageChanged: (i) => setState(() => _i = i),
          itemBuilder: (_, i) {
            final m = widget.media[i];
            final video = m['type'] == 'video';
            final key = (video ? (m['poster_key'] ?? m['key']) : m['key']).toString();
            return GestureDetector(
              onTap: () => openProviderMediaViewer(context, widget.media, i),
              child: Stack(fit: StackFit.expand, children: [
                Container(
                  color: Colors.black,
                  child: Image(
                    image: ResizeImage(ProviderApi.image(key), width: 1080),
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => const ColoredBox(color: PC.card2),
                  ),
                ),
                if (video)
                  const Center(child: Icon(Icons.play_circle_fill, color: Colors.white, size: 56)),
              ]),
            );
          },
        ),
      ),
      if (widget.media.length > 1)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            for (var i = 0; i < widget.media.length; i++)
              Container(
                width: i == _i ? 14 : 5,
                height: 5,
                margin: const EdgeInsets.symmetric(horizontal: 2),
                decoration: BoxDecoration(color: i == _i ? PC.red : PC.line, borderRadius: BorderRadius.circular(3)),
              ),
          ]),
        ),
    ]);
  }
}

/// عرض الصور والفيديو ملو الشاشة
void openProviderMediaViewer(BuildContext context, List<Map<String, dynamic>> media, int start) {
  Navigator.of(context, rootNavigator: true).push(PageRouteBuilder(
    opaque: true,
    pageBuilder: (_, __, ___) => _Viewer(media: media, start: start),
    transitionsBuilder: (_, a, __, c) => FadeTransition(opacity: a, child: c),
  ));
}

class _Viewer extends StatefulWidget {
  const _Viewer({required this.media, required this.start});
  final List<Map<String, dynamic>> media;
  final int start;
  @override
  State<_Viewer> createState() => _ViewerState();
}

class _ViewerState extends State<_Viewer> {
  late int _i = widget.start;
  late final PageController _pc = PageController(initialPage: widget.start);

  @override
  void dispose() {
    _pc.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(children: [
        PageView.builder(
          controller: _pc,
          itemCount: widget.media.length,
          onPageChanged: (i) => setState(() => _i = i),
          itemBuilder: (_, i) {
            final m = widget.media[i];
            if (m['type'] == 'video') return _VideoView(key: ValueKey(m['key']), m: m, active: i == _i);
            return InteractiveViewer(
              child: Center(
                child: Image(image: ProviderApi.image(m['key'].toString()), fit: BoxFit.contain),
              ),
            );
          },
        ),
        Positioned(
          top: MediaQuery.of(context).padding.top + 6,
          left: 8,
          child: IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close, color: Colors.white)),
        ),
        if (widget.media.length > 1)
          Positioned(
            top: MediaQuery.of(context).padding.top + 18,
            right: 16,
            child: Text('${_i + 1} / ${widget.media.length}', style: const TextStyle(color: Colors.white70, fontSize: 12)),
          ),
      ]),
    );
  }
}

class _VideoView extends StatefulWidget {
  const _VideoView({super.key, required this.m, required this.active});
  final Map<String, dynamic> m;
  final bool active;
  @override
  State<_VideoView> createState() => _VideoViewState();
}

class _VideoViewState extends State<_VideoView> {
  VideoPlayerController? _c;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    final c = await MediaCache.video(ProviderApi.url(widget.m['key'].toString()), headers: ProviderApi.headers);
    if (!mounted) {
      c.dispose();
      return;
    }
    await c.initialize();
    c.setLooping(true);
    if (widget.active) c.play();
    if (mounted) setState(() => _c = c);
  }

  @override
  void didUpdateWidget(covariant _VideoView old) {
    super.didUpdateWidget(old);
    if (_c == null) return;
    widget.active ? _c!.play() : _c!.pause();
  }

  @override
  void dispose() {
    _c?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = _c;
    if (c == null || !c.value.isInitialized) {
      final poster = widget.m['poster_key']?.toString();
      return Stack(fit: StackFit.expand, children: [
        if (poster != null) Image(image: ProviderApi.image(poster), fit: BoxFit.contain),
        const Center(child: CircularProgressIndicator(color: Colors.white54, strokeWidth: 2)),
      ]);
    }
    return GestureDetector(
      onTap: () => setState(() => c.value.isPlaying ? c.pause() : c.play()),
      child: Stack(fit: StackFit.expand, children: [
        Center(child: AspectRatio(aspectRatio: c.value.aspectRatio, child: VideoPlayer(c))),
        if (!c.value.isPlaying) const Center(child: Icon(Icons.play_arrow_rounded, color: Colors.white70, size: 72)),
        Positioned(left: 0, right: 0, bottom: 0, child: VideoProgressIndicator(c, allowScrubbing: true, colors: const VideoProgressColors(playedColor: PC.red))),
      ]),
    );
  }
}
