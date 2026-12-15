import 'dart:async';
import 'dart:convert';

import 'package:common/common.dart';
import 'package:core/core.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:home_feature/src/domain/entity/expense_category.dart';
import 'package:home_feature/src/domain/interactor/expense_categories_interactor.dart';
import 'package:home_feature/src/domain/repository/expense_categories_repository.dart';
import 'package:home_feature/src/ui/add_expense/expense_categories_cubit.dart';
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
    final repository = _Categories()..failLoad = true;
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
                body: BlocProvider(
                  create: (_) =>
                      ExpenseCategoriesCubit(interactor: ExpenseCategoriesInteractor(repository: repository)),
                  child: StatefulBuilder(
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
    final categoryError = find.text('Could not update categories. Try again.');
    await tap(categoryButton);
    expect(categoryError, findsOneWidget);
    expect(menuOption('☕  Coffee'), findsNothing);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    repository.failLoad = false;
    await tap(categoryButton);
    await tap(menuOption('☕  Coffee'));
    expect(find.text('☕'), findsOneWidget);

    await tap(categoryButton);
    await tap(find.text('Manage categories'));
    final protectedRow = find.widgetWithText(ListTile, 'No category');
    expect(find.descendant(of: protectedRow, matching: find.byIcon(Icons.drag_handle)), findsNothing);
    expect(find.descendant(of: protectedRow, matching: find.byType(IconButton)), findsNothing);

    Future<void> openRemovalConfirmation() async {
      await tester.tap(find.byTooltip('Delete category'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
    }

    await openRemovalConfirmation();
    expect(find.textContaining('Their amounts will stay the same.'), findsOneWidget);
    final dialogContext = tester.element(find.byType(AlertDialog));
    final cancel = MaterialLocalizations.of(dialogContext).cancelButtonLabel;
    await tap(find.widgetWithText(TextButton, cancel));
    expect(find.text('Coffee'), findsOneWidget);

    await openRemovalConfirmation();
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
    final save = find.widgetWithText(FilledButton, 'Save category');
    repository.failAdd = true;
    await tap(save);
    expect(categoryError, findsOneWidget);
    expect(find.text('Cycling'), findsOneWidget);

    repository.failAdd = false;
    await tap(save);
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

  test('a pending load blocks another operation and unlocks the cubit after an exception', () async {
    final repository = _Categories();
    final cubit = ExpenseCategoriesCubit(interactor: ExpenseCategoriesInteractor(repository: repository));
    addTearDown(cubit.close);
    expect(await cubit.loadCategories(), isTrue);

    final gate = Completer<void>();
    repository.loadGate = gate;
    final loading = cubit.loadCategories();
    expect(cubit.state.isBusy, isTrue);
    expect(await cubit.addCategory(name: 'Cycling', emoji: '🚲'), isFalse);

    final handled = expectLater(loading, throwsStateError);
    gate.completeError(StateError('Test load error'));
    await handled;

    expect(cubit.state.isBusy, isFalse);
    expect(cubit.state.categories.map((category) => category.name), ['Coffee']);

    repository.loadGate = null;
    expect(await cubit.addCategory(name: 'Cycling', emoji: '🚲'), isTrue);
    expect(cubit.state.categories.map((category) => category.name), ['Coffee', 'Cycling']);
  });

  test('a failed refresh after adding reports a load error and keeps the saved category', () async {
    final repository = _Categories();
    final cubit = ExpenseCategoriesCubit(interactor: ExpenseCategoriesInteractor(repository: repository));
    addTearDown(cubit.close);
    expect(await cubit.loadCategories(), isTrue);

    repository.failLoad = true;
    expect(await cubit.addCategory(name: 'Cycling', emoji: '🚲'), isTrue);
    expect(cubit.state.isBusy, isFalse);
    expect(cubit.state.categories.map((category) => category.name), ['Coffee']);
    expect(cubit.state.error, (operation: ExpenseCategoriesOperation.load, failure: ExpenseCategoriesFailure.storage));

    repository.failLoad = false;
    expect(await cubit.loadCategories(), isTrue);
    expect(cubit.state.categories.map((category) => category.name), ['Coffee', 'Cycling']);
  });

  test('a removal awaiting confirmation blocks other operations and cancellation keeps the category', () async {
    final repository = _Categories();
    final cubit = ExpenseCategoriesCubit(interactor: ExpenseCategoriesInteractor(repository: repository));
    addTearDown(cubit.close);
    expect(await cubit.loadCategories(), isTrue);
    final category = cubit.state.categories.single;

    await cubit.requestRemoval(category);
    expect(cubit.state.pendingRemoval, category);
    expect(await cubit.loadCategories(), isFalse);

    await cubit.answerRemovalConfirmation(confirmed: false);
    expect(cubit.state.isInteractionBlocked, isFalse);
    expect(cubit.state.categories, [category]);
    expect(cubit.state.removedCategoryId, isNull);

    repository.requiresRemovalConfirmation = false;
    await cubit.requestRemoval(category);
    expect(cubit.state.pendingRemoval, isNull);
    expect(cubit.state.removedCategoryId, category.id);
    expect(cubit.state.categories, isEmpty);
  });

  test('failed reorder keeps the last saved category order', () async {
    final repository = _Categories();
    await repository.add(name: 'Cycling', emoji: '🚲');
    final cubit = ExpenseCategoriesCubit(interactor: ExpenseCategoriesInteractor(repository: repository));
    addTearDown(cubit.close);
    expect(await cubit.loadCategories(), isTrue);

    await cubit.reorderCategories(0, 1);

    expect(cubit.state.categories.map((category) => category.name), ['Coffee', 'Cycling']);
    expect(cubit.state.isBusy, isFalse);
    expect(cubit.state.error, (
      operation: ExpenseCategoriesOperation.reorder,
      failure: ExpenseCategoriesFailure.orderChanged,
    ));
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
  bool failLoad = false;
  bool failAdd = false;
  bool requiresRemovalConfirmation = true;
  Completer<void>? loadGate;

  @override
  Future<Either<ExpenseCategoriesFailure, List<ExpenseCategory>>> load() async {
    await loadGate?.future;
    if (failLoad) return const Left(ExpenseCategoriesFailure.storage);
    return Right(List.of(_items));
  }

  @override
  Future<Either<ExpenseCategoriesFailure, CategoryRemovalResult>> remove(int id, {required bool confirmUsed}) async {
    if (requiresRemovalConfirmation && !confirmUsed) {
      return const Right(CategoryRemovalResult.confirmationRequired);
    }
    _items.removeWhere((category) => category.id == id);
    return const Right(CategoryRemovalResult.removed);
  }

  @override
  Future<Either<ExpenseCategoriesFailure, Unit>> add({required String name, required String emoji}) async {
    if (failAdd) return const Left(ExpenseCategoriesFailure.storage);
    _items.add(ExpenseCategory(id: 2, name: name, emoji: emoji, isBuiltIn: false));
    return const Right(unit);
  }

  @override
  Future<Either<ExpenseCategoriesFailure, Unit>> reorder(List<int> ids) async =>
      const Left(ExpenseCategoriesFailure.orderChanged);
}
