import 'package:flutter_test/flutter_test.dart';
import 'package:trompette_celeste_app/core/finance_utils.dart';

void main() {
  test('paidByDue soustrait les annulations', () {
    final paid = paidByDue([
      {'due_id': 'a', 'amount': 1000, 'reversal_of': null},
      {'due_id': 'a', 'amount': 400, 'reversal_of': 'x'},
      {'due_id': 'b', 'amount': 50, 'reversal_of': null},
    ]);
    expect(paid['a'], 600);
    expect(paid['b'], 50);
  });
}
