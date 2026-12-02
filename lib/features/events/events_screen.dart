import 'package:flutter/material.dart';
import '../../core/app_session.dart';
import '../../core/labels.dart';
import '../../core/ui.dart';

class EventsScreen extends StatefulWidget {
  const EventsScreen({super.key});
  @override
  State<EventsScreen> createState() => _EventsState();
}

class _EventsState extends State<EventsScreen> {
  bool upcoming = true;
  int v = 0;

  @override
  Widget build(BuildContext context) => Scaffold(
        floatingActionButton: AppSession.I.isStaff
            ? FloatingActionButton.extended(
                icon: const Icon(Icons.add),
                label: const Text('Événement'),
                onPressed: () async {
                  final ok = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => const EventForm()));
                  if (ok == true) setState(() => v++);
                })
            : null,
        body: Column(children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: SegmentedButton<bool>(
              segments: const [ButtonSegment(value: true, label: Text('À venir')), ButtonSegment(value: false, label: Text('Passés'))],
              selected: {upcoming},
              onSelectionChanged: (s) => setState(() => upcoming = s.first),
            ),
          ),
          Expanded(
            child: FutureView<List<Map<String, dynamic>>>(
              key: ValueKey('$upcoming-$v'),
              load: () async {
                final now = DateTime.now().toUtc().toIso8601String();
                final qb = sb.from('events').select();
                return rowsOf(upcoming ? await qb.gte('starts_at', now).order('starts_at') : await qb.lt('starts_at', now).order('starts_at', ascending: false).limit(100));
              },
              builder: (c, list, reload) => list.isEmpty
                  ? emptyText(upcoming ? 'Aucun événement à venir.' : 'Aucun événement passé.')
                  : RefreshIndicator(
                      onRefresh: () async => reload(),
                      child: ListView(children: [
                        for (final e in list)
                          ListTile(
                            leading: const Icon(Icons.event),
                            title: Text('${e['title']}', style: TextStyle(decoration: e['status'] == 'cancelled' ? TextDecoration.lineThrough : null)),
                            subtitle: Text('${eventKindLabels[e['kind']]} • ${fmtDate(e['starts_at'])}${e['location'] != null ? ' • ${e['location']}' : ''}'),
                            trailing: Chip(label: Text(eventStatusLabels[e['status']] ?? '')),
                            onTap: () async {
                              final ok = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => EventDetail(e)));
                              if (ok == true) reload();
                            },
                          ),
                      ]),
                    ),
            ),
          ),
        ]),
      );
}

class EventDetail extends StatelessWidget {
  final Map<String, dynamic> e;
  const EventDetail(this.e, {super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text('${e['title']}'), actions: [
          if (AppSession.I.isStaff)
            IconButton(
                icon: const Icon(Icons.edit),
                onPressed: () async {
                  final ok = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => EventForm(event: e)));
                  if (ok == true && context.mounted) Navigator.pop(context, true);
                }),
          if (AppSession.I.isDirection)
            IconButton(
                icon: const Icon(Icons.delete_outline),
                onPressed: () async {
                  if (!await confirmDialog(context, 'Supprimer cet événement et ses présences ?')) return;
                  try {
                    await sb.from('events').delete().eq('id', e['id']);
                    if (context.mounted) Navigator.pop(context, true);
                  } catch (x) {
                    if (context.mounted) snack(context, errText(x), error: true);
                  }
                }),
        ]),
        body: FutureView<String>(
          load: () async {
            if (e['responsible_id'] == null) return '—';
            final r = await sb.from('public_directory').select('first_name,last_name').eq('id', e['responsible_id']).maybeSingle();
            return fullName(r);
          },
          builder: (c, who, _) => ListView(padding: const EdgeInsets.all(16), children: [
            ListTile(leading: const Icon(Icons.category_outlined), title: Text(eventKindLabels[e['kind']] ?? '')),
            ListTile(leading: const Icon(Icons.schedule), title: Text(fmtDate(e['starts_at']))),
            ListTile(leading: const Icon(Icons.place_outlined), title: Text('${e['location'] ?? 'Lieu non précisé'}')),
            ListTile(leading: const Icon(Icons.person_outline), title: Text('Responsable : $who')),
            ListTile(leading: const Icon(Icons.flag_outlined), title: Text(eventStatusLabels[e['status']] ?? '')),
            if (e['description'] != null) Padding(padding: const EdgeInsets.all(16), child: Text('${e['description']}')),
          ]),
        ),
      );
}

class EventForm extends StatefulWidget {
  final Map<String, dynamic>? event;
  const EventForm({super.key, this.event});
  @override
  State<EventForm> createState() => _EventFormState();
}

class _EventFormState extends State<EventForm> {
  late final title = TextEditingController(text: widget.event?['title'] ?? '');
  late final desc = TextEditingController(text: widget.event?['description'] ?? '');
  late final place = TextEditingController(text: widget.event?['location'] ?? '');
  late String kind = widget.event?['kind'] ?? 'repetition';
  late String status = widget.event?['status'] ?? 'planned';
  late String resp = widget.event?['responsible_id'] ?? '';
  late DateTime when = widget.event == null ? DateTime.now().add(const Duration(days: 1)) : DateTime.parse(widget.event!['starts_at']).toLocal();
  late final Future<List<Map<String, dynamic>>> people = sb.from('public_directory').select('id,first_name,last_name').order('last_name').then(rowsOf);
  bool saving = false;

  Future<void> _date() async {
    final d = await showDatePicker(context: context, firstDate: DateTime(2020), lastDate: DateTime(2100), initialDate: when);
    if (d != null) setState(() => when = DateTime(d.year, d.month, d.day, when.hour, when.minute));
  }

  Future<void> _time() async {
    final t = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(when));
    if (t != null) setState(() => when = DateTime(when.year, when.month, when.day, t.hour, t.minute));
  }

  Future<void> _save() async {
    if (title.text.trim().isEmpty) return snack(context, 'Le titre est obligatoire.', error: true);
    setState(() => saving = true);
    final data = {
      'title': title.text.trim(),
      'description': desc.text.trim().isEmpty ? null : desc.text.trim(),
      'kind': kind,
      'starts_at': when.toUtc().toIso8601String(),
      'location': place.text.trim().isEmpty ? null : place.text.trim(),
      'responsible_id': resp.isEmpty ? null : resp,
      'status': status,
    };
    try {
      if (widget.event == null) {
        await sb.from('events').insert(data);
      } else {
        await sb.from('events').update(data).eq('id', widget.event!['id']);
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        snack(context, errText(e), error: true);
        setState(() => saving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(widget.event == null ? 'Nouvel événement' : 'Modifier l\'événement')),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          field(title, 'Titre'),
          dropdown('Type', kind, eventKindLabels, (v) => setState(() => kind = v ?? kind)),
          field(desc, 'Description', lines: 3),
          ListTile(leading: const Icon(Icons.calendar_today), title: Text(fmtDate(when.toIso8601String(), time: false)), onTap: _date),
          ListTile(leading: const Icon(Icons.schedule), title: Text(TimeOfDay.fromDateTime(when).format(context)), onTap: _time),
          field(place, 'Lieu'),
          FutureBuilder<List<Map<String, dynamic>>>(
            future: people,
            builder: (c, s) => dropdown('Responsable', resp, {'': '— Aucun —', for (final p in s.data ?? []) p['id'] as String: fullName(p)}, (v) => setState(() => resp = v ?? '')),
          ),
          dropdown('Statut', status, eventStatusLabels, (v) => setState(() => status = v ?? status)),
          const SizedBox(height: 8),
          const Text('Les membres seront notifiés automatiquement (nouvel événement ou changement d\'horaire).', style: TextStyle(fontSize: 12)),
          const SizedBox(height: 12),
          FilledButton(onPressed: saving ? null : _save, child: const Text('Enregistrer')),
        ]),
      );
}
