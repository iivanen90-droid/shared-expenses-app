import 'dart:convert';

import 'package:common/common.dart';
import 'package:core/core.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:home_feature/src/domain/entity/expense_category.dart';
import 'package:home_feature/src/domain/repository/expense_categories_repository.dart';
import 'package:home_feature/src/ui/add_expense/expense_category_button.dart';
import 'package:home_feature/src/ui/create_group/group_emoji_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ui_kit/ui_kit.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Map<String, dynamic> translations;
  setUpAll(() async {
    final json = await rootBundle.loadString('packages/common/lib/src/localization/langs/en.json');
    translations = jsonDecode(json) as Map<String, dynamic>;
  });

  testWidgets('selecting updates the icon and removing a used category requires confirmation', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await EasyLocalization.ensureInitialized();
    final repository = _Categories();
    DependencyProvider.registerLazySingleton<ExpenseCategoriesRepository>(() => repository);
    addTearDown(DependencyProvider.reset);
    final theme = AppTheme.main();
    ExpenseCategory? selected;
    await tester.pumpWidget(
      LocalizationsWrapper(
        initialLocale: const Locale('en'),
        assetLoader: _Translations(translations),
        child: Builder(
          builder: (context) => AppThemeProvider(
            theme: theme,
            child: MaterialApp(
              locale: context.locale,
              supportedLocales: context.supportedLocales,
              localizationsDelegates: context.appLocalizationDelegates,
              theme: theme.material,
              home: Scaffold(
                body: StatefulBuilder(
                  builder: (context, setState) => ExpenseCategoryButton(
                    selected: selected,
                    enabled: true,
                    onSelected: (value) => setState(() => selected = value),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    Future<void> tap(Finder finder) async {
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    Finder menuOption(String label) => find.ancestor(
      of: find.text(label),
      matching: find.byWidgetPredicate((widget) => widget is PopupMenuItem<Object>),
    );

    final categoryButton = find.byTooltip('Expense category');
    await tap(categoryButton);
    await tap(menuOption('☕  Coffee'));
    expect(find.text('☕'), findsOneWidget);

    await tap(categoryButton);
    await tap(find.text('Manage categories'));
    final protectedRow = find.widgetWithText(ListTile, 'No category');
    expect(find.descendant(of: protectedRow, matching: find.byIcon(Icons.drag_handle)), findsNothing);
    expect(find.descendant(of: protectedRow, matching: find.byType(IconButton)), findsNothing);

    final remove = find.byTooltip('Delete category');
    await tester.tap(remove);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.textContaining('Their amounts will stay the same.'), findsOneWidget);
    final dialogContext = tester.element(find.byType(AlertDialog));
    final cancel = MaterialLocalizations.of(dialogContext).cancelButtonLabel;
    await tap(find.widgetWithText(TextButton, cancel));
    expect(find.text('Coffee'), findsOneWidget);

    await tester.tap(remove);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await tap(find.widgetWithText(FilledButton, 'Delete'));
    expect(find.text('Coffee'), findsNothing);
    await tap(find.byTooltip('Close'));
    expect(find.text(uncategorizedExpenseEmoji), findsOneWidget);
    await tap(categoryButton);
    expect(find.textContaining('Coffee'), findsNothing);
    await tap(find.text('Add custom category'));
    await tester.enterText(find.byType(TextFormField), 'Cycling');
    await tap(find.text('Choose an emoji'));
    Navigator.of(tester.element(find.byType(GroupEmojiPicker))).pop('🚲');
    await tester.pumpAndSettle();
    await tap(find.widgetWithText(FilledButton, 'Save category'));
    await tap(menuOption('🚲  Cycling'));
    expect(find.text('🚲'), findsOneWidget);

    await tap(categoryButton);
    expect(await tester.binding.handlePopRoute(), isTrue);
    await tester.pumpAndSettle();
    expect(find.text('🚲'), findsOneWidget);

    await tap(categoryButton);
    await tap(menuOption('No category'));
    expect(find.text(uncategorizedExpenseEmoji), findsOneWidget);
  });
}

final class _Translations extends AssetLoader {
  const _Translations(this.values);

  final Map<String, dynamic> values;

  @override
  Future<Map<String, dynamic>> load(String path, Locale locale) async => values;
}

final class _Categories implements ExpenseCategoriesRepository {
  final _items = [const ExpenseCategory(id: 1, name: 'Coffee', emoji: '☕', isBuiltIn: false)];

  @override
  Future<List<ExpenseCategory>> load() async => List.of(_items);

  @override
  Future<CategoryRemovalResult> remove(int id, {required bool confirmUsed}) async {
    if (!confirmUsed) return CategoryRemovalResult.confirmationRequired;
    _items.removeWhere((category) => category.id == id);
    return CategoryRemovalResult.removed;
  }

  @override
  Future<void> add({required String name, required String emoji}) async {
    _items.add(ExpenseCategory(id: 2, name: name, emoji: emoji, isBuiltIn: false));
  }

  @override
  Future<void> reorder(List<int> ids) async => throw UnimplementedError();
}
