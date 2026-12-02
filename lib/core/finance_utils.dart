import 'labels.dart';

/// Montant payé par dette (les écritures d'annulation soustraient).
Map<String, num> paidByDue(List<Map<String, dynamic>> txs) {
  final m = <String, num>{};
  for (final t in txs) {
    final id = t['due_id'];
    if (id == null) continue;
    final a = n(t['amount']);
    m['$id'] = (m['$id'] ?? 0) + (t['reversal_of'] == null ? a : -a);
  }
  return m;
}
