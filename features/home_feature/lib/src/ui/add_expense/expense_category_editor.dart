import 'package:common/common.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:home_feature/src/ui/add_expense/expense_categories_cubit.dart';
import 'package:home_feature/src/ui/create_group/group_emoji_picker.dart';

class ExpenseCategoryEditor extends StatefulWidget {
  const ExpenseCategoryEditor({required this.cubit, super.key});

  final ExpenseCategoriesCubit cubit;

  @override
  State<ExpenseCategoryEditor> createState() => _ExpenseCategoryEditorState();
}

class _ExpenseCategoryEditorState extends State<ExpenseCategoryEditor> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  String? _emoji;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _pickEmoji() async {
    final emoji = await showModalBottomSheet<String>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => const GroupEmojiPicker(),
    );
    if (mounted && emoji != null) setState(() => _emoji = emoji);
  }

  Future<void> _save() async {
    final emoji = _emoji;
    final form = _form.currentState;

    if (form == null || !form.validate()) return;
    if (emoji == null) return;
    if (widget.cubit.state.isBusy) return;

    final saved = await widget.cubit.addCategory(name: _name.text, emoji: emoji);
    if (!mounted || !saved) return;

    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) =>
      BlocBuilder<ExpenseCategoriesCubit, ExpenseCategoriesState>(bloc: widget.cubit, builder: _buildDialog);

  Widget _buildDialog(BuildContext context, ExpenseCategoriesState state) {
    final saving = state.isBusy;
    final selectedEmoji = _emoji;
    final emojiIcon = selectedEmoji == null ? const Icon(Icons.emoji_emotions_outlined) : Text(selectedEmoji);
    final hasSaveError = state.error?.operation == ExpenseCategoriesOperation.add;
    final canSave = !saving && selectedEmoji != null;

    return PopScope(
      canPop: !saving,
      child: AlertDialog(
        scrollable: true,
        title: Text(LocaleKeys.expenseCategoryAdd.tr(context: context)),
        content: Form(
          key: _form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextFormField(
                controller: _name,
                enabled: !saving,
                maxLength: 50,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(labelText: LocaleKeys.expenseCategoryName.tr(context: context)),
                validator: (name) => name == null || name.trim().isEmpty
                    ? LocaleKeys.expenseCategoryNameRequired.tr(context: context)
                    : null,
              ),
              OutlinedButton.icon(
                onPressed: saving ? null : _pickEmoji,
                icon: emojiIcon,
                label: Text(LocaleKeys.groupEmoji.tr(context: context)),
              ),
              if (hasSaveError) Text(LocaleKeys.expenseCategoriesFailed.tr(context: context)),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: saving ? null : () => Navigator.pop(context),
            child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
          ),
          FilledButton(
            onPressed: canSave ? _save : null,
            child: Text(LocaleKeys.expenseCategorySave.tr(context: context)),
          ),
        ],
      ),
    );
  }
}
