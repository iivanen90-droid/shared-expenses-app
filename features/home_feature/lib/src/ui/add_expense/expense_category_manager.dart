import 'package:common/common.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:home_feature/src/domain/entity/expense_category.dart';
import 'package:home_feature/src/ui/add_expense/expense_categories_cubit.dart';
import 'package:home_feature/src/ui/add_expense/expense_category_label.dart';

class ExpenseCategoryManager extends StatelessWidget {
  const ExpenseCategoryManager({required this.cubit, required this.onRemoved, super.key});

  final ExpenseCategoriesCubit cubit;
  final ValueChanged<int> onRemoved;

  Future<void> _onRemovalStateChanged(BuildContext context, ExpenseCategoriesState state) async {
    final removedCategoryId = state.removedCategoryId;
    if (removedCategoryId != null) {
      onRemoved(removedCategoryId);
      return;
    }

    final category = state.pendingRemoval;
    if (category == null) return;

    final confirmed = await _confirmRemoval(context, category);
    await cubit.answerRemovalConfirmation(confirmed: context.mounted && confirmed);
  }

  Future<bool> _confirmRemoval(BuildContext context, ExpenseCategory category) async {
    final name = category.displayName(context);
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
  Widget build(BuildContext context) => BlocConsumer<ExpenseCategoriesCubit, ExpenseCategoriesState>(
    bloc: cubit,
    listenWhen: (_, state) => state.pendingRemoval != null || state.removedCategoryId != null,
    listener: _onRemovalStateChanged,
    builder: _buildManager,
  );

  Widget _buildManager(BuildContext context, ExpenseCategoriesState state) {
    final title = LocaleKeys.expenseCategoryManage.tr(context: context);
    final busy = state.isInteractionBlocked;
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
                onReorderItem: cubit.reorderCategories,
                itemBuilder: (context, index) {
                  final category = state.categories[index];
                  return ListTile(
                    key: ValueKey(category.id),
                    leading: Text(category.emoji),
                    title: Text(category.displayName(context)),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          onPressed: busy ? null : () => cubit.requestRemoval(category),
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
