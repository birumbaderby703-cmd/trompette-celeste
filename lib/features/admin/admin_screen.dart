import 'dart:convert';
import 'package:flutter/material.dart';
import '../../core/app_session.dart';
import '../../core/labels.dart';
import '../../core/ui.dart';

class AdminScreen extends StatelessWidget {
  const AdminScreen({super.key});
  @override
  Widget build(BuildContext context) => const TabsPage({
        'Départements': _Departments(),
        'Journal d\'activité': _Logs(),
        'Paramètres': _Settings(),
        'Sauvegardes': _Backups(),
      });
}

class _Departments extends StatefulWidget {
  const _Departments();
  @override
  State<_Departments> createState() => _DepartmentsState();
}

class _DepartmentsState extends State<_Departments> {
  int v = 0;

  Future<void> _edit(Map<String, dynamic>? d) async {
    final name = TextEditingController(text: d?['name'] ?? '');
    final mission = TextEditingController(text: d?['mission'] ?? '');
    String head = d?['head_id'] ?? '';
    bool active = d?['is_active'] ?? true;
    final people = rowsOf(await sb.from('profiles').select('id,first_name,last_name').eq('status', 'active').order('last_name'));
    if (!mounted) return;
    final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(
            builder: (ctx, set) => AlertDialog(
                  title: Text(d == null ? 'Nouveau département' : 'Modifier le département'),
                  content: SingleChildScrollView(
                      child: Column(children: [
                    field(name, 'Nom'),
                    field(mission, 'Missions', lines: 3),
                    dropdown('Responsable', head, {'': '— Aucun —', for (final p in people) p['id'] as String: fullName(p)}, (x) => set(() => head = x ?? '')),
                    SwitchListTile(title: const Text('Actif'), value: active, onChanged: (x) => set(() => active = x)),
                  ])),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
                    FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Enregistrer')),
                  ],
                )));
    if (ok != true) return;
    final data = {'name': name.text.trim(), 'mission': mission.text.trim().isEmpty ? null : mission.text.trim(), 'head_id': head.isEmpty ? null : head, 'is_active': active};
    try {
      if (d == null) {
        await sb.from('departments').insert(data);
      } else {
        await sb.from('departments').update(data).eq('id', d['id']);
      }
      if (mounted) setState(() => v++);
    } catch (e) {
      if (mounted) snack(context, errText(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        floatingActionButton: FloatingActionButton(onPressed: () => _edit(null), child: const Icon(Icons.add)),
        body: FutureView<Map<String, dynamic>>(
          key: ValueKey(v),
          load: () async => {
            'deps': rowsOf(await sb.from('departments').select().order('name')),
            'people': rowsOf(await sb.from('profiles').select('id,first_name,last_name,department_id')),
          },
          builder: (c, d, r) {
            final deps = d['deps'] as List<Map<String, dynamic>>;
            final people = d['people'] as List<Map<String, dynamic>>;
            return ListView(children: [
              const Padding(padding: EdgeInsets.all(12), child: Text('Les membres sont assignés à un département depuis leur fiche (menu Membres).')),
              for (final dep in deps)
                ListTile(
                  leading: Icon(dep['is_active'] == true ? Icons.apartment : Icons.block),
                  title: Text('${dep['name']}'),
                  subtitle: Text('Responsable : ${fullName(people.cast<Map<String, dynamic>?>().firstWhere((p) => p?['id'] == dep['head_id'], orElse: () => null))}\n'
                      '${people.where((p) => p['department_id'] == dep['id']).length} membre(s) • ${dep['mission'] ?? 'Missions non définies'}'),
                  isThreeLine: true,
                  onTap: () => _edit(dep),
                ),
            ]);
          },
        ),
      );
}

class _Logs extends StatelessWidget {
  const _Logs();
  @override
  Widget build(BuildContext context) => FutureView<Map<String, dynamic>>(
        load: () async {
          final logs = rowsOf(await sb.from('audit_logs').select().order('id', ascending: false).limit(200));
          final ids = logs.map((l) => l['actor']).where((a) => a != null).toSet().toList();
          final names = <String, String>{};
          if (ids.isNotEmpty) {
            for (final p in rowsOf(await sb.from('profiles').select('id,first_name,last_name').inFilter('id', ids))) {
              names[p['id'] as String] = fullName(p);
            }
          }
          return {'logs': logs, 'names': names};
        },
        builder: (c, d, reload) {
          final logs = d['logs'] as List<Map<String, dynamic>>;
          final names = d['names'] as Map<String, String>;
          if (logs.isEmpty) return emptyText('Journal vide.');
          return RefreshIndicator(
            onRefresh: () async => reload(),
            child: ListView(children: [
              for (final l in logs)
                ListTile(
                  dense: true,
                  leading: Icon(l['action'] == 'DELETE' ? Icons.delete_outline : l['action'] == 'INSERT' ? Icons.add_circle_outline : Icons.edit_outlined),
                  title: Text('${l['action']} • ${l['table_name']}'),
                  subtitle: Text('${names[l['actor']] ?? 'Système'} • ${fmtDate(l['created_at'])}'),
                  onTap: () => showDialog(
                      context: context,
                      builder: (ctx) => AlertDialog(
                            title: Text('${l['action']} ${l['table_name']}'),
                            content: SingleChildScrollView(child: SelectableText(const JsonEncoder.withIndent('  ').convert({'avant': l['old_data'], 'après': l['new_data']}))),
                            actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Fermer'))],
                          )),
                ),
            ]),
          );
        },
      );
}

class _Settings extends StatefulWidget {
  const _Settings();
  @override
  State<_Settings> createState() => _SettingsState();
}

class _SettingsState extends State<_Settings> {
  String? cur;
  @override
  Widget build(BuildContext context) => FutureView<Map<String, dynamic>>(
        load: () async => {'cur': await defaultCurrency(), 'curs': await currencyMap()},
        builder: (c, d, r) {
          cur ??= d['cur'] as String;
          return ListView(padding: const EdgeInsets.all(16), children: [
            const Text('Devise par défaut', style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            dropdown('Devise utilisée pour les nouvelles opérations', cur, d['curs'] as Map<String, String>, (v) async {
              setState(() => cur = v);
              try {
                await sb.from('app_settings').upsert({'key': 'default_currency', 'value': v, 'updated_by': AppSession.I.uid, 'updated_at': DateTime.now().toUtc().toIso8601String()});
                if (context.mounted) snack(context, 'Devise par défaut enregistrée.');
              } catch (e) {
                if (context.mounted) snack(context, errText(e), error: true);
              }
            }),
            const SizedBox(height: 16),
            const Text('Gestion des rôles : ouvrez la fiche d\'un membre (menu Membres) pour définir son rôle, son statut de trésorier ou désactiver son compte.'),
          ]);
        },
      );
}

class _Backups extends StatelessWidget {
  const _Backups();
  @override
  Widget build(BuildContext context) => const SingleChildScrollView(
        padding: EdgeInsets.all(16),
        child: Text(
          'Sauvegarde et restauration\n\n'
          '• Une sauvegarde automatique hebdomadaire est prévue via le workflow GitHub « Sauvegarde base de données » (dépôt PRIVÉ obligatoire). Vous pouvez aussi la lancer manuellement depuis GitHub > Actions.\n\n'
          '• Les sauvegardes sont conservées 60 jours dans GitHub (artefacts).\n\n'
          '• Restauration : pg_restore --clean --no-owner -d "<URL base>" backup.dump (procédure détaillée dans docs/BACKUP.md).\n\n'
          '• Testez la restauration sur un projet Supabase de test au moins une fois avant de compter dessus.\n\n'
          '• Les fichiers (audio, photos, vidéos) sont dans Supabase Storage : exportez-les régulièrement depuis le tableau de bord Supabase.',
        ),
      );
}
