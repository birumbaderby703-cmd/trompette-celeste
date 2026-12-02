import 'package:flutter/material.dart';
import '../../core/app_session.dart';
import '../../core/labels.dart';
import '../../core/ui.dart';

class NotificationsScreen extends StatelessWidget {
  const NotificationsScreen({super.key});
  @override
  Widget build(BuildContext context) => const TabsPage({'Notifications': _NotifList(), 'Préférences': _Prefs()});
}

class _NotifList extends StatefulWidget {
  const _NotifList();
  @override
  State<_NotifList> createState() => _NotifListState();
}

class _NotifListState extends State<_NotifList> {
  int v = 0;
  @override
  Widget build(BuildContext context) => FutureView<List<Map<String, dynamic>>>(
        key: ValueKey(v),
        load: () async => rowsOf(await sb.from('notifications').select().eq('user_id', AppSession.I.uid).order('created_at', ascending: false).limit(100)),
        builder: (c, list, reload) => list.isEmpty
            ? emptyText('Aucune notification.')
            : RefreshIndicator(
                onRefresh: () async => reload(),
                child: ListView(children: [
                  Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                          onPressed: () async {
                            await sb.from('notifications').update({'is_read': true}).eq('user_id', AppSession.I.uid);
                            if (mounted) setState(() => v++);
                          },
                          child: const Text('Tout marquer comme lu'))),
                  for (final n2 in list)
                    ListTile(
                      leading: Icon(n2['kind'] == 'urgent' ? Icons.warning_amber_rounded : Icons.notifications_outlined, color: n2['kind'] == 'urgent' ? Colors.red : null),
                      title: Text('${n2['title']}', style: TextStyle(fontWeight: n2['is_read'] == true ? FontWeight.normal : FontWeight.bold)),
                      subtitle: Text('${n2['body'] ?? ''}\n${fmtDate(n2['created_at'])}'),
                      isThreeLine: true,
                      onTap: () async {
                        await sb.from('notifications').update({'is_read': true}).eq('id', n2['id']);
                        if (mounted) setState(() => v++);
                      },
                    ),
                ]),
              ),
      );
}

class _Prefs extends StatefulWidget {
  const _Prefs();
  @override
  State<_Prefs> createState() => _PrefsState();
}

class _PrefsState extends State<_Prefs> {
  static const keys = {
    'rehearsals': 'Répétitions',
    'concerts': 'Concerts',
    'finance': 'Contributions',
    'announcements': 'Annonces',
    'songs': 'Nouveaux chants',
  };

  @override
  Widget build(BuildContext context) => FutureView<Map<String, dynamic>>(
        load: () async => (await sb.from('notification_prefs').select().eq('user_id', AppSession.I.uid).maybeSingle()) ?? {},
        builder: (c, p, reload) => StatefulBuilder(
          builder: (c, set) => ListView(children: [
            const Padding(padding: EdgeInsets.all(16), child: Text('Choisissez les notifications que vous souhaitez recevoir. Les annonces urgentes sont toujours envoyées.')),
            for (final e in keys.entries)
              SwitchListTile(
                title: Text(e.value),
                value: p[e.key] ?? true,
                onChanged: (v) async {
                  set(() => p[e.key] = v);
                  try {
                    await sb.from('notification_prefs').upsert({'user_id': AppSession.I.uid, e.key: v});
                  } catch (x) {
                    if (c.mounted) snack(c, errText(x), error: true);
                  }
                },
              ),
          ]),
        ),
      );
}
