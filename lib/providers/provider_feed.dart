import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../app_lang.dart';
import '../media_cache.dart';
import 'provider_api.dart';
import 'provider_post_card.dart';

String _t(String en, String ar) => AppLang.t(en, ar);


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
