import 'package:common/common.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:home_feature/src/domain/repository/expense_categories_repository.dart';
import 'package:home_feature/src/ui/create_group/group_emoji_picker.dart';

class ExpenseCategoryEditor extends StatefulWidget {
  const ExpenseCategoryEditor({required this.repository, super.key});

  final ExpenseCategoriesRepository repository;

  @override
  State<ExpenseCategoryEditor> createState() => _ExpenseCategoryEditorState();
}

class _ExpenseCategoryEditorState extends State<ExpenseCategoryEditor> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  String? _emoji;
  bool _saving = false;
  bool _failed = false;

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
    if (!_form.currentState!.validate() || emoji == null || _saving) return;
    setState(() {
      _saving = true;
      _failed = false;
    });
    try {
      await widget.repository.add(name: _name.text, emoji: emoji);
      if (mounted) Navigator.pop(context, true);
    } on Object {
      if (mounted) {
        setState(() {
          _saving = false;
          _failed = true;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_saving,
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
              enabled: !_saving,
              maxLength: 50,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(labelText: LocaleKeys.expenseCategoryName.tr(context: context)),
              validator: (name) => name == null || name.trim().isEmpty
                  ? LocaleKeys.expenseCategoryNameRequired.tr(context: context)
                  : null,
            ),
            OutlinedButton.icon(
              onPressed: _saving ? null : _pickEmoji,
              icon: _emoji == null ? const Icon(Icons.emoji_emotions_outlined) : Text(_emoji!),
              label: Text(LocaleKeys.groupEmoji.tr(context: context)),
            ),
            if (_failed) Text(LocaleKeys.expenseCategoriesFailed.tr(context: context)),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context),
          child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
        ),
        FilledButton(
          onPressed: _saving || _emoji == null ? null : _save,
          child: Text(LocaleKeys.expenseCategorySave.tr(context: context)),
        ),
      ],
    ),
  );
}
