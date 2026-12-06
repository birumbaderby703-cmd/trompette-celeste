import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/app_session.dart';
import '../../core/labels.dart';
import '../../core/theme/app_theme.dart';
import '../../core/ui.dart';

class MemberCard extends StatelessWidget {
  final Map<String, dynamic> p;
  const MemberCard(this.p, {super.key});
  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.all(16),
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          gradient: const LinearGradient(colors: [AppColors.navy, AppColors.black]),
        ),
        child: Row(children: [
          Avatar(path: p['photo_path'], name: fullName(p), radius: 38),
          const SizedBox(width: 16),
          Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('LA TROMPETTE CÉLESTE', style: TextStyle(color: Colors.white70, fontSize: 11, letterSpacing: 1)),
            const SizedBox(height: 4),
            Text(fullName(p), style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800)),
            Text('${voiceLabels[p['voice']] ?? 'Pupitre non défini'} • ${p['function_title'] ?? 'Choriste'}', style: const TextStyle(color: Colors.white70)),
            const SizedBox(height: 6),
            Text('ID : ${p['member_code']}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
          ])),
          if ((p['phone'] ?? '').toString().isNotEmpty)
  IconButton(
    onPressed: () async {
      final uri = Uri.parse('tel:${p['phone']}');
      if (await canLaunchUrl(uri)) await launchUrl(uri);
    },
    icon: const Icon(Icons.call, color: Colors.green, size: 28),
  ),
        ]),
      );
}

class MembersScreen extends StatefulWidget {
  const MembersScreen({super.key});
  @override
  State<MembersScreen> createState() => _MembersState();
}

class _MembersState extends State<MembersScreen> {
  String q = '';
  int version = 0;

  @override
  Widget build(BuildContext context) => Scaffold(
        floatingActionButton: AppSession.I.isDirection
            ? FloatingActionButton.extended(
                icon: const Icon(Icons.person_add),
                label: const Text('Ajouter'),
                onPressed: () => showDialog(
                    context: context,
                    builder: (ctx) => AlertDialog(
                          title: const Text('Ajouter un membre'),
                          content: const Text(
                              'Pour des raisons de sécurité, chaque choriste crée lui-même son compte (bouton « Créer un compte choriste » sur l\'écran de connexion) et confirme son e-mail.\n\nIl apparaît ensuite ici : ouvrez sa fiche pour définir son pupitre, sa fonction, son département et son statut.'),
                          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Compris'))],
                        )),
              )
            : null,
        body: Column(children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: TextField(
                decoration: const InputDecoration(prefixIcon: Icon(Icons.search), labelText: 'Rechercher (nom, téléphone, identifiant)'),
                onChanged: (v) => setState(() => q = v.toLowerCase())),
          ),
          Expanded(
            child: FutureView<List<Map<String, dynamic>>>(
              key: ValueKey(version),
              load: () async => rowsOf(await sb.from('profiles').select().order('last_name')),
              builder: (context, list, reload) {
                list.sort((a, b) => (b['status'] == 'pending' ? 1 : 0).compareTo(a['status'] == 'pending' ? 1 : 0));
                final f = list.where((p) => '${fullName(p)} ${p['phone'] ?? ''} ${p['member_code']}'.toLowerCase().contains(q)).toList();
                if (f.isEmpty) return emptyText('Aucun membre trouvé.');
                return RefreshIndicator(
                  onRefresh: () async => reload(),
                  child: ListView.builder(
                    itemCount: f.length,
                    itemBuilder: (c, i) {
                      final p = f[i];
                      return ListTile(
                        leading: Avatar(path: p['photo_path'], name: fullName(p)),
                        title: Text(fullName(p)),
                        subtitle: Text('${voiceLabels[p['voice']] ?? '—'} • ${p['function_title'] ?? roleLabels[p['role']]}'),
                        trailing: p['status'] == 'pending' && AppSession.I.isDirection
                            ? Row(mainAxisSize: MainAxisSize.min, children: [
                                IconButton(
                                    tooltip: 'Approuver',
                                    icon: const Icon(Icons.check_circle, color: Colors.green),
                                    onPressed: () async {
                                      try {
                                        await sb.from('profiles').update({'status': 'active'}).eq('id', p['id']);
                                        reload();
                                      } catch (e) {
                                        if (context.mounted) snack(context, errText(e), error: true);
                                      }
                                    }),
                                IconButton(
                                    tooltip: 'Refuser',
                                    icon: const Icon(Icons.cancel, color: Colors.red),
                                    onPressed: () async {
                                      if (!await confirmDialog(context, 'Refuser ${fullName(p)} ?')) return;
                                      try {
                                        await sb.from('profiles').update({'status': 'inactive'}).eq('id', p['id']);
                                        reload();
                                      } catch (e) {
                                        if (context.mounted) snack(context, errText(e), error: true);
                                      }
                                    }),
                              ])
                            : Chip(label: Text(statusLabels[p['status']] ?? '')),
                        onTap: () async {
                          final changed = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => MemberDetail(p)));
                          if (changed == true) reload();
                        },
                      );
                    },
                  ),
                );
              },
            ),
          ),
        ]),
      );
}

class MemberDetail extends StatefulWidget {
  final Map<String, dynamic> p;
  const MemberDetail(this.p, {super.key});
  @override
  State<MemberDetail> createState() => _MemberDetailState();
}

class _MemberDetailState extends State<MemberDetail> {
  late String? voice = widget.p['voice'];
  late String status = widget.p['status'];
  late String role = widget.p['role'];
  late bool treasurer = widget.p['is_treasurer'] == true;
  late String? dept = widget.p['department_id'];
  late final fn = TextEditingController(text: widget.p['function_title'] ?? '');
  late Future<List<Map<String, dynamic>>> deps = sb.from('departments').select('id,name').eq('is_active', true).then(rowsOf);

  Future<void> _save() async {
    try {
      final data = <String, dynamic>{
        'voice': (voice == null || voice!.isEmpty) ? null : voice,
        'function_title': fn.text.trim().isEmpty ? null : fn.text.trim(),
        'status': status,
        'department_id': (dept == null || dept!.isEmpty) ? null : dept,
      };
      if (AppSession.I.isAdmin) {
        data['role'] = role;
        data['is_treasurer'] = treasurer;
      }
      await sb.from('profiles').update(data).eq('id', widget.p['id']);
      if (!mounted) return;
      snack(context, 'Fiche mise à jour.');
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) snack(context, errText(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.p;
    final dir = AppSession.I.isDirection;
    return Scaffold(
      appBar: AppBar(title: Text(fullName(p))),
      body: ListView(children: [
        MemberCard(p),
        ListTile(leading: const Icon(Icons.phone), title: Text(p['phone'] ?? 'Non renseigné')),
        ListTile(leading: const Icon(Icons.email_outlined), title: Text(p['email'] ?? 'Non renseigné')),
        ListTile(leading: const Icon(Icons.calendar_today), title: Text('Inscrit le ${fmtDate(p['joined_at'], time: false)}')),
        if (dir)
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(children: [
              dropdown('Pupitre vocal', voice, {'': '— Non défini —', ...voiceLabels}, (v) => setState(() => voice = v)),
              field(fn, 'Fonction dans la chorale'),
              dropdown('Statut', status, statusLabels, (v) => setState(() => status = v ?? status)),
              FutureBuilder<List<Map<String, dynamic>>>(
                future: deps,
                builder: (c, s) => dropdown('Département', dept, {'': '— Aucun —', for (final d in s.data ?? []) d['id'] as String: d['name'] as String},
                    (v) => setState(() => dept = v)),
              ),
              if (AppSession.I.isAdmin) ...[
                dropdown('Rôle', role, roleLabels, (v) => setState(() => role = v ?? role)),
                SwitchListTile(title: const Text('Trésorier autorisé'), value: treasurer, onChanged: (v) => setState(() => treasurer = v)),
              ],
              const SizedBox(height: 8),
              SizedBox(width: double.infinity, child: FilledButton(onPressed: _save, child: const Text('Enregistrer'))),
            ]),
            ),
                          if (dir || AppSession.I.isAdmin)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: FilledButton.icon(
                    onPressed: () async {
                      final confirm = await showDialog<bool>(
                        context: context,
                        builder: (c) => AlertDialog(
                          title: const Text('Retirer ce membre ?'),
                          content: Text('${fullName(p)} ne pourra plus se connecter.'),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(c, false),
                              child: const Text('Annuler'),
                            ),
                            FilledButton(
                              onPressed: () => Navigator.pop(c, true),
                              style: FilledButton.styleFrom(backgroundColor: Colors.red),
                              child: const Text('Retirer'),
                            ),
                          ],
                        ),
                      );
                      if (confirm != true) return;
                      try {
                        await Supabase.instance.client.from('profiles').delete().eq('id', p['id']);
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Membre retire')));
                          Navigator.pop(context, true);
                        }
                      } catch (e) {
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Erreur : $e')));
                        }
                      }
                    },
                    icon: const Icon(Icons.person_remove),
                    label: const Text('Retirer ce membre'),
                    style: FilledButton.styleFrom(backgroundColor: Colors.red, minimumSize: const Size.fromHeight(52)),
                  ),
                ),
      ]),
    );
  }
}
