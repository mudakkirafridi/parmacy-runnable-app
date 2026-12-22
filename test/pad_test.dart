import 'package:flutter/material.dart';
import 'package:pharmacy_hisab/core/ledger.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:pharmacy_hisab/data/app_store.dart';
import 'package:pharmacy_hisab/ui/screens.dart';
import 'package:pharmacy_hisab/main.dart';
import 'package:pharmacy_hisab/features/reports/export.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AppStore a;
  const day = '2026-10-14';
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    a = AppStore();
    await a.init();
    a.entries.clear();
    a.orders.clear();
    a.profiles.clear();
    a.state = a.ledger.empty();
    await a.saveProfile({
      'id': 'care',
      'name': 'CareBaby',
      'module': 'suppliers',
      'active': true,
    });
  });
  Future<void> post(
    String type,
    int rs, {
    String party = '',
    String date = day,
    int paid = 0,
    String account = 'cash',
  }) => a.submit({
    'id': type,
    'type': type,
    'amount': rs * 100,
    'party': party,
    'date': date,
    'account': account,
    'reference': '2026-10',
    if (type == 'supplier_payment')
      'allocations': a.allocateOldest(
        'suppliers',
        party,
        rs * 100,
        allowExcess: false,
      ),
  }, paidNow: paid * 100);
  test(
    'Unpaid balances carry forward, daily payments reset and settled loans leave the list',
    () async {
      await post('supplier_bill', 40000, party: 'care', paid: 12000);
      await post('loan_lend', 5000, party: 'ali');
      DayRegister page(String day) {
        final period = PadPeriod(a.entries, day, day);
        return DayRegister(a.entries, period)..showOutstanding(period);
      }

      const tomorrow = '2026-10-15';
      final pending = page(tomorrow);
      expect(pending.companies['care']!.due, 2800000);
      expect(pending.companies['care']!.ograei, 0);
      expect(pending.customers['ali']!.due, 500000);
      await post('supplier_payment', 10000, party: 'care', date: tomorrow);
      await post('loan_collect', 5000, party: 'ali', date: tomorrow);
      final paid = page(tomorrow);
      expect(paid.companies['care']!.due, 1800000);
      expect(paid.companies['care']!.ograei, 1000000);
      expect(paid.customers, isEmpty);
      expect(page(day).customers['ali']!.due, 500000);
      expect(page('2026-10-16').companies['care']!.ograei, 0);
      expect(a.entries.where((e) => e['party'] == 'ali'), hasLength(2));
    },
  );
  test(
    'Pay periods are unique by staff and basis, and do not pay cash until payment',
    () async {
      expect(salaryPeriodFor('Weekly', '2026-10-18'), 'W-2026-10-12');
      expect(salaryPeriodFor('Weekly', '2026-10-19'), 'W-2026-10-19');
      expect(salaryPeriodFor('Weekly', '2026-01-01'), 'W-2025-12-29');
      expect(staffBasis({}), 'Monthly');
      for (final basis in salaryBases) {
        final profile = <String, dynamic>{
          'id': basis,
          'module': 'salary',
          'name': 'Staff $basis',
          'active': true,
          'basis': basis,
          'rate': '1200',
        };
        final period = salaryPeriodFor(basis, day);
        await a.saveStaffProfile(
          profile,
          salaryPeriod: period,
          salaryAmount: 120000,
          salaryDate: day,
        );
        expect(a.salaryDue(basis), 120000);
        expect(a.balance('money:cash'), 0);
        expect(
          () => a.salaryAccrual(profile, period, 120000, date: day),
          throwsStateError,
        );
        final next = basis == 'Daily'
            ? '2026-10-15'
            : basis == 'Weekly'
            ? '2026-10-19'
            : '2026-11-01';
        await a.submit(
          a.salaryAccrual(
            profile,
            salaryPeriodFor(basis, next),
            120000,
            date: next,
          ),
        );
        expect(a.salaryDue(basis), 240000);
      }
    },
  );
  test('amounts round-trip in exact paisa', () {
    for (final n in [
      1,
      9,
      10,
      99,
      100,
      999999,
      1000000,
      1000001,
      99999999999,
      900000000000,
    ]) {
      expect(paisa(money(n).substring(3)), n);
    }
    expect(money(paisa('10000')), 'Rs 10,000');
    expect(money(-1000001), 'Rs -10,000.01');
  });
  test('CareBaby part payment, next payment and historical balances', () async {
    await post('opening_cash', 100000);
    await post('supplier_bill', 50000, party: 'care', paid: 20000);
    expect(a.balance('money:cash'), 8000000);
    expect(a.balance('supplier:care'), -3000000);
    expect(a.bills('suppliers', 'care').single['remaining'], 3000000);
    await post('supplier_payment', 5000, party: 'care', date: '2026-10-15');
    final period = PadPeriod(a.entries, day, day);
    expect(period.opening, 10000000);
    expect(period.closing, 8000000);
    expect(period.spent, 2000000);
    expect(period.balance('supplier:care'), -3000000);
    expect(a.balance('supplier:care'), -2500000);
    expect(a.balance('money:cash'), 7500000);
  });
  test('invalid paid amount posts nothing', () async {
    await expectLater(
      post('supplier_bill', 50000, party: 'care', paid: 51000),
      throwsStateError,
    );
    expect(a.entries, isEmpty);
  });
  test(
    'staff advance deducted once, customer collections and bank receipts',
    () async {
      await post('salary_advance', 5000, party: 'staff');
      await post('salary_accrual', 30000, party: 'staff');
      expect(a.salaryDue('staff'), 2500000);
      await post('salary_payment', 25000, party: 'staff');
      expect(a.salaryDue('staff'), 0);
      expect(a.balance('salaryAdvance:staff'), 0);
      await post('loan_lend', 1200, party: 'customer');
      await post('loan_collect', 200, party: 'customer');
      await post('balance_in', 6000, account: 'bank');
      expect(a.balance('loanAsset:customer'), 100000);
      expect(a.balance('money:cash'), -3100000);
      expect(a.balance('money:bank'), 600000);
    },
  );
  for (final width in [360.0, 1200.0]) {
    testWidgets('register and reports at $width', (t) async {
      t.view.physicalSize = Size(width, 1050);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      await post('opening_cash', 100000);
      await post('supplier_bill', 50000, party: 'care', paid: 20000);
      for (final page in [
        const HomeScreen(),
        const ReportsScreen(),
        const NotebookEntryScreen(),
        const NotebookEntryScreen(
          initialType: 'supplier_bill',
          initialParty: 'care',
        ),
      ]) {
        await t.pumpWidget(
          ProviderScope(
            overrides: [appProvider.overrideWith((ref) => a)],
            child: MaterialApp(theme: theme(false, false), home: page),
          ),
        );
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
        if (page is HomeScreen || page is ReportsScreen) {
          expect(find.text('30,000'), findsWidgets);
          expect(find.textContaining('80,000'), findsWidgets);
        }
      }
    });
  }

  testWidgets('bill form saves both amounts and returns to the register', (
    t,
  ) async {
    t.view.physicalSize = const Size(430, 1150);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(
      ProviderScope(
        overrides: [appProvider.overrideWith((ref) => a)],
        child: const HisabApp(),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('Starting money'), findsOneWidget);
    await t.tap(find.text('Opening cash / bank'));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('notebook-amount')), '100000');
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('notebook-save')));
    await t.pumpAndSettle();
    await t.tap(find.text('Save').last);
    await t.pumpAndSettle();
    expect(a.balance('money:cash'), 10000000);
    expect(find.text('Starting money'), findsNothing);
    expect(find.text('Reports'), findsNothing);
    expect(find.text('Entries'), findsNothing);
    expect(find.text('Cash in Daraz'), findsOneWidget);
    expect(find.text('Computer sale'), findsOneWidget);
    await t.tap(find.text('Add entry'));
    await t.pumpAndSettle();
    await t.tap(find.text('Company bill'));
    await t.pumpAndSettle();
    await t.tap(find.byIcon(Icons.arrow_back));
    await t.pumpAndSettle();
    expect(find.text('Orders & returns'), findsOneWidget);
    await t.tap(find.text('Company bill'));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('notebook-party-supplier_bill-')));
    await t.pumpAndSettle();
    await t.tap(find.text('CareBaby').last);
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('notebook-amount')), '50000');
    await t.enterText(find.byKey(const Key('paid-now')), '20000');
    await t.pumpAndSettle();
    expect(find.text('Rs 30,000'), findsWidgets);
    await t.tap(find.byKey(const Key('notebook-save')));
    await t.pumpAndSettle();
    await t.tap(find.text('Save').last);
    await t.pumpAndSettle();
    expect(a.balance('money:cash'), 8000000);
    expect(a.balance('supplier:care'), -3000000);
    expect(find.byType(HomeScreen), findsOneWidget);
    await t.tap(find.byTooltip('Date range'));
    await t.pumpAndSettle();
    expect(find.text('30,000'), findsWidgets);
    a.toggleLanguage();
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
  });

  test(
    'owner funds, rent, wallet and transfers reconcile without closing',
    () async {
      await post('opening_cash', 100000);
      await post('capital', 15000, party: a.owners.first['id']);
      await a.submit({
        'id': 'rent',
        'type': 'expense',
        'amount': 250000,
        'date': day,
        'account': 'cash',
        'category': 'Rent',
      });
      await a.submit({
        'id': 'wallet',
        'type': 'balance_in',
        'amount': 200000,
        'date': day,
        'account': 'bank',
        'channel': 'Easypaisa · Owner',
        'notes': 'From Ali',
      });
      await a.submit({
        'id': 'move',
        'type': 'transfer',
        'amount': 50000,
        'date': day,
        'account': 'bank',
        'target': 'cash',
      });
      final d = PadPeriod(a.entries, day, day);
      expect(d.received, 1700000);
      expect(d.spent, 250000);
      expect(d.closing, 11450000);
      expect(d.balance('money:bank'), 150000);
      expect(d.balance('money:cash'), 11300000);
      expect(
        a.entries.firstWhere((e) => e['id'] == 'wallet')['channel'],
        'Easypaisa · Owner',
      );
      await a.saveDrawerCount(day, 11299900);
      expect(a.drawerCount(day)! - a.balance('money:cash'), -100);
      expect(a.state['closed'], isEmpty);
    },
  );
  test('same bill retry does not duplicate the initial payment', () async {
    await post('supplier_bill', 50000, party: 'care', paid: 20000);
    await post('supplier_bill', 50000, party: 'care', paid: 20000);
    expect(a.entries.length, 2);
    expect(a.balance('money:cash'), -2000000);
  });

  test('full bill stays separate from rolling ograei and repayments', () async {
    Future<void> bill(String id, String company, int total, int paid) =>
        a.submit({
          'id': id,
          'type': 'supplier_bill',
          'amount': total * 100,
          'reference': id,
          'party': company,
          'date': day,
          'account': 'cash',
        }, paidNow: paid * 100);
    await post('opening_cash', 100000);
    await bill('m', 'madina', 35000, 35000);
    await bill('c1', 'care', 90000, 15000);
    expect(a.balance('supplier:care'), -7500000);
    await bill('c2', 'care', 20000, 0);
    DayRegister pad(String date) =>
        DayRegister(a.entries, PadPeriod(a.entries, date, date));
    final first = pad(day).companies;
    expect(first['madina']!.due, 0);
    expect(first['madina']!.ograei, 0);
    expect(first['care']!.initial, 1500000);
    expect(first['care']!.ograei, 0);
    expect(first['madina']!.paid, 3500000);
    expect(first['care']!.bill, 11000000);
    expect(first['care']!.due, 9500000);
    expect(first['care']!.paid, 1500000);
    expect(a.balance('money:cash'), 5000000);
    await post('supplier_payment', 5000, party: 'care', date: '2026-10-15');
    final next = pad('2026-10-15').companies;
    expect(next.keys, ['care']);
    expect(next['care']!.bill, 0);
    expect(next['care']!.ograei, 500000);
    expect(next['care']!.initial, 0);
    expect(next['care']!.due, 9000000);
    expect(pad(day).companies['care']!.due, 9500000);
    expect(pad('2026-10-16').companies, isEmpty);
    final report = latestReportData(
      buildReportData(
        a,
        a.entries,
        '2000-01-01',
        '2026-10-16',
        'Company history',
        module: 'company_history',
        party: 'care',
      ),
    );
    expect(report.rows.first, [
      '—',
      '—',
      'Rs 5,000',
      'Rs 90,000',
      '—',
      '2026-10-15',
    ]);
    expect(report.rows.length, 4);
    expect(a.balance('money:cash'), 4500000);
  });
  test('only seeded labels are removed when loading a workspace', () {
    final data = a.snapshot();
    data['entries'] = [
      {
        'id': 'test-pad52-carebill',
        'partyName': 'CareBaby (TEST)',
        'notes': 'TEST - Stock purchase',
      },
      {'id': 'ordinary', 'notes': 'TEST - retain'},
    ];
    a.restore(data);
    expect(a.entries.first['partyName'], 'CareBaby');
    expect(a.entries.first['notes'], 'Stock purchase');
    expect(a.entries.last['notes'], 'TEST - retain');
  });

  test(
    'medicine credit offsets gross sales and stays separate from pharmacy debts',
    () async {
      await post('daily_sale_cash', 10000);
      await post('loan_lend', 2000, party: 'ali');
      expect(a.balance('money:cash'), 800000);
      await post('loan_borrow', 5000, party: 'ali');
      const tomorrow = '2026-10-15';
      await post('loan_collect', 800, party: 'ali', date: tomorrow);
      await post('loan_repay', 900, party: 'ali', date: tomorrow);
      final next = DayRegister(
        a.entries,
        PadPeriod(a.entries, tomorrow, tomorrow),
      );
      expect(next.customers['ali']!.bill, 0);
      expect(next.customers['ali']!.paid, 80000);
      expect(next.customers['ali']!.due, 120000);
      expect(next.lenders['ali']!.paid, 90000);
      expect(next.lenders['ali']!.due, 410000);
      expect(a.balance('money:cash'), 1290000);
    },
  );

  test(
    'Same day instalments and bank transfers remain distinct in history',
    () async {
      await post('supplier_bill', 40000, party: 'care', paid: 12000);
      await post('supplier_payment', 10000, party: 'care');
      final line = DayRegister(
        a.entries,
        PadPeriod(a.entries, day, day),
      ).companies['care']!;
      expect(
        [line.bill, line.initial, line.ograei, line.due],
        [4000000, 1200000, 1000000, 1800000],
      );
      final og = buildReportData(
        a,
        a.entries,
        day,
        day,
        'Ograei',
        module: 'ograi',
      );
      expect(og.rows.length, 1);
      expect(og.rows.single, contains('Rs 10,000'));
      for (final t in ['balance_in', 'balance_out']) {
        await a.submit({
          'id': t,
          'type': t,
          'amount': t == 'balance_in' ? 500000 : 150000,
          'account': 'bank',
          'channel': 'Easypaisa · Pharmacy',
          'notes': 'Ali',
          'date': day,
        });
      }
      final d = PadPeriod(a.entries, day, day);
      expect(d.balance('money:bank'), 350000);
      expect(d.sales, 0);
      final bank = buildReportData(
        a,
        a.entries.where((e) => e['account'] == 'bank').toList(),
        day,
        day,
        'Bank history',
        module: 'bank',
      );
      expect(bank.rows.first.first, contains('Ali'));
      expect(bank.summary['Balance'], 'Rs 3,500');
      final company = latestReportData(
        buildReportData(
          a,
          a.entries,
          day,
          day,
          'Company history',
          module: 'company_history',
        ),
      );
      expect((await buildReportPdf(company)).take(4), [37, 80, 68, 70]);
      expect((await buildReportPictures(company)).single.take(4), [
        137,
        80,
        78,
        71,
      ]);
    },
  );

  test(
    'starting funds and past dates reconcile with outside purchases and zakat',
    () async {
      await post('opening_cash', 100000);
      await post('supplier_bill', 40000, party: 'care', paid: 12000);
      await post('daily_sale_cash', 5000);
      await a.saveDrawerCount(day, 9300000);
      await a.submit({
        'type': 'expense',
        'id': 'outside',
        'amount': 150000,
        'date': day,
        'account': 'cash',
        'category': 'Outside medicine',
      });
      await a.submit({
        'type': 'expense',
        'id': 'meal',
        'amount': 90000,
        'date': day,
        'account': 'cash',
        'category': 'Dinner',
      });
      await post('zakat', 600, party: 'care');
      final dayBook = PadPeriod(a.entries, day, day),
          reg = DayRegister(a.entries, dayBook);
      expect(reg.expenses.single['category'], 'Dinner');
      expect(reg.outside.single['amount'], 150000);
      expect(reg.zakat.single['amount'], 60000);
      expect(dayBook.closing, 9000000);
      await post('supplier_payment', 10000, party: 'care', date: '2026-10-15');
      final summary = buildReportData(
        a,
        a.entries.where((e) => e['date'] == day).toList(),
        '2000-01-01',
        day,
        'All reports',
      ).summary;
      expect(summary['Opening'], 'Rs 100,000');
      expect(summary['Expenses (period)'], 'Rs 900');
      expect(summary['Outside medicine'], 'Rs 1,500');
      expect(summary['Closing balance'], 'Rs 90,000');
      expect(summary['Remaining company payments'], 'Rs 28,000');
      expect(a.state['closed'], isEmpty);
    },
  );
}
