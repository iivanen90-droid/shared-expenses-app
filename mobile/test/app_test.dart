import 'package:flutter/cupertino.dart' show CupertinoPage;
import 'package:router/router.dart';

import 'dart:convert';
import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/services.dart'
    show StandardMethodCodec, CachingAssetBundle, rootBundle, SystemChannels, MethodCall, MethodChannel;
import 'package:flutter/foundation.dart' show debugDefaultTargetPlatformOverride;
import 'package:common/common.dart';
import 'package:core/core.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:home_feature/home_feature.dart';
import 'package:mobile/app.dart';
import 'package:mobile/main_common.dart' as bootstrap;
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:ui_kit/ui_kit.dart';
import 'package:get_it/get_it.dart';

late String _currencyCatalog;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _TranslationsLoader translations;
  SharedPreferencesAsyncPlatform? previousPlatform;
  setUpAll(() async {
    _currencyCatalog = await rootBundle.loadString('packages/home_feature/assets/currencies.json');
    final data = <String, Map<String, dynamic>>{};
    for (final language in ['uk', 'en']) {
      final json = await rootBundle.loadString('packages/common/lib/src/localization/langs/$language.json');
      data[language] = jsonDecode(json) as Map<String, dynamic>;
    }
    translations = _TranslationsLoader(data);
  });
  setUp(() async {
    previousPlatform = SharedPreferencesAsyncPlatform.instance;
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    SharedPreferences.setMockInitialValues({});
    await EasyLocalization.ensureInitialized();
  });
  tearDown(() {
    SharedPreferencesAsyncPlatform.instance = previousPlatform;
  });
  testWidgets('bootstrap requests portrait before DI and prepares the first frame', (tester) async {
    tester.platformDispatcher.localeTestValue = const Locale('uk');
    addTearDown(tester.platformDispatcher.clearLocaleTestValue);
    var orientationRequests = 0;
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    try {
      await tester.runAsync(() async {
        messenger.setMockMethodCallHandler(SystemChannels.platform, (MethodCall call) async {
          if (call.method == 'SystemChrome.setPreferredOrientations') {
            expect(call.arguments, ['DeviceOrientation.portraitUp']);
            expect(DependencyProvider.isRegistered<ApplicationInitializer>(), isFalse);
            orientationRequests++;
          }
          return null;
        });
        await SharedPreferencesAsync().setString(appLanguageKey, 'en');
        await bootstrap.run(environment: EnvironmentType.dev);
      });
      expect(orientationRequests, 1);
      expect(DependencyProvider.get<StartupStatus>().isReady, isTrue);
      await tester.pumpAndSettle();
      expect(find.byType(LocalizationsWrapper), findsOneWidget);
      expect(tester.widget<LocalizationsWrapper>(find.byType(LocalizationsWrapper)).initialLocale, const Locale('en'));
      expect(tester.widget<MaterialApp>(find.byType(MaterialApp)).locale, const Locale('en'));
    } finally {
      messenger.setMockMethodCallHandler(SystemChannels.platform, null);
      await _disposeBootstrapApp(tester);
    }
  });

  testWidgets('bootstrap uses the device language when there is no saved choice', (tester) async {
    tester.platformDispatcher.localeTestValue = const Locale('uk');
    addTearDown(tester.platformDispatcher.clearLocaleTestValue);
    try {
      await tester.runAsync(() async {
        await bootstrap.run(environment: EnvironmentType.dev);
      });
      await tester.pumpAndSettle();
      expect(tester.widget<MaterialApp>(find.byType(MaterialApp)).locale, const Locale('uk'));
      expect(await SharedPreferencesAsync().getString(appLanguageKey), isNull);
    } finally {
      await _disposeBootstrapApp(tester);
    }
  });

  testWidgets('splash waits for initialization and is removed when tabs open', (tester) async {
    final initializer = _BlockingInitializer();
    await _withApp(tester, translations, () async {
      try {
        await tester.pump();
        expect(find.bySemanticsIdentifier('splash_brand'), findsOneWidget);
        expect(find.text('Спільні витрати'), findsOneWidget);
        expect(find.byType(NavigationBar), findsNothing);
        initializer.release.complete();
        await tester.pumpAndSettle();
        expect(find.bySemanticsIdentifier('home_title'), findsOneWidget);
        expect(find.byType(NavigationBar), findsOneWidget);
        expect(GoRouterConfig.rootNavigatorKey.currentState?.canPop(), isFalse);
        expect(GoRouterConfig.homeNavigatorKey.currentState?.canPop(), isFalse);
        final didPop = await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(didPop, isFalse);
        expect(find.bySemanticsIdentifier('splash_brand'), findsNothing);
        expect(find.bySemanticsIdentifier('home_title'), findsOneWidget);
      } finally {
        if (!initializer.release.isCompleted) initializer.release.complete();
      }
    }, initializer: initializer);
  });

  testWidgets('splash remains readable in both languages with large text on a small screen and supports retry', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 400);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final initializer = _RetryInitializer();
    await _withApp(tester, translations, () async {
      await tester.pumpAndSettle();
      expect(find.text('Спільні витрати'), findsOneWidget);
      expect(find.text('Не вдалося запустити застосунок'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.element(find.bySemanticsIdentifier('splash_brand')).setLocale(const Locale('en'));
      await tester.pumpAndSettle();
      expect(find.text('Shared expenses'), findsOneWidget);
      expect(find.text('Unable to start the app'), findsOneWidget);
      expect(tester.takeException(), isNull);
      final retry = find.bySemanticsIdentifier('splash_retry');
      await tester.ensureVisible(retry);
      await tester.tap(retry);
      await tester.pumpAndSettle();
      expect(initializer.attempts, 2);
      expect(find.bySemanticsIdentifier('splash_brand'), findsNothing);
      expect(find.bySemanticsIdentifier('home_title'), findsOneWidget);
      expect(GoRouterConfig.rootNavigatorKey.currentState?.canPop(), isFalse);
    }, initializer: initializer);
  });

  testWidgets('bootstrap prepares the application root on Android and iOS', (tester) async {
    final originalPlatform = debugDefaultTargetPlatformOverride;
    try {
      for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
        debugDefaultTargetPlatformOverride = platform;
        try {
          await tester.runAsync(() => bootstrap.run(environment: EnvironmentType.dev));
          expect(DependencyProvider.get<StartupStatus>().isReady, isTrue);
          await tester.pumpAndSettle();
          expect(find.byType(LocalizationsWrapper), findsOneWidget);
        } finally {
          await _disposeBootstrapApp(tester);
        }
      }
    } finally {
      debugDefaultTargetPlatformOverride = originalPlatform;
    }
  });

  testWidgets('New group opens a modal above Home with both actions', (tester) async {
    await _withApp(tester, translations, () async {
      await tester.pumpAndSettle();
      final home = find.bySemanticsIdentifier('home_title');
      final homeElement = tester.element(home);
      final navigation = find.byType(NavigationBar);
      expect(tester.widget<NavigationBar>(navigation).destinations, hasLength(2));
      await tester.tap(find.bySemanticsIdentifier('home_new_tricount'));
      await tester.pumpAndSettle();

      final sheet = find.byType(BottomSheet);
      final start = find.bySemanticsIdentifier('add_tricount_start');
      final join = find.bySemanticsIdentifier('add_tricount_join');
      expect(sheet, findsOneWidget);
      expect(find.descendant(of: sheet, matching: find.byType(ListTile)), findsNWidgets(2));
      expect(start, findsOneWidget);
      expect(join, findsOneWidget);
      expect(GoRouterConfig.rootNavigatorKey.currentState?.canPop(), isTrue);
      expect(GoRouterConfig.homeNavigatorKey.currentState?.canPop(), isFalse);
      expect(find.bySemanticsIdentifier('tab_profile').hitTestable(), findsNothing);

      await tester.tap(find.bySemanticsIdentifier('add_tricount_close'));
      await tester.pumpAndSettle();
      expect(sheet, findsNothing);
      expect(tester.element(home), same(homeElement));
      await tester.tap(find.bySemanticsIdentifier('tab_profile'));
      await tester.pumpAndSettle();
      expect(find.bySemanticsIdentifier('profile_page'), findsOneWidget);
      await tester.tap(find.bySemanticsIdentifier('tab_home'));
      await tester.pumpAndSettle();
      expect(tester.element(home), same(homeElement));
    });
  });

  testWidgets('Join opens a localized screen and returns to the same Home without the sheet', (tester) async {
    await _withApp(tester, translations, () async {
      await tester.pumpAndSettle();
      final home = find.bySemanticsIdentifier('home_title');
      final homeElement = tester.element(home);

      Future<void> openJoin() async {
        await tester.tap(find.bySemanticsIdentifier('home_new_tricount'));
        await tester.pumpAndSettle();
        await tester.tap(find.bySemanticsIdentifier('add_tricount_join'));
        await tester.pumpAndSettle();
        expect(find.byType(BottomSheet), findsNothing);
        expect(find.byType(NavigationBar).hitTestable(), findsNothing);
      }

      await openJoin();
      final linkField = find.byType(TextField);
      expect(find.text('Приєднатися до групи'), findsOneWidget);
      expect(find.text('Вставте посилання тут'), findsOneWidget);
      final joinButton = find.widgetWithText(FilledButton, 'Приєднатися');
      expect(tester.widget<FilledButton>(joinButton).onPressed, isNull);
      await tester.enterText(linkField, '   ');
      await tester.pumpAndSettle();
      expect(tester.widget<FilledButton>(joinButton).onPressed, isNull);
      await tester.enterText(linkField, 'invite text');
      await tester.pumpAndSettle();
      await tester.tap(joinButton);
      await tester.pumpAndSettle();
      expect(find.text('Недійсне посилання-запрошення'), findsOneWidget);
      expect(find.text('invite text'), findsOneWidget);

      await tester.element(linkField).setLocale(const Locale('en'));
      await tester.pumpAndSettle();
      expect(find.text('Join a group'), findsOneWidget);
      expect(find.text('Paste your link here'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Join'), findsOneWidget);
      expect(find.text('Invalid invitation link'), findsOneWidget);

      await tester.enterText(linkField, '');
      await tester.pumpAndSettle();
      expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Join')).onPressed, isNull);
      expect(find.text('Invalid invitation link'), findsNothing);

      await tester.tap(find.byType(CloseButton));
      await tester.pumpAndSettle();
      expect(tester.element(home), same(homeElement));
      expect(find.byType(BottomSheet), findsNothing);
      expect(linkField, findsNothing);

      await openJoin();
      expect(find.text('invite text'), findsNothing);
      expect(find.text('Invalid invitation link'), findsNothing);
      await _goBack(tester);
      expect(tester.element(home), same(homeElement));
      expect(linkField, findsNothing);
    });
  });

  testWidgets('the modal dismisses by Back, tapping outside, or dragging down', (tester) async {
    await _withApp(tester, translations, () async {
      await tester.pumpAndSettle();
      final action = find.bySemanticsIdentifier('home_new_tricount');
      final sheet = find.byType(BottomSheet);

      for (final dismiss in <Future<void> Function()>[
        () async {
          await tester.binding.handlePopRoute();
        },
        () => tester.tapAt(const Offset(8, 8)),
        () => tester.dragFrom(tester.getRect(sheet).topCenter + const Offset(0, 18), const Offset(0, 350)),
      ]) {
        await tester.tap(action);
        await tester.pumpAndSettle();
        expect(sheet, findsOneWidget);
        await dismiss();
        await tester.pumpAndSettle();
        expect(sheet, findsNothing);
        expect(action.hitTestable(), findsOneWidget);
      }
    });
  });

  testWidgets('expense fields retain their text after scrolling through a long form', (tester) async {
    final groups = _GroupsRepository()
      ..groups.add(
        HomeGroup(
          id: 40,
          stableId: 'long-trip',
          name: 'Long trip',
          emoji: '🧳',
          currencyCode: 'UAH',
          participants: List.generate(40, (index) => 'Participant ${index + 1}'),
        ),
      );

    await _withApp(
      tester,
      translations,
      () async {
        await _openExpenseForm(tester, 'Long trip');

        final title = find.bySemanticsIdentifier('expense_title');
        final amount = find.bySemanticsIdentifier('expense_amount');
        final form = find.byType(ListView);
        await tester.enterText(title, 'Coffee');
        await tester.enterText(amount, '100,00');
        FocusManager.instance.primaryFocus?.unfocus();
        await tester.pumpAndSettle();

        await tester.drag(form, const Offset(0, -2400));
        await tester.pumpAndSettle();
        expect(title, findsNothing);
        expect(amount, findsNothing);

        await tester.drag(form, const Offset(0, 2800));
        await tester.pumpAndSettle();
        final titleInput = find.descendant(of: title, matching: find.byType(EditableText));
        final amountInput = find.descendant(of: amount, matching: find.byType(EditableText));
        expect(tester.widget<EditableText>(titleInput).controller.text, 'Coffee');
        expect(tester.widget<EditableText>(amountInput).controller.text, '100,00');
      },
      repository: groups,
      expensesRepository: _ExpensesRepository(),
    );
  });

  testWidgets('expense entry validates, retries a failed save and refreshes the group list', (tester) async {
    final groups = _GroupsRepository()
      ..groups.add(
        const HomeGroup(
          id: 40,
          stableId: 'city-trip',
          name: 'City trip',
          emoji: '🧳',
          currencyCode: 'UAH',
          participants: ['Alex', 'Sam', 'Kim'],
        ),
      );
    final expenses = _ExpensesRepository();

    await _withApp(
      tester,
      translations,
      () async {
        await _openExpenseForm(tester, 'City trip');
        final submit = find.bySemanticsIdentifier('expense_submit');
        await _tapVisibleAndSettle(tester, submit);
        expect(find.text('Введіть назву.'), findsOneWidget);
        expect(find.text('Виберіть, хто сплатив.'), findsOneWidget);
        expect(expenses.attempts, 0);

        await tester.enterText(find.bySemanticsIdentifier('expense_title'), '  Coffee  ');
        await tester.enterText(find.bySemanticsIdentifier('expense_amount'), '100,00');
        await tester.pumpAndSettle();
        expect(find.text('33,34 UAH'), findsOneWidget);
        expect(find.text('33,33 UAH'), findsNWidgets(2));
        await _tapVisibleAndSettle(tester, find.byType(DropdownButtonFormField<int>));
        await _tapVisibleAndSettle(tester, find.text('Sam').last);
        await _tapVisibleAndSettle(tester, find.widgetWithText(CheckboxListTile, 'Sam'));
        expect(find.text('50,00 UAH'), findsNWidgets(2));

        await _tapVisibleAndSettle(tester, submit);
        expect(find.text('Не вдалося зберегти витрату. Спробуйте ще раз.'), findsOneWidget);
        expect(expenses.attempts, 1);
        await _tapVisibleAndSettle(tester, submit);
        expect(expenses.attempts, 2);
        expect(expenses.saved?.splitIndices, [0, 2]);
        expect(expenses.saved?.payerIndex, 1);
        expect(find.text('City trip'), findsOneWidget);
        expect(find.text('Coffee'), findsOneWidget);
        expect(find.text('Сплатив(-ла) Sam'), findsOneWidget);
        expect(find.text('100,00 UAH'), findsOneWidget);
        expect(find.text('Сьогодні'), findsOneWidget);
        await _tapVisibleAndSettle(tester, find.text('Баланси'));
        expect(find.text('+100,00 UAH').hitTestable(), findsOneWidget);
        expect(find.text('−50,00 UAH').hitTestable(), findsNWidgets(2));
      },
      repository: groups,
      expensesRepository: expenses,
    );
  });

  testWidgets('balances show suggested transfers and restore the selected participant on reopening', (tester) async {
    final groups = _GroupsRepository()
      ..groups.add(
        const HomeGroup(
          id: 40,
          stableId: 'balance-trip',
          name: 'Balance trip',
          emoji: '🧳',
          currencyCode: 'UAH',
          participants: ['Alex', 'Sam', 'Kim'],
        ),
      );
    final expenses = _ExpensesRepository()
      ..saved = NewGroupExpense(
        title: 'Coffee',
        categoryEmoji: '☕',
        amountInMinorUnits: 10001,
        payerIndex: 1,
        date: DateTime(2026, 12, 11),
        splitIndices: [0, 1],
      );

    await _withApp(
      tester,
      translations,
      () async {
        Future<void> tapText(String text) async {
          await tester.tap(find.text(text).hitTestable());
          await tester.pumpAndSettle();
        }

        await tester.pumpAndSettle();
        await tapText('Balance trip');
        await tapText('Баланси');
        expect(find.text('−50,01 UAH').hitTestable(), findsOneWidget);
        expect(find.text('+50,01 UAH').hitTestable(), findsOneWidget);
        await tapText('Обрати себе');
        await tester.tap(find.widgetWithText(SimpleDialogOption, 'Kim'));
        await tester.pumpAndSettle();
        expect(find.text('У тебе немає боргу').hitTestable(), findsOneWidget);
        await tapText('У тебе немає боргу');
        expect(find.text('Alex → Sam').hitTestable(), findsOneWidget);
        expect(find.text('50,01 UAH').hitTestable(), findsOneWidget);
        await _goBack(tester);

        await tapText('Змінити свого учасника');
        await tester.tap(find.widgetWithText(SimpleDialogOption, 'Sam'));
        await tester.pumpAndSettle();
        expect(find.text('Тобі винні 50,01 UAH').hitTestable(), findsOneWidget);
        expect(find.text('Я').hitTestable(), findsOneWidget);
        await _goBack(tester);
        await tapText('Balance trip');
        await tapText('Баланси');
        expect(find.text('Тобі винні 50,01 UAH').hitTestable(), findsOneWidget);
      },
      repository: groups,
      expensesRepository: expenses,
    );
  });

  testWidgets('editing a group refreshes its details and Home, and closing discards a draft', (tester) async {
    final groups = _GroupsRepository()
      ..groups.add(
        const HomeGroup(
          id: 43,
          stableId: 'edit-trip',
          name: 'Edit trip',
          emoji: '🧳',
          currencyCode: 'UAH',
          participants: ['Owner', 'Sam', 'Unused'],
        ),
      );
    final expenses = _ExpensesRepository()
      ..saved = NewGroupExpense(
        title: 'Hotel',
        categoryEmoji: '🧾',
        amountInMinorUnits: 1000,
        payerIndex: 0,
        date: DateTime.now(),
        splitIndices: [1],
      );

    await _withApp(
      tester,
      translations,
      () async {
        Future<void> openEditor() async {
          await _tapVisibleAndSettle(tester, find.byTooltip('Дії з групою'));
          await _tapVisibleAndSettle(tester, find.text('Редагувати'));
        }

        await tester.pumpAndSettle();
        await _tapVisibleAndSettle(tester, find.text('Edit trip'));
        await openEditor();
        expect(find.text('UAH'), findsOneWidget);
        final name = find.bySemanticsIdentifier('edit_group_name');
        await tester.enterText(name, 'Discarded');
        final closeButton = find.byIcon(Icons.close);
        await _tapVisibleAndSettle(tester, closeButton);
        expect(find.text('Edit trip'), findsOneWidget);
        expect(find.text('Discarded'), findsNothing);

        await openEditor();
        await tester.enterText(name, 'Updated trip');
        await _tapVisibleAndSettle(tester, find.bySemanticsIdentifier('edit_group_select_me_0'));
        await _tapVisibleAndSettle(tester, find.bySemanticsIdentifier('edit_group_remove_1'));
        expect(
          find.text('Цей учасник має історію операцій або непогашений баланс. Його не можна видалити.'),
          findsOneWidget,
        );
        await _tapVisibleAndSettle(tester, find.bySemanticsIdentifier('edit_group_remove_2'));
        await tester.enterText(find.bySemanticsIdentifier('edit_group_participant_1'), 'Sam updated');
        FocusManager.instance.primaryFocus?.unfocus();
        await tester.pump(const Duration(seconds: 4));
        await tester.pumpAndSettle();
        await _tapVisibleAndSettle(tester, find.bySemanticsIdentifier('edit_group_save'));
        expect(find.text('Updated trip'), findsOneWidget);
        expect(groups.groups.single.participants, ['Owner', 'Sam updated']);

        await openEditor();
        expect(find.text('Я'), findsOneWidget);
        expect(find.bySemanticsIdentifier('edit_group_remove_0'), findsNothing);
        final ownerField = find.descendant(
          of: find.bySemanticsIdentifier('edit_group_participant_0'),
          matching: find.byType(EditableText),
        );
        expect(tester.widget<EditableText>(ownerField).readOnly, isTrue);

        await _tapVisibleAndSettle(tester, closeButton);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.text('Updated trip'), findsOneWidget);
        expect(find.text('Edit trip'), findsNothing);
      },
      repository: groups,
      expensesRepository: expenses,
    );
  });

  testWidgets('a transfer is saved in the group currency and updates the debt', (tester) async {
    final groups = _GroupsRepository()
      ..groups.add(
        const HomeGroup(
          id: 41,
          stableId: 'transfer-trip',
          name: 'Transfer trip',
          emoji: '🧳',
          currencyCode: 'UAH',
          participants: ['Alex', 'Sam'],
        ),
      );
    final expenses = _ExpensesRepository()
      ..saved = NewGroupExpense(
        title: 'Hotel',
        categoryEmoji: '🧾',
        amountInMinorUnits: 10000,
        payerIndex: 1,
        date: DateTime.now(),
        splitIndices: [0],
      );

    await _withApp(
      tester,
      translations,
      () async {
        Future<void> selectCurrency(String code) async {
          await _tapVisibleAndSettle(tester, find.bySemanticsIdentifier('expense_currency'));
          await tester.enterText(find.byKey(const ValueKey('currency_search')), code);
          await tester.pumpAndSettle();
          await _tapVisibleAndSettle(tester, find.widgetWithText(ListTile, code).hitTestable());
        }

        await _openTransferForm(tester, 'Transfer trip');
        expect(find.byType(CheckboxListTile), findsNothing);
        expect(find.text('Від кого'), findsOneWidget);
        expect(find.text('Кому'), findsOneWidget);

        await tester.enterText(find.bySemanticsIdentifier('expense_title'), 'Hotel repayment');
        final amount = find.bySemanticsIdentifier('expense_amount');
        await tester.enterText(amount, '40,00');
        await selectCurrency('USD');

        final submit = find.bySemanticsIdentifier('expense_submit');
        expect(find.text('Переказ можна зберегти лише у валюті групи (UAH).'), findsOneWidget);
        final submitButtonFinder = find.descendant(of: submit, matching: find.byType(FilledButton));
        final submitButton = tester.widget<FilledButton>(submitButtonFinder);
        expect(submitButton.onPressed, isNull);

        await selectCurrency('UAH');
        final amountInput = find.descendant(of: amount, matching: find.byType(EditableText));
        expect(tester.widget<EditableText>(amountInput).controller.text, '40,00');

        await _tapVisibleAndSettle(tester, find.bySemanticsIdentifier('expense_payer'));
        await _tapVisibleAndSettle(tester, find.text('Alex').last);
        await _tapVisibleAndSettle(tester, find.bySemanticsIdentifier('transfer_recipient'));
        await _tapVisibleAndSettle(tester, find.text('Sam').last);

        await _tapVisibleAndSettle(tester, submit);
        expect(find.text('Не вдалося зберегти переказ. Спробуйте ще раз.'), findsOneWidget);
        await _tapVisibleAndSettle(tester, submit);
        expect(expenses.attempts, 2);
        expect(expenses.saved?.transferRecipientIndex, 1);
        expect(expenses.saved?.splitIndices, isEmpty);
        expect(find.text('Hotel repayment'), findsOneWidget);
        expect(find.text('Переказ · Alex → Sam'), findsOneWidget);
        await _tapVisibleAndSettle(tester, find.text('Баланси'));
        expect(find.text('−60,00 UAH').hitTestable(), findsOneWidget);
        expect(find.text('+60,00 UAH').hitTestable(), findsOneWidget);
      },
      repository: groups,
      expensesRepository: expenses,
    );
  });

  testWidgets('a changed retry opens the original shared operation without saving twice', (tester) async {
    const group = HomeGroup(
      id: 41,
      stableId: 'shared-trip',
      name: 'Trip',
      emoji: 'T',
      currencyCode: 'UAH',
      participants: ['Alex', 'Sam'],
      isShared: true,
      sharedAccountId: 'owner',
    );
    final groups = _GroupsRepository()..groups.add(group);
    final expenses = _LostResponseExpenses();

    await _withApp(
      tester,
      translations,
      () async {
        await _openExpenseForm(tester, 'Trip');
        final amount = find.bySemanticsIdentifier('expense_amount');
        final submit = find.bySemanticsIdentifier('expense_submit');
        await tester.enterText(find.bySemanticsIdentifier('expense_title'), 'Coffee');
        await tester.enterText(amount, '100');
        await _tapVisibleAndSettle(tester, find.bySemanticsIdentifier('expense_payer'));
        await _tapVisibleAndSettle(tester, find.text('Alex').last);
        await _tapVisibleAndSettle(tester, submit);
        expect(find.text('Не вдалося зберегти витрату. Спробуйте ще раз.'), findsOneWidget);

        await tester.ensureVisible(amount);
        await tester.enterText(amount, '150');
        await _tapVisibleAndSettle(tester, submit);

        expect(expenses.saved?.operationId, isNotNull);
        expect(expenses.retry?.operationId, expenses.saved?.operationId);
        expect(expenses.retry?.amountInMinorUnits, 15000);

        expect(find.textContaining('Цю операцію вже збережено'), findsOneWidget);
        expect(submit, findsNothing);

        await _tapVisibleAndSettle(tester, find.text('Переглянути операції'));

        expect(find.text('Coffee'), findsOneWidget);
        expect(find.text('100,00 UAH'), findsOneWidget);
        expect(expenses.attempts, 2);
      },
      repository: groups,
      expensesRepository: expenses,
    );
  });

  testWidgets('Share creates a link and Join previews before adding a group', (tester) async {
    final groups = _GroupsRepository();
    groups.groups.add(
      const HomeGroup(id: 72, name: 'Owner trip', emoji: 'T', currencyCode: 'UAH', participants: ['Alex']),
    );
    final sharing = _SharingRepository(groups);

    await _withApp(
      tester,
      translations,
      () async {
        await tester.pumpAndSettle();
        await _tapVisibleAndSettle(tester, find.text('Owner trip'));
        await _tapVisibleAndSettle(tester, find.byTooltip('Дії з групою'));
        await _tapVisibleAndSettle(tester, find.text('Поділитися'));
        final readsBeforeInvitation = groups.groupReads;
        await _tapVisibleAndSettle(tester, find.text('Створити запрошення'));
        expect(groups.groupReads, readsBeforeInvitation);
        expect(sharing.created, 1);
        expect(find.text(sharing.link), findsOneWidget);
        expect(find.text('Копіювати посилання'), findsOneWidget);

        await _goBack(tester);
        await _goBack(tester);
        await _tapVisibleAndSettle(tester, find.bySemanticsIdentifier('home_new_tricount'));
        await _tapVisibleAndSettle(tester, find.bySemanticsIdentifier('add_tricount_join'));
        await tester.enterText(find.byType(TextField), sharing.link);
        await _tapVisibleAndSettle(tester, find.text('Приєднатися'));
        expect(find.text('Прив’язати акаунт до учасника Sam'), findsOneWidget);
        await _confirmJoining(tester, sharing);
      },
      repository: groups,
      expensesRepository: _ExpensesRepository(),
      sharingRepository: sharing,
    );
  });

  testWidgets('initial and stream delivery before one frame open the invitation once', (tester) async {
    final groups = _GroupsRepository();
    final sharing = _SharingRepository(groups);
    const links = GroupInviteLink(
      AuthConfiguration(
        url: 'https://project.supabase.co',
        publishableKey: 'sb_publishable_test',
        environment: EnvironmentType.dev,
      ),
    );
    final initial = Completer<String>();
    final messenger = tester.binding.defaultBinaryMessenger;
    const events = 'com.llfbandit.app_links/events';
    messenger.setMockMethodCallHandler(const MethodChannel(events), (_) async => null);
    messenger.setMockMethodCallHandler(
      const MethodChannel('com.llfbandit.app_links/messages'),
      (call) async => call.method == 'getInitialLink' ? initial.future : null,
    );
    await _withApp(
      tester,
      translations,
      () async {
        await tester.pumpAndSettle();
        final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
        final provider = app.routerConfig!.routeInformationProvider!;
        var transitions = 0;
        void countJoin() {
          final uri = provider.value.uri;
          if (uri.queryParameters['link'] == sharing.link) transitions++;
        }

        provider.addListener(countJoin);
        final event = const StandardMethodCodec().encodeSuccessEnvelope(sharing.link);
        await messenger.handlePlatformMessage(events, event, null);
        initial.complete(sharing.link);
        await tester.pumpAndSettle();
        provider.removeListener(countJoin);
        expect(find.text(sharing.link), findsOneWidget);
        expect(transitions, 1);
      },
      repository: groups,
      sharingRepository: sharing,
      inviteLinks: links,
    );
  });

  testWidgets('An invitation received on startup survives sign-in and requires confirmation', (tester) async {
    final groups = _GroupsRepository();
    final sharing = _SharingRepository(groups)..isSignedIn = false;
    final auth = _AuthService();
    addTearDown(auth.updates.close);
    const links = GroupInviteLink(
      AuthConfiguration(
        url: 'https://project.supabase.co',
        publishableKey: 'sb_publishable_test',
        environment: EnvironmentType.dev,
      ),
    );
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      const MethodChannel('com.llfbandit.app_links/messages'),
      (call) async => call.method == 'getInitialLink' ? sharing.link : null,
    );
    messenger.setMockMethodCallHandler(const MethodChannel('com.llfbandit.app_links/events'), (_) async => null);

    await _withApp(
      tester,
      translations,
      () async {
        await tester.pumpAndSettle();
        expect(find.text(sharing.link), findsOneWidget);
        await _tapVisibleAndSettle(tester, find.text('Приєднатися'));
        await tester.tap(find.bySemanticsIdentifier('auth_google'));
        await tester.pump();
        expect(auth.lastSource, AuthSource.google);

        sharing.isSignedIn = true;
        auth.emitSession(AuthenticationStatus.signedIn);
        await tester.pumpAndSettle();
        expect(find.text(sharing.link), findsOneWidget);
        await _tapVisibleAndSettle(tester, find.text('Приєднатися'));
        await _confirmJoining(tester, sharing);
      },
      repository: groups,
      expensesRepository: _ExpensesRepository(),
      sharingRepository: sharing,
      authService: auth,
      inviteLinks: links,
    );
  });

  testWidgets('Insights opens from the group menu and updates the chart and totals by period', (tester) async {
    final groups = _GroupsRepository();
    groups.groups.add(
      const HomeGroup(
        id: 44,
        stableId: 'insights-trip',
        name: 'Insights trip',
        emoji: '🧳',
        currencyCode: 'UAH',
        participants: ['Alex', 'Sam'],
      ),
    );
    final now = DateTime.now();
    final expenses = _ExpensesRepository();
    expenses.saved = NewGroupExpense(
      title: 'Coffee expense',
      categoryEmoji: '☕',
      categoryId: 1,
      amountInMinorUnits: 10000,
      payerIndex: 0,
      date: DateTime(now.year, now.month),
      splitIndices: [1],
    );
    expenses._earlier.add(
      NewGroupExpense(
        title: 'Old expense',
        categoryEmoji: '🧾',
        amountInMinorUnits: 5000,
        payerIndex: 1,
        date: DateTime(now.year - 1, now.month),
        splitIndices: [0],
      ),
    );

    await _withApp(
      tester,
      translations,
      () async {
        await tester.pumpAndSettle();
        await _tapVisibleAndSettle(tester, find.text('Insights trip'));
        await _tapVisibleAndSettle(tester, find.byTooltip('Дії з групою'));
        await _tapVisibleAndSettle(tester, find.text('Статистика'));

        final total = find.bySemanticsIdentifier('insights_total');
        final chart = find.bySemanticsIdentifier('insights_chart');
        final noExpenses = find.text('Немає витрат за цей період');

        void expectTotal(String amount) {
          final amountFinder = find.descendant(of: total, matching: find.text(amount));
          expect(amountFinder, findsOneWidget);
        }

        expectTotal('100,00 UAH');
        expect(find.text('Coffee'), findsOneWidget);
        expect(chart, findsOneWidget);

        await _tapVisibleAndSettle(tester, find.byTooltip('Попередній період'));
        expect(noExpenses, findsOneWidget);
        expect(chart, findsNothing);
        await _tapVisibleAndSettle(tester, find.byTooltip('Наступний період'));
        expect(chart, findsOneWidget);

        await _tapVisibleAndSettle(tester, find.text('Усі'));
        expectTotal('150,00 UAH');
        expect(find.text('Без категорії'), findsOneWidget);

        await _tapVisibleAndSettle(tester, find.bySemanticsIdentifier('insights_calendar'));
        final picker = find.byType(DateRangePickerDialog);
        expect(picker, findsOneWidget);
        final pickerContext = tester.element(picker);
        final localizations = MaterialLocalizations.of(pickerContext);
        final saveButton = find.text(localizations.saveButtonLabel);
        await _tapVisibleAndSettle(tester, saveButton);
        expect(picker, findsNothing);
        expectTotal('100,00 UAH');
      },
      repository: groups,
      expensesRepository: expenses,
      categoriesRepository: _InsightsCategoriesRepository(),
    );
  });

  testWidgets('a group of one cannot record a transfer', (tester) async {
    final groups = _GroupsRepository()
      ..groups.add(
        const HomeGroup(id: 42, name: 'Solo trip', emoji: '🧳', currencyCode: 'UAH', participants: ['Alex']),
      );
    final expenses = _ExpensesRepository();

    await _withApp(
      tester,
      translations,
      () async {
        await _openTransferForm(tester, 'Solo trip');

        expect(find.text('Щоб записати переказ, у групі має бути щонайменше двоє учасників.'), findsOneWidget);
        final submit = find.bySemanticsIdentifier('expense_submit');
        final button = find.descendant(of: submit, matching: find.byType(FilledButton));
        expect(tester.widget<FilledButton>(button).onPressed, isNull);
      },
      repository: groups,
      expensesRepository: expenses,
    );
  });

  testWidgets('the open modal translates both options when the locale changes', (tester) async {
    await _withApp(tester, translations, () async {
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsIdentifier('home_new_tricount'));
      await tester.pumpAndSettle();

      final heading = find.bySemanticsIdentifier('add_tricount_title');
      expect(find.text('Додати'), findsOneWidget);
      expect(find.text('Створити нову групу'), findsOneWidget);
      expect(find.text('Приєднатися до наявної групи'), findsOneWidget);
      await tester.element(heading).setLocale(const Locale('en'));
      await tester.pumpAndSettle();
      expect(find.text('Add'), findsOneWidget);
      expect(find.text('Start a new group'), findsOneWidget);
      expect(find.text('Join an existing group'), findsOneWidget);
    });
  });

  testWidgets('the form validates fields, preserves edits on save failure and confirms only a successful write', (
    tester,
  ) async {
    final repository = _GroupsRepository()
      ..failNextSave = true
      ..groups.add(const HomeGroup(id: 40, name: 'Earlier group', emoji: '⭐', currencyCode: 'EUR', participants: []));
    await _withApp(tester, translations, () async {
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsIdentifier('home_new_tricount'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsIdentifier('add_tricount_start'));
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsNothing);

      final name = find.byKey(const ValueKey('group_name'));
      final create = find.text('Створити групу');
      await tester.tap(create);
      await tester.pumpAndSettle();
      expect(find.text('Введіть назву групи'), findsOneWidget);
      expect(find.text('Виберіть валюту'), findsWidgets);
      expect(repository.attempts, 0);
      await tester.enterText(name, '  Mountain Trip  ');
      await tester.tap(find.byTooltip('Виберіть емоджі'));
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsOneWidget);
      await tester.tap(find.text('😀').hitTestable().first);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('group_currency')));
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsOneWidget);
      await tester.enterText(find.byKey(const ValueKey('currency_search')), 'гривня');
      await tester.pumpAndSettle();
      await tester.tap(find.text('українська гривня'));
      await tester.pumpAndSettle();
      expect(find.text('українська гривня (UAH)'), findsOneWidget);

      final add = find.text('Додати учасника');
      await tester.tap(add);
      await tester.pumpAndSettle();
      await tester.ensureVisible(create);
      await tester.tap(create);
      await tester.pumpAndSettle();
      expect(find.text('Введіть ім’я учасника'), findsOneWidget);
      expect(repository.attempts, 0);
      final first = find.byType(TextFormField).at(1);
      await tester.enterText(first, 'Remove me');
      await tester.ensureVisible(add);
      await tester.tap(add);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).at(2), '  Alex  ');
      final remove = find.byTooltip('Видалити учасника').first;
      await tester.ensureVisible(remove);
      await tester.tap(remove);
      await tester.pumpAndSettle();

      await tester.ensureVisible(create);
      await tester.tap(create);
      await tester.pumpAndSettle();
      expect(find.text('Не вдалося зберегти групу. Спробуйте ще раз.'), findsOneWidget);
      expect(find.text('  Mountain Trip  '), findsOneWidget);
      expect(find.text('  Alex  '), findsOneWidget);
      expect(find.text('Групу створено'), findsNothing);
      await tester.ensureVisible(create);
      await tester.tap(create);
      await tester.pumpAndSettle();
      expect(find.text('Групу створено'), findsOneWidget);
      expect(repository.groups.first.currencyCode, 'UAH');
      expect(repository.groups.first.emoji, '😀');
      expect(repository.groups.first.participants, ['Alex']);

      final heading = find.text('Групу створено');
      expect(find.text('До групи'), findsOneWidget);
      await tester.element(heading).setLocale(const Locale('en'));
      await tester.pumpAndSettle();
      expect(find.text('Group created'), findsOneWidget);
      await tester.tap(find.text("Let's go!"));
      await tester.pumpAndSettle();
      final groupTitle = find.descendant(of: find.byType(AppBar), matching: find.text('Mountain Trip'));
      expect(groupTitle, findsOneWidget);
      expect(find.bySemanticsIdentifier('group_details'), findsOneWidget);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.bySemanticsIdentifier('home_title'), findsOneWidget);
      expect(find.text('Group created'), findsNothing);
      expect(name, findsNothing);
      await tester.tap(find.text('Mountain Trip'));
      await tester.pumpAndSettle();
      expect(groupTitle, findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Earlier group'));
      await tester.pumpAndSettle();
      expect(find.descendant(of: find.byType(AppBar), matching: find.text('Earlier group')), findsOneWidget);
    }, repository: repository);
  });

  testWidgets('unconfirmed upload preserves creation and displays a localized notice and Home status', (tester) async {
    final repository = _GroupsRepository()..remoteState = GroupRemoteState.notConfirmed;
    await _withApp(tester, translations, () async {
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsIdentifier('home_new_tricount'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsIdentifier('add_tricount_start'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('group_name')), 'Offline trip');
      await tester.tap(find.byKey(const ValueKey('group_currency')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('currency_search')), 'USD');
      await tester.pumpAndSettle();
      await tester.tap(find.descendant(of: find.byType(ListTile), matching: find.text('USD')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Створити групу'));
      await tester.pumpAndSettle();
      expect(repository.groups, hasLength(1));
      expect(find.text('Групу створено'), findsOneWidget);
      expect(
        find.text(
          'Збережено на цьому пристрої. Запис на сервер не підтверджено; автоматичний повтор поки недоступний.',
        ),
        findsOneWidget,
      );
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      await tester.tap(find.text('До групи'));
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Offline trip'), findsOneWidget);
      expect(
        find.text(
          'Збережено на цьому пристрої. Запис на сервер не підтверджено; автоматичний повтор поки недоступний.',
        ),
        findsWidgets,
      );
    }, repository: repository);
  });

  testWidgets('repeated submits reveal a blank participant above the viewport without saving', (tester) async {
    final repository = _GroupsRepository();
    await _withApp(tester, translations, () async {
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsIdentifier('home_new_tricount'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsIdentifier('add_tricount_start'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('group_name')), 'Long trip');
      await tester.tap(find.byKey(const ValueKey('group_currency')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('currency_search')), 'USD');
      await tester.pumpAndSettle();
      await tester.tap(find.descendant(of: find.byType(ListTile), matching: find.text('USD')));
      await tester.pumpAndSettle();

      final scrollable = find
          .descendant(of: find.byKey(const ValueKey('group_form_scroll')), matching: find.byType(Scrollable))
          .first;
      final add = find.text('Додати учасника');
      for (var i = 0; i < 18; i++) {
        await tester.scrollUntilVisible(add, 100, scrollable: scrollable);
        await tester.tap(add);
        await tester.pumpAndSettle();
        if (i > 0) {
          await tester.scrollUntilVisible(add, 100, scrollable: scrollable);
          await tester.enterText(find.byType(TextFormField).last, 'Person $i');
          await tester.pumpAndSettle();
        }
      }

      final create = find.text('Створити групу');
      final participantError = find.text('Введіть ім’я учасника');
      expect(participantError, findsNothing);

      for (var attempt = 0; attempt < 2; attempt++) {
        await tester.scrollUntilVisible(create, 100, scrollable: scrollable);
        expect(participantError.hitTestable(), findsNothing);
        await tester.tap(create);
        await tester.pumpAndSettle();
        expect(repository.attempts, 0);
        expect(participantError.hitTestable(), findsOneWidget);
      }
    }, repository: repository);
  });

  testWidgets('splash opens themed Home with an empty repository through the real DI and router', (tester) async {
    await _withApp(tester, translations, () async {
      await tester.pumpAndSettle();
      expect(find.bySemanticsIdentifier('home_title'), findsOneWidget);
      expect(find.text('Tricount'), findsOneWidget);
      expect(find.text('У вас ще немає груп'), findsOneWidget);
      expect(find.text('Нова група'), findsOneWidget);
      final context = tester.element(find.bySemanticsIdentifier('home_title'));
      expect(Theme.of(context).colorScheme.primary, context.colors.primary);
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('iOS opens the themed localized home screen on a Cupertino page', (tester) async {
    final originalPlatform = debugDefaultTargetPlatformOverride;
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    try {
      await _withApp(tester, translations, () async {
        await tester.pumpAndSettle();
        expect(find.bySemanticsIdentifier('home_title'), findsOneWidget);
        expect(find.text('Tricount'), findsOneWidget);
        final context = tester.element(find.bySemanticsIdentifier('home_title'));
        expect(ModalRoute.of(context)?.settings, isA<CupertinoPage<void>>());
        expect(tester.takeException(), isNull);
      });
    } finally {
      debugDefaultTargetPlatformOverride = originalPlatform;
    }
  });

  testWidgets('unconfigured authentication returns to Home with the same local group', (tester) async {
    final repository = _GroupsRepository();
    final saved = await repository.create((
      name: 'Test trip',
      emoji: '💸',
      currencyCode: 'UAH',
      participants: ['Participant'],
    ));
    final group = saved.getOrElse((_) => throw StateError('Test group setup failed'));
    await _withApp(tester, translations, () async {
      await tester.pumpAndSettle();
      expect(find.text(group.name), findsOneWidget);
      final homeElement = tester.element(find.bySemanticsIdentifier('home_title'));
      await _openAccount(tester);
      expect(find.text('Вхід'), findsOneWidget);
      expect(find.bySemanticsIdentifier('auth_google'), findsNothing);
      expect(find.text('Вхід зараз недоступний. Ви можете користуватися локальними групами.'), findsOneWidget);
      await _goBack(tester);
      await tester.tap(find.bySemanticsIdentifier('tab_home').hitTestable());
      await tester.pumpAndSettle();
      expect(tester.element(find.bySemanticsIdentifier('home_title')), same(homeElement));
      expect(find.text(group.name), findsOneWidget);
      expect(repository.groups.single, same(group));
    }, repository: repository);
  });

  testWidgets('Google can be cancelled and followed by GitHub sign-in', (tester) async {
    final auth = _AuthService();
    addTearDown(auth.updates.close);
    await _withApp(tester, translations, () async {
      await _openAccount(tester);
      await tester.tap(find.bySemanticsIdentifier('auth_google'));
      await tester.pump();
      expect(auth.lastSource, AuthSource.google);
      expect(auth.launches, 1);
      final github = find.bySemanticsIdentifier('auth_github');
      final githubButtonFinder = find.descendant(of: github, matching: find.byType(OutlinedButton));
      final githubButton = tester.widget<OutlinedButton>(githubButtonFinder);
      expect(githubButton.onPressed, isNull);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      await tester.tap(find.text('Скасувати вхід'));
      await tester.pumpAndSettle();
      expect(auth.signOuts, 1);
      expect(find.text('Вхід скасовано.'), findsOneWidget);
      await tester.tap(github);
      await tester.pump();
      expect(auth.lastSource, AuthSource.github);
      expect(auth.launches, 2);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      auth.emitSession(AuthenticationStatus.signedIn);
      await tester.pumpAndSettle();
      expect(find.bySemanticsIdentifier('home_title'), findsOneWidget);
    }, authService: auth);
  });

  testWidgets('Google completion returns to Home and Profile owns localized sign-out', (tester) async {
    final auth = _AuthService();
    addTearDown(auth.updates.close);
    final repository = _GroupsRepository();
    await repository.create((name: 'Saved trip', emoji: '💸', currencyCode: 'UAH', participants: ['Participant']));
    await _withApp(
      tester,
      translations,
      () async {
        await _openAccount(tester);
        await tester.tap(find.bySemanticsIdentifier('auth_google'));
        await tester.pump();
        auth.emitSession(AuthenticationStatus.signedIn);
        await tester.pumpAndSettle();
        expect(find.text('Saved trip'), findsOneWidget);
        expect(find.bySemanticsIdentifier('auth_google'), findsNothing);
        expect(find.byType(CircularProgressIndicator), findsNothing);
        await tester.tap(find.bySemanticsIdentifier('tab_profile').hitTestable());
        await tester.pumpAndSettle();
        expect(find.text('Вийти'), findsOneWidget);
        await tester.element(find.bySemanticsIdentifier('profile_logout')).setLocale(const Locale('en'));
        await tester.pumpAndSettle();
        expect(find.text('Sign out'), findsOneWidget);
        await tester.tap(find.bySemanticsIdentifier('profile_logout'));
        await tester.pumpAndSettle();
        expect(auth.signOuts, 1);
        expect(find.text('Continue with Google'), findsOneWidget);
        expect(find.text('Continue with GitHub'), findsOneWidget);
        expect(await tester.binding.handlePopRoute(), isFalse);
        await tester.pumpAndSettle();
        expect(repository.groups.single.name, 'Saved trip');
      },
      authService: auth,
      repository: repository,
    );
  });

  testWidgets('storage failure keeps the active account recoverable from Profile', (tester) async {
    final auth = _AuthService();
    addTearDown(auth.updates.close);
    await _withApp(tester, translations, () async {
      await _openAccount(tester);
      await tester.tap(find.bySemanticsIdentifier('auth_google'));
      await tester.pump();
      auth.emitSession(
        AuthenticationStatus.signedIn,
        failure: const AuthenticationFailure(AuthenticationFailureKind.storage),
      );
      await tester.pumpAndSettle();
      expect(find.text('Не вдалося безпечно зберегти або видалити сесію. Спробуйте ще раз.'), findsOneWidget);
      expect(find.bySemanticsIdentifier('auth_google'), findsNothing);
      await tester.tap(find.text('Обліковий запис'));
      await tester.pumpAndSettle();
      expect(find.bySemanticsIdentifier('profile_logout'), findsOneWidget);
      await tester.tap(find.bySemanticsIdentifier('profile_logout'));
      await tester.pumpAndSettle();
      expect(find.text('Продовжити з Google'), findsOneWidget);
    }, authService: auth);
  });

  testWidgets('failed Profile logout stays retryable and does not navigate early', (tester) async {
    final auth = _AuthService(initialStatus: AuthenticationStatus.signedIn)
      ..profile = const AuthenticationProfile(name: 'Test Person', email: 'test@example.invalid')
      ..failSignOut = true;
    addTearDown(auth.updates.close);
    await _withApp(tester, translations, () async {
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsIdentifier('tab_profile').hitTestable());
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsIdentifier('profile_logout'));
      await tester.pumpAndSettle();
      expect(find.text('Не вдалося вийти. Спробуйте ще раз.'), findsOneWidget);
      expect(find.text('Test Person'), findsOneWidget);
      expect(find.bySemanticsIdentifier('profile_logout'), findsOneWidget);
      expect(find.bySemanticsIdentifier('auth_google'), findsNothing);

      await tester.element(find.bySemanticsIdentifier('profile_logout')).setLocale(const Locale('en'));
      await tester.pumpAndSettle();
      expect(find.text('Unable to sign out. Please try again.'), findsOneWidget);

      auth.failSignOut = false;
      await tester.tap(find.bySemanticsIdentifier('profile_logout'));
      await tester.pumpAndSettle();
      expect(auth.signOuts, 2);
      expect(find.text('Continue with Google'), findsOneWidget);
    }, authService: auth);
  });

  testWidgets('closing a pending auth page cancels its attempt and permits reopening', (tester) async {
    final auth = _AuthService();
    addTearDown(auth.updates.close);
    await _withApp(tester, translations, () async {
      await _openAccount(tester);
      await tester.tap(find.bySemanticsIdentifier('auth_google'));
      await tester.pump();
      await _goBack(tester);
      expect(auth.signOuts, 1);
      await tester.tap(find.bySemanticsIdentifier('profile_account'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsIdentifier('auth_google'));
      await tester.pump();
      expect(auth.launches, 2);
      await tester.tap(find.text('Скасувати вхід'));
      await tester.pumpAndSettle();
    }, authService: auth);
  });

  testWidgets(
    'Profile shows account details, persists the chosen language, clears navigation on logout and retains local groups',
    (tester) async {
      final auth = _AuthService(initialStatus: AuthenticationStatus.signedIn)
        ..profile = const AuthenticationProfile(name: 'Test Person', email: 'test@example.invalid');
      final groups = _GroupsRepository()
        ..groups.add(const HomeGroup(id: 1, name: 'Local group', emoji: '🌍', currencyCode: 'UAH', participants: []));
      addTearDown(auth.updates.close);
      await _withApp(
        tester,
        translations,
        () async {
          await tester.pumpAndSettle();
          await tester.tap(find.bySemanticsIdentifier('tab_profile'));
          await tester.pumpAndSettle();
          expect(find.text('Test Person'), findsOneWidget);
          expect(find.text('test@example.invalid'), findsOneWidget);
          await tester.tap(find.bySemanticsIdentifier('profile_language'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('English').last);
          await tester.pumpAndSettle();
          expect(find.text('Language'), findsOneWidget);
          expect(find.text('Home'), findsOneWidget);
          expect(await DependencyProvider.get<PreferencesStorage>().readString(key: appLanguageKey), 'en');
          await tester.tap(find.bySemanticsIdentifier('profile_logout'));
          await tester.pumpAndSettle();
          expect(find.text('Continue with Google'), findsOneWidget);
          expect(find.byType(NavigationBar), findsNothing);
          expect(find.text('Test Person'), findsNothing);
          expect(GoRouterConfig.rootNavigatorKey.currentState?.canPop(), isFalse);
          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();
          expect(find.bySemanticsIdentifier('profile_page'), findsNothing);
          expect(groups.groups.single.name, 'Local group');
          expect(await DependencyProvider.get<PreferencesStorage>().readString(key: appLanguageKey), 'en');
        },
        authService: auth,
        repository: groups,
      );
    },
  );

  testWidgets('startup failure offers a semantic retry button and recovers', (tester) async {
    final initializer = _RetryInitializer();
    await _withApp(tester, translations, () async {
      await tester.pumpAndSettle();
      expect(DependencyProvider.get<StartupStatus>().isReady, isFalse);
      expect(find.bySemanticsIdentifier('splash_retry'), findsOneWidget);
      expect(initializer.attempts, 1);
      await tester.tap(find.bySemanticsIdentifier('splash_retry'));
      await tester.pumpAndSettle();
      expect(find.bySemanticsIdentifier('home_title'), findsOneWidget);
      expect(initializer.attempts, 2);
      expect(tester.takeException(), isNull);
    }, initializer: initializer);
  });
}

Future<void> _openAccount(WidgetTester tester) async {
  await tester.pumpAndSettle();
  await tester.tap(find.bySemanticsIdentifier('tab_profile').hitTestable());
  await tester.pumpAndSettle();
  await tester.tap(find.bySemanticsIdentifier('profile_account'));
  await tester.pumpAndSettle();
}

Future<void> _disposeBootstrapApp(WidgetTester tester) async {
  try {
    await tester.pumpWidget(const SizedBox.shrink());
  } finally {
    // Bootstrap creates its services in runAsync; dispose them in that zone too.
    await tester.runAsync(DependencyProvider.reset);
  }
}

Future<void> _goBack(WidgetTester tester) async {
  final didPop = await tester.binding.handlePopRoute();

  expect(didPop, isTrue);
  await tester.pumpAndSettle();
}

Future<void> _tapVisibleAndSettle(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target.hitTestable());
  await tester.pumpAndSettle();
}

Future<void> _confirmJoining(WidgetTester tester, _SharingRepository sharing) async {
  expect(sharing.joined, 0);

  final confirmButton = find.text('Підтвердити приєднання');
  await _tapVisibleAndSettle(tester, confirmButton);

  expect(sharing.joined, 1);
  expect(find.text('Shared trip'), findsOneWidget);
}

Future<void> _openExpenseForm(WidgetTester tester, String groupName) async {
  await tester.pumpAndSettle();
  await _tapVisibleAndSettle(tester, find.text(groupName));
  await _tapVisibleAndSettle(tester, find.text('Додати витрату'));
}

Future<void> _openTransferForm(WidgetTester tester, String groupName) async {
  await _openExpenseForm(tester, groupName);
  await _tapVisibleAndSettle(tester, find.text('Переказ'));
}

Future<void> _withApp(
  WidgetTester tester,
  AssetLoader translations,
  Future<void> Function() testBody, {
  ApplicationInitializer? initializer,
  _GroupsRepository? repository,
  GroupExpensesRepository? expensesRepository,
  AuthService? authService,
  ExpenseCategoriesRepository? categoriesRepository,
  GroupSharingRepository? sharingRepository,
  GroupInviteLink? inviteLinks,
}) async {
  final groups = repository ?? _GroupsRepository();
  try {
    MainDependenciesModuleResolver.register(environment: EnvironmentType.dev);
    if (expensesRepository != null) {
      await GetIt.instance.unregister<GroupExpensesRepository>();
      DependencyProvider.registerLazySingleton<GroupExpensesRepository>(() => expensesRepository);
    }
    if (categoriesRepository != null) {
      await GetIt.instance.unregister<ExpenseCategoriesRepository>();
      DependencyProvider.registerLazySingleton<ExpenseCategoriesRepository>(() => categoriesRepository);
    }
    if (sharingRepository != null) {
      await GetIt.instance.unregister<GroupSharingRepository>();
      DependencyProvider.registerLazySingleton<GroupSharingRepository>(() => sharingRepository);
    }
    if (inviteLinks != null) {
      await GetIt.instance.unregister<GroupInviteLink>();
      DependencyProvider.registerLazySingleton<GroupInviteLink>(() => inviteLinks);
    }
    if (authService != null) {
      await GetIt.instance.unregister<AuthService>();
      DependencyProvider.registerLazySingleton<AuthService>(() => authService);
      await GetIt.instance.unregister<AuthSessionSource>();
      DependencyProvider.registerLazySingleton<AuthSessionSource>(() => authService as AuthSessionSource);
    }
    await GetIt.instance.unregister<HomeGroupsRepository>();
    DependencyProvider.registerLazySingleton<HomeGroupsRepository>(() => groups, dispose: (_) => groups.close());
    if (initializer != null) {
      await GetIt.instance.unregister<ApplicationInitializer>();
      DependencyProvider.registerLazySingleton<ApplicationInitializer>(() => initializer);
    }
    await tester.pumpWidget(
      DefaultAssetBundle(
        bundle: _TestAssetBundle(),
        child: LocalizationsWrapper(initialLocale: const Locale('uk'), assetLoader: translations, child: const App()),
      ),
    );
    await testBody();
  } finally {
    await _disposeApp(tester);
  }
}

Future<void> _disposeApp(WidgetTester tester) async {
  try {
    await tester.pumpWidget(const SizedBox.shrink());
  } finally {
    await DependencyProvider.reset();
  }
}

class _SharingRepository implements GroupSharingRepository {
  _SharingRepository(this.groups);
  final _GroupsRepository groups;
  final link = 'sharedexpenses-dev://join#${'a' * 64}';
  int created = 0;
  int joined = 0;

  @override
  bool isSignedIn = true;

  @override
  String? get currentUserId => isSignedIn ? 'owner' : null;

  @override
  SharingResult<CreatedGroupInvitation> createInvitation(HomeGroup group, int? targetKey) async {
    created++;
    final invitation = GroupInvitation(link: Uri.parse(link), expiresAt: DateTime(2027, 1, 1));
    return Right(CreatedGroupInvitation(group: group, invitation: invitation));
  }

  @override
  Future<Either<GroupSharingFailure, Unit>> revokeInvitations(HomeGroup group) async => const Right(unit);

  @override
  Future<Either<GroupSharingFailure, GroupInvitationPreview>> preview(String token) async => const Right(
    GroupInvitationPreview(name: 'Shared trip', emoji: 'T', participantName: 'Sam', alreadyMember: false),
  );

  @override
  Future<Either<GroupSharingFailure, HomeGroup>> join(String token, String name) async {
    joined++;
    const group = HomeGroup(id: 73, name: 'Shared trip', emoji: 'T', currencyCode: 'UAH', participants: ['Sam']);
    groups.groups.add(group);
    groups._updates.add(Right(List.of(groups.groups)));
    return const Right(group);
  }
}

class _InsightsCategoriesRepository implements ExpenseCategoriesRepository {
  @override
  Future<Either<ExpenseCategoriesFailure, List<ExpenseCategory>>> load() async =>
      const Right([ExpenseCategory(id: 1, name: 'Coffee', emoji: '☕', isBuiltIn: false)]);

  @override
  Future<Either<ExpenseCategoriesFailure, Unit>> add({required String name, required String emoji}) =>
      throw UnimplementedError();

  @override
  Future<Either<ExpenseCategoriesFailure, Unit>> reorder(List<int> ids) => throw UnimplementedError();

  @override
  Future<Either<ExpenseCategoriesFailure, CategoryRemovalResult>> remove(int id, {required bool confirmUsed}) =>
      throw UnimplementedError();
}

class _LostResponseExpenses extends _ExpensesRepository {
  NewGroupExpense? retry;

  @override
  Future<Either<ExpensesStorageFailure, Unit>> add(HomeGroup group, NewGroupExpense expense) async {
    attempts++;
    if (saved == null) {
      // The server committed the operation before the response was lost.
      saved = expense;
      return const Left(ExpensesStorageFailure());
    }
    retry = expense;
    return const Left(ExpensesStorageFailure.operationConflict());
  }
}

class _ExpensesRepository implements GroupExpensesRepository {
  final _earlier = <NewGroupExpense>[];
  NewGroupExpense? saved;
  int attempts = 0;

  @override
  Future<Either<ExpensesStorageFailure, Unit>> add(HomeGroup group, NewGroupExpense expense) async {
    attempts++;
    if (attempts == 1) return const Left(ExpensesStorageFailure());
    final previous = saved;
    if (previous != null) _earlier.insert(0, previous);
    saved = expense;
    return const Right(unit);
  }

  @override
  Future<Either<ExpensesStorageFailure, List<GroupExpense>>> load(HomeGroup group, {bool localOnly = false}) async {
    final latest = saved;
    if (latest == null) return const Right([]);
    final expenses = [latest, ..._earlier];
    return Right([
      for (final (index, expense) in expenses.indexed)
        GroupExpense(
          stableId: 'expense-$index',
          categoryEmoji: expense.categoryEmoji,
          categoryId: expense.categoryId,
          title: expense.title,
          payer: group.participants[expense.payerIndex],
          payerIndex: expense.payerIndex,
          splitParticipantIndices: expense.splitIndices,
          occurredAt: expense.date,
          amountInMinorUnits: expense.amountInMinorUnits,
          currencyCode: group.currencyCode,
          transferRecipientIndex: expense.transferRecipientIndex,
          transferRecipientName: switch (expense.transferRecipientIndex) {
            final int recipient => group.participants[recipient],
            null => null,
          },
        ),
    ]);
  }
}

class _GroupsRepository implements HomeGroupsRepository {
  int groupReads = 0;
  final groups = <HomeGroup>[];
  final _updates = StreamController<Either<GroupsStorageFailure, List<HomeGroup>>>.broadcast();
  bool failNextSave = false;
  GroupRemoteState remoteState = GroupRemoteState.localOnly;
  int attempts = 0;

  @override
  Stream<Either<GroupsStorageFailure, List<HomeGroup>>> watchGroups() async* {
    yield Right(List.of(groups));
    yield* _updates.stream;
  }

  @override
  Future<Either<GroupsStorageFailure, HomeGroup>> create(NewGroup group) async {
    attempts++;
    if (failNextSave) {
      failNextSave = false;
      return const Left(GroupsStorageFailure());
    }
    final saved = HomeGroup(
      id: groups.length + 1,
      name: group.name,
      emoji: group.emoji,
      currencyCode: group.currencyCode,
      participants: group.participants,
      remoteState: remoteState,
    );
    groups.insert(0, saved);
    _updates.add(Right(List.of(groups)));
    return Right(saved);
  }

  @override
  Future<Either<GroupsStorageFailure, HomeGroup?>> getGroupById(int id, {bool localOnly = false}) async {
    groupReads++;
    for (final group in groups) {
      if (group.id == id) return Right(group);
    }
    return const Right(null);
  }

  @override
  Future<Either<GroupEditFailure, HomeGroup>> saveEdit(HomeGroup original, PreparedGroupEdit edit) async {
    final index = groups.indexWhere((group) => group.id == original.id);
    if (index < 0) return const Left(GroupEditFailure.unavailable);

    final updated = edit.updatedGroup;
    groups[index] = updated;
    _updates.add(Right(List.of(groups)));
    return Right(updated);
  }

  Future<void> close() => _updates.close();
}

class _TestAssetBundle extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) => rootBundle.load(key);

  @override
  Future<String> loadString(String key, {bool cache = true}) => key == 'packages/home_feature/assets/currencies.json'
      ? Future.value(_currencyCatalog)
      : rootBundle.loadString(key, cache: cache);
}

class _TranslationsLoader extends AssetLoader {
  const _TranslationsLoader(this.translations);
  final Map<String, Map<String, dynamic>> translations;
  @override
  Future<Map<String, dynamic>> load(String path, Locale locale) =>
      Future.value(translations[locale.languageCode] ?? const {});
}

class _RetryInitializer implements ApplicationInitializer {
  int attempts = 0;
  @override
  Future<void> initialize() async {
    attempts++;
    if (attempts == 1) throw StateError("Initialization failed");
    DependencyProvider.get<StartupStatus>().markReady();
  }
}

class _BlockingInitializer implements ApplicationInitializer {
  final release = Completer<void>();
  @override
  Future<void> initialize() async {
    await release.future;
    DependencyProvider.get<StartupStatus>().markReady();
  }
}

class _AuthService implements AuthService, AuthSessionSource {
  _AuthService({AuthenticationStatus initialStatus = AuthenticationStatus.signedOut}) : session = initialStatus;
  AuthenticationStatus session;
  AuthenticationProfile? profile;
  AuthenticationFailure? _failure;
  @override
  AuthenticationProfile? get currentProfile => session == AuthenticationStatus.signedIn ? profile : null;
  @override
  AuthenticationSnapshot get current => (session: session, failure: _failure);
  final updates = StreamController<AuthenticationSnapshot>.broadcast();
  int launches = 0;
  AuthSource? lastSource;
  int signOuts = 0;
  bool failSignOut = false;
  @override
  Future<void> initialize() async {}
  void emitSession(AuthenticationStatus value, {AuthenticationFailure? failure}) {
    session = value;
    _failure = failure;
    if (value != AuthenticationStatus.signedIn) profile = null;
    updates.add(current);
  }

  @override
  Stream<AuthenticationSnapshot> watchChanges() => updates.stream;
  @override
  Future<Either<AuthenticationFailure, Unit>> launchSignIn({required AuthSource source}) async {
    launches++;
    lastSource = source;
    _failure = null;
    return const Right(unit);
  }

  @override
  Future<Either<AuthenticationFailure, Unit>> signOut() async {
    signOuts++;
    if (failSignOut) {
      const failure = AuthenticationFailure(AuthenticationFailureKind.storage);
      _failure = failure;
      updates.add(current);
      return const Left(failure);
    }
    emitSession(AuthenticationStatus.signedOut);
    return const Right(unit);
  }
}
