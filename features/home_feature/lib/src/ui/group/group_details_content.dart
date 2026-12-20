import 'package:common/common.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:home_feature/src/domain/entity/group_balances.dart';
import 'package:home_feature/src/domain/entity/group_expense.dart';
import 'package:home_feature/src/domain/entity/home_group.dart';
import 'package:home_feature/src/ui/group/group_expenses_list.dart';
import 'package:home_feature/src/ui/group/group_balances_tab.dart';

class GroupDetailsContent extends StatefulWidget {
  const GroupDetailsContent({
    required this.group,
    required this.expenses,
    required this.balances,
    required this.currentParticipant,
    required this.savingParticipant,
    required this.onSelectParticipant,
    required this.onAddExpense,
    required this.onEdit,
    required this.onInsights,
    this.onShare,
    this.onRefresh,
    this.onRetryExpenses,
    super.key,
  });

  final HomeGroup group;
  final List<GroupExpense> expenses;
  final GroupBalances? balances;
  final int? currentParticipant;
  final bool savingParticipant;
  final Future<bool> Function(int index) onSelectParticipant;
  final Future<bool> Function() onAddExpense;
  final VoidCallback onEdit;
  final VoidCallback onInsights;
  final VoidCallback? onShare;
  final VoidCallback? onRefresh;
  final VoidCallback? onRetryExpenses;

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

  Future<void> _addExpense() async {
    final added = await widget.onAddExpense();
    if (!mounted || !added || !_searching) return;
    _toggleSearch();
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
        if (widget.onRefresh != null)
          IconButton(
            tooltip: LocaleKeys.inviteRefresh.tr(context: context),
            onPressed: widget.onRefresh,
            icon: const Icon(Icons.refresh),
          ),
        IconButton(
          icon: Icon(_searching ? Icons.search_off : Icons.search),
          tooltip: (_searching ? LocaleKeys.groupExpenseSearchClose : LocaleKeys.groupExpenseSearch).tr(
            context: context,
          ),
          onPressed: _toggleSearch,
        ),
        PopupMenuButton<_GroupAction>(
          tooltip: LocaleKeys.groupActions.tr(context: context),
          onSelected: (action) {
            switch (action) {
              case _GroupAction.edit:
                widget.onEdit();
              case _GroupAction.insights:
                widget.onInsights();
              case _GroupAction.share:
                final share = widget.onShare;
                if (share != null) {
                  share();
                } else {
                  _showUnavailable();
                }
              case _GroupAction.delete:
                _showUnavailable();
            }
          },
          itemBuilder: (context) => [
            for (final action in _GroupAction.values)
              PopupMenuItem(
                value: action,
                enabled:
                    action != _GroupAction.edit ||
                    (!widget.group.sharingPending && (!widget.group.isShared || widget.group.sharedAdmin)),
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
            if (widget.group.sharingPending)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Row(
                  children: [
                    Expanded(child: Text(LocaleKeys.invitePublicationPending.tr(context: context))),
                    TextButton(
                      onPressed: widget.onShare,
                      child: Text(LocaleKeys.retry.tr(context: context)),
                    ),
                  ],
                ),
              ),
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
                  _ExpenseTab(expenses: widget.expenses, query: _query, onRetry: widget.onRetryExpenses),
                  GroupBalancesTab(
                    group: widget.group,
                    balances: widget.balances,
                    currentParticipant: widget.currentParticipant,
                    savingParticipant: widget.savingParticipant,
                    onSelectParticipant: widget.onSelectParticipant,
                    onRetry: widget.onRetryExpenses,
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
              onPressed: widget.group.sharingPending ? null : _addExpense,
              icon: const Icon(Icons.add),
              label: Text(LocaleKeys.groupAddExpense.tr(context: context)),
            )
          : const SizedBox.shrink(),
    ),
  );
}

class _ExpenseTab extends StatelessWidget {
  const _ExpenseTab({required this.expenses, required this.query, required this.onRetry});

  final List<GroupExpense> expenses;
  final String query;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final retry = onRetry;
    if (retry == null) return GroupExpensesList(expenses: expenses, query: query);
    return Column(
      children: [
        Text(LocaleKeys.expenseLoadFailed.tr(context: context)),
        TextButton(
          onPressed: retry,
          child: Text(LocaleKeys.retry.tr(context: context)),
        ),
        if (expenses.isNotEmpty)
          Expanded(
            child: GroupExpensesList(expenses: expenses, query: query),
          ),
      ],
    );
  }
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
