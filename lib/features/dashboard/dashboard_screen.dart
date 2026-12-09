import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import '../../core/app_session.dart';
import '../../core/finance_utils.dart';
import '../../core/labels.dart';
import '../../core/ui.dart';

class StatCard extends StatelessWidget {
  final String label, value;
  final IconData icon;
  const StatCard(this.label, this.value, this.icon, {super.key});
  @override
  Widget build(BuildContext context) => SizedBox(
        width: 160,
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(icon, color: Theme.of(context).colorScheme.primary),
              const SizedBox(height: 8),
              Text(value, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
              Text(label, style: const TextStyle(fontSize: 12)),
            ]),
          ),
        ),
      );
}

class DashboardScreen extends StatelessWidget {
  const DashboardScreen({super.key});

  Future<Map<String, dynamic>> _load() async {
    final s = AppSession.I;
    final att = rowsOf(await sb.from('attendances').select('status').eq('member_id', s.uid));
    final dues = rowsOf(await sb.from('dues').select('id,amount_due,currency_code').eq('member_id', s.uid));
    final txs = rowsOf(await sb.from('transactions').select('due_id,amount,reversal_of').eq('member_id', s.uid).not('due_id', 'is', null));
    final events = rowsOf(await sb
        .from('events')
        .select()
        .gte('starts_at', DateTime.now().toUtc().toIso8601String())
        .order('starts_at')
        .limit(5));
    Map<String, dynamic>? stats;
    if (true) {
      final r = await sb.rpc('dashboard_stats');
      if (r != null) stats = Map<String, dynamic>.from(r as Map);
    }
    final allPaid = rowsOf(await sb.from('transactions').select('member_id,amount,currency_code,created_at').order('created_at', ascending: false).limit(50));
final profs = rowsOf(await sb.from('profiles').select('id,first_name, last_name'));
    return {'att': att, 'dues': dues, 'txs': txs, 'events': events, 'stats': stats, 'allPaid': allPaid, 'profs': profs};
  }

  @override
  Widget build(BuildContext context) {
    final p = AppSession.I.profile!;
    return FutureView<Map<String, dynamic>>(
      load: _load,
      builder: (context, d, reload) {
        final att = d['att'] as List<Map<String, dynamic>>;
        int c(String st) => att.where((a) => a['status'] == st).length;
        final paid = paidByDue(d['txs'] as List<Map<String, dynamic>>);
        final owed = <String, num>{};
        for (final du in d['dues'] as List<Map<String, dynamic>>) {
          final rem = n(du['amount_due']) - (paid['${du['id']}'] ?? 0);
          if (rem > 0) owed['${du['currency_code']}'] = (owed['${du['currency_code']}'] ?? 0) + rem;
        }
        final stats = d['stats'] as Map<String, dynamic>?;
        final events = d['events'] as List<Map<String, dynamic>>;
        return RefreshIndicator(
          onRefresh: () async => reload(),
          child: ListView(padding: const EdgeInsets.only(bottom: 24), children: [
            Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                child: Text('Bonjour ${p['first_name']} 👋', style: Theme.of(context).textTheme.headlineSmall)),
            sectionTitle(context, 'Ma situation'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Wrap(children: [
                StatCard('Présences', '${c('present')}', Icons.check_circle_outline),
                StatCard('Retards', '${c('late')}', Icons.schedule),
                StatCard('Absences', '${c('absent')}', Icons.cancel_outlined),
                StatCard('Reste à payer', owed.isEmpty ? '0' : owed.entries.map((e) => money(e.value, e.key)).join('\n'), Icons.payments_outlined),
              ]),
            ),
            if (stats != null) ..._adminStats(context, stats),
            sectionTitle(context, 'Ceux qui ont déjà payé'),
if ((d['allPaid'] as List? ?? []).isEmpty)
  emptyText('Aucun paiement pour le moment.')
else
  ...(d['allPaid'] as List).map((t) {
    final m = t as Map;
    final profs = d['profs'] as List? ?? [];
    String name = 'Membre';
    for (final p in profs) {
      if ((p as Map)['id'].toString() == m['member_id'].toString()) name = ((p['first_name'] ?? '') + ' ' + (p['last_name'] ?? '')).toString().trim();
    }
    final date = (m['created_at'] ?? '').toString().length >= 10 ? (m['created_at'] as String).substring(0, 10) : '';
    return ListTile(
      leading: const Icon(Icons.check_circle, color: Colors.green),
      title: Text(name),
      subtitle: Text(date),
      trailing: Text('${m['amount']} ${m['currency_code'] ?? ''}'),
    );
  }),
            sectionTitle(context, 'Prochains événements'),
            if (events.isEmpty) emptyText('Aucun événement à venir.'),
            for (final e in events)
              ListTile(
                leading: const Icon(Icons.event),
                title: Text('${e['title']}'),
                subtitle: Text('${eventKindLabels[e['kind']]} • ${fmtDate(e['starts_at'])}${e['location'] != null ? ' • ${e['location']}' : ''}'),
              ),
          ]),
        );
      },
    );
  }

  List<Widget> _adminStats(BuildContext context, Map<String, dynamic> s) {
    final voices = Map<String, dynamic>.from(s['voices'] ?? {});
    final att = Map<String, dynamic>.from(s['attendance'] ?? {});
    final tot = att.values.fold<num>(0, (a, b) => a + n(b));
    final rate = tot == 0 ? 0 : ((n(att['present'] ?? 0) + n(att['late'] ?? 0)) / tot * 100);
    final fin = s['finance'] == null ? null : Map<String, dynamic>.from(s['finance']);
    const colors = [Color(0xFF0B2A5B), Color(0xFF3F6FD1), Color(0xFF6C93E0), Color(0xFF9DB6EA)];
    final voiceKeys = voices.keys.toList();
    return [
      sectionTitle(context, 'Vue d\'ensemble de la chorale'),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Wrap(children: [
          StatCard('Membres', '${s['members_total']}', Icons.groups),
          StatCard('Membres actifs', '${s['members_active']}', Icons.verified_user_outlined),
          StatCard('Taux de présence', '${rate.toStringAsFixed(0)} %', Icons.percent),
          StatCard('Absences', '${att['absent'] ?? 0}', Icons.person_off_outlined),
          StatCard('Retards', '${att['late'] ?? 0}', Icons.timer_outlined),
          StatCard('Événements', '${s['events_count']}', Icons.event_available_outlined),
        ]),
      ),
      sectionTitle(context, 'Répartition des pupitres'),
      if (voiceKeys.isEmpty)
        emptyText('Aucun pupitre renseigné.')
      else
        SizedBox(
          height: 200,
          child: Row(children: [
            Expanded(
              child: PieChart(PieChartData(sections: [
                for (var i = 0; i < voiceKeys.length; i++)
                  PieChartSectionData(
                      value: n(voices[voiceKeys[i]]).toDouble(),
                      color: colors[i % colors.length],
                      title: '${voices[voiceKeys[i]]}',
                      radius: 55,
                      titleStyle: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
              ])),
            ),
            Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
              for (var i = 0; i < voiceKeys.length; i++)
                Row(children: [
                  Container(width: 12, height: 12, color: colors[i % colors.length]),
                  const SizedBox(width: 6),
                  Text(voiceLabels[voiceKeys[i]] ?? voiceKeys[i]),
                ]),
            ]),
            const SizedBox(width: 16),
          ]),
        ),
      if (fin != null && fin.isNotEmpty) ...[
        sectionTitle(context, 'Finances (recettes / dépenses)'),
        SizedBox(
          height: 200,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: BarChart(BarChartData(
              barGroups: [
                for (var i = 0; i < fin.keys.length; i++)
                  BarChartGroupData(x: i, barRods: [
                    BarChartRodData(toY: n(fin[fin.keys.elementAt(i)]['income'] ?? 0).toDouble(), color: Colors.green, width: 18),
                    BarChartRodData(toY: n(fin[fin.keys.elementAt(i)]['expense'] ?? 0).toDouble(), color: Colors.red, width: 18),
                  ])
              ],
              titlesData: FlTitlesData(
                topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                leftTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                bottomTitles: AxisTitles(
                    sideTitles: SideTitles(showTitles: true, getTitlesWidget: (v, m) => Text(fin.keys.elementAt(v.toInt())))),
              ),
            )),
          ),
        ),
        for (final e in fin.entries)
          ListTile(
            dense: true,
            title: Text('${e.key} : recettes ${money(n(e.value['income'] ?? 0), e.key)}  •  dépenses ${money(n(e.value['expense'] ?? 0), e.key)}'),
          ),
      ],
    ];
  }
}
