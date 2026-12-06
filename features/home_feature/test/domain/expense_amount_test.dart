import 'package:flutter_test/flutter_test.dart';
import 'package:home_feature/src/domain/entity/expense_amount.dart';

void main() {
  test('expense amounts use only whole minor units in the group currency', () {
    expect(parseExpenseAmount(' 12,34 ', 2), 1234);
    expect(parseExpenseAmount('12.3', 2), 1230);
    expect(parseExpenseAmount('12.345', 3), 12345);
    expect(parseExpenseAmount('100', 0), 100);
    expect(parseExpenseAmount('100.1', 0), isNull);
    for (final invalid in ['', '-1', '0.00', '1.001', '1,2.3', '1e2', '9999999999999999999999']) {
      expect(parseExpenseAmount(invalid, 2), isNull, reason: invalid);
    }
  });

  test('selected participants receive the full sum in their group order', () {
    expect(equalExpenseShares(10000, 3), [3334, 3333, 3333]);
    expect(equalExpenseShares(2, 3), [1, 1, 0]);
    expect(equalExpenseShares(10000, 1), [10000]);
    expect(equalExpenseShares(10000, 0), isEmpty);
  });
}
