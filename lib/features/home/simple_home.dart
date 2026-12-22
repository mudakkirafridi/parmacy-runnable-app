part of '../../ui/screens.dart';

class HomeScreen extends ConsumerStatefulWidget {
  final bool report;
  final int section;
  final String? selectedDate;
  const HomeScreen({
    super.key,
    this.report = false,
    this.section = 0,
    this.selectedDate,
  });
  @override
  ConsumerState<HomeScreen> createState() => _HomeState();
}

// Read posted effects, including reversals, so historical balances reconcile.
class PadPeriod {
  final String from, to;
  final balances = <String, int>{}, changes = <String, int>{};
  final rows = <Json>[];
  int received = 0, spent = 0;
  PadPeriod(Iterable<Json> entries, this.from, this.to) {
    for (final e in entries) {
      final date = e['date'] as String;
      if (date.compareTo(to) > 0) continue;
      final active = date.compareTo(from) >= 0;
      if (active) rows.add(e);
      int movement = 0;
      for (final item in (e['effects'] as Json).entries) {
        final key = item.key, n = item.value as int;
        balances[key] = (balances[key] ?? 0) + n;
        if (active) {
          changes[key] = (changes[key] ?? 0) + n;
          if (key.startsWith('money:')) movement += n;
        }
      }
      if (e["type"] == "opening_cash") continue;
      received += max(0, movement);
      spent += max(0, -movement);
    }
    rows.sort((x, y) => y['date'].compareTo(x['date']));
  }
  int get closing => balances.entries
      .where((e) => e.key.startsWith('money:'))
      .fold<int>(0, (s, e) => s + e.value);
  int get opening => closing - received + spent;
  int get sales =>
      -(changes['netSales'] ?? 0) -
      (changes['sales'] ?? 0) -
      (changes['returns'] ?? 0);
  int change(String k) => changes[k] ?? 0;
  int balance(String k) => balances[k] ?? 0;
}

// Activity is restricted to the chosen dates. Only the closing balance
// includes earlier days. Same-day reversals cancel the original movement.
class RegisterLine {
  int bill = 0, initial = 0, paid = 0, refund = 0, returned = 0, due = 0;
  int get ograei => paid - initial + refund;
  bool get empty =>
      bill == 0 && initial == 0 && ograei == 0 && returned == 0 && refund == 0;
}

class DayRegister {
  final companies = <String, RegisterLine>{},
      customers = <String, RegisterLine>{},
      lenders = <String, RegisterLine>{},
      staff = <String, RegisterLine>{};
  final expenses = <Json>[], outside = <Json>[], zakat = <Json>[];
  final orderPayments = <String, int>{};
  final channels = <String, int>{};
  void showOutstanding(PadPeriod period) {
    for (final item in period.balances.entries) {
      if (item.value == 0) continue;
      final key = item.key;
      if (key.startsWith('supplier:') && item.value < 0) {
        companies
            .putIfAbsent(key.substring('supplier:'.length), RegisterLine.new)
            .due = -item
            .value;
      } else if (key.startsWith('loanAsset:')) {
        customers
            .putIfAbsent(key.substring('loanAsset:'.length), RegisterLine.new)
            .due = item
            .value;
      } else if (key.startsWith('loanDebt:')) {
        lenders
            .putIfAbsent(key.substring('loanDebt:'.length), RegisterLine.new)
            .due = -item
            .value;
      }
    }
    customers.removeWhere((_, line) => line.due == 0);
    lenders.removeWhere((_, line) => line.due == 0);
  }

  DayRegister(List<Json> history, PadPeriod period) {
    final byId = {for (final e in history) e['id']: e};
    final reversed = {
      for (final e in period.rows)
        if (e['type'] == 'reversal') e['reference'],
    };
    for (final e in period.rows) {
      final undo = e['type'] == 'reversal';
      final original = undo ? byId[e['reference']] : e;
      if (original == null) continue;
      final id = original['party'] as String? ?? '';
      final n = (e['amount'] as int) * (undo ? -1 : 1);
      final fx = e['effects'] as Json;
      if (fx['money:bank'] != null) {
        final channel = original['channel'] as String? ?? 'Bank';
        channels[channel] =
            (channels[channel] ?? 0) + (fx['money:bank'] as int);
      }
      RegisterLine line(Map<String, RegisterLine> table) =>
          table.putIfAbsent(id, RegisterLine.new);
      switch (original['type']) {
        case 'supplier_bill':
        case 'opening_supplier':
          line(companies).bill += n;
        case 'supplier_payment':
          line(companies).paid += n;
          if (paidWithBill(original)) line(companies).initial += n;
          for (final allocation in original['allocations'] ?? []) {
            final key = allocation['id'];
            orderPayments[key] =
                (orderPayments[key] ?? 0) +
                (undo ? -1 : 1) * (allocation['amount'] as int);
          }
        case 'supplier_refund':
          line(companies).paid -= n;
          line(companies).refund += n;
        case 'supplier_return':
          line(companies).returned += n;
        case 'loan_lend':
        case 'opening_loan_asset':
          line(customers).bill += n;
        case 'loan_collect':
          line(customers).paid += n;
        case 'loan_borrow':
        case 'opening_loan_debt':
          line(lenders).bill += n;
        case 'loan_repay':
          line(lenders).paid += n;
        case 'salary_advance':
          line(staff).bill += n;
        case 'salary_apply':
          line(staff).paid += n;
        case 'expense':
        case 'rent_payment':
          if (!reversed.contains(original['id'])) {
            if (original['category'] == 'Outside medicine') {
              outside.add({...original, ...e});
            } else {
              expenses.add(e);
            }
          }
        case 'zakat':
        case 'company_zakat':
          if (!reversed.contains(original['id']))
            zakat.add({...original, ...e});
      }
    }
    for (final table in [companies, customers, lenders, staff]) {
      table.removeWhere((_, line) => line.empty);
      for (final item in table.entries) {
        final id = item.key;
        item.value.due = table == companies
            ? -period.balance('supplier:$id')
            : table == customers
            ? period.balance('loanAsset:$id')
            : table == lenders
            ? -period.balance('loanDebt:$id')
            : max(
                0,
                period.balance('salaryAdvance:$id') +
                    period.balance('salary:$id'),
              );
      }
    }
  }
}

class _HomeState extends ConsumerState<HomeScreen> {
  late String from, to;
  int historyLimit = 6;
  @override
  void initState() {
    super.initState();
    to =
        widget.selectedDate ??
        (ref.read(appProvider).live ? today() : '2026-10-14');
    from = widget.report ? '${to.substring(0, 7)}-01' : to;
  }

  void changeDate(String date) {
    if (date != to) context.push('/day/$date?section=${widget.section}');
  }

  Future<void> pick() async {
    final first = DateTime(2000), last = DateTime.parse(today());
    if (widget.report) {
      final range = await showDateRangePicker(
        context: context,
        firstDate: first,
        lastDate: last,
        initialDateRange: DateTimeRange(
          start: DateTime.parse(from),
          end: DateTime.parse(to),
        ),
      );
      if (range != null && mounted) {
        setState(() {
          from = DateFormat('yyyy-MM-dd').format(range.start);
          to = DateFormat('yyyy-MM-dd').format(range.end);
        });
      }
    } else {
      final day = await showDatePicker(
        context: context,
        firstDate: first,
        lastDate: last,
        initialDate: DateTime.parse(to),
      );
      if (day != null && mounted) {
        final selected = DateFormat('yyyy-MM-dd').format(day);
        changeDate(selected);
      }
    }
  }

  @override
  Widget build(BuildContext c) {
    final a = ref.watch(appProvider), report = widget.report;
    final period = PadPeriod(a.entries, from, to);
    bool inside(String day) =>
        day.compareTo(from) >= 0 && day.compareTo(to) <= 0;
    final orders = a.orders
        .where(
          (e) =>
              e['status'] != 'cancelled' &&
              (inside(e['date']) ||
                  (!report &&
                      e['status'] == 'open' &&
                      e['date'].compareTo(from) < 0)),
        )
        .toList();
    final close = a.state['closed']?[to];
    final cash = period.balance('money:cash');
    final ink = a.dark ? const Color(0xffc8dafa) : const Color(0xff203e73);
    const indigo = Color(0xff284a84);
    final line = BorderSide(color: ink.withValues(alpha: .28));
    String num(int n) => money(n).substring(3);
    String label(String s) => a.tr(s);
    void add([
      String type = '',
      String party = '',
      String category = 'Expense',
    ]) {
      c.push(
        Uri(
          path: '/entry',
          queryParameters: {
            if (type.isNotEmpty) 'type': type,
            if (party.isNotEmpty) 'party': party,
          },
        ).toString(),
        extra: <String, dynamic>{'date': to, 'category': category},
      );
    }

    Widget row(
      List<String> values, {
      List<int>? widths,
      bool header = false,
      bool total = false,
      VoidCallback? tap,
    }) {
      return InkWell(
        onTap: tap,
        child: Container(
          decoration: BoxDecoration(
            color: header
                ? indigo
                : total
                ? ink.withValues(alpha: .08)
                : null,
            border: Border(bottom: line),
          ),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (int i = 0; i < values.length; i++)
                  Expanded(
                    flex: widths?[i] ?? 1,
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 38),
                      decoration: BoxDecoration(
                        border: i == 0
                            ? null
                            : BorderDirectional(
                                start: header
                                    ? const BorderSide(color: Colors.white30)
                                    : line,
                              ),
                      ),
                      padding: EdgeInsets.symmetric(
                        horizontal: widths?.length == 5 ? 3 : 8,
                        vertical: 9,
                      ),
                      alignment: header
                          ? Alignment.center
                          : i == 0
                          ? AlignmentDirectional.centerStart
                          : AlignmentDirectional.centerEnd,
                      child: DefaultTextStyle(
                        style: TextStyle(
                          fontFamily: a.ur ? 'NotoUrdu' : 'Inter',
                          fontSize:
                              widths?.length == 5 &&
                                  MediaQuery.sizeOf(c).width < 480
                              ? 12
                              : 14,
                          height: a.ur ? 2.2 : 1.3,
                          color: header ? Colors.white : ink,
                          fontWeight: header || total
                              ? FontWeight.w700
                              : FontWeight.w500,
                        ),
                        child: header || i == 0
                            ? Text(
                                values[i],
                                textAlign: header ? TextAlign.center : null,
                              )
                            : FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(values[i]),
                              ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
    }

    Widget section(List<Widget> rows) => Container(
      decoration: BoxDecoration(
        border: Border(left: line, right: line),
      ),
      child: Column(children: rows),
    );
    Widget link(String title, VoidCallback tap) => InkWell(
      onTap: tap,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 10),
        decoration: BoxDecoration(border: Border(bottom: line)),
        child: Text(
          '+  ${label(title)}',
          style: TextStyle(color: ink, fontWeight: FontWeight.w700),
        ),
      ),
    );
    final register = DayRegister(a.entries, period);
    if (!report) register.showOutstanding(period);
    final payments = register.orderPayments, channels = register.channels;
    final locked = (a.state['closed'] as Json).keys.any(
      (d) => d.compareTo(to) >= 0,
    );
    bool canAdd(String module) => !report && !locked && a.canPost(module);
    String dash(int n) => n == 0 ? '—' : num(n);
    int sum(Iterable<int> ns) => ns.fold(0, (s, n) => s + n);
    Widget actions(String first, String one, String second, String two) => Row(
      children: [
        for (final button in [(first, one), (second, two)])
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(3),
              child: FilledButton(
                onPressed: () => add(button.$2),
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 48),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 8,
                  ),
                  textStyle: TextStyle(
                    fontFamily: a.ur ? 'NotoUrdu' : 'Inter',
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                child: Text(label(button.$1), textAlign: TextAlign.center),
              ),
            ),
          ),
      ],
    );
    final companies = register.companies;
    final tab = widget.section.clamp(0, 3);
    Widget heading(String title, IconData icon) => Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 8),
      child: Row(
        children: [
          Icon(icon, size: 20, color: ink),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              label(title),
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: ink,
              ),
            ),
          ),
        ],
      ),
    );
    Widget companyTable(bool later) {
      final items = companies.entries
          .where(
            (x) => later
                ? x.value.ograei != 0 || (!report && x.value.due > 0)
                : x.value.bill != 0 ||
                      x.value.initial != 0 ||
                      x.value.returned != 0 ||
                      x.value.refund != 0,
          )
          .toList();
      final widths = later ? [5, 4, 4] : [6, 4, 4, 4, 4];
      List<int> amounts(RegisterLine x) =>
          later ? [x.ograei, x.due] : [x.bill, x.initial, x.returned, x.due];
      return section([
        row(
          [
            label('Name'),
            if (later)
              label('Ograei')
            else ...[
              label('Bill'),
              label('Paid now'),
              label('Return'),
            ],
            label('Baqaya'),
          ],
          widths: widths,
          header: true,
        ),
        for (final x in items)
          row(
            [a.name(x.key), ...amounts(x.value).map(num)],
            widths: widths,
            tap: () => companyActions(
              c,
              a,
              {'id': x.key, 'name': a.name(x.key)},
              date: to,
              remaining: x.value.due,
              allowEntry: canAdd('suppliers'),
            ),
          ),
        if (items.isEmpty) row([label(later ? 'No ograei' : 'No bills')]),
        if (items.length > 1)
          row(
            [
              label('Total'),
              for (int i = 0; i < widths.length - 1; i++)
                num(sum(items.map((x) => amounts(x.value)[i]))),
            ],
            total: true,
            widths: widths,
          ),
        if (!later)
          for (final x in items.where((x) => x.value.refund != 0))
            row([a.name(x.key), label('Company refund'), num(x.value.refund)]),
        if (items.any((x) => x.value.due < 0))
          row([label('Negative baqaya means an advance')]),
        if (canAdd('suppliers'))
          link(
            later ? 'Add ograei' : 'Add bill',
            () => add(later ? 'supplier_payment' : 'supplier_bill'),
          ),
      ]);
    }

    void loanActions(String id, bool lender) async {
      final choice = await showModalBottomSheet<String>(
        context: c,
        builder: (ctx) => SafeArea(
          child: ListView(
            shrinkWrap: true,
            children: [
              ListTile(
                title: Text(
                  a.name(id),
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
              if (canAdd('loans'))
                for (final type
                    in lender
                        ? ['loan_borrow', 'loan_repay']
                        : ['loan_lend', 'loan_collect'])
                  ListTile(
                    title: Text(label(notebookTypes[type]!)),
                    onTap: () => Navigator.pop(ctx, type),
                  ),
              ListTile(
                title: Text(label('Full history')),
                onTap: () => Navigator.pop(ctx, 'history'),
              ),
            ],
          ),
        ),
      );
      if (choice == null || !c.mounted) return;
      if (choice == 'history') {
        c.push('/reports?module=loans&party=${Uri.encodeComponent(id)}');
      } else {
        add(choice, id);
      }
    }

    List<Widget> loanLines(
      Map<String, RegisterLine> table,
      String title,
      String given,
      String received,
    ) => [
      row(
        [label(title), label(given), label(received), label('Baqaya')],
        header: true,
        widths: [5, 4, 4, 4],
      ),
      for (final item in table.entries)
        row(
          [
            a.name(item.key),
            dash(item.value.bill),
            dash(item.value.paid),
            num(item.value.due),
          ],
          widths: [5, 4, 4, 4],
          tap: () => table == register.staff
              ? c.push(
                  '/reports?module=salary&party=${Uri.encodeComponent(item.key)}',
                )
              : loanActions(item.key, table == register.lenders),
        ),
      if (table.isEmpty) row([label('No loan activity')]),
    ];
    final loans = section([
      ...loanLines(register.customers, 'Customer', 'Udhar', 'Received'),
      if (register.lenders.isNotEmpty)
        ...loanLines(register.lenders, 'Lender', 'Taken', 'Repaid'),
    ]);
    final expenses = section([
      row([label('Expenses'), label('Amount')], header: true),
      for (final e in register.expenses)
        row([
          e['type'] == 'reversal'
              ? label('Reversal')
              : e['category'] == 'Outside medicine'
              ? '${label('Outside medicine')} ${e['notes'] ?? ''}'
              : label(e['category'] ?? a.typeLabel(e['type'])),
          num((e['amount'] as int) * (e['type'] == 'reversal' ? -1 : 1)),
        ], tap: () => entryDetails(c, a, e)),
      if (register.expenses.isNotEmpty)
        row([
          label('Total'),
          num(
            sum(
              register.expenses.map<int>(
                (e) =>
                    (e['amount'] as int) * (e['type'] == 'reversal' ? -1 : 1),
              ),
            ),
          ),
        ], total: true),
      if (canAdd('expenses')) link('Add expense', () => add('expense')),
    ]);
    final order = section([
      row(
        [label('Order for company'), label('Payment')],
        header: true,
        widths: [3, 2],
      ),
      for (final o in orders)
        row(
          [
            '${o['companyName']} · ${o['status']}${!inside(o['date']) ? ' · ${o['date']}' : ''}\n${money(o['amount'])}',
            num(payments[o['billId']] ?? 0),
          ],
          widths: [3, 2],
          tap: () => o['status'] == 'open' && a.canPost('orders')
              ? c.push(
                  '/entry?type=order',
                  extra: <String, dynamic>{...o, 'editingOrder': true},
                )
              : orderDetails(c, a, o),
        ),
      if (!report && a.canPost('orders'))
        link('Company order', () => add('order')),
      row([
        '${label('Order total')}  ${num(sum(orders.map<int>((o) => o['amount'])))}',
        num(sum(orders.map<int>((o) => payments[o['billId']] ?? 0))),
      ], total: true),
    ]);
    final employees = section([
      row([label('Staff'), label('Entry'), label('Amount')], header: true),
      for (final e in period.rows.where((e) => e['module'] == 'salary'))
        row(
          [
            a.name(e['party']),
            a.typeLabel(e['type']),
            num(e['amount'] * (e['type'] == 'reversal' ? -1 : 1)),
          ],
          tap: () => c.push(
            '/reports?module=salary&party=${Uri.encodeComponent(e['party'])}',
          ),
        ),
      if (register.staff.isNotEmpty)
        ...loanLines(register.staff, 'Staff', 'Advance', 'Deducted'),
      if (a.can('salary')) ...[
        row([label('Absent name'), label('Cost amount')], header: true),
        for (final p in a.profiles.where((e) => e['module'] == 'salary'))
          for (final d in (p['absences'] as Map? ?? {}).entries.where(
            (e) => inside(e.key),
          ))
            row(
              ['${p['name']}${report ? ' · ${d.key}' : ''}', num(d.value)],
              tap: report || !a.canPost('salary')
                  ? null
                  : () => absenceDialog(c, a, to, p['id']),
            ),
        if (!report && a.canPost('salary'))
          link('Mark absent', () => absenceDialog(c, a, to, null)),
      ],
    ]);
    final zakat = section([
      row([label('Zakat'), label('Amount')], header: true),
      for (final e in register.zakat)
        row([
          label('Zakat payment'),
          num((e['amount'] as int) * (e['type'] == 'reversal' ? -1 : 1)),
        ], tap: () => entryDetails(c, a, e)),
      row([
        label('Total'),
        num(period.change('zakat') + period.change('zakat:company')),
      ], total: true),
      if (canAdd('zakat')) link('Zakat payment', () => add('zakat')),
    ]);
    final sale = a.computerSale(to);
    final counted = a.drawerCount(to);
    final difference =
        close?['difference'] ?? (counted == null ? null : counted - cash);
    Widget dailyButton(
      String title,
      IconData icon,
      int? amount,
      VoidCallback? tap,
    ) {
      return Expanded(
        child: Material(
          color: a.dark ? const Color(0xff19243b) : const Color(0xffedf3ff),
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: tap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 13),
              child: Column(
                children: [
                  Row(
                    children: [
                      Icon(icon, size: 20, color: a.dark ? Colors.white : blue),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          label(title),
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: ink,
                            fontSize: 14,
                          ),
                        ),
                      ),
                      if (tap != null)
                        Icon(
                          amount == null
                              ? Icons.add_circle_outline
                              : Icons.edit_outlined,
                          size: 18,
                        ),
                    ],
                  ),
                  const SizedBox(height: 7),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      amount == null
                          ? (tap == null ? '—' : label('Enter amount'))
                          : money(amount),
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: ink,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final daily = Row(
      children: [
        dailyButton(
          'Cash in Daraz',
          Icons.point_of_sale,
          counted,
          !report && a.owner && !locked
              ? () => dailyAmountDialog(c, a, to)
              : null,
        ),
        const SizedBox(width: 10),
        dailyButton(
          'Computer sale',
          Icons.desktop_windows_outlined,
          report || sale != null ? period.sales : null,
          report
              ? null
              : sale != null
              ? a.owner && !locked
                    ? () => dailyAmountDialog(c, a, to, sale: sale)
                    : () => entryDetails(c, a, sale)
              : a.canPost('sales') && !locked
              ? () => add('daily_sale_cash')
              : null,
        ),
      ],
    );
    final book = section([
      row([
        label('Opening'),
        label('Money in'),
        label('Money out'),
        label('Balance'),
      ], header: true),
      row([
        num(period.opening),
        num(period.received),
        num(period.spent),
        num(period.closing),
      ], total: true),
      row([
        '${label("Cash")}   ${num(cash)}',
        '${label("Bank")}   ${num(period.balance("money:bank"))}',
      ]),
      if (report)
        for (final item in channels.entries) row([item.key, num(item.value)]),
    ]);
    final day = DateTime.parse(to);
    final name = a.settings['name'];
    final bankRows = period.rows.where(
      (e) => e['effects']['money:bank'] != null,
    );
    final outside = register.outside;
    final bank = section([
      if (a.can('cashbook')) ...[
        row(
          [label('Bank & wallet'), label('Money in'), label('Money out')],
          header: true,
          widths: [6, 4, 4],
        ),
        for (final e in bankRows)
          row(
            [
              '${e['channel'] ?? 'Bank'}\n${['balance_in', 'balance_out'].contains(e['type']) ? e['notes'] ?? '' : a.entryName(e)}',
              dash(max<int>(0, e['effects']['money:bank'])),
              dash(max<int>(0, -(e['effects']['money:bank'] as int))),
            ],
            widths: [6, 4, 4],
            tap: () => entryDetails(c, a, e),
          ),
        if (!report && a.owner)
          link('Payment accounts', () => c.push('/accounts')),
        if (a.owner && canAdd('cashbook'))
          actions(
            'Receive in bank',
            'balance_in',
            'Send from bank',
            'balance_out',
          ),
      ],
      if (a.can('expenses')) ...[
        const SizedBox(height: 16),
        row(
          [label('Outside medicine'), label('Cash'), label('Bank')],
          header: true,
          widths: [6, 4, 4],
        ),
        for (final e in outside)
          row(
            [
              e['notes']?.toString().trim().isNotEmpty == true
                  ? e['notes']
                  : label('Outside medicine'),
              dash(-(e['effects']['money:cash'] as int? ?? 0)),
              dash(-(e['effects']['money:bank'] as int? ?? 0)),
            ],
            widths: [6, 4, 4],
            tap: () => entryDetails(c, a, e),
          ),
        if (outside.isNotEmpty)
          row(
            [
              label('Total'),
              for (final key in ['money:cash', 'money:bank'])
                num(
                  sum(
                    outside.map<int>((e) => -(e['effects'][key] as int? ?? 0)),
                  ),
                ),
            ],
            total: true,
            widths: [6, 4, 4],
          ),
        if (canAdd('expenses'))
          link(
            'Outside medicine',
            () => add('expense', '', 'Outside medicine'),
          ),
      ],
    ]);
    final historyMenus = [
      {
        'company_history': 'Company history',
        'ograi': 'Ograei',
        'orders': 'Order history',
        'outside': 'Outside medicine',
        'bank': 'Bank history',
        'cashbook': 'Cashbook reports',
        'all': 'All reports',
      },
      {'expenses': 'Expense reports', 'zakat': 'Zakat reports'},
      {'loans': 'Loan history'},
      {'salary': 'Staff history'},
    ][tab];
    final hidden = a.hiddenEntryIds;
    final previous =
        [
          for (final e in a.entries)
            if (e['date'].compareTo(to) < 0 &&
                e['correctionReversal'] != true &&
                !hidden.contains(e['id']) &&
                switch (tab) {
                  1 =>
                    e['category'] != 'Outside medicine' &&
                        [
                          'expenses',
                          'rent',
                          'zakat',
                          'zakat_companies',
                        ].contains(e['module']),
                  2 => e['module'] == 'loans',
                  3 => e['module'] == 'salary',
                  _ =>
                    e['category'] == 'Outside medicine' ||
                        [
                          'suppliers',
                          'sales',
                          'cashbook',
                        ].contains(e['module']) ||
                        e['effects']['money:bank'] != null,
                })
              e,
          if (tab == 0 && a.can('orders'))
            for (final o in a.orders)
              if (o['date'].compareTo(to) < 0 && o['status'] != 'cancelled')
                <String, dynamic>{...o, 'type': 'order'},
        ]..sort((x, y) {
          final date = y['date'].compareTo(x['date']) as int;
          return date != 0
              ? date
              : '${y['createdAt'] ?? ''}'.compareTo('${x['createdAt'] ?? ''}');
        });
    Widget oldRow(Json e) {
      final t = e['type'];
      final title = t == 'order'
          ? e['companyName']
          : ['balance_in', 'balance_out'].contains(t)
          ? e['notes'] ?? 'Bank'
          : a.entryName(e);
      final kind = t == 'supplier_payment'
          ? label(paidWithBill(e) ? 'Paid now' : 'Ograei')
          : a.typeLabel(t);
      return row(
        [
          '$title\n$kind',
          DateFormat('dd MMM yy').format(DateTime.parse(e['date'])),
          num(e['amount'] * (t == 'reversal' ? -1 : 1)),
        ],
        widths: [6, 4, 4],
        tap: () => changeDate(e['date']),
      );
    }

    Widget arrow(int offset) => IconButton(
      tooltip: label(offset < 0 ? 'Previous day' : 'Next day'),
      onPressed:
          offset > 0 && to.compareTo(today()) >= 0 ||
              offset < 0 && to == '2000-01-01'
          ? null
          : () => changeDate(
              DateFormat(
                'yyyy-MM-dd',
              ).format(DateTime(day.year, day.month, day.day + offset)),
            ),
      icon: Icon(offset < 0 ? Icons.chevron_left : Icons.chevron_right),
    );
    return Frame(
      maxWidth: 980,
      title: report ? 'Reports' : '',
      tab: report ? null : tab,
      tabDate: widget.selectedDate,
      actions: [
        if (report)
          IconButton(
            tooltip: label('All reports'),
            onPressed: () => c.push('/reports?module=all&from=$from&to=$to'),
            icon: const Icon(Icons.ios_share),
          ),
      ],
      body: RefreshIndicator(
        onRefresh: a.refresh,
        child: LayoutBuilder(
          builder: (c, box) {
            final wide = box.maxWidth >= 915;
            return ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsets.all(wide ? 24 : 10),
              children: [
                Material(
                  color: a.dark ? const Color(0xff121e35) : Colors.white,
                  elevation: 2,
                  child: Padding(
                    padding: EdgeInsets.all(wide ? 20 : 8),
                    child: Column(
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            pharmacyLogo(wide ? 64 : 46),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                name == null || name == 'Family Pharmacy'
                                    ? (a.ur ? 'شیر فارمیسی' : 'Sher Pharmacy')
                                    : name,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: wide ? 32 : 23,
                                  fontFamily: a.ur ? 'NotoUrdu' : 'Georgia',
                                  fontFamilyFallback: const [
                                    'Times New Roman',
                                    'Inter',
                                    'serif',
                                  ],
                                  fontWeight: FontWeight.bold,
                                  color: ink,
                                ),
                              ),
                            ),
                            if (!report)
                              TextButton(
                                onPressed: a.toggleLanguage,
                                child: Text(
                                  a.ur ? 'English' : 'اردو',
                                  style: TextStyle(
                                    fontFamily: a.ur ? 'Inter' : 'NotoUrdu',
                                    fontSize: a.ur ? 13 : 18,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        if (!report)
                          Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Row(
                              children: [
                                for (final item in [
                                  ('Add entry', Icons.add),

                                  (
                                    'Add profile',
                                    Icons.person_add_alt_outlined,
                                  ),
                                ]) ...[
                                  if (item.$1 != 'Add entry')
                                    const SizedBox(width: 6),
                                  Expanded(
                                    child: FilledButton.icon(
                                      onPressed: () => item.$1 == 'Add entry'
                                          ? add()
                                          : profileDialog(c, a, ''),
                                      style: FilledButton.styleFrom(
                                        minimumSize: const Size(0, 48),
                                        backgroundColor: item.$1 == 'Add entry'
                                            ? blue
                                            : indigo,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                        ),
                                      ),
                                      icon: Icon(item.$2, size: 16),
                                      label: FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: Text(label(item.$1)),
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        if (!report)
                          TextButton.icon(
                            onPressed: () => c.push('/profiles'),
                            icon: const Icon(Icons.groups_outlined, size: 20),
                            label: Text(label('All profiles')),
                          ),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            if (!report) arrow(-1),
                            Flexible(
                              child: TextButton.icon(
                                onPressed: pick,
                                icon: const Icon(
                                  Icons.calendar_month_outlined,
                                  size: 18,
                                ),
                                label: Text(
                                  report
                                      ? '$from – $to'
                                      : a.ur
                                      ? MaterialLocalizations.of(
                                          c,
                                        ).formatMediumDate(day)
                                      : DateFormat(
                                          'EEE, dd MMM yyyy',
                                        ).format(day),
                                ),
                              ),
                            ),
                            if (!report) arrow(1),
                            if (!report)
                              IconButton(
                                tooltip: label('Date range'),
                                onPressed: () => c.push('/reports'),
                                icon: const Icon(Icons.date_range_outlined),
                                visualDensity: VisualDensity.compact,
                              ),
                          ],
                        ),
                        if (report || tab == 0) ...[
                          if (!report &&
                              a.owner &&
                              !a.entries.any(
                                (e) =>
                                    e['type'] == 'opening_cash' &&
                                    e['reversedBy'] == null,
                              ))
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              child: Tile(
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Text(
                                      label('Starting money'),
                                      style: TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 18,
                                        color: ink,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      label(
                                        'Enter the amount available before purchases and sales.',
                                      ),
                                    ),
                                    const SizedBox(height: 10),
                                    FilledButton.icon(
                                      onPressed: () => add('opening_cash'),
                                      icon: const Icon(Icons.savings_outlined),
                                      label: Text(label('Opening cash / bank')),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          if (a.can('suppliers')) ...[
                            heading(
                              'Company bills',
                              Icons.receipt_long_outlined,
                            ),
                            companyTable(false),
                            heading('Ograei', Icons.payments_outlined),
                            companyTable(true),
                          ],
                          if (a.can('orders')) ...[
                            heading(
                              'Company orders',
                              Icons.local_shipping_outlined,
                            ),
                            order,
                          ],
                          const SizedBox(height: 16),
                          daily,
                          if (difference != null)
                            row([
                              label('Difference'),
                              num(difference),
                            ], total: true),
                          if (a.can('cashbook') || a.can('expenses')) ...[
                            const SizedBox(height: 12),
                            bank,
                          ],
                          if (report)
                            book
                          else
                            ExpansionTile(
                              title: Text(label('Balance')),
                              trailing: Text(money(period.closing)),
                              children: [book],
                            ),
                        ],
                        if (report || tab == 1) ...[
                          heading('Expenses', Icons.receipt_long_outlined),
                          expenses,
                          if (a.can('zakat')) ...[
                            heading('Zakat', Icons.volunteer_activism_outlined),
                            zakat,
                          ],
                        ],
                        if (report || tab == 2) ...[
                          if (canAdd('loans'))
                            actions(
                              'Give loan',
                              'loan_lend',
                              'Receive loan',
                              'loan_collect',
                            ),
                          if (canAdd('loans'))
                            actions(
                              'Pharmacy takes a loan',
                              'loan_borrow',
                              'Pharmacy pays back',
                              'loan_repay',
                            ),
                          heading('Loan / Udhar', Icons.handshake_outlined),
                          loans,
                        ],
                        if (report || tab == 3) ...[
                          if (canAdd('salary'))
                            actions(
                              'Pay salary',
                              'salary_payment',
                              'Staff loan',
                              'salary_advance',
                            ),
                          heading('Salary & advances', Icons.groups_outlined),
                          employees,
                          if (!report && a.can('salary')) ...[
                            heading('All staff', Icons.groups_outlined),
                            staffDirectory(c, a, period),
                          ],
                        ],
                        if (!report) ...[
                          heading('Full history', Icons.history),
                          for (final menu in historyMenus.entries)
                            if (menu.key == 'all' ||
                                a.can(reportModule(menu.key)))
                              ListTile(
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                ),
                                title: Text(label(menu.value)),
                                leading: const Icon(
                                  Icons.picture_as_pdf_outlined,
                                ),
                                trailing: const Icon(Icons.chevron_right),
                                onTap: () =>
                                    c.push('/reports?module=${menu.key}'),
                              ),
                          if (previous.isNotEmpty &&
                              (report || tab != 0 || a.showPreviousDays)) ...[
                            heading('Previous days', Icons.event_note_outlined),
                            section([
                              row(
                                [
                                  label('Entry'),
                                  label('Date'),
                                  label('Amount'),
                                ],
                                widths: [6, 4, 4],
                                header: true,
                              ),
                              for (final e in previous.take(historyLimit))
                                oldRow(e),
                            ]),
                            if (historyLimit < previous.length)
                              TextButton(
                                onPressed: () =>
                                    setState(() => historyLimit += 20),
                                child: Text(label('Show more')),
                              ),
                          ],
                        ],
                        if (report) ...[
                          Wrap(
                            children: [
                              for (final menu in reportMenus.entries.where(
                                (e) =>
                                    e.key == 'all' ||
                                    a.can(reportModule(e.key)),
                              ))
                                TextButton(
                                  onPressed: () => c.push(
                                    '/reports?module=${menu.key}&from=$from&to=$to',
                                  ),
                                  child: Text(label(menu.value)),
                                ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

Future<void> absenceDialog(
  BuildContext c,
  AppStore a,
  String date,
  String? staff,
) async {
  final people = a.people('salary');
  if (people.isEmpty) {
    await profileDialog(c, a, 'salary');
    return;
  }
  final cost = TextEditingController();
  void load() {
    final n = people
        .where((p) => p['id'] == staff)
        .firstOrNull?['absences']?[date];
    cost.text = n == null ? '' : '${n / 100}';
  }

  load();
  await showSafeDialog(
    context: c,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) {
        final person = people.where((p) => p['id'] == staff).firstOrNull;
        Future<void> save(bool remove) async {
          try {
            final dates = Json.from(person?['absences'] ?? {});
            if (remove) {
              dates.remove(date);
            } else {
              dates[date] = cost.text.isEmpty ? 0 : paisa(cost.text);
            }
            await a.saveProfile({...person!, 'absences': dates});
            if (ctx.mounted) Navigator.pop(ctx);
          } catch (e) {
            if (ctx.mounted) toast(ctx, e.toString());
          }
        }

        return AlertDialog(
          title: Text('${a.tr("Mark absent")} · $date'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: staff,
                  isExpanded: true,
                  hint: Text(a.tr('Select staff')),
                  items: [
                    for (final p in people)
                      DropdownMenuItem(value: p['id'], child: Text(p['name'])),
                  ],
                  onChanged: (v) => set(() {
                    staff = v;
                    load();
                  }),
                ),
                TextField(
                  controller: cost,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Cost (Rs) · record only',
                    helperText: 'Does not change cash or salary',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(a.tr('Cancel')),
            ),
            if (person?['absences']?[date] != null)
              TextButton(
                onPressed: () => save(true),
                child: const Text('Remove'),
              ),
            FilledButton(
              onPressed: person == null ? null : () => save(false),
              child: Text(a.tr('Save')),
            ),
          ],
        );
      },
    ),
  );
}

Future<void> quickEntrySheet(BuildContext c, AppStore a) async {
  c.push('/entry');
}

Future<void> reverseDialog(BuildContext c, AppStore a, Json entry) async {
  const reason = 'Entry removed';
  bool saving = false;
  String? error;
  final linked = a.entries
      .where(
        (e) =>
            e['reversedBy'] == null &&
            e['type'] != 'reversal' &&
            (e['allocations'] as List? ?? []).any(
              (x) => x['id'] == entry['id'],
            ),
      )
      .toList();
  await showSafeDialog(
    context: c,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => AlertDialog(
        title: const LocalizedText('Remove / reverse entry'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${a.typeLabel(entry['type'])} - ${money(entry['amount'])}'),
            const SizedBox(height: 12),
            for (final e in linked)
              TextButton(
                onPressed: () {
                  Navigator.pop(ctx);
                  entryDetails(c, a, e);
                },
                child: Text('${a.typeLabel(e['type'])} ${money(e['amount'])}'),
              ),
            if (error != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(error!, style: const TextStyle(color: Colors.red)),
              ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: saving ? null : () => Navigator.pop(ctx),
            child: const LocalizedText('Cancel'),
          ),
          FilledButton(
            onPressed: saving
                ? null
                : () async {
                    set(() => saving = true);
                    try {
                      await a.reverseEntry(entry, reason, today());
                      if (ctx.mounted) Navigator.pop(ctx);
                    } catch (e) {
                      if (ctx.mounted) {
                        set(() {
                          saving = false;
                          error = e.toString().replaceFirst('Bad state: ', '');
                        });
                      }
                    }
                  },
            child: Text(saving ? 'Saving...' : 'Confirm reversal'),
          ),
        ],
      ),
    ),
  );
}

Future<void> companyActions(
  BuildContext c,
  AppStore a,
  Json company, {
  String? date,
  int? remaining,
  bool allowEntry = true,
}) async {
  final id = company['id'] as String;
  final choice = await showModalBottomSheet<String>(
    context: c,
    isScrollControlled: true,
    builder: (ctx) => SafeArea(
      child: ListView(
        shrinkWrap: true,
        children: [
          ListTile(
            title: Text(
              company['name'],
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            subtitle: Text(
              '${a.tr("Baqaya")}   ${money(remaining ?? -a.balance("supplier:$id"))}',
            ),
          ),
          if (allowEntry && a.canPost('suppliers'))
            for (final item in [
              ('supplier_payment', 'Add ograei', Icons.payments_outlined),
              ('supplier_bill', 'Add bill', Icons.receipt_long_outlined),
              (
                'supplier_return',
                'Company return',
                Icons.assignment_return_outlined,
              ),
              ('order', 'Company order', Icons.shopping_bag_outlined),
            ])
              ListTile(
                leading: Icon(item.$3, color: blue),
                title: Text(a.tr(item.$2)),
                onTap: () => Navigator.pop(ctx, item.$1),
              ),
          ListTile(
            leading: const Icon(Icons.history),
            title: Text(a.tr('Full ograei history')),
            onTap: () => Navigator.pop(ctx, 'history'),
          ),
        ],
      ),
    ),
  );
  if (choice == null || !c.mounted) return;
  final party = Uri.encodeComponent(id);
  if (choice == 'history') {
    c.push('/reports?module=company_history&party=$party');
    return;
  }
  c.push(
    '/entry?type=$choice&party=$party',
    extra: <String, dynamic>{'date': date ?? today()},
  );
}

Future<void> actualBalanceDialog(BuildContext c, AppStore a) async {
  final counted = TextEditingController();
  String account = 'cash';
  bool saving = false;
  String? error;
  await showSafeDialog(
    context: c,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => AlertDialog(
        title: const LocalizedText('Actual balance'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: account,
              decoration: InputDecoration(labelText: a.tr('Account')),
              items: [
                for (final key in a.state['accounts'])
                  DropdownMenuItem(
                    value: key as String,
                    child: Text(
                      key == 'cash'
                          ? 'Cash'
                          : key == 'bank'
                          ? 'Bank'
                          : key,
                    ),
                  ),
              ],
              onChanged: (v) => set(() => account = v!),
            ),
            const SizedBox(height: 12),
            pair('Current record', money(a.balance('money:$account'))),
            const SizedBox(height: 12),
            TextField(
              key: const Key('actual-balance'),
              controller: counted,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText: a.tr('Actual amount'),
                prefixText: 'Rs ',
              ),
              autocorrect: false,
              enableSuggestions: false,
            ),
            if (error != null)
              Text(error!, style: const TextStyle(color: Colors.red)),
          ],
        ),
        actions: [
          TextButton(
            onPressed: saving ? null : () => Navigator.pop(ctx),
            child: const LocalizedText('Cancel'),
          ),
          FilledButton(
            onPressed: saving
                ? null
                : () async {
                    try {
                      final delta =
                          paisa(counted.text) - a.balance('money:$account');
                      set(() => saving = true);
                      if (delta != 0) {
                        await a.submit({
                          'id': const Uuid().v4(),
                          'type': delta > 0 ? 'balance_in' : 'balance_out',
                          'amount': delta.abs(),
                          'account': account,
                          'date': today(),
                          'notes': 'Actual balance check',
                        });
                      }
                      if (ctx.mounted) Navigator.pop(ctx);
                    } catch (e) {
                      if (ctx.mounted) {
                        set(() {
                          saving = false;
                          error = e.toString().replaceFirst('Bad state: ', '');
                        });
                      }
                    }
                  },
            child: const LocalizedText('Save balance'),
          ),
        ],
      ),
    ),
  );
  counted.dispose();
}

Future<bool> dailyAmountDialog(
  BuildContext c,
  AppStore a,
  String date, {
  Json? sale,
}) async {
  final drawer = sale == null;
  final original = drawer ? a.drawerCount(date) : sale['amount'] as int;
  final field = TextEditingController(
    text: original == null ? '' : amountText(original),
  );
  field.selection = TextSelection(
    baseOffset: 0,
    extentOffset: field.text.length,
  );
  String? error;
  var saving = false;
  final result = await showSafeDialog<bool>(
    context: c,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, update) => AlertDialog(
        title: Text(a.tr(drawer ? 'Cash in Daraz' : 'Computer sale')),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(dateLabel(date)),
              const SizedBox(height: 16),
              TextField(
                key: const Key('daily-amount'),
                controller: field,
                enabled: !saving,
                autofocus: true,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  labelText: a.tr(drawer ? 'Counted cash' : 'Computer sale'),
                  prefixText: 'Rs ',
                  errorText: error,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                a.tr(
                  drawer
                      ? 'Saved on this device. The day stays open.'
                      : 'Enter the updated total for the day.',
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: saving ? null : () => Navigator.pop(ctx),
            child: Text(a.tr('Cancel')),
          ),
          FilledButton(
            key: const Key('save-daily'),
            onPressed: saving
                ? null
                : () async {
                    update(() => saving = true);
                    try {
                      final n = paisa(field.text);
                      if (drawer) {
                        await a.saveDrawerCount(date, n);
                      } else {
                        await a.editComputerSale(sale, n);
                      }
                      if (ctx.mounted) Navigator.pop(ctx, true);
                    } catch (e) {
                      if (ctx.mounted)
                        update(() {
                          saving = false;
                          error = e is FormatException
                              ? a.tr('Enter a valid amount')
                              : e.toString().replaceFirst('Bad state: ', '');
                        });
                    }
                  },
            child: Text(a.tr('Save')),
          ),
        ],
      ),
    ),
  );
  field.dispose();
  return result == true;
}
