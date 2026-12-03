import 'package:flutter/material.dart';
import '../../core/app_session.dart';
import '../../core/labels.dart';
import '../../core/pdf_export.dart';
import '../../core/ui.dart';

class AttendanceScreen extends StatelessWidget {
  const AttendanceScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final s = AppSession.I;
    return TabsPage({
      'Mes présences': const _MyAttendance(),
      if (s.isStaff) 'Faire l\'appel': const _TakeAttendance(),
      if (s.isStaff) 'Statistiques': const _AttStats(),
      'Règles de discipline': const _Rules(),
    });
  }
}

class _MyAttendance extends StatelessWidget {
  const _MyAttendance();
  @override
  Widget build(BuildContext context) => FutureView<List<Map<String, dynamic>>>(
        load: () async => rowsOf(await sb
            .from('attendances')
            .select('status,note,events(title,kind,starts_at)')
            .eq('member_id', AppSession.I.uid)
            .order('recorded_at', ascending: false)
            .limit(200)),
        builder: (c, list, reload) {
          int k(String s) => list.where((a) => a['status'] == s).length;
          return RefreshIndicator(
            onRefresh: () async => reload(),
            child: ListView(children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Wrap(spacing: 8, children: [
                  for (final e in attLabels.entries) Chip(label: Text('${e.value} : ${k(e.key)}')),
                ]),
              ),
              if (list.isEmpty) emptyText('Aucune présence enregistrée pour le moment.'),
              for (final a in list)
                ListTile(
                  leading: Icon(
                      a['status'] == 'present'
                          ? Icons.check_circle
                          : a['status'] == 'late'
                              ? Icons.schedule
                              : a['status'] == 'excused'
                                  ? Icons.info_outline
                                  : Icons.cancel,
                      color: a['status'] == 'present' ? Colors.green : a['status'] == 'absent' ? Colors.red : Colors.orange),
                  title: Text('${a['events']?['title'] ?? 'Événement'}'),
                  subtitle: Text('${eventKindLabels[a['events']?['kind']] ?? ''} • ${fmtDate(a['events']?['starts_at'])}'),
                  trailing: Text(attLabels[a['status']] ?? ''),
                ),
            ]),
          );
        },
      );
}

class _TakeAttendance extends StatefulWidget {
  const _TakeAttendance();
  @override
  State<_TakeAttendance> createState() => _TakeState();
}

class _TakeState extends State<_TakeAttendance> {
  late final Future<List<Map<String, dynamic>>> events =
      sb.from('events').select('id,title,kind,starts_at').order('starts_at', ascending: false).limit(60).then(rowsOf);
  String? eventId;
  List<Map<String, dynamic>> members = [];
  Map<String, String> status = {};
  bool loading = false, saving = false;

  Future<void> _pick(String id) async {
    setState(() {
      eventId = id;
      loading = true;
    });
    try {
      members = rowsOf(await sb.from('profiles').select('id,first_name,last_name,voice').eq('status', 'active').order('last_name'));
      final ex = rowsOf(await sb.from('attendances').select('member_id,status').eq('event_id', id));
      status = {for (final e in ex) e['member_id'] as String: e['status'] as String};
    } catch (e) {
      if (mounted) snack(context, errText(e), error: true);
    }
    if (mounted) setState(() => loading = false);
  }

  Future<void> _save() async {
    if (eventId == null || status.isEmpty) return snack(context, 'Aucune présence à enregistrer.', error: true);
    setState(() => saving = true);
    try {
      await sb.from('attendances').upsert([
        for (final e in status.entries) {'event_id': eventId, 'member_id': e.key, 'status': e.value}
      ], onConflict: 'event_id,member_id');
      var msg = 'Appel enregistré.';
      try {
        final n2 = await sb.rpc('apply_discipline', params: {'p_event': eventId});
        if (n2 is int && n2 > 0) msg += ' $n2 pénalité(s) appliquée(s).';
      } catch (_) {}
      if (mounted) snack(context, msg);
    } catch (e) {
      if (mounted) snack(context, errText(e), error: true);
    }
    if (mounted) setState(() => saving = false);
  }
  Future<void> _createWeeklyRehearsals() async {
    final now = DateTime.now();
    DateTime nextWeekday(int weekday) {
      var d = DateTime(now.year, now.month, now.day, 17, 30);
      while (d.weekday != weekday || d.isBefore(now)) {
        d = d.add(const Duration(days: 1));
      }
      return d;
    }
    final days = [nextWeekday(2), nextWeekday(5), nextWeekday(6)];
    for (final d in days) {
      await sb.from('events').insert({
        'title': 'Répétition',
        'kind': 'rehearsal',
        'starts_at': d.toIso8601String(),
      });
    }
    setState(() {
      events = sb.from('events').select().order('starts_at', ascending: true);
    });
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('3 répétitions créées : Mar / Ven / Sam à 17h30')),
    );
  }
  @override
  Widget build(BuildContext context) => FutureBuilder<List<Map<String, dynamic>>>(
        future: events,
        builder: (c, s) {
          if (!s.hasData) return s.hasError ? ErrorView(message: errText(s.error!), onRetry: () => setState(() {})) : const Center(child: CircularProgressIndicator());
          final evs = s.data!;
          if (evs.isEmpty) return Column(children: [
  Padding(
    padding: const EdgeInsets.all(12),
    child: ElevatedButton.icon(
      onPressed: _createWeeklyRehearsals,
      icon: const Icon(Icons.add),
      label: const Text('Créer répétitions Mar / Ven / Sam à 17h30'),
    ),
  ),
  emptyText('Créez d\'abord un événement dans le Calendrier.'),
]);
          return Column(children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: dropdown('Événement', eventId, {
                for (final e in evs) e['id'] as String: '${e['title']} (${fmtDate(e['starts_at'], time: false)})'
              }, (v) {
                if (v != null) _pick(v);
              }),
            ),
            if (eventId != null)
              Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                TextButton(
                    onPressed: () => setState(() {
                          for (final m in members) {
                            status.putIfAbsent(m['id'] as String, () => 'present');
                          }
                        }),
                    child: const Text('Tous présents')),
                const SizedBox(width: 8),
              ]),
            Expanded(
              child: loading
                  ? const Center(child: CircularProgressIndicator())
                  : ListView(children: [
                      for (final m in members)
                        ListTile(
                          title: Text(fullName(m)),
                          subtitle: Wrap(spacing: 6, children: [
                            for (final e in attLabels.entries)
                              ChoiceChip(
                                label: Text(e.value),
                                selected: status[m['id']] == e.key,
                                onSelected: (_) => setState(() => status[m['id'] as String] = e.key),
                              ),
                          ]),
                        ),
                    ]),
            ),
            if (eventId != null)
              Padding(
                  padding: const EdgeInsets.all(12),
                  child: SizedBox(width: double.infinity, child: FilledButton(onPressed: saving ? null : _save, child: const Text('Enregistrer l\'appel')))),
          ]);
        },
      );
}

class _AttStats extends StatefulWidget {
  const _AttStats();
  @override
  State<_AttStats> createState() => _AttStatsState();
}

class _AttStatsState extends State<_AttStats> {
  DateTime month = DateTime(DateTime.now().year, DateTime.now().month);

  Future<List<Map<String, dynamic>>> _load() async {
    final start = month.toUtc().toIso8601String();
    final end = DateTime(month.year, month.month + 1).toUtc().toIso8601String();
    final r = rowsOf(await sb
        .from('attendances')
        .select('status,member_id,profiles(first_name,last_name),events!inner(starts_at)')
        .gte('events.starts_at', start)
        .lt('events.starts_at', end));
    final m = <String, Map<String, dynamic>>{};
    for (final a in r) {
      final id = a['member_id'] as String;
      m.putIfAbsent(id, () => {'name': fullName(a['profiles']), 'present': 0, 'late': 0, 'absent': 0, 'excused': 0});
      m[id]![a['status']] = (m[id]![a['status']] as int) + 1;
    }
    final out = m.values.toList()..sort((a, b) => '${a['name']}'.compareTo('${b['name']}'));
    return out;
  }

  String get label => '${month.month.toString().padLeft(2, '0')}/${month.year}';

  @override
  Widget build(BuildContext context) => FutureView<List<Map<String, dynamic>>>(
        key: ValueKey(month),
        load: _load,
        builder: (c, list, reload) => Column(children: [
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            IconButton(onPressed: () => setState(() => month = DateTime(month.year, month.month - 1)), icon: const Icon(Icons.chevron_left)),
            Text('Mois : $label', style: const TextStyle(fontWeight: FontWeight.bold)),
            IconButton(onPressed: () => setState(() => month = DateTime(month.year, month.month + 1)), icon: const Icon(Icons.chevron_right)),
            IconButton(
                tooltip: 'Exporter en PDF',
                icon: const Icon(Icons.picture_as_pdf),
                onPressed: list.isEmpty
                    ? null
                    : () => exportTablePdf(
                          title: 'Rapport de présences $label',
                          headers: ['Membre', 'Présent', 'Retard', 'Absent', 'Excusé'],
                          data: [for (final r in list) ['${r['name']}', '${r['present']}', '${r['late']}', '${r['absent']}', '${r['excused']}']],
                        )),
          ]),
          Expanded(
            child: list.isEmpty
                ? emptyText('Aucune donnée pour ce mois.')
                : ListView(children: [
                    for (final r in list)
                      ListTile(
                        title: Text('${r['name']}'),
                        subtitle: Text('Présent ${r['present']} • Retard ${r['late']} • Absent ${r['absent']} • Excusé ${r['excused']}'),
                      ),
                  ]),
          ),
        ]),
      );
}

class _Rules extends StatefulWidget {
  const _Rules();
  @override
  State<_Rules> createState() => _RulesState();
}

class _RulesState extends State<_Rules> {
  int v = 0;

  Future<void> _edit(Map<String, dynamic>? r) async {
    final label = TextEditingController(text: r?['label'] ?? '');
    final amount = TextEditingController(text: r == null ? '' : '${r['amount']}');
    String applies = r?['applies_to'] ?? 'late';
    String kind = r?['event_kind'] ?? '';
    String cur = r?['currency_code'] ?? await defaultCurrency();
    bool active = r?['is_active'] ?? true;
    final curs = await currencyMap();
    if (!mounted) return;
    final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(
            builder: (ctx, set) => AlertDialog(
                  title: Text(r == null ? 'Nouvelle règle' : 'Modifier la règle'),
                  content: SingleChildScrollView(
                      child: Column(children: [
                    field(label, 'Libellé (ex. Retard répétition)'),
                    dropdown('S\'applique à', applies, {'late': 'Retard', 'absent': 'Absence'}, (x) => set(() => applies = x ?? applies)),
                    dropdown('Type d\'événement', kind, {'': 'Tous', ...eventKindLabels}, (x) => set(() => kind = x ?? '')),
                    field(amount, 'Montant', type: TextInputType.number),
                    dropdown('Devise', cur, curs, (x) => set(() => cur = x ?? cur)),
                    SwitchListTile(title: const Text('Règle active'), value: active, onChanged: (x) => set(() => active = x)),
                  ])),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
                    FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Enregistrer')),
                  ],
                )));
    if (ok != true) return;
    final data = {
      'label': label.text.trim(),
      'applies_to': applies,
      'event_kind': kind.isEmpty ? null : kind,
      'amount': num.tryParse(amount.text.replaceAll(',', '.')) ?? 0,
      'currency_code': cur,
      'is_active': active,
      'updated_by': AppSession.I.uid,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    };
    try {
      if (r == null) {
        await sb.from('discipline_rules').insert(data);
      } else {
        await sb.from('discipline_rules').update(data).eq('id', r['id']);
      }
      if (mounted) setState(() => v++);
    } catch (e) {
      if (mounted) snack(context, errText(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        floatingActionButton: AppSession.I.isDirection ? FloatingActionButton(onPressed: () => _edit(null), child: const Icon(Icons.add)) : null,
        body: FutureView<List<Map<String, dynamic>>>(
          key: ValueKey(v),
          load: () async => rowsOf(await sb.from('discipline_rules').select().order('label')),
          builder: (c, list, reload) => list.isEmpty
              ? emptyText('Aucune règle définie. La direction peut en ajouter (retard, absence → montant).')
              : ListView(children: [
                  for (final r in list)
                    ListTile(
                      leading: Icon(r['is_active'] == true ? Icons.rule : Icons.pause_circle_outline),
                      title: Text('${r['label']}'),
                      subtitle: Text('${attLabels[r['applies_to']]} • ${eventKindLabels[r['event_kind']] ?? 'Tous événements'} • ${money(n(r['amount']), r['currency_code'])}'),
                      onTap: AppSession.I.isDirection ? () => _edit(r) : null,
                    ),
                ]),
        ),
      );
}
