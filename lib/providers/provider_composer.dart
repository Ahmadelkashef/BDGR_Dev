import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:uuid/uuid.dart';
import 'package:video_compressor_plus/video_compressor_plus.dart';

import '../app_lang.dart';
import 'provider_api.dart';

String _t(String en, String ar) => AppLang.t(en, ar);

class _Pick {
  _Pick(this.x, this.video, {this.secs, this.thumb});
  final XFile x;
  final bool video;
  final double? secs;
  final Uint8List? thumb;
}

/// بوست جديد لصفحة مقدّم الخدمة: صور وفيديوهات (بيتنشر على طول، المساحة بس هي الحد).
/// بيرجع true لو اتنشر.
Future<bool?> openProviderComposer(BuildContext context, {required String providerId, Map<String, dynamic>? quota}) {
  return Navigator.of(context, rootNavigator: true).push<bool>(
      MaterialPageRoute(builder: (_) => _Composer(providerId: providerId, quota: quota)));
}

class _Composer extends StatefulWidget {
  const _Composer({required this.providerId, this.quota});
  final String providerId;
  final Map<String, dynamic>? quota;
  @override
  State<_Composer> createState() => _ComposerState();
}

class _ComposerState extends State<_Composer> {
  final _picker = ImagePicker();
  final _caption = TextEditingController();
  final List<_Pick> _files = [];
  bool _busy = false;
  String _step = '';
  double? _progress;

  num get _used => (widget.quota?['used'] as num?) ?? 0;
  num get _limit => (widget.quota?['limit'] as num?) ?? 104857600;

  @override
  void dispose() {
    _caption.dispose();
    super.dispose();
  }

  void _snack(String m) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(m), behavior: SnackBarBehavior.floating, backgroundColor: PC.card2));

  Future<void> _pick() async {
    final room = ProviderApi.postMaxFiles - _files.length;
    if (room <= 0 || _busy) return;
    try {
      final picked = room == 1
          ? [await _picker.pickMedia(maxWidth: 1440, maxHeight: 1440, imageQuality: 80)]
          : await _picker.pickMultipleMedia(maxWidth: 1440, maxHeight: 1440, imageQuality: 80, limit: room);
      var tooLong = 0;
      for (final x in picked.whereType<XFile>().take(room)) {
        final p = x.path.toLowerCase();
        final video = p.endsWith('.mp4') || p.endsWith('.mov') || p.endsWith('.m4v') || (x.mimeType ?? '').startsWith('video/');
        if (!video) {
          _files.add(_Pick(x, false));
          continue;
        }
        final info = await VideoCompress.getMediaInfo(x.path);
        final secs = (info.duration ?? 0) / 1000;
        if (secs > ProviderApi.videoMaxS + 0.5) {
          tooLong++;
          continue;
        }
        Uint8List? thumb;
        try {
          thumb = await VideoCompress.getByteThumbnail(x.path, quality: 40, position: 1000);
        } catch (_) {}
        _files.add(_Pick(x, true, secs: secs, thumb: thumb));
      }
      if (mounted) setState(() {});
      if (tooLong > 0) {
        _snack(_t('Videos must be ${ProviderApi.videoMaxS} s or less — $tooLong skipped',
            'الفيديو لازم ${ProviderApi.videoMaxS} ثانية أو أقل — اتشال $tooLong'));
      }
    } catch (_) {
      _snack(_t("Couldn't open your gallery", 'مقدرناش نفتح المعرض'));
    }
  }

  Future<void> _publish() async {
    if (_files.isEmpty || _busy) return;
    setState(() {
      _busy = true;
      _progress = null;
    });
    final postId = const Uuid().v4();
    final prefix = 'p/${widget.providerId}/posts/$postId';
    final uploaded = <String>[];
    try {
      // 1) جهّز (اضغط الفيديو)
      final ready = <(File, File?, bool, double?, int?, int?)>[];
      for (final f in _files) {
        if (!f.video) {
          ready.add((File(f.x.path), null, false, null, null, null));
          continue;
        }
        setState(() {
          _step = _t('Compressing the video…', 'بنضغط الفيديو…');
          _progress = 0;
        });
        final sub = VideoCompress.compressProgress$.subscribe((v) {
          if (mounted) setState(() => _progress = (v / 100).clamp(0.0, 1.0).toDouble());
        });
        MediaInfo? out;
        try {
          out = await VideoCompress.compressVideo(f.x.path, quality: VideoQuality.MediumQuality, deleteOrigin: false, includeAudio: true);
        } finally {
          sub.unsubscribe();
        }
        var file = File(f.x.path);
        if (out?.file != null && (out!.filesize ?? 1 << 40) < await file.length()) file = out.file!;
        final poster = await VideoCompress.getFileThumbnail(file.path, quality: 70, position: 1000);
        ready.add((file, poster, true, ((out?.duration ?? (f.secs ?? 0) * 1000) / 1000), out?.width, out?.height));
      }
      // 2) المساحة
      var bytes = 0;
      for (final r in ready) {
        bytes += await r.$1.length() + (r.$2 == null ? 0 : await r.$2!.length());
      }
      if (_used + bytes > _limit) throw Exception('quota_full');
      // 3) ارفع
      setState(() {
        _step = _t('Uploading…', 'بنرفع…');
        _progress = 0;
      });
      final media = <Map<String, dynamic>>[];
      for (var i = 0; i < ready.length; i++) {
        final r = ready[i];
        final key = '$prefix/$i.${r.$3 ? 'mp4' : 'jpg'}';
        await ProviderApi.uploadFile(key, r.$1, r.$3 ? 'video/mp4' : 'image/jpeg');
        uploaded.add(key);
        String? posterKey;
        if (r.$2 != null) {
          posterKey = '$prefix/${i}_poster.jpg';
          await ProviderApi.uploadFile(posterKey, r.$2!, 'image/jpeg');
          uploaded.add(posterKey);
        }
        media.add({
          'type': r.$3 ? 'video' : 'image',
          'key': key,
          if (posterKey != null) 'poster_key': posterKey,
          if (r.$4 != null) 'duration_s': r.$4,
          if (r.$5 != null) 'w': r.$5,
          if (r.$6 != null) 'h': r.$6,
        });
        if (mounted) setState(() => _progress = (i + 1) / ready.length);
      }
      await ProviderApi.postCreate({
        'id': postId,
        'provider_id': widget.providerId,
        'caption': _caption.text.trim(),
        'media': media,
      });
      if (!kIsWeb) VideoCompress.deleteAllCache();
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      await ProviderApi.removeFiles(uploaded);
      if (mounted) {
        setState(() => _busy = false);
        _snack(ProviderApi.err(e));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final pct = (_used / _limit).clamp(0.0, 1.0).toDouble();
    return Directionality(
      textDirection: AppLang.isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        backgroundColor: PC.bg,
        appBar: AppBar(
          backgroundColor: PC.bg,
          surfaceTintColor: PC.bg,
          foregroundColor: Colors.white,
          title: Text(_t('New post', 'بوست جديد'), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
          actions: [
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 10),
              child: TextButton(
                onPressed: _files.isEmpty || _busy ? null : _publish,
                style: TextButton.styleFrom(backgroundColor: PC.red, foregroundColor: Colors.white, disabledBackgroundColor: PC.card2),
                child: Text(_t('Post', 'انشر'), style: const TextStyle(fontWeight: FontWeight.w800)),
              ),
            ),
          ],
        ),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          TextField(
            controller: _caption,
            maxLength: 500,
            maxLines: 4,
            minLines: 2,
            enabled: !_busy,
            style: const TextStyle(color: Colors.white, fontSize: 14),
            decoration: InputDecoration(
              hintText: _t('Write something… (training times, a new branch, results)', 'اكتب حاجة… (مواعيد تمرين، فرع جديد، نتايج)'),
              hintStyle: const TextStyle(color: PC.muted, fontSize: 13),
              counterStyle: const TextStyle(color: PC.muted, fontSize: 10),
              filled: true,
              fillColor: PC.card,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 104,
            child: ListView(scrollDirection: Axis.horizontal, children: [
              for (var i = 0; i < _files.length; i++)
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 8),
                  child: Stack(children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: SizedBox(
                        width: 100,
                        height: 100,
                        child: _files[i].video
                            ? (_files[i].thumb != null
                                ? Image.memory(_files[i].thumb!, fit: BoxFit.cover)
                                : Container(color: PC.card2))
                            : Image.file(File(_files[i].x.path), fit: BoxFit.cover, cacheWidth: 240),
                      ),
                    ),
                    if (_files[i].video)
                      const Positioned.fill(child: Center(child: Icon(Icons.play_circle_fill, color: Colors.white70, size: 30))),
                    if (!_busy)
                      Positioned(
                        top: 3,
                        right: 3,
                        child: GestureDetector(
                          onTap: () => setState(() => _files.removeAt(i)),
                          child: const CircleAvatar(radius: 11, backgroundColor: Colors.black54, child: Icon(Icons.close, size: 13, color: Colors.white)),
                        ),
                      ),
                  ]),
                ),
              if (_files.length < ProviderApi.postMaxFiles && !_busy)
                GestureDetector(
                  onTap: _pick,
                  child: Container(
                    width: 100,
                    height: 100,
                    decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFF444444), width: 1.4)),
                    child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      const Icon(Icons.add_photo_alternate_outlined, color: PC.muted),
                      const SizedBox(height: 4),
                      Text(_t('Photos / videos', 'صور / فيديو'), style: const TextStyle(color: PC.muted, fontSize: 11)),
                    ]),
                  ),
                ),
            ]),
          ),
          const SizedBox(height: 14),
          Text('${_t('Space', 'المساحة')}: ${ProviderApi.mb(_used)} / ${ProviderApi.mb(_limit)}',
              style: const TextStyle(color: PC.muted, fontSize: 12)),
          const SizedBox(height: 5),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
                value: pct, minHeight: 5, backgroundColor: PC.card2, color: pct > .9 ? PC.red : PC.gold),
          ),
          if (_busy) ...[
            const SizedBox(height: 22),
            Text(_step, style: const TextStyle(color: Colors.white, fontSize: 13)),
            const SizedBox(height: 8),
            LinearProgressIndicator(value: _progress, color: PC.red, backgroundColor: PC.card2),
          ],
        ]),
      ),
    );
  }
}
