import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:pharmacy_hisab/main.dart';
import 'package:pharmacy_hisab/data/app_store.dart';
import 'package:pharmacy_hisab/ui/screens.dart';

void main() {
  testWidgets('Sher Pharmacy register, menu and login previews', (t) async {
    t.view.physicalSize = const Size(430, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    for (final font in [
      ('Inter', 'assets/fonts/Inter.ttf'),
      ('Georgia', 'assets/fonts/Inter-Bold.ttf'),
      ('NotoUrdu', 'assets/fonts/NotoNastaliqUrdu.ttf'),
      ('NotoArabic', 'assets/fonts/NotoSansArabic.ttf'),
      ('MaterialIcons', 'fonts/MaterialIcons-Regular.otf'),
    ]) {
      final loader = FontLoader(font.$1)..addFont(rootBundle.load(font.$2));
      await loader.load();
    }
    SharedPreferences.setMockInitialValues({});
    final a = AppStore();
    await t.runAsync(a.init);

    a.entries.clear();
    a.orders.clear();
    a.profiles.clear();
    a.state = a.ledger.empty();
    await t.runAsync(() async {
      for (final profile in [
        ('madina', 'Madina', 'suppliers'),
        ('care', 'CareBaby', 'suppliers'),
        ('pampers', 'Pampers', 'suppliers'),
        ('ali', 'Ali', 'loans'),
        ('adil', 'Adil', 'salary'),
        ('hamid', 'Hamid', 'salary'),
      ]) {
        await a.saveProfile({
          'id': profile.$1,
          'name': profile.$2,
          'module': profile.$3,
          if (profile.$3 == 'salary')
            'rate': profile.$1 == 'adil' ? '35000' : '30000',
          'active': true,
        });
      }
      Future<void> post(
        String key,
        String type,
        String party,
        int amount, {
        int paid = 0,
      }) => a.submit({
        'id': key,
        'type': type,
        'party': party,
        'amount': amount * 100,
        'reference': key,
        'date': '2026-10-14',
        'account': 'cash',
        if (type == 'expense') 'category': 'Rent',
      }, paidNow: paid * 100);
      await post('open', 'opening_cash', '', 100000);
      await post('M1', 'supplier_bill', 'madina', 35000, paid: 35000);
      await post('C1', 'supplier_bill', 'care', 90000, paid: 15000);
      await post('C2', 'supplier_bill', 'care', 20000);
      await a.submit({
        'id': 'pamp',
        'type': 'supplier_bill',
        'date': '2026-10-13',
        'reference': 'P1',
        'party': 'pampers',
        'amount': 4000000,
      });
      await a.submit({
        'id': 'pamp-instalment',
        'type': 'supplier_payment',
        'account': 'cash',
        'date': '2026-10-14',
        'allocations': [
          {'id': 'pamp', 'amount': 1000000},
        ],
        'party': 'pampers',
        'amount': 1000000,
      });
      await post('loan', 'loan_lend', 'ali', 3000);
      await post('2026-10', 'salary_accrual', 'hamid', 30000);
      await post('staff', 'salary_advance', 'hamid', 5000);
      await a.saveOrder({
        'id': 'o',
        'party': 'madina',
        'companyName': 'Madina',
        'staffId': 'hamid',
        'staffName': 'Hamid',
        'amount': 1200000,
        'date': '2026-10-14',
        'status': 'open',
        'notes': '',
        'billId': '',
        'billAmount': 0,
      });
      await a.submit({
        'id': 'dinner',
        'type': 'expense',
        'amount': 90000,
        'date': '2026-10-14',
        'category': 'Dinner',
        'account': 'cash',
      });
      await post('rent', 'expense', '', 7000);
      await post('sales', 'daily_sale_cash', '', 18500);
    });
    final key = GlobalKey();
    await t.pumpWidget(
      ProviderScope(
        overrides: [appProvider.overrideWith((ref) => a)],
        child: RepaintBoundary(key: key, child: const HisabApp()),
      ),
    );
    Future<void> shot(String name) async {
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      await t.runAsync(() async {
        final image =
            await (key.currentContext!.findRenderObject()
                    as RenderRepaintBoundary)
                .toImage();
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);

        await Directory('design/v510').create(recursive: true);
        await File(
          'design/v510/$name.png',
        ).writeAsBytes(bytes!.buffer.asUint8List());
        image.dispose();
      });
    }

    await t.runAsync(() async {
      await precacheImage(
        const AssetImage('assets/sher.png'),
        t.element(find.byType(HomeScreen)),
      );
    });
    await shot('mobile');
    t.view.physicalSize = const Size(1220, 1430);
    await shot('register');
    Future<void> tap(Finder f) async {
      await t.ensureVisible(f);
      await t.pumpAndSettle();
      await t.tap(f);
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
    }

    Future<void> updateDaily(String title, String value) async {
      await tap(find.text(title));
      await t.enterText(find.byKey(const Key('daily-amount')), value);
      await tap(find.byKey(const Key('save-daily')));
      expect(a.state['closed'], isEmpty);
    }

    expect(find.text('Expense'), findsNothing);
    await tap(find.text('Add entry'));
    await tap(find.text('Expense').first);
    expect(find.byType(NotebookEntryScreen), findsOneWidget);
    router.pop();
    await t.pumpAndSettle();
    router.pop();
    await t.pumpAndSettle();
    final before = a.balance('money:cash');
    await updateDaily('Cash in Daraz', '10000');
    expect(a.balance('money:cash'), before);
    await updateDaily('Computer sale', '20000');
    await updateDaily('Computer sale', '21000');
    expect(a.balance('money:cash'), before + 250000);
    await updateDaily('Cash in Daraz', '12500');
    expect(a.drawerCount('2026-10-14'), 1250000);
    expect(a.computerSale('2026-10-14')!['amount'], 2100000);
    t.view.physicalSize = const Size(390, 850);
    await t.pumpAndSettle();
    await tap(find.text('Add profile'));
    expect(find.text('Profile type'), findsWidgets);
    await shot('profile-form');
    await tap(find.text('Profile type').first);
    expect(find.text('Zakat recipients'), findsNothing);
    await tap(find.text('Staff profiles').last);
    await t.enterText(find.byKey(const Key('profile-name')), 'Sami');
    await t.enterText(find.byKey(const Key('profile-salary')), '32000');
    await tap(find.text('Daily').last);
    expect(find.text('Daily salary (Rs)'), findsWidgets);
    await tap(find.text('Weekly').last);
    await t.enterText(find.byKey(const Key('profile-salary')), '8000');
    await shot('staff-form');
    await tap(find.text('Cancel'));
    t.view.physicalSize = const Size(1220, 1430);
    await t.pumpAndSettle();
    await tap(find.byTooltip('Previous day'));
    expect(find.byIcon(Icons.arrow_back), findsNothing);
    expect(find.text('CareBaby'), findsNothing);
    expect(find.text('40,000'), findsWidgets);
    await tap(find.byTooltip('Next day'));
    expect(find.text('CareBaby'), findsNWidgets(2));
    await tap(find.byTooltip('Next day'));
    expect(find.text('CareBaby'), findsWidgets);
    expect(find.text('95,000'), findsWidgets);
    expect(find.textContaining('Madina · open'), findsWidgets);
    await shot('next-day');
    await t.pumpAndSettle();
    await tap(find.byTooltip('Previous day'));
    await tap(find.textContaining('Receive in bank').first);
    expect(find.text('Sender name'), findsWidgets);
    await tap(find.text('Add bank / wallet'));
    await t.enterText(find.byKey(const Key('wallet-name')), 'Easypaisa Abbas');
    await tap(find.text('Save').last);
    await tap(find.text('Edit account name'));
    await t.enterText(find.byKey(const Key('wallet-name')), 'JazzCash Umar');
    await tap(find.text('Save').last);
    expect(a.people('people').single['name'], 'JazzCash Umar');
    await shot('bank');
    await tap(find.byIcon(Icons.arrow_back));
    await tap(find.textContaining('+  Outside medicine'));
    await t.enterText(find.byKey(const Key('notebook-amount')), '10000');
    await t.enterText(find.byKey(const Key('outside-notes')), 'City Pharmacy');
    await tap(find.byKey(const ValueKey('account-expense')));
    await tap(find.text('Bank').last);
    await tap(find.byKey(const ValueKey('wallet-Bank')));
    await tap(find.text('JazzCash Umar').last);
    await shot('outside');
    await tap(find.byKey(const Key('notebook-save')));
    expect(find.text('Rs 10,000'), findsWidgets);
    await tap(find.text('Save').last);
    expect(a.balance('money:bank'), -1000000);
    expect(a.entries.first['channel'], 'JazzCash Umar');
    expect(a.entries.first['category'], 'Outside medicine');
    expect(find.text('10,000'), findsWidgets);
    await tap(find.text('CareBaby').first);
    await tap(find.text('Full ograei history'));
    expect(find.text('Rs 95,000'), findsWidgets);
    t.view.physicalSize = const Size(390, 920);
    await shot('history');
    t.view.physicalSize = const Size(1220, 1430);
    await t.pumpAndSettle();
    await tap(find.byIcon(Icons.arrow_back));
    await tap(find.text('Expenses').last);
    expect(find.textContaining('City Pharmacy'), findsNothing);
    await tap(find.text('Dinner'));
    expect(find.text('Edit'), findsOneWidget);
    expect(find.text('Remove / reverse entry'), findsOneWidget);
    Navigator.of(t.element(find.text('Edit'))).pop();
    await t.pumpAndSettle();
    await tap(find.text('Home'));
    await tap(find.textContaining('Madina · open'));
    expect(find.text('Edit order'), findsOneWidget);
    await tap(find.text('Remove order'));
    await tap(find.text('Remove order').last);
    expect(a.orders.single['status'], 'cancelled');
    expect(find.textContaining('Madina · open'), findsNothing);
    await tap(find.text('Staff').last);
    t.view.physicalSize = const Size(390, 930);
    ScaffoldMessenger.of(t.element(find.byType(HomeScreen))).clearSnackBars();
    await t.pump(const Duration(seconds: 5));
    await shot('staff');
    expect(find.text('Rs 25,000'), findsWidgets);
    expect(find.text('Rs 35,000'), findsWidgets);
    a.toggleLanguage();
    await shot('urdu');
    a.toggleLanguage();
    await t.pumpAndSettle();
    await tap(find.byKey(const Key('profile-edit-adil')));
    await t.enterText(find.byKey(const Key('profile-name')), 'Adil Khan');
    await t.enterText(find.byKey(const Key('profile-salary')), '37000');
    await tap(find.text('Save profile'));
    expect(find.text('Rs 37,000'), findsWidgets);
    expect(a.name('adil'), 'Adil Khan');
    await tap(find.byKey(const Key('profile-delete-adil')));
    await tap(find.text('Move to bin'));
    expect(a.people('salary').length, 1);
    await tap(find.text('All profiles'));
    ScaffoldMessenger.of(
      t.element(find.byType(ProfilesScreen)),
    ).clearSnackBars();
    await t.pump(const Duration(seconds: 5));
    await shot('profiles');
    await tap(find.text('Recycle bin'));
    await tap(find.byKey(const Key('profile-edit-adil')));
    expect(a.people('salary').length, 2);
    await tap(find.byIcon(Icons.arrow_back));
    await tap(find.byIcon(Icons.arrow_back));
    t.view.physicalSize = const Size(1220, 1430);
    await t.pumpAndSettle();
    await tap(find.text('Loans').last);
    t.view.physicalSize = const Size(390, 850);
    await shot('loans');
    await tap(find.text('Ali').first);
    await tap(find.text('Receive loan').last);
    expect(find.text('Rs 3,000'), findsWidgets);
    await tap(find.byIcon(Icons.arrow_back));
    expect(find.byType(HomeScreen), findsOneWidget);

    t.view.physicalSize = const Size(430, 900);
    router.go('/accounts');
    await shot('accounts');
    expect(find.text('JazzCash Umar'), findsOneWidget);
    await tap(find.text('Delete'));
    await tap(find.text('Move to bin'));
    expect(a.people('people'), isEmpty);
    expect(a.balance('money:bank'), -1000000);
    await t.runAsync(() async {
      for (final type in ['capital', 'withdrawal']) {
        await a.submit({
          'id': 'fund-$type',
          'type': type,
          'party': a.owners.first['id'],
          'amount': type == 'capital' ? 2500000 : 500000,
          'date': '2026-10-15',
          'account': 'cash',
        });
      }
    });
    router.go('/funds');
    await shot('funds');
    expect(find.text('Rs 120,000'), findsOneWidget);
    await tap(find.text('Edit starting money'));
    expect(find.byKey(const Key('edit-entry-amount')), findsOneWidget);
    await t.enterText(find.byKey(const Key('edit-entry-amount')), '110000');
    await tap(find.text('Save'));
    expect(find.text('Rs 130,000'), findsOneWidget);
    await tap(find.text('Add funds'));
    expect(find.text('Select owner'), findsWidgets);
    router.go('/reports?module=expenses');
    await shot('expenses-report');
    router.go('/entry?type=zakat');
    await shot('zakat');
    expect(find.text('Select person'), findsNothing);
    await t.enterText(find.byKey(const Key('notebook-amount')), '830');
    await tap(find.text('Save entry'));
    await tap(find.text('Save').last);
    expect(a.entries.first['type'], 'zakat');
    expect(a.entries.first['amount'], 83000);
    expect(a.people('zakat'), isEmpty);
    router.go('/entry');
    await shot('entry');
    router.go('/');
    await t.pumpAndSettle();
    await tap(find.text('Add profile'));
    await tap(find.text('Profile type').first);
    await tap(find.text('Staff profiles').last);
    await t.enterText(find.byKey(const Key('profile-name')), 'Sami');
    await t.enterText(find.byKey(const Key('profile-salary')), '32000');
    await tap(find.text('Weekly').last);
    await tap(find.text('Save profile'));
    final staff = a.people('salary').singleWhere((p) => p['name'] == 'Sami');
    expect(staffBasis(staff), 'Weekly');
    expect(a.salaryDue(staff['id']), 3200000);
    expect(
      a.entries.where(
        (e) => e['party'] == staff['id'] && e['type'] == 'salary_accrual',
      ),
      hasLength(1),
    );
    await t.pumpWidget(
      ProviderScope(
        overrides: [appProvider.overrideWith((ref) => a)],
        child: RepaintBoundary(
          key: key,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: theme(false, false),
            home: LoginScreen(authenticate: (_, _) async => 'preview'),
          ),
        ),
      ),
    );
    await shot('login');
  });
}
