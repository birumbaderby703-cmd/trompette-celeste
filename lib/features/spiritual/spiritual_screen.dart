import 'package:flutter/material.dart';
import '../../core/app_session.dart';
import '../../core/labels.dart';
import '../../core/ui.dart';

class SpiritualScreen extends StatelessWidget {
  const SpiritualScreen({super.key});
  @override
  Widget build(BuildContext context) => TabsPage({for (final e in spiritualLabels.entries) e.value: _Kind(e.key)});
}

class _Kind extends StatefulWidget {
  final String kind;
  const _Kind(this.kind);
  @override
  State<_Kind> createState() => _KindState();
}

class _KindState extends State<_Kind> {
  int v = 0;

  Future<void> _add() async {
    final title = TextEditingController(), body = TextEditingController();
    final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
              title: Text('Ajouter : ${spiritualLabels[widget.kind]}'),
              content: SingleChildScrollView(child: Column(children: [field(title, 'Titre / référence'), field(body, 'Contenu', lines: 6)])),
              actions: [
                TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
                FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Publier')),
              ],
            ));
    if (ok != true) return;
    if (title.text.trim().isEmpty) return snack(context, 'Titre obligatoire.', error: true);
    try {
      await sb.from('spiritual_resources').insert({
        'kind': widget.kind,
        'title': title.text.trim(),
        'body': body.text.trim().isEmpty ? null : body.text.trim(),
        'publish_on': DateTime.now().toIso8601String().substring(0, 10),
      });
      if (mounted) setState(() => v++);
    } catch (e) {
      if (mounted) snack(context, errText(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        floatingActionButton: AppSession.I.isStaff ? FloatingActionButton(onPressed: _add, child: const Icon(Icons.add)) : null,
        body: FutureView<List<Map<String, dynamic>>>(
          key: ValueKey(v),
          load: () async => rowsOf(await sb.from('spiritual_resources').select().eq('kind', widget.kind).order('created_at', ascending: false)),
          builder: (c, list, reload) => list.isEmpty
              ? emptyText('Rien de publié pour le moment.')
              : ListView(children: [
                  for (final r in list)
                    Card(
                      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      child: ExpansionTile(
                        title: Text('${r['title']}'),
                        subtitle: Text(fmtDate(r['created_at'], time: false)),
                        childrenPadding: const EdgeInsets.all(16),
                        children: [
                          Align(alignment: Alignment.centerLeft, child: SelectableText('${r['body'] ?? ''}')),
                          if (AppSession.I.isStaff)
                            Align(
                                alignment: Alignment.centerRight,
                                child: TextButton(
                                    onPressed: () async {
                                      if (!await confirmDialog(context, 'Supprimer ?')) return;
                                      await sb.from('spiritual_resources').delete().eq('id', r['id']);
                                      if (mounted) setState(() => v++);
                                    },
                                    child: const Text('Supprimer'))),
                        ],
                      ),
                    ),
                ]),
        ),
      );
}
