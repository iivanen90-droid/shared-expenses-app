import 'package:common/common.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:home_feature/src/domain/entity/group_expense.dart';
import 'package:home_feature/src/domain/entity/home_group.dart';
import 'package:home_feature/src/ui/group/group_expenses_list.dart';

class GroupDetailsContent extends StatefulWidget {
  const GroupDetailsContent({required this.group, required this.expenses, super.key});

  final HomeGroup group;
  final List<GroupExpense> expenses;

  @override
  State<GroupDetailsContent> createState() => _GroupDetailsContentState();
}

class _GroupDetailsContentState extends State<GroupDetailsContent> with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 2, vsync: this);
  bool _searching = false;
  String _query = '';

  void _toggleSearch() {
    if (!_searching) _tabs.animateTo(0);
    setState(() {
      _searching = !_searching;
      _query = '';
    });
  }

  void _showUnavailable() {
    final message = LocaleKeys.groupActionUnavailable.tr(context: context);

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      centerTitle: true,
      title: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ExcludeSemantics(child: Text(widget.group.emoji)),
          const SizedBox(width: 8),
          Flexible(child: Text(widget.group.name, maxLines: 1, overflow: TextOverflow.ellipsis)),
        ],
      ),
      actions: [
        IconButton(
          icon: Icon(_searching ? Icons.search_off : Icons.search),
          tooltip: (_searching ? LocaleKeys.groupExpenseSearchClose : LocaleKeys.groupExpenseSearch).tr(
            context: context,
          ),
          onPressed: _toggleSearch,
        ),
        PopupMenuButton<_GroupAction>(
          tooltip: LocaleKeys.groupActions.tr(context: context),
          onSelected: (_) => _showUnavailable(),
          itemBuilder: (context) => [
            for (final action in _GroupAction.values)
              PopupMenuItem(
                value: action,
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(action.icon),
                  title: Text(action.label.tr(context: context)),
                ),
              ),
          ],
        ),
      ],
      bottom: _searching
          ? PreferredSize(
              preferredSize: const Size.fromHeight(68),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                child: TextField(
                  autofocus: true,
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    prefixIcon: const Icon(Icons.search),
                    labelText: LocaleKeys.groupExpenseSearch.tr(context: context),
                  ),
                  onChanged: (query) => setState(() => _query = query),
                ),
              ),
            )
          : null,
    ),
    body: SafeArea(
      child: Semantics(
        identifier: 'group_details',
        container: true,
        child: Column(
          children: [
            TabBar(
              controller: _tabs,
              tabs: [
                Tab(text: LocaleKeys.groupExpensesTab.tr(context: context)),
                Tab(text: LocaleKeys.groupBalancesTab.tr(context: context)),
              ],
            ),
            Expanded(
              child: TabBarView(
                controller: _tabs,
                children: [
                  GroupExpensesList(expenses: widget.expenses, query: _query),
                  Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(LocaleKeys.groupBalancesUnavailable.tr(context: context)),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
    floatingActionButton: ListenableBuilder(
      listenable: _tabs,
      builder: (context, _) => _tabs.index == 0
          ? FloatingActionButton.extended(
              onPressed: _showUnavailable,
              icon: const Icon(Icons.add),
              label: Text(LocaleKeys.groupAddExpense.tr(context: context)),
            )
          : const SizedBox.shrink(),
    ),
  );
}

enum _GroupAction {
  edit(LocaleKeys.groupActionEdit, Icons.edit_outlined),
  share(LocaleKeys.groupActionShare, Icons.share_outlined),
  insights(LocaleKeys.groupActionInsights, Icons.insights_outlined),
  delete(LocaleKeys.groupActionDelete, Icons.delete_outline);

  const _GroupAction(this.label, this.icon);

  final String label;
  final IconData icon;
}
