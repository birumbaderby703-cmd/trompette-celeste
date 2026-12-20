import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import '../../core/app_session.dart';
import '../../core/finance_utils.dart';
import '../../core/labels.dart';
import '../../core/pdf_export.dart';
import '../../core/ui.dart';

class FinanceScreen extends StatelessWidget {
  const FinanceScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final t = AppSession.I.canEditFinance ;
    return TabsPage({
      'Ma situation': const _MyFinance(),
       'Transactions': const _TxList(),
       'Dettes': const _DuesAdmin(),
       'Rapports': const _Reports(),
    });
  }
}

Future<void> _receipt(Map<String, dynamic> t, String who) => exportTablePdf(
      title: 'Recu n° ${t['receipt_no']}',
      headers: ['Champ', 'Valeur'],
      data: [
        ['Date', fmtDate(t['created_at'])],
        ['Membre', who],
        ['Type', '${txCatLabels[t['category']]}'],
        ['Sens', t['direction'] == 'income' ? 'Recette' : 'Depense'],
        ['Montant', money(n(t['amount']), t['currency_code'])],
        ['Description', '${t['description'] ?? '-'}'],
        if (t['reversal_of'] != null) ['Annulation', 'Motif : ${t['reason']}'],
      ],
    );

class _MyFinance extends StatelessWidget {
  const _MyFinance();
  @override
  Widget build(BuildContext context) => FutureView<Map<String, dynamic>>(
        load: () async {
          final uid = AppSession.I.uid;
          return {
            'dues': rowsOf(await sb.from('dues').select().eq('member_id', uid).order('created_at', ascending: false)),
            'txs': rowsOf(await sb.from('transactions').select().eq('member_id', uid).order('created_at', ascending: false)),
          };
        },
        builder: (c, d, reload) {
          final dues = d['dues'] as List<Map<String, dynamic>>;
          final txs = d['txs'] as List<Map<String, dynamic>>;
          final paid = paidByDue(txs);
          final owed = <String, num>{};
          for (final du in dues) {
            final rem = n(du['amount_due']) - (paid['${du['id']}'] ?? 0);
            if (rem > 0) owed['${du['currency_code']}'] = (owed['${du['currency_code']}'] ?? 0) + rem;
          }
          return RefreshIndicator(
            onRefresh: () async => reload(),
            child: ListView(children: [
              Card(
                margin: const EdgeInsets.all(16),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Text('Reste à payer'),
                    Text(owed.isEmpty ? 'Rien à payer ✔' : owed.entries.map((e) => money(e.value, e.key)).join('  •  '),
                        style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
                  ]),
                ),
              ),
              sectionTitle(c, 'Mes contributions'),
              if (dues.isEmpty) emptyText('Aucune contribution demandée.'),
              for (final du in dues)
                ListTile(
                  title: Text('${du['label']}'),
                  subtitle: Text('${txCatLabels[du['category']]} • Échéance : ${fmtDate(du['due_date'], time: false)}'),
                  trailing: Text(
                      'Reste ${money(n(du['amount_due']) - (paid['${du['id']}'] ?? 0), du['currency_code'])}\nsur ${money(n(du['amount_due']), du['currency_code'])}',
                      textAlign: TextAlign.right,
                      style: const TextStyle(fontSize: 12)),
                ),
              sectionTitle(c, 'Mes paiements'),
              if (txs.isEmpty) emptyText('Aucun paiement enregistré.'),
              for (final t in txs)
                ListTile(
                  leading: Icon(t['reversal_of'] != null ? Icons.undo : Icons.receipt_long),
                  title: Text('${txCatLabels[t['category']]} — ${t['reversal_of'] != null ? '-' : ''}${money(n(t['amount']), t['currency_code'])}'),
                  subtitle: Text('Reçu n° ${t['receipt_no']} • ${fmtDate(t['created_at'])}${t['reversal_of'] != null ? ' • ANNULATION' : ''}'),
                  trailing: const Icon(Icons.picture_as_pdf),
                  onTap: () => _receipt(t, fullName(AppSession.I.profile)),
                ),
            ]),
          );
        },
      );
}

class _TxList extends StatefulWidget {
  const _TxList();
  @override
  State<_TxList> createState() => _TxListState();
}

class _TxListState extends State<_TxList> {
  int v = 0;

  Future<void> _open(Widget dialog) async {
    final ok = await showDialog<bool>(context: context, builder: (_) => dialog);
    if (ok == true && mounted) setState(() => v++);
  }

  Future<void> _reverse(Map<String, dynamic> t) async {
    final reason = TextEditingController();
    final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
              title: Text('Corriger le reçu n° ${t['receipt_no']}'),
              content: Column(mainAxisSize: MainAxisSize.min, children: [
                const Text('La transaction d\'origine reste visible. Une écriture d\'annulation tracée sera ajoutée.'),
                const SizedBox(height: 12),
                field(reason, 'Motif de la correction (obligatoire)', lines: 2),
              ]),
              actions: [
                TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
                FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Annuler la transaction')),
              ],
            ));
    if (ok != true) return;
    if (reason.text.trim().length < 4) return snack(context, 'Motif trop court.', error: true);
    try {
      await sb.from('transactions').insert({
        'direction': t['direction'],
        'category': t['category'],
        'member_id': t['member_id'],
        'due_id': t['due_id'],
        'amount': t['amount'],
        'currency_code': t['currency_code'],
        'description': 'Annulation du reçu n° ${t['receipt_no']}',
        'reversal_of': t['id'],
        'reason': reason.text.trim(),
        'created_by': AppSession.I.uid,
      });
      if (mounted) setState(() => v++);
    } catch (e) {
      if (mounted) snack(context, errText(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        floatingActionButton: !AppSession.I.isTreasurer ? null : Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.end, children: [
          FloatingActionButton.extended(
              heroTag: 'exp', onPressed: () => _open(const _TxDialog(expense: true)), icon: const Icon(Icons.remove), label: const Text('Dépense')),
          const SizedBox(height: 8),
          FloatingActionButton.extended(
              heroTag: 'pay', onPressed: () => _open(const _TxDialog(expense: false)), icon: const Icon(Icons.add), label: const Text('Paiement')),
        ]),
        body: FutureView<List<Map<String, dynamic>>>(
          key: ValueKey(v),
          load: () async => rowsOf(await sb.from('transactions').select('*,profiles(first_name,last_name)').order('created_at', ascending: false).limit(300)),
          builder: (c, list, reload) {
            final reversed = {for (final t in list) if (t['reversal_of'] != null) '${t['reversal_of']}'};
            if (list.isEmpty) return emptyText('Aucune transaction.');
            return ListView(padding: const EdgeInsets.only(bottom: 140), children: [
              for (final t in list)
                ListTile(
                  leading: Icon(t['direction'] == 'income' ? Icons.arrow_downward : Icons.arrow_upward,
                      color: t['direction'] == 'income' ? Colors.green : Colors.red),
                  title: Text(
                      '${t['reversal_of'] != null ? 'ANNULATION • ' : ''}${txCatLabels[t['category']]} — ${money(n(t['amount']), t['currency_code'])}',
                      style: TextStyle(decoration: reversed.contains('${t['id']}') ? TextDecoration.lineThrough : null)),
                  subtitle: Text('Reçu n° ${t['receipt_no']} • ${fmtDate(t['created_at'])} • ${t['profiles'] != null ? fullName(t['profiles']) : (t['description'] ?? '')}'),
                  trailing: PopupMenuButton<String>(
                    onSelected: (a) {
                      if (a == 'pdf') _receipt(t, t['profiles'] != null ? fullName(t['profiles']) : '-');
                      if (a == 'rev') _reverse(t);
                    },
                    itemBuilder: (_) => [
                      const PopupMenuItem(value: 'pdf', child: Text('Reçu PDF')),
                      if (t['reversal_of'] == null && !reversed.contains('${t['id']}')) const PopupMenuItem(value: 'rev', child: Text('Corriger / annuler')),
                    ],
                  ),
                ),
            ]);
          },
        ),
      );
}

class _TxDialog extends StatefulWidget {
  final bool expense;
  const _TxDialog({required this.expense});
  @override
  State<_TxDialog> createState() => _TxDialogState();
}

class _TxDialogState extends State<_TxDialog> {
  final amount = TextEditingController(), desc = TextEditingController();
  String? member, category, due;
  String cur = 'BIF';
  List<Map<String, dynamic>> members = [], dues = [];
  Map<String, String> curs = {'BIF': 'BIF (FBU)'};
  bool saving = false;

  @override
  void initState() {
    super.initState();
    category = widget.expense ? 'expense' : 'monthly_due';
    _init();
  }

  Future<void> _init() async {
    cur = await defaultCurrency();
    curs = await currencyMap();
    if (!widget.expense) {
      members = rowsOf(await sb.from('profiles').select('id,first_name,last_name').eq('status', 'active').order('last_name'));
    }
    if (mounted) setState(() {});
  }

  Future<void> _loadDues(String id) async {
    dues = rowsOf(await sb.from('dues').select('id,label,amount_due,currency_code').eq('member_id', id));
    if (mounted) setState(() {});
  }

  Future<void> _save() async {
    final a = num.tryParse(amount.text.replaceAll(',', '.'));
    if (a == null || a <= 0) return snack(context, 'Montant invalide.', error: true);
    if (!widget.expense && member == null) return snack(context, 'Choisissez un membre.', error: true);
    if (widget.expense && desc.text.trim().isEmpty) return snack(context, 'Décrivez la dépense.', error: true);
    setState(() => saving = true);
    try {
      await sb.from('transactions').insert({
        'direction': (due != null && due!.isNotEmpty) ? 'income' : (widget.expense ? 'expense' : 'income'),
        'category': (due != null && due!.isNotEmpty) ? 'monthly_due' : category,
        'member_id': (due != null && due!.isNotEmpty) ? member : (widget.expense ? null : member),
        'due_id': (due == null || due!.isEmpty) ? null : due,
        'amount': a,
        'currency_code': cur,
        'description': desc.text.trim().isEmpty ? null : desc.text.trim(),
        'created_by': AppSession.I.uid,
      });
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        snack(context, errText(e), error: true);
        setState(() => saving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.expense ? 'Nouvelle dépense' : 'Enregistrer un paiement'),
        content: SingleChildScrollView(
          child: Column(children: [
            if (!widget.expense) ...[
              dropdown('Membre', member, {for (final m in members) m['id'] as String: fullName(m)}, (v) {
                setState(() {
                  member = v;
                  due = null;
                });
                if (v != null) _loadDues(v);
              }),
              dropdown('Type', category, {for (final k in incomeCats) k: txCatLabels[k]!}, (v) => setState(() => category = v)),
              if (dues.isNotEmpty)
                dropdown('Lier à une dette (facultatif)', due, {'': '— Aucune —', for (final d in dues) d['id'] as String: '${d['label']} (${money(n(d['amount_due']), d['currency_code'])})'},
                    (v) => setState(() => due = v)),
            ],
            field(amount, 'Montant', type: TextInputType.number),
            dropdown('Devise', cur, curs, (v) => setState(() => cur = v ?? cur)),
            field(desc, widget.expense ? 'Description (obligatoire)' : 'Note (facultatif)', lines: 2),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Annuler')),
          FilledButton(onPressed: saving ? null : _save, child: const Text('Valider')),
        ],
      );
}

class _DuesAdmin extends StatefulWidget {
  const _DuesAdmin();
  @override
  State<_DuesAdmin> createState() => _DuesAdminState();
}

class _DuesAdminState extends State<_DuesAdmin> {
  int v = 0;

  Future<void> _create() async {
    final members = rowsOf(await sb.from('profiles').select('id,first_name,last_name').eq('status', 'active').order('last_name'));
    final curs = await currencyMap();
    String? member, category = 'monthly_due';
    String cur = await defaultCurrency();
    DateTime? date;
    final label = TextEditingController(), amount = TextEditingController();
    if (!mounted) return;
    final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(
            builder: (ctx, set) => AlertDialog(
                  title: const Text('Nouvelle dette / cotisation'),
                  content: SingleChildScrollView(
                      child: Column(children: [
                    dropdown('Membre', member, {for (final m in members) m['id'] as String: fullName(m)}, (x) => set(() => member = x)),
                    field(label, 'Libellé (ex. Cotisation mars)'),
                    dropdown('Type', category, {for (final k in incomeCats) k: txCatLabels[k]!}, (x) => set(() => category = x)),
                    field(amount, 'Montant', type: TextInputType.number),
                    dropdown('Devise', cur, curs, (x) => set(() => cur = x ?? cur)),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(date == null ? 'Échéance (facultatif)' : fmtDate(date!.toIso8601String(), time: false)),
                      trailing: const Icon(Icons.calendar_today),
                      onTap: () async {
                        final d = await showDatePicker(context: ctx, firstDate: DateTime(2020), lastDate: DateTime(2100), initialDate: DateTime.now());
                        if (d != null) set(() => date = d);
                      },
                    ),
                  ])),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
                    FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Créer')),
                  ],
                )));
    if (ok != true) return;
    final a = num.tryParse(amount.text.replaceAll(',', '.'));
    if (member == null || label.text.trim().isEmpty || a == null || a <= 0) return snack(context, 'Formulaire incomplet.', error: true);
    try {
      await sb.from('dues').insert({
        'member_id': member,
        'label': label.text.trim(),
        'category': category,
        'amount_due': a,
        'currency_code': cur,
        'due_date': date?.toIso8601String().substring(0, 10),
        'created_by': AppSession.I.uid,
      });
      if (mounted) setState(() => v++);
    } catch (e) {
      if (mounted) snack(context, errText(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        floatingActionButton: FloatingActionButton(onPressed: _create, child: const Icon(Icons.add)),
        body: FutureView<Map<String, dynamic>>(
          key: ValueKey(v),
          load: () async => {
            'dues': rowsOf(await sb.from('dues').select('*,profiles(first_name,last_name)').order('created_at', ascending: false).limit(300)),
            'txs': rowsOf(await sb.from('transactions').select('due_id,amount,reversal_of').not('due_id', 'is', null)),
          },
          builder: (c, d, reload) {
            final dues = d['dues'] as List<Map<String, dynamic>>;
            final paid = paidByDue(d['txs'] as List<Map<String, dynamic>>);
            if (dues.isEmpty) return emptyText('Aucune dette enregistrée.');
            return ListView(padding: const EdgeInsets.only(bottom: 80), children: [
              for (final du in dues)
                Builder(builder: (_) {
                  final rem = n(du['amount_due']) - (paid['${du['id']}'] ?? 0);
                  return ListTile(
                    leading: Icon(rem <= 0 ? Icons.check_circle : Icons.pending_outlined, color: rem <= 0 ? Colors.green : Colors.orange),
                    title: Text('${fullName(du['profiles'])} — ${du['label']}'),
                    subtitle: Text('Dû ${money(n(du['amount_due']), du['currency_code'])} • Échéance ${fmtDate(du['due_date'], time: false)}'),
                    trailing: Text(rem <= 0 ? 'Soldé' : 'Reste\n${money(rem, du['currency_code'])}', textAlign: TextAlign.right),
                  );
                }),
            ]);
          },
        ),
      );
}

class _Reports extends StatefulWidget {
  const _Reports();
  @override
  State<_Reports> createState() => _ReportsState();
}

class _ReportsState extends State<_Reports> {
  int year = DateTime.now().year;
  String cur = 'BIF';

  @override
  Widget build(BuildContext context) => FutureView<List<Map<String, dynamic>>>(
        key: ValueKey('$year'),
        load: () async => rowsOf(await sb
            .from('transactions')
            .select('direction,amount,reversal_of,created_at,currency_code')
            .gte('created_at', DateTime(year).toUtc().toIso8601String())
            .lt('created_at', DateTime(year + 1).toUtc().toIso8601String())),
        builder: (c, txs, reload) {
          final inc = List<double>.filled(12, 0), exp = List<double>.filled(12, 0);
          for (final t in txs.where((t) => t['currency_code'] == cur)) {
            final m = DateTime.parse('${t['created_at']}').toLocal().month - 1;
            final a = n(t['amount']).toDouble() * (t['reversal_of'] == null ? 1 : -1);
            if (t['direction'] == 'income') {
              inc[m] += a;
            } else {
              exp[m] += a;
            }
          }
          final ti = inc.fold<double>(0, (a, b) => a + b), te = exp.fold<double>(0, (a, b) => a + b);
          return ListView(padding: const EdgeInsets.all(12), children: [
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              IconButton(onPressed: () => setState(() => year--), icon: const Icon(Icons.chevron_left)),
              Text('Année $year', style: const TextStyle(fontWeight: FontWeight.bold)),
              IconButton(onPressed: () => setState(() => year++), icon: const Icon(Icons.chevron_right)),
              const SizedBox(width: 12),
              DropdownButton<String>(value: cur, items: const [DropdownMenuItem(value: 'BIF', child: Text('FBU')), DropdownMenuItem(value: 'USD', child: Text('USD'))], onChanged: (v) => setState(() => cur = v ?? cur)),
              IconButton(
                  tooltip: 'Rapport PDF',
                  icon: const Icon(Icons.picture_as_pdf),
                  onPressed: () => exportTablePdf(
                        title: 'Rapport financier $year ($cur)',
                        headers: ['Mois', 'Recettes', 'Depenses', 'Solde'],
                        data: [
                          for (var i = 0; i < 12; i++) ['${i + 1}', money(inc[i], cur), money(exp[i], cur), money(inc[i] - exp[i], cur)],
                          ['TOTAL', money(ti, cur), money(te, cur), money(ti - te, cur)],
                        ],
                      )),
            ]),
            Wrap(children: [
              Chip(label: Text('Recettes : ${money(ti, cur)}')),
              const SizedBox(width: 8),
              Chip(label: Text('Dépenses : ${money(te, cur)}')),
              const SizedBox(width: 8),
              Chip(label: Text('Solde : ${money(ti - te, cur)}')),
            ]),
            const SizedBox(height: 16),
            SizedBox(
              height: 240,
              child: BarChart(BarChartData(
                barGroups: [
                  for (var i = 0; i < 12; i++)
                    BarChartGroupData(x: i, barRods: [
                      BarChartRodData(toY: inc[i], color: Colors.green, width: 6),
                      BarChartRodData(toY: exp[i], color: Colors.red, width: 6),
                    ])
                ],
                titlesData: FlTitlesData(
                  topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  leftTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  bottomTitles: AxisTitles(sideTitles: SideTitles(showTitles: true, getTitlesWidget: (v, m) => Text('${v.toInt() + 1}', style: const TextStyle(fontSize: 11)))),
                ),
              )),
            ),
            const SizedBox(height: 8),
            const Text('Vert : recettes • Rouge : dépenses (par mois)', textAlign: TextAlign.center),
          ]);
        },
      );
}
