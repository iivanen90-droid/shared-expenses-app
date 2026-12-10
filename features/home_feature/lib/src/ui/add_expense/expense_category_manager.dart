import 'package:common/common.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:home_feature/src/domain/entity/expense_category.dart';
import 'package:home_feature/src/domain/repository/expense_categories_repository.dart';

String expenseCategoryName(BuildContext context, ExpenseCategory category) =>
    category.isBuiltIn ? category.name.tr(context: context) : category.name;

class ExpenseCategoryManager extends StatefulWidget {
  const ExpenseCategoryManager({
    required this.categories,
    required this.repository,
    required this.onRemoved,
    super.key,
  });

  final List<ExpenseCategory> categories;
  final ExpenseCategoriesRepository repository;
  final ValueChanged<int> onRemoved;

  @override
  State<ExpenseCategoryManager> createState() => _ExpenseCategoryManagerState();
}

class _ExpenseCategoryManagerState extends State<ExpenseCategoryManager> {
  late List<ExpenseCategory> _categories = [...widget.categories];
  bool _busy = false;
  bool _failed = false;

  Future<void> _update(Future<void> Function() change) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _failed = false;
    });
    try {
      await change();
    } on Object {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _reorder(int from, int to) => _update(() async {
    final reordered = [..._categories];
    final category = reordered.removeAt(from);
    reordered.insert(to, category);
    await widget.repository.reorder([for (final item in reordered) item.id]);
    if (mounted) setState(() => _categories = reordered);
  });

  Future<void> _remove(ExpenseCategory category) => _update(() async {
    final repository = widget.repository;
    var result = await repository.remove(category.id, confirmUsed: false);
    if (!mounted) return;

    if (result == CategoryRemovalResult.confirmationRequired) {
      final confirmed = await _confirmRemoval(category);
      if (!mounted || !confirmed) return;
      result = await repository.remove(category.id, confirmUsed: true);
    }

    if (!mounted || result != CategoryRemovalResult.removed) return;
    widget.onRemoved(category.id);
    setState(() => _categories.removeWhere((item) => item.id == category.id));
  });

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
  Widget build(BuildContext context) {
    final title = LocaleKeys.expenseCategoryManage.tr(context: context);
    return PopScope(
      canPop: !_busy,
      child: FractionallySizedBox(
        heightFactor: 0.85,
        child: Column(
          children: [
            ListTile(
              title: Text(title, style: Theme.of(context).textTheme.titleLarge),
              trailing: IconButton(
                onPressed: _busy ? null : () => Navigator.pop(context),
                icon: const Icon(Icons.close),
                tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
              ),
            ),
            if (_busy) const LinearProgressIndicator(),
            if (_failed) Text(LocaleKeys.expenseCategoriesFailed.tr(context: context)),
            ListTile(
              leading: const Text(uncategorizedExpenseEmoji),
              title: Text(LocaleKeys.expenseCategoryNone.tr(context: context)),
            ),
            Expanded(
              child: ReorderableListView.builder(
                buildDefaultDragHandles: false,
                itemCount: _categories.length,
                onReorderItem: _reorder,
                itemBuilder: (context, index) {
                  final category = _categories[index];
                  return ListTile(
                    key: ValueKey(category.id),
                    leading: Text(category.emoji),
                    title: Text(expenseCategoryName(context, category)),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          onPressed: _busy ? null : () => _remove(category),
                          icon: const Icon(Icons.delete_outline),
                          tooltip: LocaleKeys.expenseCategoryRemove.tr(context: context),
                        ),
                        ReorderableDragStartListener(
                          enabled: !_busy,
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
