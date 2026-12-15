import 'package:common/common.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:home_feature/src/domain/entity/expense_category.dart';
import 'package:home_feature/src/ui/add_expense/expense_categories_cubit.dart';
import 'package:home_feature/src/ui/add_expense/expense_category_editor.dart';
import 'package:home_feature/src/ui/add_expense/expense_category_label.dart';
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
      final cubit = context.read<ExpenseCategoriesCubit>();
      final loaded = await cubit.loadCategories();
      if (!mounted || !loaded) return;

      var reopenMenu = true;
      while (mounted && reopenMenu) {
        final choice = await _showMenu(cubit.state.categories);
        if (!mounted) return;
        switch (choice) {
          case _CategorySelected(:final category):
            widget.onSelected(category);
            return;
          case _CategoryActionSelected(action: _CategoryAction.manage):
            await _showCategoryManager(cubit);
            return;
          case _CategoryActionSelected(action: _CategoryAction.add):
            final added = await _showCategoryEditor(cubit);
            final reloadFailed = cubit.state.error?.operation == ExpenseCategoriesOperation.load;
            reopenMenu = added && !reloadFailed;
          case null:
            return;
        }
      }
    } finally {
      _opening = false;
    }
  }

  Future<void> _showCategoryManager(ExpenseCategoriesCubit cubit) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      enableDrag: false,
      isDismissible: false,
      useSafeArea: true,
      builder: (_) => ExpenseCategoryManager(
        cubit: cubit,
        onRemoved: (id) {
          if (mounted && widget.selected?.id == id) widget.onSelected(null);
        },
      ),
    );
  }

  Future<bool> _showCategoryEditor(ExpenseCategoriesCubit cubit) async {
    final added = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => ExpenseCategoryEditor(cubit: cubit),
    );
    return added ?? false;
  }

  Future<_CategoryMenuResult?> _showMenu(List<ExpenseCategory> categories) {
    final buttonBox = context.findRenderObject()! as RenderBox;
    final buttonSize = buttonBox.size;

    final overlay = Navigator.of(context).overlay!;
    final overlayBox = overlay.context.findRenderObject()! as RenderBox;

    final buttonBottomLeft = Offset(0, buttonSize.height);
    final origin = buttonBox.localToGlobal(buttonBottomLeft, ancestor: overlayBox);
    final anchor = Rect.fromLTWH(origin.dx, origin.dy, buttonSize.width, 0);
    return showMenu<_CategoryMenuResult>(
      context: context,
      semanticLabel: LocaleKeys.expenseCategory.tr(context: context),
      position: RelativeRect.fromSize(anchor, overlayBox.size),
      items: [
        PopupMenuItem(
          value: const _CategorySelected(null),
          child: Text(LocaleKeys.expenseCategoryNone.tr(context: context)),
        ),
        for (final category in categories)
          CheckedPopupMenuItem(
            value: _CategorySelected(category),
            checked: category.id == widget.selected?.id,
            child: Text('${category.emoji}  ${category.displayName(context)}'),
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
  Widget build(BuildContext context) {
    final categoryEmoji = widget.selected?.emoji ?? uncategorizedExpenseEmoji;

    return BlocListener<ExpenseCategoriesCubit, ExpenseCategoriesState>(
      listenWhen: (previous, current) {
        final errorChanged = previous.error != current.error;
        final isLoadError = current.error?.operation == ExpenseCategoriesOperation.load;
        return errorChanged && isLoadError;
      },
      listener: (context, _) {
        final message = LocaleKeys.expenseCategoriesFailed.tr(context: context);
        final snackBar = SnackBar(content: Text(message));
        ScaffoldMessenger.of(context).showSnackBar(snackBar);
      },
      child: IconButton.outlined(
        tooltip: LocaleKeys.expenseCategory.tr(context: context),
        onPressed: widget.enabled ? _open : null,
        icon: Text(categoryEmoji, style: context.texts.title),
      ),
    );
  }
}
