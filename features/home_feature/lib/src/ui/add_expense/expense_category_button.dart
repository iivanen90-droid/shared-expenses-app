import 'package:common/common.dart';
import 'package:core/core.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:home_feature/src/domain/entity/expense_category.dart';
import 'package:home_feature/src/domain/repository/expense_categories_repository.dart';
import 'package:home_feature/src/ui/add_expense/expense_category_editor.dart';
import 'package:home_feature/src/ui/add_expense/expense_category_manager.dart';
import 'package:ui_kit/ui_kit.dart';

enum _CategoryAction { add, manage }

sealed class _CategoryMenuResult {
  const _CategoryMenuResult();
}

final class _CategorySelected extends _CategoryMenuResult {
  const _CategorySelected(this.category);

  final ExpenseCategory? category;
}

final class _CategoryActionSelected extends _CategoryMenuResult {
  const _CategoryActionSelected(this.action);

  final _CategoryAction action;
}

class ExpenseCategoryButton extends StatefulWidget {
  const ExpenseCategoryButton({required this.selected, required this.enabled, required this.onSelected, super.key});

  final ExpenseCategory? selected;
  final bool enabled;
  final ValueChanged<ExpenseCategory?> onSelected;

  @override
  State<ExpenseCategoryButton> createState() => _ExpenseCategoryButtonState();
}

class _ExpenseCategoryButtonState extends State<ExpenseCategoryButton> {
  bool _opening = false;

  Future<void> _open() async {
    if (_opening) return;
    _opening = true;
    try {
      final repository = DependencyProvider.get<ExpenseCategoriesRepository>();
      while (mounted) {
        final categories = await repository.load();
        if (!mounted) return;
        final choice = await _showMenu(categories);
        if (!mounted) return;
        switch (choice) {
          case _CategorySelected(:final category):
            widget.onSelected(category);
            return;
          case _CategoryActionSelected(action: _CategoryAction.manage):
            await _showCategoryManager(categories, repository);
            return;
          case _CategoryActionSelected(action: _CategoryAction.add):
            final added = await _showCategoryEditor(repository);
            if (!added) return;
          case null:
            return;
        }
      }
    } on Object {
      if (mounted) {
        final message = LocaleKeys.expenseCategoriesFailed.tr(context: context);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
      }
    } finally {
      _opening = false;
    }
  }

  Future<void> _showCategoryManager(List<ExpenseCategory> categories, ExpenseCategoriesRepository repository) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      enableDrag: false,
      isDismissible: false,
      useSafeArea: true,
      builder: (_) => ExpenseCategoryManager(
        categories: categories,
        repository: repository,
        onRemoved: (id) {
          if (mounted && widget.selected?.id == id) widget.onSelected(null);
        },
      ),
    );
  }

  Future<bool> _showCategoryEditor(ExpenseCategoriesRepository repository) async {
    final added = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => ExpenseCategoryEditor(repository: repository),
    );
    return added == true;
  }

  Future<_CategoryMenuResult?> _showMenu(List<ExpenseCategory> categories) {
    final button = context.findRenderObject()! as RenderBox;
    final overlay = Navigator.of(context).overlay!.context.findRenderObject()! as RenderBox;
    final origin = button.localToGlobal(Offset(0, button.size.height), ancestor: overlay);
    final anchor = Rect.fromLTWH(origin.dx, origin.dy, button.size.width, 0);
    return showMenu<_CategoryMenuResult>(
      context: context,
      semanticLabel: LocaleKeys.expenseCategory.tr(context: context),
      position: RelativeRect.fromSize(anchor, overlay.size),
      items: [
        PopupMenuItem(
          value: const _CategorySelected(null),
          child: Text(LocaleKeys.expenseCategoryNone.tr(context: context)),
        ),
        for (final category in categories)
          CheckedPopupMenuItem(
            value: _CategorySelected(category),
            checked: category.id == widget.selected?.id,
            child: Text('${category.emoji}  ${expenseCategoryName(context, category)}'),
          ),
        const PopupMenuDivider(),
        PopupMenuItem(
          value: const _CategoryActionSelected(_CategoryAction.add),
          child: Text(LocaleKeys.expenseCategoryAdd.tr(context: context)),
        ),
        PopupMenuItem(
          value: const _CategoryActionSelected(_CategoryAction.manage),
          child: Text(LocaleKeys.expenseCategoryManage.tr(context: context)),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => IconButton.outlined(
    tooltip: LocaleKeys.expenseCategory.tr(context: context),
    onPressed: widget.enabled ? _open : null,
    icon: Text(widget.selected?.emoji ?? uncategorizedExpenseEmoji, style: context.texts.title),
  );
}
