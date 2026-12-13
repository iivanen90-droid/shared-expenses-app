import 'package:common/common.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:home_feature/src/domain/entity/expense_category.dart';
import 'package:home_feature/src/domain/repository/expense_categories_repository.dart';
import 'package:home_feature/src/ui/add_expense/expense_categories_cubit.dart';

String expenseCategoryName(BuildContext context, ExpenseCategory category) =>
    category.isBuiltIn ? category.name.tr(context: context) : category.name;

class ExpenseCategoryManager extends StatefulWidget {
  const ExpenseCategoryManager({required this.cubit, required this.onRemoved, super.key});

  final ExpenseCategoriesCubit cubit;
  final ValueChanged<int> onRemoved;

  @override
  State<ExpenseCategoryManager> createState() => _ExpenseCategoryManagerState();
}

class _ExpenseCategoryManagerState extends State<ExpenseCategoryManager> {
  bool _confirmingRemoval = false;

  Future<void> _reorder(int from, int to) async {
    if (_confirmingRemoval || widget.cubit.state.isBusy) return;
    await widget.cubit.reorderCategories(from, to);
  }

  Future<void> _remove(ExpenseCategory category) async {
    final cubit = widget.cubit;
    if (_confirmingRemoval || cubit.state.isBusy) return;
    var result = await cubit.removeCategory(category.id, confirmUsed: false);
    if (!mounted) return;

    if (result == CategoryRemovalResult.confirmationRequired) {
      setState(() => _confirmingRemoval = true);
      try {
        final confirmed = await _confirmRemoval(category);
        if (!mounted || !confirmed) return;
        result = await cubit.removeCategory(category.id, confirmUsed: true);
      } finally {
        if (mounted) setState(() => _confirmingRemoval = false);
      }
    }

    if (!mounted || result != CategoryRemovalResult.removed) return;
    widget.onRemoved(category.id);
  }

  Future<bool> _confirmRemoval(ExpenseCategory category) async {
    final name = expenseCategoryName(context, category);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(LocaleKeys.expenseCategoryRemove.tr(context: context)),
        content: Text(LocaleKeys.expenseCategoryRemoveUsed.tr(context: context, args: [name])),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(LocaleKeys.groupActionDelete.tr(context: context)),
          ),
        ],
      ),
    );
    return confirmed == true;
  }

  @override
  Widget build(BuildContext context) =>
      BlocBuilder<ExpenseCategoriesCubit, ExpenseCategoriesState>(bloc: widget.cubit, builder: _buildManager);

  Widget _buildManager(BuildContext context, ExpenseCategoriesState state) {
    final title = LocaleKeys.expenseCategoryManage.tr(context: context);
    final busy = state.isBusy || _confirmingRemoval;
    final operation = state.error?.operation;
    return PopScope(
      canPop: !busy,
      child: FractionallySizedBox(
        heightFactor: 0.85,
        child: Column(
          children: [
            ListTile(
              title: Text(title, style: Theme.of(context).textTheme.titleLarge),
              trailing: IconButton(
                onPressed: busy ? null : () => Navigator.pop(context),
                icon: const Icon(Icons.close),
                tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
              ),
            ),
            if (busy) const LinearProgressIndicator(),
            if (operation == ExpenseCategoriesOperation.reorder || operation == ExpenseCategoriesOperation.remove)
              Text(LocaleKeys.expenseCategoriesFailed.tr(context: context)),
            ListTile(
              leading: const Text(uncategorizedExpenseEmoji),
              title: Text(LocaleKeys.expenseCategoryNone.tr(context: context)),
            ),
            Expanded(
              child: ReorderableListView.builder(
                buildDefaultDragHandles: false,
                itemCount: state.categories.length,
                onReorderItem: _reorder,
                itemBuilder: (context, index) {
                  final category = state.categories[index];
                  return ListTile(
                    key: ValueKey(category.id),
                    leading: Text(category.emoji),
                    title: Text(expenseCategoryName(context, category)),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          onPressed: busy ? null : () => _remove(category),
                          icon: const Icon(Icons.delete_outline),
                          tooltip: LocaleKeys.expenseCategoryRemove.tr(context: context),
                        ),
                        ReorderableDragStartListener(
                          enabled: !busy,
                          index: index,
                          child: const Padding(padding: EdgeInsets.all(12), child: Icon(Icons.drag_handle)),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
