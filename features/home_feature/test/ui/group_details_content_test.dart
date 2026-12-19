import 'dart:convert';

import 'package:common/common.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:home_feature/src/domain/entity/group_balances.dart';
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
  SharedPreferences.setMockInitialValues({});
  await EasyLocalization.ensureInitialized();
  final theme = AppTheme.main();
  await tester.pumpWidget(
    LocalizationsWrapper(
      initialLocale: locale,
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
              balances: const GroupBalances(netAmounts: [], settlements: []),
              currentParticipant: null,
              savingParticipant: false,
              onSelectParticipant: (_) async => false,
              onAddExpense: onAddExpense ?? () async => false,
              onEdit: () {},
              onInsights: () {},
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tapAndSettle(WidgetTester tester, Finder target) async {
  await tester.tap(target);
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

  testWidgets('empty group opens expense entry and displays group actions', (tester) async {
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

    await _tapAndSettle(tester, find.text('Add Expense'));
    expect(opens, 1);
    await _tapAndSettle(tester, find.byTooltip('Group actions'));
    for (final label in ['Edit', 'Share', 'Insights', 'Delete']) {
      expect(find.text(label), findsOneWidget);
    }
    expect(find.text('Archive'), findsNothing);
    await _tapAndSettle(tester, find.text('Delete'));
    expect(find.text('This action will be available later'), findsOneWidget);
    expect(find.text('Trip'), findsOneWidget);

    await _tapAndSettle(tester, find.text('Balances'));
    expect(find.text('Everyone is settled up'), findsOneWidget);
    expect(find.text('Add Expense'), findsNothing);
  });

  testWidgets('same-day expenses keep their input order before and after search', (tester) async {
    final recentDay = DateTime(2025, 1, 2);
    final earlierDay = DateTime(2025, 1, 1);
    final expenses = List.generate(
      48,
      (index) => GroupExpense(
        stableId: 'expense-$index',
        categoryEmoji: '☕',
        title: index == 1 ? 'Train' : 'Coffee $index',
        payer: 'Sam',
        payerIndex: 0,
        splitParticipantIndices: const [0],
        occurredAt: index.isEven ? recentDay : earlierDay,
        amountInMinorUnits: 100,
        currencyCode: 'UAH',
      ),
    );
    await _openGroup(tester, expenses, const Locale('en'));

    final first = find.text('Coffee 0');
    final second = find.text('Coffee 2');
    expect(tester.getTopLeft(first).dy, lessThan(tester.getTopLeft(second).dy));

    await _tapAndSettle(tester, find.byTooltip('Search expenses'));
    await tester.enterText(find.byType(TextField), 'coffee');
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(first).dy, lessThan(tester.getTopLeft(second).dy));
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
        payerIndex: 0,
        splitParticipantIndices: const [0],
        occurredAt: oldDay,
        amountInMinorUnits: -50,
        currencyCode: 'UAH',
      ),
      GroupExpense(
        categoryEmoji: '🚆',
        title: 'Train',
        stableId: 'train',
        payer: 'Coffee',
        payerIndex: 0,
        splitParticipantIndices: const [0],
        occurredAt: today,
        amountInMinorUnits: 1200,
        currencyCode: 'JPY',
      ),
      GroupExpense(
        categoryEmoji: '☕',
        title: 'Coffee',
        stableId: 'coffee',
        payer: 'Alex',
        payerIndex: 0,
        splitParticipantIndices: const [0],
        occurredAt: today.add(const Duration(minutes: 1)),
        amountInMinorUnits: 123450,
        currencyCode: 'UAH',
      ),
    ], const Locale('uk'));

    final recent = find.text('Сьогодні');
    final earlier = find.text(DateFormat.yMMMd('uk').format(oldDay));
    expect(tester.getTopLeft(recent).dy, lessThan(tester.getTopLeft(earlier).dy));
    expect(find.text('Сплатив(-ла) Alex'), findsOneWidget);
    expect(find.text('1\u00a0234,50 UAH'), findsOneWidget);
    expect(find.text('1\u00a0200 JPY'), findsOneWidget);
    expect(find.text('-0,50 UAH'), findsOneWidget);

    await _tapAndSettle(tester, find.byTooltip('Пошук витрат'));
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

    await _tapAndSettle(tester, find.byTooltip('Закрити пошук витрат'));
    expect(find.text('Train'), findsOneWidget);
  });
}
