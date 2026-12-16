import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/widgets.dart';
import 'package:home_feature/src/domain/entity/expense_category.dart';

extension ExpenseCategoryLabel on ExpenseCategory {
  String displayName(BuildContext context) {
    if (isBuiltIn) return name.tr(context: context);
    return name;
  }
}
