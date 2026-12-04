import 'package:flutter/material.dart';
import 'package:mobile_app/motion_kit.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../../app_lang.dart';
import '../../brand.dart';
import '../../fantasy.dart' show cardBg, brandRed, surface2, muted, line;
import '../../media_cache.dart';
import '../competition_sports.dart';
import 'athlete_form.dart';
import 'team_api.dart';

String _t(String en, String ar) => AppLang.t(en, ar);
const Color _gold = Color(0xFFFFD54F);

void _snack(BuildContext context, String text) {
  if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text), behavior: SnackBarBehavior.floating));
}

Widget _dir(Widget child) => Directionality(textDirection: AppLang.isArabic ? TextDirection.rtl : TextDirection.ltr, child: child);

PreferredSizeWidget _bar(String title) => AppBar(
      backgroundColor: Brand.background, foregroundColor: Colors.white, elevation: 0,
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w900)));

ButtonStyle _primary() => ElevatedButton.styleFrom(
    backgroundColor: brandRed, foregroundColor: Colors.white, elevation: 0,
    disabledBackgroundColor: surface2, disabledForegroundColor: muted,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)));

ButtonStyle _outline() => OutlinedButton.styleFrom(
    foregroundColor: Colors.white, side: const BorderSide(color: Colors.white24),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)));

String _posLabel(String? p) => switch (p) {
      'gk' => AppLang.tr('competitions.main.gk', 'GK', 'حارس'), 'def' => AppLang.tr('competitions.main.def', 'DEF', 'دفاع'), 'mid' => AppLang.tr('competitions.main.mid', 'MID', 'وسط'), 'att' => AppLang.tr('competitions.main.att', 'ATT', 'هجوم'), _ => '' };

String _timeLabel(String k) => switch (k) {
      'weekday_morning' => AppLang.tr('competitions.main.weekdays_morning', 'Weekdays · morning', 'أيام الأسبوع · الصبح'),
      'weekday_evening' => AppLang.tr('competitions.main.weekdays_evening', 'Weekdays · evening', 'أيام الأسبوع · بالليل'),
      'weekend_morning' => AppLang.tr('competitions.main.weekend_morning', 'Weekend · morning', 'الويك إند · الصبح'),
      'weekend_evening' => AppLang.tr('competitions.main.weekend_evening', 'Weekend · evening', 'الويك إند · بالليل'),
      _ => k };

Widget _avatar(String? url, String name, {double size = 40}) => ClipOval(
      child: SizedBox(width: size, height: size, child: (url ?? '').isEmpty
          ? Container(color: surface2, alignment: Alignment.center,
              child: Text(name.isEmpty ? '?' : name.characters.first.toUpperCase(),
                  style: TextStyle(color: Colors.white70, fontSize: size * 0.4, fontWeight: FontWeight.w800)))
          : Image(image: MediaCache.image(url!), fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => Container(color: surface2))),
    );

// ═══════════════════════════════════════════════════════════════════════════
// المداخل
// ═══════════════════════════════════════════════════════════════════════════

/// "هعمل فريق (كابتن)": بيانات اللاعب الأول، بعدين صفحة إنشاء الفريق
Future<void> openTeamCreate(BuildContext context) async {
  if (!await ensureAthleteComplete(context) || !context.mounted) return;
  final id = await Navigator.of(context).push<String>(MaterialPageRoute(builder: (_) => const TeamCreatePage()));
  if (id != null && context.mounted) {
    await Navigator.of(context).push(teamPageRoute(id, justCreated: true));
  }
}

/// "هنضم لفريق": صفحة الكود (البيانات بتتطلب وقت ما يبعت الطلب)
Future<void> openTeamJoin(BuildContext context, {String? code}) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => TeamJoinPage(code: code)));

Route<void> teamPageRoute(String id, {bool justCreated = false}) =>
    MaterialPageRoute(builder: (_) => TeamPage(teamId: id, justCreated: justCreated));

// ═══════════════════════════════════════════════════════════════════════════
// كارت "فريقي ⚽" في صفحة المسابقات
// ═══════════════════════════════════════════════════════════════════════════

/// صفحة "فرقي": كل الفرق + الدعوات + الطلبات + فريق جديد / انضم بكود
class MyTeamsPage extends StatelessWidget {
  const MyTeamsPage({super.key});
  @override
  Widget build(BuildContext context) => _dir(Scaffold(
        backgroundColor: Brand.background,
        appBar: _bar(AppLang.tr('competitions.my_teams_page.my_teams', 'My teams', 'فرقي')),
        body: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 24), children: const [TeamHubCard(compact: false)]),
      ));
}

/// compact = الكارت الصغير في صفحة المسابقات (سطر واحد + دوسة تفتح "فرقي")
class TeamHubCard extends StatefulWidget {
  const TeamHubCard({super.key, this.compact = true});
  final bool compact;
  @override
  State<TeamHubCard> createState() => _TeamHubCardState();
}

class _TeamHubCardState extends State<TeamHubCard> {
  Map<String, dynamic>? _d;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    TeamApi.changed.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    TeamApi.changed.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final d = await TeamApi.home();
      if (mounted) setState(() => _d = d);
    } catch (e) {
      debugPrint('team home error: $e');
    }
  }

  List<Map<String, dynamic>> _list(String k) =>
      ((_d?[k] as List?) ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();

  Future<void> _decideInvite(String id, bool accept) async {
    if (_busy) return;
    if (accept && !await ensureAthleteComplete(context)) return;
    setState(() => _busy = true);
    try {
      final r = await TeamApi.decide(id, accept);
      if (accept && mounted) {
        final team = r['team'] as Map?;
        if (team != null) Navigator.of(context).push(teamPageRoute('${team['id']}'));
      }
    } catch (e) {
      if (mounted) _snack(context, TeamApi.error(e));
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final d = _d;
    if (d == null) return const SizedBox.shrink();
    final teams = _list('teams'), invites = _list('invites'), requests = _list('requests');
    if (widget.compact && teams.isNotEmpty) return _compact(teams, invites);
    // بوكس لكل رياضة (الكورة دلوقتي، والرياضات التانية لما تتعمل)
    String sportOf(Map<String, dynamic> m) =>
        '${m['sport'] ?? (m['team'] is Map ? (m['team'] as Map)['sport'] : null) ?? 'football'}';
    final sports = <String>{'football', ...teams.map(sportOf), ...invites.map(sportOf), ...requests.map(sportOf)};
    return Column(children: [
      for (final sp in sports)
        Padding(padding: const EdgeInsets.only(bottom: 14), child: _sportBox(sp,
            teams.where((t) => sportOf(t) == sp).toList(),
            invites.where((t) => sportOf(t) == sp).toList(),
            requests.where((t) => sportOf(t) == sp).toList())),
    ]);
  }

  Widget _sportBox(String sport, List<Map<String, dynamic>> teams, List<Map<String, dynamic>> invites,
      List<Map<String, dynamic>> requests) {
    final football = sport == 'football';   // الفرق متاحة للكورة بس دلوقتي
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: cardBg, borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _gold.withOpacity(0.35)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SportBanner(sport: sport, subtitle: teams.isEmpty ? null
            : _t('${teams.length} team${teams.length > 1 ? 's' : ''}', teams.length == 1 ? 'فريق واحد' : '${teams.length} فرق')),
        Padding(padding: const EdgeInsets.fromLTRB(14, 12, 14, 14), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        // دعوات جاية لي
        for (final i in invites) _inviteRow(i),
        // فرقي
        for (final t in teams) _teamRow(t),
        // طلبات بعتها ومستنية
        for (final r in requests) _requestRow(r),
        // عنده فريق: يقدر يعمل/ينضم لفريق في شكل تاني (5 ضد 5 / 7 ضد 7 / 11 ضد 11 — فريق واحد لكل شكل)
        if (football && teams.isNotEmpty && _freeFormats().isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(AppLang.tr('competitions.team_hub_card.play_another_format_too', 'Play another format too: {a1}', 'تقدر تلعب في شكل تاني كمان: {a1}', {'a1': _freeFormats().join(' · ')}),
              style: const TextStyle(color: muted, fontSize: 12)),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: SizedBox(height: 42, child: OutlinedButton.icon(onPressed: () => openTeamCreate(context), style: _outline(),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: Text(AppLang.tr('competitions.team_hub_card.new_team', 'New team', 'فريق جديد'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13))))),
            const SizedBox(width: 8),
            Expanded(child: SizedBox(height: 42, child: OutlinedButton(onPressed: () => openTeamJoin(context), style: _outline(),
                child: Text(AppLang.tr('competitions.team_hub_card.join_with_code', 'Join with code', 'انضم بكود'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13))))),
          ]),
        ],
        if (football && teams.isEmpty) ...[
          if (invites.isEmpty && requests.isEmpty)
            Padding(padding: const EdgeInsets.only(bottom: 10), child: Text(
              AppLang.tr('competitions.team_hub_card.create_your_team_as', 'Create your team as captain, or join a friend\'s team with its code.', 'اعمل فريقك وإنت الكابتن، أو انضم لفريق صاحبك بالكود بتاعه.'),
              style: const TextStyle(color: muted, fontSize: 12.5, height: 1.4))),
          Row(children: [
            Expanded(child: SizedBox(height: 44, child: ElevatedButton(onPressed: () => openTeamCreate(context), style: _primary(),
                child: Text(AppLang.tr('competitions.team_hub_card.create_captain', 'Create (captain)', 'اعمل فريق (كابتن)'), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13))))),
            const SizedBox(width: 8),
            Expanded(child: SizedBox(height: 44, child: OutlinedButton(onPressed: () => openTeamJoin(context), style: _outline(),
                child: Text(AppLang.tr('competitions.team_hub_card.join_a_team', 'Join a team', 'انضم لفريق'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13))))),
          ]),
        ],
        ])),
      ]),
    );
  }

  /// الكارت الصغير: "⚽ فرقي · 3 فرق ›" + سطر الأشكال + تنبيه لو فيه دعوات/طلبات مستنية
  Widget _compact(List<Map<String, dynamic>> teams, List<Map<String, dynamic>> invites) {
    final pending = teams.fold<int>(0, (s, t) => s + ((t['pending'] as num?)?.toInt() ?? 0));
    final alerts = <String>[
      if (invites.isNotEmpty) AppLang.tr('competitions.team_hub_card.invite', '{length} invite{a2}', '{length} دعوة', {'length': invites.length, 'a2': invites.length > 1 ? 's' : ''}),
      if (pending > 0) AppLang.tr('competitions.team_hub_card.request', '{pending} request{a2}', '{pending} طلب', {'pending': pending, 'a2': pending > 1 ? 's' : ''}),
    ];
    final line = teams.map((t) => '${AppLang.isArabic ? t['format_ar'] : t['format_en']}: ${t['count']}/${t['min']}${t['ready'] == true ? ' ✓' : ''}').join(' · ');
    return GestureDetector(
      onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const MyTeamsPage())),
      child: Container(
        padding: const EdgeInsets.fromLTRB(10, 10, 10, 10),
        decoration: BoxDecoration(color: cardBg, borderRadius: BorderRadius.circular(16), border: Border.all(color: _gold.withOpacity(0.35))),
        child: Row(children: [
          SportThumb(sport: '${teams.first['sport'] ?? 'football'}', size: 52),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(sportLabel('${teams.first['sport'] ?? 'football'}').toUpperCase(),
                style: const TextStyle(color: _gold, fontSize: 10.5, fontWeight: FontWeight.w900, letterSpacing: 1.2)),
            const SizedBox(height: 2),
            Row(children: [
              Text(AppLang.tr('competitions.team_hub_card.my_teams', 'My teams', 'فرقي'), style: const TextStyle(color: Colors.white, fontSize: 15.5, fontWeight: FontWeight.w900)),
              if (alerts.isNotEmpty) ...[
                const SizedBox(width: 8),
                Container(width: 7, height: 7, decoration: const BoxDecoration(color: brandRed, shape: BoxShape.circle)),
                const SizedBox(width: 4),
                Flexible(child: Text(alerts.join(' · '), maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: brandRed, fontSize: 12, fontWeight: FontWeight.w800))),
              ],
            ]),
            const SizedBox(height: 4),
            Text(line, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: muted, fontSize: 12)),
          ])),
          const SizedBox(width: 8),
          Text(_t('${teams.length} team${teams.length > 1 ? 's' : ''}', teams.length == 1 ? 'فريق واحد' : '${teams.length} فرق'),
              style: const TextStyle(color: Colors.white70, fontSize: 12.5, fontWeight: FontWeight.w800)),
          const Icon(Icons.chevron_right_rounded, color: muted),
        ]),
      ),
    );
  }

  /// الأشكال اللي لسه مالوش فيها فريق
  List<String> _freeFormats() {
    final used = _list('teams').map((t) => '${t['format']}').toSet();
    return _list('formats').where((f) => !used.contains('${f['key']}'))
        .map((f) => AppLang.isArabic ? '${f['ar']}' : '${f['en']}').toList();
  }

  Widget _teamRow(Map<String, dynamic> t) {
    final ready = t['ready'] == true;
    final pending = (t['pending'] as num?)?.toInt() ?? 0;
    return GestureDetector(
      onTap: () => Navigator.of(context).push(teamPageRoute('${t['id']}')),
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: surface2, borderRadius: BorderRadius.circular(14)),
        child: Row(children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Flexible(child: Text('${t['name']}', maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w900))),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(color: _gold.withOpacity(0.14), borderRadius: BorderRadius.circular(8)),
                child: Text('${AppLang.isArabic ? t['format_ar'] : t['format_en']}',
                    style: const TextStyle(color: _gold, fontSize: 11, fontWeight: FontWeight.w900))),
            ]),
            const SizedBox(height: 3),
            Text(AppLang.tr('competitions.team_hub_card.players', '{a1} / {a2} players', '{a1} من {a2} لاعيبة', {'a1': t['count'], 'a2': t['min']})
                + (t['is_captain'] == true ? AppLang.tr('competitions.team_hub_card.captain', ' · Captain', ' · كابتن') : ''),
                style: const TextStyle(color: muted, fontSize: 12)),
          ])),
          if (pending > 0) Container(
            margin: const EdgeInsetsDirectional.only(end: 8),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(color: brandRed, borderRadius: BorderRadius.circular(10)),
            child: Text(AppLang.tr('competitions.team_hub_card.new', '{pending} new', '{pending} جديد', {'pending': pending}), style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800))),
          Text(ready ? AppLang.tr('competitions.team_hub_card.ready', 'Ready ✓', 'جاهز ✓') : AppLang.tr('competitions.team_hub_card.not_ready', 'Not ready', 'لسه'),
              style: TextStyle(color: ready ? Brand.green : muted, fontSize: 12, fontWeight: FontWeight.w800)),
          const Icon(Icons.chevron_right_rounded, color: muted),
        ]),
      ),
    );
  }

  Widget _inviteRow(Map<String, dynamic> i) {
    final t = Map<String, dynamic>.from(i['team'] as Map);
    final cap = Map<String, dynamic>.from((t['captain'] as Map?) ?? {});
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: _gold.withOpacity(0.08), borderRadius: BorderRadius.circular(14), border: Border.all(color: _gold.withOpacity(0.4))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(AppLang.tr('competitions.team_hub_card.invited_you_to', '📩 {a1} invited you to "{a2}"', '📩 {a1} عزمك على فريق "{a2}"', {'a1': cap['name'], 'a2': t['name']}),
            style: const TextStyle(color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.w800)),
        const SizedBox(height: 4),
        Text('${AppLang.isArabic ? t['format_ar'] : t['format_en']} · ${t['count']} / ${t['max']}', style: const TextStyle(color: muted, fontSize: 12)),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(child: SizedBox(height: 40, child: ElevatedButton(onPressed: _busy ? null : () => _decideInvite('${i['request_id']}', true), style: _primary(),
              child: Text(AppLang.tr('competitions.team_hub_card.accept', 'Accept', 'قبول'), style: const TextStyle(fontWeight: FontWeight.w900))))),
          const SizedBox(width: 8),
          Expanded(child: SizedBox(height: 40, child: OutlinedButton(onPressed: _busy ? null : () => _decideInvite('${i['request_id']}', false), style: _outline(),
              child: Text(AppLang.tr('competitions.team_hub_card.decline', 'Decline', 'رفض'))))),
        ]),
      ]),
    );
  }

  Widget _requestRow(Map<String, dynamic> r) {
    final t = Map<String, dynamic>.from(r['team'] as Map);
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
      decoration: BoxDecoration(color: surface2, borderRadius: BorderRadius.circular(14)),
      child: Row(children: [
        const Icon(Icons.hourglass_top_rounded, color: muted, size: 18),
        const SizedBox(width: 8),
        Expanded(child: Text(AppLang.tr('competitions.team_hub_card.waiting_for_the_captain', 'Waiting for the captain of "{a1}"', 'مستني موافقة كابتن "{a1}"', {'a1': t['name']}),
            style: const TextStyle(color: Colors.white70, fontSize: 12.5, fontWeight: FontWeight.w700))),
        TextButton(
          onPressed: _busy ? null : () async {
            try { await TeamApi.cancel('${r['request_id']}'); } catch (e) { if (mounted) _snack(context, TeamApi.error(e)); }
          },
          child: Text(AppLang.tr('competitions.team_hub_card.cancel', 'Cancel', 'إلغاء'), style: const TextStyle(color: muted)),
        ),
      ]),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// إنشاء فريق (الكابتن)
// ═══════════════════════════════════════════════════════════════════════════

class TeamCreatePage extends StatefulWidget {
  const TeamCreatePage({super.key});
  @override
  State<TeamCreatePage> createState() => _TeamCreatePageState();
}

class _TeamCreatePageState extends State<TeamCreatePage> {
  List<Map<String, dynamic>> _formats = [];
  Set<String> _used = {};   // أشكال عنده فيها فريق بالفعل (فريق واحد لكل شكل)
  String? _format;
  final _name = TextEditingController();
  final Set<String> _times = {};
  bool _loading = true, _saving = false;

  @override
  void initState() {
    super.initState();
    TeamApi.home().then((d) {
      if (!mounted) return;
      setState(() {
        _formats = ((d['formats'] as List?) ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
        _used = ((d['teams'] as List?) ?? []).map((e) => '${(e as Map)['format']}').toSet();
        final free = _formats.where((f) => !_used.contains(f['key'])).toList();
        _format = free.isEmpty ? null : free.first['key'] as String;
        _loading = false;
      });
    }).catchError((Object e) {
      if (mounted) { setState(() => _loading = false); _snack(context, TeamApi.error(e)); }
    });
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  bool get _valid => _format != null && _name.text.trim().length >= 2;

  Future<void> _create() async {
    if (!_valid || _saving) return;
    setState(() => _saving = true);
    try {
      final t = await TeamApi.create({'sport': 'football', 'format': _format, 'name': _name.text.trim(), 'play_times': _times.toList()});
      if (mounted) Navigator.of(context).pop('${t['id']}');
    } catch (e) {
      if (mounted) _snack(context, TeamApi.error(e));
    }
    if (mounted) setState(() => _saving = false);
  }

  @override
  Widget build(BuildContext context) => _dir(Scaffold(
        backgroundColor: Brand.background,
        appBar: _bar(AppLang.tr('competitions.team_create_page.create_your_team', 'Create your team', 'اعمل فريقك')),
        body: _loading
            ? const Center(child: CircularProgressIndicator(color: brandRed, strokeWidth: 2))
            : ListView(padding: const EdgeInsets.fromLTRB(16, 6, 16, 24), children: [
                Text(AppLang.tr('competitions.team_create_page.you_are_the_captain', 'You are the captain ⚽', 'إنت الكابتن ⚽'), style: const TextStyle(color: _gold, fontSize: 13, fontWeight: FontWeight.w900)),
                const SizedBox(height: 14),
                Text(AppLang.tr('competitions.team_create_page.format', 'Format', 'شكل الفريق'), style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w900)),
                const SizedBox(height: 8),
                for (final f in _formats) GestureDetector(
                  onTap: _used.contains(f['key']) ? null : () => setState(() => _format = f['key'] as String),
                  child: Opacity(opacity: _used.contains(f['key']) ? 0.45 : 1, child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: _format == f['key'] ? brandRed.withOpacity(0.12) : cardBg,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: _format == f['key'] ? brandRed : line),
                    ),
                    child: Row(children: [
                      Expanded(child: Text(AppLang.isArabic ? '${f['ar']}' : '${f['en']}',
                          style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w900))),
                      Text(_used.contains(f['key']) ? AppLang.tr('competitions.team_create_page.you_have_a_team', 'You have a team', 'عندك فريق') : AppLang.tr('competitions.team_create_page.players', '{a1}–{a2} players', 'من {a1} لـ {a2} لاعيبة', {'a1': f['min'], 'a2': f['max']}),
                          style: const TextStyle(color: muted, fontSize: 12.5)),
                      const SizedBox(width: 8),
                      Icon(_used.contains(f['key']) ? Icons.check_circle_rounded : (_format == f['key'] ? Icons.radio_button_checked : Icons.radio_button_off),
                          color: _format == f['key'] ? brandRed : muted, size: 20),
                    ]),
                  )),
                ),
                Padding(padding: const EdgeInsets.only(bottom: 6), child: Text(
                    AppLang.tr('competitions.team_create_page.one_team_per_format', 'One team per format — you can have a 5, a 7 and an 11-a-side team.', 'فريق واحد لكل شكل — تقدر يبقى عندك فريق 5 وفريق 7 وفريق 11.'),
                    style: const TextStyle(color: muted, fontSize: 11.5))),
                const SizedBox(height: 10),
                Text(AppLang.tr('competitions.team_create_page.team_name', 'Team name', 'اسم الفريق'), style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w900)),
                const SizedBox(height: 8),
                TextField(
                  controller: _name, maxLength: 30, onChanged: (_) => setState(() {}),
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
                  decoration: InputDecoration(
                    hintText: AppLang.tr('competitions.team_create_page.e_g_maadi_lions', 'e.g. Maadi Lions', 'مثلاً: أسود المعادي'), hintStyle: const TextStyle(color: muted),
                    filled: true, fillColor: surface2,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none)),
                ),
                const SizedBox(height: 6),
                Text(AppLang.tr('competitions.team_create_page.best_time_to_play', 'Best time to play (optional)', 'أنسب وقت للعب (اختياري)'), style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w900)),
                const SizedBox(height: 8),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final k in const ['weekday_evening', 'weekend_morning', 'weekend_evening', 'weekday_morning'])
                    GestureDetector(
                      onTap: () => setState(() => _times.contains(k) ? _times.remove(k) : _times.add(k)),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: _times.contains(k) ? brandRed.withOpacity(0.16) : surface2,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: _times.contains(k) ? brandRed : Colors.transparent)),
                        child: Text(_timeLabel(k), style: TextStyle(color: _times.contains(k) ? Colors.white : Colors.white70, fontSize: 12.5, fontWeight: FontWeight.w800)),
                      ),
                    ),
                ]),
                const SizedBox(height: 24),
                SizedBox(height: 50, child: ElevatedButton(
                  onPressed: _valid && !_saving ? _create : null, style: _primary(),
                  child: _saving
                      ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : Text(AppLang.tr('competitions.team_create_page.create_team', 'Create team', 'اعمل الفريق'), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900)),
                )),
              ]),
      ));
}

// ═══════════════════════════════════════════════════════════════════════════
// الانضمام بكود
// ═══════════════════════════════════════════════════════════════════════════

class TeamJoinPage extends StatefulWidget {
  const TeamJoinPage({super.key, this.code});
  final String? code;
  @override
  State<TeamJoinPage> createState() => _TeamJoinPageState();
}

class _TeamJoinPageState extends State<TeamJoinPage> {
  late final _code = TextEditingController(text: widget.code ?? '');
  Map<String, dynamic>? _team;
  bool _busy = false;
  String? _done;

  @override
  void initState() {
    super.initState();
    if ((widget.code ?? '').isNotEmpty) WidgetsBinding.instance.addPostFrameCallback((_) => _find());
  }

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _find() async {
    if (_code.text.trim().length < 4 || _busy) return;
    FocusScope.of(context).unfocus();
    setState(() { _busy = true; _team = null; _done = null; });
    try {
      final t = await TeamApi.preview(_code.text);
      if (mounted) setState(() => _team = t);
    } catch (e) {
      if (mounted) _snack(context, TeamApi.error(e));
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _join() async {
    if (_busy) return;
    if (!await ensureAthleteComplete(context) || !mounted) return;
    setState(() => _busy = true);
    try {
      final r = await TeamApi.join(_code.text);
      if (!mounted) return;
      if (r['status'] == 'accepted') {
        final team = r['team'] as Map?;
        Navigator.of(context).pushReplacement(teamPageRoute('${team?['id'] ?? _team?['id']}'));
        return;
      }
      setState(() => _done = AppLang.tr('competitions.team_join_page.request_sent_the_captain', 'Request sent ✓ The captain will confirm it.', 'طلبك اتبعت ✓ الكابتن هيأكده.'));
    } catch (e) {
      if (mounted) _snack(context, TeamApi.error(e));
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final t = _team;
    final st = t?['my_status'];
    final cap = Map<String, dynamic>.from((t?['captain'] as Map?) ?? {});
    final full = t != null && (t['count'] as num) >= (t['max'] as num);
    return _dir(Scaffold(
      backgroundColor: Brand.background,
      appBar: _bar(AppLang.tr('competitions.team_join_page.join_a_team', 'Join a team', 'انضم لفريق')),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 6, 16, 24), children: [
        Text(AppLang.tr('competitions.team_join_page.enter_the_team_code', 'Enter the team code your captain sent you.', 'اكتب كود الفريق اللي الكابتن بعتهولك.'),
            style: const TextStyle(color: muted, fontSize: 13)),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(child: TextField(
            controller: _code, textCapitalization: TextCapitalization.characters, maxLength: 12,
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp('[A-Za-z0-9]'))],
            onSubmitted: (_) => _find(),
            style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w900, letterSpacing: 3),
            decoration: InputDecoration(
              counterText: '', hintText: 'ABC234', hintStyle: const TextStyle(color: Colors.white24, letterSpacing: 3),
              filled: true, fillColor: surface2,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none)),
          )),
          const SizedBox(width: 8),
          SizedBox(height: 52, child: ElevatedButton(onPressed: _busy ? null : _find, style: _primary(),
              child: Text(AppLang.tr('competitions.team_join_page.find', 'Find', 'دوّر'), style: const TextStyle(fontWeight: FontWeight.w900)))),
        ]),
        const SizedBox(height: 18),
        if (t != null) Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: cardBg, borderRadius: BorderRadius.circular(16), border: Border.all(color: _gold.withOpacity(0.35))),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${t['name']}', style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w900)),
            const SizedBox(height: 4),
            Text('${AppLang.isArabic ? t['format_ar'] : t['format_en']} · ${t['count']} / ${t['max']} ${AppLang.tr('competitions.team_join_page.players', 'players', 'لاعيبة')}',
                style: const TextStyle(color: muted, fontSize: 12.5)),
            const SizedBox(height: 12),
            Row(children: [
              _avatar(cap['avatar'] as String?, '${cap['name'] ?? ''}', size: 34),
              const SizedBox(width: 10),
              Expanded(child: Text(AppLang.tr('competitions.team_join_page.captain', 'Captain: {a1}', 'الكابتن: {a1}', {'a1': cap['name']}),
                  style: const TextStyle(color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.w800))),
            ]),
            const SizedBox(height: 16),
            if (_done != null)
              Text(_done!, style: const TextStyle(color: Brand.green, fontSize: 13.5, fontWeight: FontWeight.w800))
            else if (st == 'member')
              SizedBox(width: double.infinity, height: 46, child: OutlinedButton(style: _outline(),
                  onPressed: () => Navigator.of(context).pushReplacement(teamPageRoute('${t['id']}')),
                  child: Text(AppLang.tr('competitions.team_join_page.you_are_in_this', 'You are in this team — open it', 'إنت في الفريق ده — افتحه'))))
            else if (st == 'requested')
              Text(AppLang.tr('competitions.team_join_page.your_request_is_waiting', 'Your request is waiting for the captain.', 'طلبك مستني موافقة الكابتن.'), style: const TextStyle(color: muted))
            else if (full)
              Text(AppLang.tr('competitions.team_join_page.this_team_is_full', 'This team is full.', 'الفريق ده كامل.'), style: const TextStyle(color: muted))
            else
              SizedBox(width: double.infinity, height: 48, child: ElevatedButton(onPressed: _busy ? null : _join, style: _primary(),
                  child: Text(st == 'invited' ? AppLang.tr('competitions.team_join_page.accept_invite', 'Accept invite', 'اقبل الدعوة') : AppLang.tr('competitions.team_join_page.send_join_request', 'Send join request', 'ابعت طلب انضمام'),
                      style: const TextStyle(fontWeight: FontWeight.w900)))),
          ]),
        ),
      ]),
    ));
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// صفحة الفريق
// ═══════════════════════════════════════════════════════════════════════════

class TeamPage extends StatefulWidget {
  const TeamPage({super.key, required this.teamId, this.justCreated = false});
  final String teamId;
  final bool justCreated;
  @override
  State<TeamPage> createState() => _TeamPageState();
}

class _TeamPageState extends State<TeamPage> {
  Map<String, dynamic>? _t0;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final t = await TeamApi.get(widget.teamId);
      if (mounted) setState(() { _t0 = t; _error = null; });
    } catch (e) {
      if (mounted) setState(() => _error = TeamApi.error(e));
    }
  }

  List<Map<String, dynamic>> _list(String k) =>
      ((_t0?[k] as List?) ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();

  Future<void> _run(Future<void> Function() f) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await f();
      await _load();
    } catch (e) {
      if (mounted) _snack(context, TeamApi.error(e));
    }
    if (mounted) setState(() => _busy = false);
  }

  void _share() {
    final t = _t0!;
    Share.share(TeamApi.shareText('${t['name']}', '${t['code']}'));
  }

  Future<void> _inviteByUsername() async {
    final ctrl = TextEditingController();
    final u = await showDialog<String>(context: context, builder: (ctx) => _dir(AlertDialog(
      backgroundColor: const Color(0xFF1A1A1A),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Text(AppLang.tr('competitions.team_page.invite_by_username', 'Invite by username', 'ادعي باليوزرنيم'), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900)),
      content: TextField(
        controller: ctrl, autofocus: true,
        style: const TextStyle(color: Colors.white),
        decoration: InputDecoration(prefixText: '@', prefixStyle: const TextStyle(color: muted), hintText: 'username',
            hintStyle: const TextStyle(color: Colors.white24), filled: true, fillColor: surface2,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none)),
        onSubmitted: (v) => Navigator.pop(ctx, v),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: Text(AppLang.tr('competitions.team_page.cancel', 'Cancel', 'إلغاء'), style: const TextStyle(color: muted))),
        TextButton(onPressed: () => Navigator.pop(ctx, ctrl.text), child: Text(AppLang.tr('competitions.team_page.invite', 'Invite', 'ادعي'), style: const TextStyle(color: brandRed, fontWeight: FontWeight.w900))),
      ],
    )));
    if (u == null || u.trim().isEmpty) return;
    await _run(() async {
      final r = await TeamApi.invite(widget.teamId, u.replaceAll('@', ''));
      final user = Map<String, dynamic>.from((r['user'] as Map?) ?? {});
      if (mounted) {
        _snack(context, r['status'] == 'accepted'
            ? AppLang.tr('competitions.team_page.had_asked_to_join', '{a1} had asked to join — now in the team ✓', '{a2} كان باعت طلب — دخل الفريق ✓', {'a1': user['name'] ?? 'They', 'a2': user['name'] ?? ''})
            : AppLang.tr('competitions.team_page.invite_sent_to', 'Invite sent to {a1} (@{a2}) ✓', 'الدعوة اتبعتت لـ {a1} (@{a2}) ✓', {'a1': user['name'], 'a2': user['username']}));
      }
    });
  }

  Future<bool> _confirm(String title, String body, String yes) async =>
      await showDialog<bool>(context: context, builder: (ctx) => _dir(AlertDialog(
        backgroundColor: const Color(0xFF1A1A1A),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(title, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900)),
        content: Text(body, style: const TextStyle(color: Colors.white70, height: 1.5)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(AppLang.tr('competitions.team_page.cancel', 'Cancel', 'إلغاء'), style: const TextStyle(color: muted))),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text(yes, style: const TextStyle(color: brandRed, fontWeight: FontWeight.w900))),
        ],
      ))) == true;

  @override
  Widget build(BuildContext context) {
    final t = _t0;
    if (t == null) {
      return _dir(Scaffold(backgroundColor: Brand.background, appBar: _bar(AppLang.tr('competitions.team_page.my_team', 'My team', 'فريقي')),
          body: Center(child: _error != null
              ? Text(_error!, style: const TextStyle(color: muted))
              : const CircularProgressIndicator(color: brandRed, strokeWidth: 2))));
    }
    final cap = t['is_captain'] == true;
    final count = (t['count'] as num).toInt(), min = (t['min'] as num).toInt(), max = (t['max'] as num).toInt();
    final ready = t['ready'] == true;
    final members = _list('members'), requests = _list('requests'), invites = _list('invites');
    final times = ((t['play_times'] as List?) ?? []).map((e) => '$e').toList();
    final incomplete = members.where((m) => m['complete'] != true).length;
    return _dir(Scaffold(
      backgroundColor: Brand.background,
      appBar: _bar(AppLang.tr('competitions.team_page.my_team', 'My team', 'فريقي')),
      body: BadgerRefresh( onRefresh: _load,
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 28), children: [
          if (widget.justCreated) Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: Brand.green.withOpacity(0.1), borderRadius: BorderRadius.circular(14), border: Border.all(color: Brand.green.withOpacity(0.4))),
            child: Text(AppLang.tr('competitions.team_page.your_team_is_created', 'Your team is created 🎉 Now invite your friends with the code.', 'فريقك اتعمل 🎉 دلوقتي ادعي صحابك بالكود.'),
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800))),
          // الهيدر
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: const LinearGradient(colors: [Color(0xFF1C1A12), Color(0xFF121212)], begin: Alignment.topLeft, end: Alignment.bottomRight),
              borderRadius: BorderRadius.circular(18), border: Border.all(color: _gold.withOpacity(0.4))),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: Text('${t['name']}', style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w900))),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(color: (ready ? Brand.green : muted).withOpacity(0.14), borderRadius: BorderRadius.circular(12)),
                  child: Text(ready ? AppLang.tr('competitions.team_page.ready', 'Ready ✓', 'جاهز ✓') : AppLang.tr('competitions.team_page.not_ready', 'Not ready', 'لسه مش جاهز'),
                      style: TextStyle(color: ready ? Brand.green : Colors.white70, fontSize: 12, fontWeight: FontWeight.w900))),
              ]),
              const SizedBox(height: 4),
              Text('⚽ ${AppLang.isArabic ? t['format_ar'] : t['format_en']} · ${AppLang.tr('competitions.team_page.captain', 'Captain', 'الكابتن')}: ${(t['captain'] as Map?)?['name'] ?? ''}',
                  style: const TextStyle(color: muted, fontSize: 12.5)),
              const SizedBox(height: 14),
              ClipRRect(borderRadius: BorderRadius.circular(4), child: LinearProgressIndicator(
                value: (count / min).clamp(0, 1).toDouble(), minHeight: 6,
                backgroundColor: Colors.white12, valueColor: AlwaysStoppedAnimation(ready ? Brand.green : _gold))),
              const SizedBox(height: 6),
              Text(count < min
                  ? AppLang.tr('competitions.team_page.of_players_need_more', '{count} of {min} players · need {a3} more (max {max})', '{count} من {min} لاعيبة · ناقص {a3} (أقصى حاجة {max})', {'count': count, 'min': min, 'a3': min - count, 'max': max})
                  : AppLang.tr('competitions.team_page.players_max', '{count} players (max {max})', '{count} لاعيبة (أقصى حاجة {max})', {'count': count, 'max': max}),
                  style: const TextStyle(color: Colors.white70, fontSize: 12.5, fontWeight: FontWeight.w700)),
              if (incomplete > 0) Padding(padding: const EdgeInsets.only(top: 4), child: Text(
                  AppLang.tr('competitions.team_page.player_s_still_need', '{incomplete} player(s) still need to complete their info.', '{incomplete} لاعب لسه مكمّلش بياناته.', {'incomplete': incomplete}),
                  style: const TextStyle(color: _gold, fontSize: 12))),
              if (times.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(
                  '🕒 ${times.map(_timeLabel).join(' · ')}', style: const TextStyle(color: muted, fontSize: 12))),
              const SizedBox(height: 14),
              // الكود
              GestureDetector(
                onTap: () {
                  Clipboard.setData(ClipboardData(text: '${t['code']}'));
                  _snack(context, AppLang.tr('competitions.team_page.code_copied', 'Code copied', 'الكود اتنسخ'));
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(color: Colors.black26, borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.white12)),
                  child: Row(children: [
                    Text(AppLang.tr('competitions.team_page.team_code', 'Team code', 'كود الفريق'), style: const TextStyle(color: muted, fontSize: 12)),
                    const Spacer(),
                    Text('${t['code']}', style: const TextStyle(color: _gold, fontSize: 18, fontWeight: FontWeight.w900, letterSpacing: 3)),
                    const SizedBox(width: 8),
                    const Icon(Icons.copy_rounded, color: muted, size: 16),
                  ]),
                ),
              ),
            ]),
          ),
          const SizedBox(height: 12),
          if (cap && count < max) Row(children: [
            Expanded(child: SizedBox(height: 46, child: ElevatedButton.icon(onPressed: _share, style: _primary(),
                icon: const Icon(Icons.ios_share_rounded, size: 18),
                label: Text(AppLang.tr('competitions.team_page.invite_friends', 'Invite friends', 'ادعي صحابك'), style: const TextStyle(fontWeight: FontWeight.w900))))),
            const SizedBox(width: 8),
            Expanded(child: SizedBox(height: 46, child: OutlinedButton.icon(onPressed: _busy ? null : _inviteByUsername, style: _outline(),
                icon: const Icon(Icons.alternate_email_rounded, size: 18),
                label: Text(AppLang.tr('competitions.team_page.by_username', 'By username', 'باليوزرنيم'), style: const TextStyle(fontWeight: FontWeight.w800))))),
          ]),
          // طلبات الانضمام (الكابتن)
          if (cap && requests.isNotEmpty) ...[
            const SizedBox(height: 18),
            _title(AppLang.tr('competitions.team_page.join_requests', 'Join requests', 'طلبات الانضمام'), requests.length),
            for (final r in requests) _requestTile(r),
          ],
          const SizedBox(height: 18),
          _title(AppLang.tr('competitions.team_page.players', 'Players', 'اللاعيبة'), members.length),
          for (final m in members) _memberTile(m, cap),
          // دعوات مستنية (الكابتن)
          if (cap && invites.isNotEmpty) ...[
            const SizedBox(height: 18),
            _title(AppLang.tr('competitions.team_page.invites_sent', 'Invites sent', 'دعوات مستنية'), invites.length),
            for (final i in invites) _inviteTile(i),
          ],
          const SizedBox(height: 26),
          Center(child: TextButton(
            onPressed: _busy ? null : () async {
              if (cap) {
                if (!await _confirm(AppLang.tr('competitions.team_page.delete_the_team', 'Delete the team?', 'تحذف الفريق؟'),
                    AppLang.tr('competitions.team_page.all_players_will_be', 'All players will be removed. This can\'t be undone.', 'كل اللاعيبة هيتشالوا، ومش هينفع ترجّعه.'), AppLang.tr('competitions.team_page.delete', 'Delete', 'احذف'))) return;
                await _run(() async { await TeamApi.disband(widget.teamId); if (mounted) Navigator.of(context).pop(); });
              } else {
                if (!await _confirm(AppLang.tr('competitions.team_page.leave_the_team', 'Leave the team?', 'تسيب الفريق؟'), AppLang.tr('competitions.team_page.you_can_join_again', 'You can join again with the code.', 'تقدر ترجع تاني بالكود.'), AppLang.tr('competitions.team_page.leave', 'Leave', 'سيب'))) return;
                await _run(() async { await TeamApi.leave(widget.teamId); if (mounted) Navigator.of(context).pop(); });
              }
            },
            child: Text(cap ? AppLang.tr('competitions.team_page.delete_team', 'Delete team', 'احذف الفريق') : AppLang.tr('competitions.team_page.leave_team', 'Leave team', 'سيب الفريق'), style: const TextStyle(color: Colors.white38)),
          )),
        ]),
      ),
    ));
  }

  Widget _title(String s, int n) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text('$s · $n', style: const TextStyle(color: muted, fontSize: 12, fontWeight: FontWeight.w900, letterSpacing: 0.6)));

  Widget _sub(Map<String, dynamic> m) {
    final parts = <String>[
      if (_posLabel(m['position'] as String?).isNotEmpty) _posLabel(m['position'] as String?),
      if ((m['area_en'] ?? '').toString().isNotEmpty) '${m['area_en']}',
      if (m['age'] != null) AppLang.tr('competitions.team_page.yrs', '{a1} yrs', '{a1} سنة', {'a1': m['age']}),
    ];
    return Text(parts.join(' · '), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: muted, fontSize: 12));
  }

  Widget _memberTile(Map<String, dynamic> m, bool cap) => Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
        decoration: BoxDecoration(color: cardBg, borderRadius: BorderRadius.circular(14), border: Border.all(color: line)),
        child: Row(children: [
          _avatar(m['avatar'] as String?, '${m['name'] ?? ''}'),
          const SizedBox(width: 10),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Flexible(child: Text('${m['name'] ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w800))),
              if (m['role'] == 'captain') const Padding(padding: EdgeInsetsDirectional.only(start: 6),
                  child: Text('©', style: TextStyle(color: _gold, fontSize: 14, fontWeight: FontWeight.w900))),
              if (m['me'] == true) Padding(padding: const EdgeInsetsDirectional.only(start: 6),
                  child: Text(AppLang.tr('competitions.team_page.you', '(you)', '(إنت)'), style: const TextStyle(color: muted, fontSize: 11.5))),
            ]),
            _sub(m),
            if (m['complete'] != true) Text(AppLang.tr('competitions.team_page.info_not_complete_yet', 'Info not complete yet', 'لسه مكمّلش بياناته'), style: const TextStyle(color: _gold, fontSize: 11.5)),
          ])),
          if (cap && m['role'] != 'captain')
            IconButton(
              tooltip: AppLang.tr('competitions.team_page.remove', 'Remove', 'شيل'),
              icon: const Icon(Icons.person_remove_alt_1_outlined, color: muted, size: 20),
              onPressed: _busy ? null : () async {
                if (!await _confirm(AppLang.tr('competitions.team_page.remove_2', 'Remove {a1}?', 'تشيل {a1}؟', {'a1': m['name']}), AppLang.tr('competitions.team_page.they_can_ask_to', 'They can ask to join again.', 'يقدر يطلب ينضم تاني.'), AppLang.tr('competitions.team_page.remove', 'Remove', 'شيل'))) return;
                await _run(() => TeamApi.remove(widget.teamId, (m['user_id'] as num).toInt()));
              },
            ),
        ]),
      );

  Widget _requestTile(Map<String, dynamic> r) {
    final u = Map<String, dynamic>.from((r['user'] as Map?) ?? {});
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: brandRed.withOpacity(0.06), borderRadius: BorderRadius.circular(14), border: Border.all(color: brandRed.withOpacity(0.35))),
      child: Column(children: [
        Row(children: [
          _avatar(u['avatar'] as String?, '${u['name'] ?? ''}'),
          const SizedBox(width: 10),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${u['name'] ?? ''}  @${u['username'] ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w800)),
            _sub(r),
          ])),
        ]),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(child: SizedBox(height: 40, child: ElevatedButton(style: _primary(),
              onPressed: _busy ? null : () => _run(() => TeamApi.decide('${r['request_id']}', true)),
              child: Text(AppLang.tr('competitions.team_page.accept', 'Accept', 'قبول'), style: const TextStyle(fontWeight: FontWeight.w900))))),
          const SizedBox(width: 8),
          Expanded(child: SizedBox(height: 40, child: OutlinedButton(style: _outline(),
              onPressed: _busy ? null : () => _run(() => TeamApi.decide('${r['request_id']}', false)),
              child: Text(AppLang.tr('competitions.team_page.decline', 'Decline', 'رفض'))))),
        ]),
      ]),
    );
  }

  Widget _inviteTile(Map<String, dynamic> i) {
    final u = Map<String, dynamic>.from((i['user'] as Map?) ?? {});
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
      decoration: BoxDecoration(color: cardBg, borderRadius: BorderRadius.circular(14), border: Border.all(color: line)),
      child: Row(children: [
        _avatar(u['avatar'] as String?, '${u['name'] ?? ''}', size: 34),
        const SizedBox(width: 10),
        Expanded(child: Text('${u['name'] ?? ''}  @${u['username'] ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Colors.white70, fontSize: 13, fontWeight: FontWeight.w700))),
        TextButton(onPressed: _busy ? null : () => _run(() => TeamApi.cancel('${i['request_id']}')),
            child: Text(AppLang.tr('competitions.team_page.cancel', 'Cancel', 'إلغاء'), style: const TextStyle(color: muted))),
      ]),
    );
  }
}

/// اسم الرياضة بالعربي/الإنجليزي من قايمة المسابقات
String sportLabel(String id) {
  final sp = kCompSports.where((x) => x.id == id).firstOrNull;
  if (sp == null) return id;
  return sp.name();
}

/// صورة الرياضة الصغيرة (من غير فيديو) — نفس صور صفحة المسابقات (مش من الـ storage بتاعنا)
class SportThumb extends StatelessWidget {
  const SportThumb({super.key, required this.sport, this.size = 48});
  final String sport;
  final double size;
  @override
  Widget build(BuildContext context) {
    final sp = kCompSports.where((x) => x.id == sport).firstOrNull;
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: SizedBox(width: size, height: size, child: sp == null
          ? Container(color: surface2, child: const Icon(Icons.sports, color: Colors.white54))
          : Image(image: MediaCache.image(sp.imageUrl), fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => Container(color: surface2, child: Icon(sp.icon, color: Colors.white54)))),
    );
  }
}

/// هيدر بوكس الرياضة: صورة الرياضة خلفية + تدرّج غامق + أيقونة + الاسم (عربي وإنجليزي)
class SportBanner extends StatelessWidget {
  const SportBanner({super.key, required this.sport, this.subtitle});
  final String sport;
  final String? subtitle;
  @override
  Widget build(BuildContext context) {
    final sp = kCompSports.where((x) => x.id == sport).firstOrNull;
    final ar = AppLang.isArabic;
    return SizedBox(height: 92, child: Stack(fit: StackFit.expand, children: [
      if (sp != null)
        Image(image: MediaCache.image(sp.imageUrl), fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => Container(color: surface2))
      else
        Container(color: surface2),
      const DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(
          begin: Alignment.bottomCenter, end: Alignment.topCenter,
          colors: [Color(0xF0101114), Color(0x99101114), Color(0x33101114)]))),
      Padding(padding: const EdgeInsets.fromLTRB(14, 10, 14, 12), child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        Container(width: 34, height: 34,
          decoration: BoxDecoration(color: Colors.black54, shape: BoxShape.circle, border: Border.all(color: _gold.withOpacity(0.6))),
          child: Icon(sp?.icon ?? Icons.sports, color: _gold, size: 19)),
        const SizedBox(width: 10),
        Expanded(child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text((sp == null ? sport : (ar ? sp.en : sp.ar)).toUpperCase(),
              style: TextStyle(color: Colors.white.withOpacity(0.65), fontSize: 10.5, fontWeight: FontWeight.w800, letterSpacing: 1.4)),
          Text(sp == null ? sport : sp.name(),
              style: const TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w900)),
        ])),
        if (subtitle != null)
          Text(subtitle!, style: const TextStyle(color: _gold, fontSize: 12.5, fontWeight: FontWeight.w900)),
      ])),
    ]));
  }
}
