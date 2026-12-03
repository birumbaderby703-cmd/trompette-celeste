import 'package:flutter/material.dart';
import '../../core/app_session.dart';
import '../../core/labels.dart';
import '../../core/ui.dart';

class AnnouncementsScreen extends StatefulWidget {
  const AnnouncementsScreen({super.key});
  @override
  State<AnnouncementsScreen> createState() => _AnnState();
}

class _AnnState extends State<AnnouncementsScreen> {
  int v = 0;

  Future<void> _create() async {
    final title = TextEditingController(), body = TextEditingController();
    bool urgent = false, comments = true;
    String dept = '', voice = '';
    final deps = rowsOf(await sb.from('departments').select('id,name').eq('is_active', true));
    if (!mounted) return;
    final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(
            builder: (ctx, set) => AlertDialog(
                  title: const Text('Nouvelle annonce'),
                  content: SingleChildScrollView(
                      child: Column(children: [
                    field(title, 'Titre'),
                    field(body, 'Message', lines: 5),
                    dropdown('Département ciblé', dept, {'': 'Tous', for (final d in deps) d['id'] as String: d['name'] as String}, (x) => set(() => dept = x ?? '')),
                    dropdown('Pupitre ciblé', voice, {'': 'Tous', ...voiceLabels}, (x) => set(() => voice = x ?? '')),
                    SwitchListTile(title: const Text('Annonce urgente'), value: urgent, onChanged: (x) => set(() => urgent = x)),
                    SwitchListTile(title: const Text('Autoriser les commentaires'), value: comments, onChanged: (x) => set(() => comments = x)),
                  ])),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
                    FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Publier')),
                  ],
                )));
    if (ok != true) return;
    if (title.text.trim().isEmpty || body.text.trim().isEmpty) return snack(context, 'Titre et message obligatoires.', error: true);
    try {
      await sb.from('announcements').insert({
        'title': title.text.trim(),
        'body': body.text.trim(),
        'is_urgent': urgent,
        'allow_comments': comments,
        'target_department': dept.isEmpty ? null : dept,
        'target_voice': voice.isEmpty ? null : voice,
      });
      if (mounted) setState(() => v++);
    } catch (e) {
      if (mounted) snack(context, errText(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        floatingActionButton: AppSession.I.isDirection || AppSession.I.isAdmin ? FloatingActionButton.extended(onPressed: _create, icon: const Icon(Icons.campaign), label: const Text('Publier')) : null,
        body: FutureView<List<Map<String, dynamic>>>(
          key: ValueKey(v),
          load: () async => rowsOf(await sb.from('announcements').select().order('created_at', ascending: false).limit(100)),
          builder: (c, list, reload) => list.isEmpty
              ? emptyText('Aucune annonce.')
              : RefreshIndicator(
                  onRefresh: () async => reload(),
                  child: ListView(children: [
                    for (final a in list)
                      Card(
                        margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        child: ListTile(
                          leading: Icon(a['is_urgent'] == true ? Icons.warning_amber_rounded : Icons.campaign_outlined, color: a['is_urgent'] == true ? Colors.red : null),
                          title: Text('${a['title']}'),
                          subtitle: Text('${a['body']}', maxLines: 2, overflow: TextOverflow.ellipsis),
                          trailing: Text(fmtDate(a['created_at'], time: false), style: const TextStyle(fontSize: 11)),
                          onTap: () async {
                            final ok = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => AnnouncementDetail(a)));
                            if (ok == true) reload();
                          },
                        ),
                      ),
                  ]),
                ),
        ),
      );
}

class AnnouncementDetail extends StatefulWidget {
  final Map<String, dynamic> a;
  const AnnouncementDetail(this.a, {super.key});
  @override
  State<AnnouncementDetail> createState() => _AnnDetailState();
}

class _AnnDetailState extends State<AnnouncementDetail> {
  final text = TextEditingController();
  int v = 0;

  Future<Map<String, dynamic>> _load() async {
    final cs = rowsOf(await sb.from('announcement_comments').select().eq('announcement_id', widget.a['id']).order('created_at'));
    final ids = cs.map((c) => c['author_id']).toSet().toList();
    final names = <String, String>{};
    if (ids.isNotEmpty) {
      for (final p in rowsOf(await sb.from('public_directory').select('id,first_name,last_name').inFilter('id', ids))) {
        names[p['id'] as String] = fullName(p);
      }
    }
    return {'cs': cs, 'names': names};
  }

  Future<void> _send() async {
    if (text.text.trim().isEmpty) return;
    try {
      await sb.from('announcement_comments').insert({'announcement_id': widget.a['id'], 'body': text.text.trim()});
      text.clear();
      if (mounted) setState(() => v++);
    } catch (e) {
      if (mounted) snack(context, errText(e), error: true);
    }
  }

  Future<void> _delete() async {
    if (!await confirmDialog(context, 'Supprimer cette annonce ?')) return;
    try {
      await sb.from('announcements').delete().eq('id', widget.a['id']);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) snack(context, errText(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final a = widget.a;
    return Scaffold(
      appBar: AppBar(title: const Text('Annonce'), actions: [if (AppSession.I.isDirection || AppSession.I.isAdmin) IconButton(onPressed: _delete, icon: const Icon(Icons.delete_outline))]),
      body: Column(children: [
        Expanded(
          child: FutureView<Map<String, dynamic>>(
            key: ValueKey(v),
            load: _load,
            builder: (c, d, r) {
              final cs = d['cs'] as List<Map<String, dynamic>>;
              final names = d['names'] as Map<String, String>;
              return ListView(padding: const EdgeInsets.all(16), children: [
                Text('${a['title']}', style: Theme.of(context).textTheme.headlineSmall),
                Text(fmtDate(a['created_at']), style: const TextStyle(fontSize: 12)),
                const SizedBox(height: 12),
                Text('${a['body']}'),
                const Divider(height: 32),
                Text(a['allow_comments'] == true ? 'Discussion (${cs.length})' : 'Commentaires désactivés', style: const TextStyle(fontWeight: FontWeight.bold)),
                for (final cm in cs) ListTile(contentPadding: EdgeInsets.zero, title: Text(names[cm['author_id']] ?? 'Membre'), subtitle: Text('${cm['body']}'),
                                              trailing: (AppSession.I.isAdmin || AppSession.I.isDirection || cm['author_id'] == AppSession.I.userId) ?
  ? IconButton(
      icon: const Icon(Icons.delete, color: Colors.red, size: 20),
      onPressed: () async {
        await sb.from('announcement_comments').delete().eq('id', cm['id']);
        setState(() {});
      },
    )
  : null,
),
              ]);
            },
          ),
        ),
        if (a['allow_comments'] == true)
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Row(children: [
                Expanded(child: TextField(controller: text, decoration: const InputDecoration(hintText: 'Votre commentaire'))),
                IconButton(onPressed: _send, icon: const Icon(Icons.send)),
              ]),
            ),
          ),
      ]),
    );
  }
}
