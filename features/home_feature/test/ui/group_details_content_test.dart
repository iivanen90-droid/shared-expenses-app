import 'dart:convert';

import 'package:common/common.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:home_feature/src/domain/entity/group_expense.dart';
import 'package:home_feature/src/domain/entity/home_group.dart';
import 'package:home_feature/src/ui/group/group_details_content.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ui_kit/ui_kit.dart';

const _group = HomeGroup(id: 1, name: 'Trip', emoji: '🧳', currencyCode: 'UAH', participants: []);

class _TranslationsLoader extends AssetLoader {
  const _TranslationsLoader(this.translations);

  final Map<String, Map<String, dynamic>> translations;

  @override
  Future<Map<String, dynamic>> load(String path, Locale locale) async => translations[locale.languageCode]!;
}

late _TranslationsLoader _translations;

Future<void> _openGroup(
  WidgetTester tester,
  List<GroupExpense> expenses,
  Locale locale, {
  Future<bool> Function()? onAddExpense,
}) async {
  SharedPreferences.setMockInitialValues({'locale': locale.languageCode});
  await EasyLocalization.ensureInitialized();
  final theme = AppTheme.main();
  await tester.pumpWidget(
    LocalizationsWrapper(
      assetLoader: _translations,
      child: Builder(
        builder: (context) => AppThemeProvider(
          theme: theme,
          child: MaterialApp(
            locale: context.locale,
            localizationsDelegates: context.appLocalizationDelegates,
            supportedLocales: context.supportedLocales,
            theme: theme.material,
            home: GroupDetailsContent(
              group: _group,
              expenses: expenses,
              onAddExpense: onAddExpense ?? () async => false,
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    final translations = <String, Map<String, dynamic>>{};
    for (final language in ['en', 'uk']) {
      final content = await rootBundle.loadString('packages/common/lib/src/localization/langs/$language.json');
      translations[language] = jsonDecode(content) as Map<String, dynamic>;
    }
    _translations = _TranslationsLoader(translations);
  });

  testWidgets('empty group opens expense entry and keeps other actions as placeholders', (tester) async {
    var opens = 0;
    await _openGroup(
      tester,
      [],
      const Locale('en'),
      onAddExpense: () async {
        opens++;
        return false;
      },
    );
    expect(find.text('Trip'), findsOneWidget);
    expect(find.text('🧳'), findsOneWidget);
    expect(find.byType(Tab), findsNWidgets(2));
    expect(find.text('No expenses yet'), findsOneWidget);

    await tester.tap(find.text('Add Expense'));
    await tester.pumpAndSettle();
    expect(opens, 1);
    await tester.tap(find.byTooltip('Group actions'));
    await tester.pumpAndSettle();
    for (final label in ['Edit', 'Share', 'Insights', 'Delete']) {
      expect(find.text(label), findsOneWidget);
    }
    expect(find.text('Archive'), findsNothing);
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(find.text('This action will be available later'), findsOneWidget);
    expect(find.text('Trip'), findsOneWidget);

    await tester.tap(find.text('Balances'));
    await tester.pumpAndSettle();
    expect(find.text('Balances will be available later'), findsOneWidget);
    expect(find.text('Add Expense'), findsNothing);
  });

  testWidgets('search filters by title and keeps localized date sections in descending order', (tester) async {
    final now = DateTime.now();
    final oldDay = DateTime(now.year, now.month, now.day - 3, 10);
    final today = DateTime(now.year, now.month, now.day, 10);
    await _openGroup(tester, [
      GroupExpense(
        categoryEmoji: '☕',
        title: 'Coffee beans',
        stableId: 'coffee-beans',
        payer: 'Sam',
        occurredAt: oldDay,
        amountInMinorUnits: -50,
        currencyCode: 'UAH',
      ),
      GroupExpense(
        categoryEmoji: '🚆',
        title: 'Train',
        stableId: 'train',
        payer: 'Coffee',
        occurredAt: today,
        amountInMinorUnits: 1200,
        currencyCode: 'JPY',
      ),
      GroupExpense(
        categoryEmoji: '☕',
        title: 'Coffee',
        stableId: 'coffee',
        payer: 'Alex',
        occurredAt: today.add(const Duration(minutes: 1)),
        amountInMinorUnits: 123450,
        currencyCode: 'UAH',
      ),
    ], const Locale('uk'));

    final recent = find.text('Сьогодні');
    final earlier = find.text(DateFormat.yMMMd('uk').format(oldDay));
    expect(recent, findsOneWidget);
    expect(earlier, findsOneWidget);
    expect(tester.getTopLeft(recent).dy, lessThan(tester.getTopLeft(earlier).dy));
    expect(find.text('Сплатив(-ла) Alex'), findsOneWidget);
    expect(find.text('1\u00a0234,50 UAH'), findsOneWidget);
    expect(find.text('1\u00a0200 JPY'), findsOneWidget);
    expect(find.text('-0,50 UAH'), findsOneWidget);

    await tester.tap(find.byTooltip('Пошук витрат'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), ' COFFEE ');
    await tester.pumpAndSettle();
    expect(recent, findsOneWidget);
    expect(earlier, findsOneWidget);
    expect(find.text('Coffee'), findsOneWidget);
    expect(find.text('Coffee beans'), findsOneWidget);
    expect(find.text('Train'), findsNothing);

    await tester.enterText(find.byType(TextField), 'taxi');
    await tester.pumpAndSettle();
    expect(find.text('За вашим запитом витрат не знайдено'), findsOneWidget);
    expect(recent, findsNothing);

    await tester.tap(find.byTooltip('Закрити пошук витрат'));
    await tester.pumpAndSettle();
    expect(find.text('Train'), findsOneWidget);
  });
}
