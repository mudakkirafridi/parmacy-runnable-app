part of '../../ui/screens.dart';

final notebookTypes = {
  for (final e in entryNames.entries)
    if (!['daily_sales', 'salary_advance'].contains(e.key)) e.key: e.value,
  'supplier_payment': 'Ograei',
  'salary_advance': 'Staff loan',
  'salary_accrual': 'Record monthly salary',
  'transfer': 'Cash / bank transfer',
  'balance_in': 'Receive in bank',
  'balance_out': 'Send from bank',
};

class NotebookEntryScreen extends ConsumerStatefulWidget {
  final String? initialType, initialParty;
  final Json? initialDraft;
  const NotebookEntryScreen({
    super.key,
    this.initialType,
    this.initialParty,
    this.initialDraft,
  });
  @override
  ConsumerState<NotebookEntryScreen> createState() => _NotebookEntryState();
}

class _NotebookEntryState extends ConsumerState<NotebookEntryScreen> {
  final form = GlobalKey<FormState>();
  final amount = TextEditingController(),
      reference = TextEditingController(),
      notes = TextEditingController(),
      staff = TextEditingController();
  final paid = TextEditingController();
  String channel = 'Bank';
  static const defaults = ['Bank'];
  bool get outside => type == 'expense' && category == 'Outside medicine';
  bool get bankSelected => account == 'bank' || type == 'transfer';
  Future<void> editWallet(AppStore a, {bool create = false}) async {
    final value = await walletDialog(
      context,
      a,
      create: create,
      channel: channel,
    );
    if (mounted && value != null) setState(() => channel = value);
  }

  int get paidNow {
    if (type != 'supplier_bill' || paid.text.trim().isEmpty) return 0;
    try {
      return paisa(paid.text);
    } catch (_) {
      return 0;
    }
  }

  bool get wallet => type == 'balance_in' || type == 'balance_out';
  late String type, party;
  String date = today(), account = 'cash', category = 'Expense';
  String id = const Uuid().v4();
  bool saving = false, allowAdvance = false;
  @override
  void initState() {
    super.initState();
    type = widget.initialType == 'daily_sales'
        ? 'daily_sale_cash'
        : widget.initialType ?? '';
    final draft = widget.initialDraft;
    party = type == 'zakat'
        ? 'anonymous-zakat'
        : draft?['party'] ?? widget.initialParty ?? '';
    if (draft != null) {
      category = draft['category'] ?? category;
      id = draft['id'] ?? id;
      date = draft['date'] ?? date;
      amount.text = draft['amount'] == null ? '' : amountText(draft['amount']);
      reference.text = draft['reference'] ?? '';
      notes.text = draft['notes'] ?? '';
      account = draft['account'] ?? 'cash';
      if (type == 'order') staff.text = draft['staffName'] ?? '';
    }

    if (wallet) account = 'bank';
    final saved = wallets(ref.read(appProvider));
    channel =
        draft?['channel'] ??
        saved.where((p) => p['template'] == 'Bank').firstOrNull?['name'] ??
        'Bank';
    if (type.startsWith('committee_') &&
        party.isNotEmpty &&
        amount.text.isEmpty) {
      final p = ref
          .read(appProvider)
          .profiles
          .where((p) => p['id'] == party)
          .firstOrNull;
      final value = type == 'committee_pay'
          ? (p?['installmentAmount'])
          : (p?['totalAmount']);
      if (value is int) {
        amount.text = (value / 100).toStringAsFixed(value % 100 == 0 ? 0 : 2);
      }
    }
    if (type == 'supplier_bill' && reference.text.isEmpty) {
      reference.text = ref.read(appProvider).nextBillNumber(party);
    }
  }

  @override
  void dispose() {
    for (final c in [amount, reference, notes, staff, paid]) {
      c.dispose();
    }
    super.dispose();
  }

  Widget input(
    TextEditingController controller,
    String label, {
    bool numeric = false,
    bool required = false,
    String? key,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: TextFormField(
      key: key == null ? null : Key(key),
      controller: controller,
      autocorrect: false,
      enableSuggestions: false,
      enableIMEPersonalizedLearning: false,
      keyboardType: numeric
          ? const TextInputType.numberWithOptions(decimal: true)
          : TextInputType.text,
      onChanged: (_) => setState(() {}),
      style: TextStyle(
        fontSize: numeric ? 25 : 16,
        fontWeight: numeric ? FontWeight.w800 : FontWeight.w400,
      ),
      decoration: InputDecoration(
        labelText: ref.read(appProvider).tr(label),
        prefixText: numeric ? 'Rs ' : null,
      ),
      validator: (v) {
        if (required && (v ?? '').trim().isEmpty) return 'Required';
        if (numeric && (v ?? '').isNotEmpty) {
          try {
            paisa(v!);
          } catch (_) {
            return 'Enter a valid amount';
          }
        }
        return null;
      },
    ),
  );
  Future<void> save(AppStore a) async {
    if (saving || !form.currentState!.validate()) return;
    final definition = a.ledger.types[type] as Json?;
    final module = type == 'order' ? 'suppliers' : definition?['module'];
    final requiresParty =
        type == 'order' ||
        definition?['partyRequired'] == true ||
        '${definition?['debit']}${definition?['credit']}'.contains('{party}');
    try {
      if (type.isEmpty) throw StateError('Select entry type');
      if (requiresParty && party.isEmpty) throw StateError('Select a name');
      if (!a.canPost(
        module == 'suppliers' && type == 'order' ? 'orders' : module,
      )) {
        throw StateError('Entry permission required');
      }
      final n = paisa(amount.text);
      final entry = <String, dynamic>{
        'id': id,
        if (type == 'supplier_bill' && widget.initialDraft?['orderId'] != null)
          'orderId': widget.initialDraft!['orderId'],
        'type': type,
        'party': party,
        'amount': n,
        'date': date,
        'account': account,
        if (type == 'transfer') 'target': account == 'cash' ? 'bank' : 'cash',
        if (bankSelected) 'channel': channel,
        'notes': notes.text.trim(),
        'reference': type == 'salary_accrual'
            ? date.substring(0, 7)
            : reference.text.trim(),
        if (type == 'expense') 'category': category,
        'allocations': <Json>[],
      };
      if (type == 'loan_collect' && n > a.balance('loanAsset:$party'))
        throw StateError(a.tr('Amount exceeds customer udhar'));
      if (type == 'supplier_bill' && reference.text.trim().isEmpty) {
        throw StateError('Enter bill number');
      }
      if (type == 'order' && (n <= 0 || staff.text.trim().isEmpty)) {
        throw StateError('Enter order amount and staff name');
      }
      if (['supplier_payment', 'supplier_return'].contains(type)) {
        final credit = type == 'supplier_return';
        if (!credit &&
            !allowAdvance &&
            n > max(0, -a.balance('supplier:$party'))) {
          throw StateError('Amount exceeds remaining balance');
        }
        entry['allocations'] = a.allocateOldest(
          'suppliers',
          party,
          n,
          allowExcess: credit || allowAdvance,
        );
        entry['allowAdvance'] = credit || allowAdvance;
      }
      if (type != 'order') a.previewEntry(entry, paidNow: paidNow);
      final yes = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(a.tr(notebookTypes[type]!)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (party.isNotEmpty && type != 'zakat') Text(a.name(party)),
              if (wallet || outside) Text(notes.text.trim()),
              big(money(n), color: blue),
              if (type == 'supplier_bill') ...[
                Text('Paid now   ${money(paidNow)}'),
                Text('Baqaya   ${money(n - paidNow)}'),
                if (a.balance('supplier:$party') != 0)
                  Text(
                    '${a.tr("Ograei after bill")}   ${money(n - paidNow - a.balance("supplier:$party"))}',
                  ),
                if (paidNow > 0) Text(account == 'cash' ? 'Cash' : channel),
              ],
              if (type == 'expense') Text(a.tr(category)),
              Text(dateLabel(date)),
              if (type != 'order' &&
                  '${definition?['debit']}${definition?['credit']}'.contains(
                    'money:',
                  ))
                Text(account == 'cash' ? 'Cash' : channel),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const LocalizedText('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const LocalizedText('Save'),
            ),
          ],
        ),
      );
      if (yes != true) return;
      setState(() => saving = true);
      if (type == 'order') {
        await a.saveOrder({
          'id': id,
          'party': party,
          'companyName': a.name(party),
          'staffName': staff.text.trim(),
          'staffId': (widget.initialDraft?['staffName'] == staff.text.trim())
              ? (widget.initialDraft?['staffId'] ?? 'manual-$id')
              : 'manual-$id',
          'billId': '',
          'billAmount': 0,
          'amount': n,
          'date': date,
          'notes': notes.text.trim(),
          'status': 'open',
        });
      } else {
        await a.submit(entry, paidNow: paidNow);
      }
      if (mounted) {
        toast(context, 'Saved successfully');
        if (context.canPop()) {
          if (widget.initialDraft?['fromMenu'] == true) {
            context.pop(true);
          } else {
            context.pop();
          }
        } else {
          context.go('/');
        }
      }
    } catch (e) {
      if (mounted) toast(context, e.toString().replaceFirst('Bad state: ', ''));
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext c) {
    final a = ref.watch(appProvider),
        definition = a.ledger.types[type] as Json?;
    final module = type == 'order'
        ? 'suppliers'
        : definition?['module'] as String? ?? '';
    final employee = type == 'salary_payment' && party.isNotEmpty
        ? a.people('salary').where((p) => p['id'] == party).firstOrNull
        : null;
    final basis = staffBasis(employee);
    final payPeriod = salaryPeriodFor(basis, date);
    int rate = 0;
    if (employee != null) {
      try {
        rate = paisa('${employee['rate'] ?? ''}');
      } on FormatException {
        rate = 0;
      }
    }
    final posted = employee != null && a.hasSalaryPeriod(party, payPeriod);
    final savedWallets = wallets(a);
    final channels = <String>{
      for (final name in defaults)
        if (!savedWallets.any((p) => p['template'] == name)) name,
      for (final p in savedWallets) p['name'] as String,
      channel,
    };
    final needsPerson =
        type == 'order' ||
        definition?['partyRequired'] == true ||
        '${definition?['debit']}${definition?['credit']}'.contains('{party}');
    final hasAccount =
        type == 'supplier_bill' && paidNow > 0 ||
        '${definition?['debit']}${definition?['credit']}'.contains('money:');
    final choices = notebookTypes.entries.where(
      (e) =>
          a.canPost(
            e.key == 'order' ? 'orders' : a.ledger.types[e.key]['module'],
          ) &&
          (a.ledger.types[e.key]?['owner'] != true || a.owner),
    );
    if (type.isEmpty) {
      final available = choices.map((e) => e.key).toSet();
      Future<void> open(String key, {bool outside = false}) async {
        final sale = key == 'daily_sale_cash' ? a.computerSale(date) : null;
        final saved = sale != null && a.owner
            ? await dailyAmountDialog(c, a, date, sale: sale)
            : await c.push<bool>(
                '/entry?type=$key',
                extra: <String, dynamic>{
                  'date': date,
                  'fromMenu': true,
                  if (outside) 'category': 'Outside medicine',
                },
              );
        if (saved == true && c.mounted) {
          if (c.canPop()) {
            c.pop();
          } else {
            c.go('/');
          }
        }
      }

      Widget group(IconData icon, String title, List<String> keys) {
        final options = keys.where(available.contains).toList();
        if (options.isEmpty) return const SizedBox.shrink();
        final single = options.length == 1;
        final leading = CircleAvatar(
          backgroundColor: pale,
          foregroundColor: blue,
          child: Icon(icon),
        );
        final heading = Text(
          a.tr(single ? notebookTypes[options.first]! : title),
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        );
        return Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Material(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(
                color: a.dark ? Colors.white24 : const Color(0xffdae6e1),
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: single
                ? ListTile(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 7,
                    ),
                    leading: leading,
                    title: heading,
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => open(options.first),
                  )
                : ExpansionTile(
                    leading: leading,
                    title: heading,
                    shape: const Border(),
                    collapsedShape: const Border(),
                    children: [
                      for (final k in options)
                        ListTile(
                          contentPadding: const EdgeInsetsDirectional.only(
                            start: 70,
                            end: 18,
                          ),
                          title: Text(a.tr(notebookTypes[k]!)),
                          trailing: const Icon(Icons.chevron_right, size: 18),
                          onTap: () => open(k),
                        ),
                      if (title == 'Staff')
                        ListTile(
                          contentPadding: const EdgeInsetsDirectional.only(
                            start: 70,
                            end: 18,
                          ),
                          title: Text(a.tr('Mark absent')),
                          onTap: () => absenceDialog(c, a, date, null),
                        ),
                    ],
                  ),
          ),
        );
      }

      return Frame(
        title: 'Add entry',
        maxWidth: 540,
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            group(Icons.receipt_long_outlined, 'Company bill', [
              'supplier_bill',
            ]),
            group(Icons.payments_outlined, 'Ograei', ['supplier_payment']),
            group(Icons.shopping_bag_outlined, 'Orders & returns', [
              'order',
              'supplier_return',
              'supplier_refund',
            ]),
            group(Icons.receipt_outlined, 'Expense', ['expense']),
            group(Icons.point_of_sale, 'Computer sale', ['daily_sale_cash']),
            if (a.canPost('expenses'))
              ListTile(
                leading: const CircleAvatar(
                  child: Icon(Icons.medication_outlined),
                ),
                title: Text(
                  a.tr('Outside medicine'),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => open('expense', outside: true),
              ),
            group(Icons.payments_outlined, 'Bank & wallet', [
              'balance_in',
              'balance_out',
              'transfer',
            ]),
            group(
              Icons.account_balance_wallet_outlined,
              'Funds, zakat & installments',
              [
                'opening_cash',
                'capital',
                'withdrawal',
                'zakat',
                'committee_pay',
                'committee_receive',
              ],
            ),
            group(Icons.handshake_outlined, 'Loan / Udhar', [
              'loan_lend',
              'loan_collect',
            ]),
            group(Icons.account_balance_outlined, 'Pharmacy loans', [
              'loan_borrow',
              'loan_repay',
            ]),

            group(Icons.groups_outlined, 'Staff', [
              'salary_advance',
              'salary_payment',
            ]),
          ],
        ),
      );
    }
    final progress = module == 'committee' && party.isNotEmpty
        ? CommitteeProgress.from(
            a.profiles.firstWhere((p) => p['id'] == party),
            a.entries,
          )
        : null;
    int entered = 0;
    try {
      if (amount.text.isNotEmpty) entered = paisa(amount.text);
    } catch (_) {}
    final tone = switch (module) {
      'expenses' => const Color(0xffc65318),
      'loans' => const Color(0xff7545bf),
      'committee' => const Color(0xff008c80),
      'salary' => const Color(0xff4158b3),
      'owner' => const Color(0xff137c59),
      _ => blue,
    };
    final entryIcon = switch (type) {
      'daily_sale_cash' => Icons.point_of_sale_rounded,
      'supplier_bill' => Icons.receipt_long_rounded,
      'supplier_payment' => Icons.payments_rounded,
      'supplier_return' => Icons.assignment_return_rounded,
      'loan_lend' => Icons.north_east_rounded,
      'loan_collect' => Icons.south_west_rounded,
      'committee_pay' => Icons.event_repeat_rounded,
      'committee_receive' => Icons.savings_rounded,
      'salary_payment' => Icons.badge_rounded,
      'expense' => Icons.receipt_rounded,
      'order' => Icons.shopping_bag_rounded,
      _ => Icons.edit_note_rounded,
    };
    return Frame(
      title: widget.initialDraft?['editingOrder'] == true
          ? 'Edit order'
          : 'New entry',
      bottom: type.isEmpty
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: FilledButton.icon(
                  key: const Key('notebook-save'),
                  style: FilledButton.styleFrom(
                    backgroundColor: blue,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: saving ? null : () => save(a),
                  icon: const Icon(Icons.check_circle_outline),
                  label: Text(
                    saving
                        ? a.tr('Saving...')
                        : type == 'order'
                        ? a.tr('Save order')
                        : a.tr('Save entry'),
                  ),
                ),
              ),
            ),
      body: Form(
        key: form,
        child: ListView(
          padding: const EdgeInsets.all(18),
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: tone.withValues(alpha: a.dark ? .18 : .07),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: tone.withValues(alpha: .25)),
              ),
              child: Row(
                key: ValueKey('notebook-type-$type'),
                children: [
                  Icon(entryIcon, color: tone),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      a.tr(
                        outside
                            ? 'Outside medicine'
                            : notebookTypes[type] ?? 'New entry',
                      ),
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 18,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            if (type.isNotEmpty) ...[
              if (needsPerson && type != 'zakat') ...[
                DropdownButtonFormField<String>(
                  key: ValueKey('notebook-party-$type-$party'),
                  initialValue: party.isEmpty ? null : party,
                  isExpanded: true,
                  decoration: InputDecoration(
                    prefixIcon: Icon(
                      icons[module] ?? Icons.person_outline,
                      color: tone,
                    ),
                    labelText: module == 'suppliers'
                        ? a.tr('Select company')
                        : module == 'salary'
                        ? a.tr('Select staff')
                        : module == 'committee'
                        ? a.tr('Select installment')
                        : module == 'owner'
                        ? a.tr('Select owner')
                        : a.tr('Select person'),
                  ),
                  items: [
                    for (final p in a.people(module))
                      DropdownMenuItem(
                        value: p['id'] as String,
                        child: Text(p['name']),
                      ),
                  ],
                  validator: (v) => v == null ? 'Select a name' : null,
                  onChanged: saving
                      ? null
                      : (v) => setState(() {
                          party = v!;
                          if (type == 'salary_payment') {
                            final due = a.salaryDue(party);
                            amount.text = due == 0
                                ? ''
                                : (due / 100).toStringAsFixed(2);
                          }
                          if (type == 'supplier_bill') {
                            reference.text = a.nextBillNumber(party);
                          }
                          if (module == 'committee' && amount.text.isEmpty) {
                            final p = a.profiles.firstWhere(
                              (p) => p['id'] == party,
                            );
                            amount.text =
                                '${(type == 'committee_pay' ? p['installmentAmount'] : p['totalAmount']) / 100}';
                          }
                        }),
                ),
                if (module != 'owner')
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                      onPressed: () => profileDialog(c, a, module),
                      icon: const Icon(Icons.person_add_alt_1, size: 18),
                      label: const LocalizedText('Add profile'),
                    ),
                  ),
                const SizedBox(height: 12),
              ],
              if (party.isNotEmpty &&
                  ['supplier_payment', 'supplier_return'].contains(type))
                Tile(
                  color: a.dark ? null : pale,
                  child: Column(
                    children: [
                      pair(
                        a.tr('Previous balance'),
                        money(max(0, -a.balance('supplier:$party'))),
                      ),
                      if (entered > 0)
                        pair(
                          a.tr('Baqaya'),
                          money(
                            max(0, -a.balance('supplier:$party') - entered),
                          ),
                          bold: true,
                        ),
                    ],
                  ),
                ),
              if (party.isNotEmpty && type == 'loan_collect')
                Tile(
                  color: a.dark ? null : pale,
                  child: pair(
                    'Qarz baqaya',
                    money(max(0, a.balance('loanAsset:$party'))),
                  ),
                ),
              if (party.isNotEmpty && type == 'loan_repay')
                Tile(
                  child: pair(
                    a.tr('Pharmacy owes'),
                    money(-a.balance('loanDebt:$party')),
                  ),
                ),
              if (party.isNotEmpty && type == 'salary_payment')
                Tile(
                  color: a.dark ? null : pale,
                  child: Column(
                    children: [
                      if (employee != null && rate > 0) ...[
                        pair(a.tr('$basis salary'), money(rate)),
                        Text(
                          salaryPeriodLabel(a, basis, date),
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        if (posted)
                          Text(a.tr('Salary recorded'))
                        else
                          OutlinedButton.icon(
                            key: const Key('record-staff-period'),
                            icon: const Icon(Icons.add),
                            label: Text(a.tr('Record salary for this period')),
                            onPressed: saving
                                ? null
                                : () async {
                                    setState(() => saving = true);
                                    try {
                                      final row = a.salaryAccrual(
                                        employee,
                                        payPeriod,
                                        rate,
                                        date: date,
                                      );
                                      await a.submit(row);
                                      if (mounted) {
                                        final due = a.salaryDue(party);
                                        amount.text = due == 0
                                            ? ''
                                            : amountText(due);
                                      }
                                    } catch (e) {
                                      if (c.mounted)
                                        toast(
                                          c,
                                          e.toString().replaceFirst(
                                            'Bad state: ',
                                            '',
                                          ),
                                        );
                                    } finally {
                                      if (mounted)
                                        setState(() => saving = false);
                                    }
                                  },
                          ),
                        const Divider(),
                      ],
                      pair('Remaining salary', money(a.salaryDue(party))),
                      if (a.balance('salaryAdvance:$party') > 0) ...[
                        pair(
                          a.tr('Staff loan'),
                          money(a.balance('salaryAdvance:$party')),
                        ),
                        pair(
                          a.tr('Salary before deduction'),
                          money(max(0, -a.balance('salary:$party'))),
                        ),
                      ],
                      pair('Advance', money(a.salaryCredit(party))),
                      if (entered > 0) ...[
                        pair(
                          'Salary after payment',
                          money(max(0, a.salaryNet(party) - entered)),
                        ),
                        pair(
                          'Advance after payment',
                          money(max(0, entered - a.salaryNet(party))),
                        ),
                      ],
                    ],
                  ),
                ),
              if (progress != null)
                Tile(
                  color: a.dark ? null : pale,
                  child: Column(
                    children: [
                      pair('Qistain baqi', money(progress.remaining)),
                      pair('Qist di', money(progress.paid)),
                      pair('Committee mili', money(progress.received)),
                      if (progress.nextDate != null)
                        pair('Next qist', dateLabel(progress.nextDate!)),
                    ],
                  ),
                ),
              if (party.isNotEmpty) const SizedBox(height: 16),
              if ([
                'loan_lend',
                'loan_collect',
                'loan_borrow',
                'loan_repay',
                'daily_sale_cash',
              ].contains(type))
                Padding(
                  padding: const EdgeInsets.only(bottom: 18),
                  child: Text(
                    a.tr(switch (type) {
                      'loan_lend' =>
                        'Medicines the customer took on udhar. Include this amount in computer sales.',
                      'loan_collect' =>
                        'The customer is paying back their udhar.',
                      'loan_borrow' => 'Someone lent money to the pharmacy.',
                      'loan_repay' =>
                        'The pharmacy is returning money to its lender.',
                      _ =>
                        'Enter the total from your medicine app, including udhar sales. Exclude old loan collections.',
                    }),
                  ),
                ),
              if (type == 'salary_accrual')
                Text('Salary month   ${date.substring(0, 7)}'),
              if (type == 'salary_advance')
                const Text(
                  'This reduces salary due. Any extra carries forward to the next salary.',
                ),
              if (widget.initialDraft?['editingOrder'] == true &&
                  type == 'order')
                Row(
                  children: [
                    Expanded(
                      child: TextButton.icon(
                        icon: const Icon(Icons.receipt_outlined),
                        onPressed: () async {
                          final saved = await c.push<bool>(
                            '/entry?type=supplier_bill',
                            extra: <String, dynamic>{
                              'orderId': id,
                              'fromMenu': true,
                              'party': widget.initialDraft!['party'],
                              'amount': widget.initialDraft!['amount'],
                              'date': today(),
                            },
                          );
                          if (saved == true && c.mounted) c.pop();
                        },
                        label: Text(a.tr('Receive bill')),
                      ),
                    ),
                    Expanded(
                      child: TextButton.icon(
                        icon: const Icon(
                          Icons.delete_outline,
                          color: Colors.red,
                        ),
                        onPressed: saving
                            ? null
                            : () async {
                                final order = a.orders
                                    .where((o) => o['id'] == id)
                                    .firstOrNull;
                                if (order == null) return;
                                final yes = await showDialog<bool>(
                                  context: c,
                                  builder: (ctx) => AlertDialog(
                                    title: Text(a.tr('Remove order')),
                                    content: Text(order['companyName']),
                                    actions: [
                                      TextButton(
                                        onPressed: () =>
                                            Navigator.pop(ctx, false),
                                        child: Text(a.tr('Cancel')),
                                      ),
                                      TextButton(
                                        onPressed: () =>
                                            Navigator.pop(ctx, true),
                                        child: Text(a.tr('Remove order')),
                                      ),
                                    ],
                                  ),
                                );
                                if (yes != true || !c.mounted) return;
                                await perform(c, () async {
                                  await a.saveOrder({
                                    ...order,
                                    'status': 'cancelled',
                                  });
                                  if (c.mounted) c.pop();
                                });
                              },
                        label: Text(a.tr('Remove order')),
                      ),
                    ),
                  ],
                ),
              if (type == 'order')
                input(staff, 'Order by', required: true, key: 'order-person'),
              input(
                amount,
                type == 'daily_sale_cash'
                    ? 'Computer sale'
                    : type == 'supplier_bill'
                    ? 'Bill total'
                    : type == 'salary_payment'
                    ? 'Pay after loan deduction'
                    : 'Amount',
                numeric: true,
                required: true,
                key: type == 'order' ? 'order-amount' : 'notebook-amount',
              ),
              if (type == 'supplier_bill') ...[
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: entered <= 0
                            ? null
                            : () => setState(() => paid.text = amount.text),
                        child: Text(a.tr('Paid in full')),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => setState(() => paid.clear()),
                        child: Text(a.tr('Pay later')),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                input(
                  paid,
                  'Paid now (optional)',
                  numeric: true,
                  key: 'paid-now',
                ),
                if (paidNow > entered)
                  Text(
                    a.tr('Paid amount exceeds bill'),
                    style: const TextStyle(color: Colors.red),
                  )
                else ...[
                  pair(a.tr('Baqaya'), money(entered - paidNow), bold: true),
                  if (party.isNotEmpty &&
                      a.balance('supplier:$party') != 0) ...[
                    pair(
                      a.tr('Previous balance'),
                      money(-a.balance('supplier:$party')),
                    ),
                    pair(
                      a.tr('Ograei after bill'),
                      money(entered - paidNow - a.balance('supplier:$party')),
                      bold: true,
                    ),
                  ],
                ],
                const SizedBox(height: 16),
              ],
              if (type == 'expense' && !outside) ...[
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: category,
                  decoration: InputDecoration(
                    labelText: a.tr('Expense category'),
                  ),
                  items: [
                    for (final s in expenseCategories)
                      DropdownMenuItem(value: s, child: Text(a.tr(s))),
                  ],
                  onChanged: (v) => setState(() => category = v!),
                ),
                const SizedBox(height: 16),
              ],
              if (outside)
                input(
                  notes,
                  'Pharmacy / medicine (optional)',
                  key: 'outside-notes',
                ),
              if (wallet)
                input(
                  notes,
                  type == 'balance_in' ? 'Sender name' : 'Recipient name',
                  required: true,
                ),
              if (hasAccount && !wallet) ...[
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  key: ValueKey('account-$type'),
                  initialValue: account,
                  decoration: InputDecoration(labelText: a.tr('Cash / Bank')),
                  items: [
                    for (final s in a.state['accounts'])
                      DropdownMenuItem(
                        value: s as String,
                        child: Text(
                          a.tr(
                            s == 'cash'
                                ? 'Cash'
                                : s == 'bank'
                                ? 'Bank'
                                : s,
                          ),
                        ),
                      ),
                  ],
                  onChanged: (v) => setState(() => account = v!),
                ),
                const SizedBox(height: 16),
              ],
              if (hasAccount && bankSelected) ...[
                DropdownButtonFormField<String>(
                  key: ValueKey('wallet-$channel'),
                  initialValue: channel,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Bank / wallet · account holder',
                  ),
                  items: [
                    for (final value in channels)
                      DropdownMenuItem(value: value, child: Text(value)),
                  ],
                  onChanged: (v) => setState(() => channel = v!),
                ),
                if (a.canPost('people'))
                  Wrap(
                    spacing: 6,
                    children: [
                      TextButton.icon(
                        onPressed: () => editWallet(a, create: true),
                        icon: const Icon(Icons.add),
                        label: Text(a.tr('Add bank / wallet')),
                      ),
                      TextButton.icon(
                        onPressed: () => editWallet(a),
                        icon: const Icon(Icons.edit_outlined),
                        label: Text(a.tr('Edit account name')),
                      ),
                    ],
                  ),
                const SizedBox(height: 16),
              ],
              if (type == 'transfer')
                Text(account == 'cash' ? 'Cash → Bank' : 'Bank → Cash'),
              Tile(
                onTap: () async {
                  final picked = await showDatePicker(
                    context: c,
                    initialDate: DateTime.parse(date),
                    firstDate: DateTime(2000),
                    lastDate: DateTime.parse(today()),
                  );
                  if (picked != null) {
                    setState(
                      () => date = picked.toIso8601String().substring(0, 10),
                    );
                  }
                },
                child: Row(
                  children: [
                    const Icon(Icons.calendar_month, color: blue),
                    const SizedBox(width: 12),
                    Expanded(child: Text(dateLabel(date))),
                    const Icon(Icons.expand_more),
                  ],
                ),
              ),
              if (type == 'supplier_bill') ...[
                const SizedBox(height: 16),
                input(
                  reference,
                  'Bill number',
                  required: true,
                  key: 'entry-reference',
                ),
              ],
              if (type == 'supplier_payment')
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const LocalizedText('Extra company advance'),
                  value: allowAdvance,
                  onChanged: (v) => setState(() => allowAdvance = v),
                ),
              if (!wallet && !outside)
                ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  title: const LocalizedText('Notes'),
                  children: [input(notes, 'Notes (optional)')],
                ),
            ],
          ],
        ),
      ),
    );
  }
}

List<Json> wallets(AppStore a) =>
    a.people('people').where((p) => p['kind'] == 'wallet').toList();
Future<String?> walletDialog(
  BuildContext context,
  AppStore a, {
  String channel = 'Bank',
  bool create = false,
}) async {
  String? selected;
  final profile = create
      ? null
      : wallets(a).where((p) => p['name'] == channel).firstOrNull;
  final name = TextEditingController(text: create ? '' : channel);
  final id = profile?['id'] ?? const Uuid().v4();
  bool storing = false;
  String? error;
  await showSafeDialog(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, refresh) => AlertDialog(
        title: Text(a.tr(create ? 'Add bank / wallet' : 'Edit account name')),
        content: TextField(
          key: const Key('wallet-name'),
          controller: name,
          autofocus: true,
          enabled: !storing,
          maxLength: 60,
          decoration: InputDecoration(
            labelText: a.tr('Account name'),
            hintText: 'Easypaisa Abbas',
            errorText: error,
          ),
        ),
        actions: [
          TextButton(
            onPressed: storing ? null : () => Navigator.pop(ctx),
            child: Text(a.tr('Cancel')),
          ),
          FilledButton(
            onPressed: storing
                ? null
                : () async {
                    final value = name.text.trim();
                    if (value.isEmpty ||
                        _NotebookEntryState.defaults.any(
                          (x) => x.toLowerCase() == value.toLowerCase(),
                        ) ||
                        a.profiles.any(
                          (p) =>
                              p['id'] != id &&
                              p['name'].toString().toLowerCase() ==
                                  value.toLowerCase(),
                        )) {
                      refresh(() => error = a.tr('Enter a new account name'));
                      return;
                    }
                    refresh(() => storing = true);
                    try {
                      await a.saveProfile({
                        ...?profile,
                        'module': 'people',
                        'kind': 'wallet',
                        'id': id,
                        'active': true,
                        'name': value,
                        if (!create && profile == null) 'template': channel,
                      });
                      selected = a.name(id);
                      if (ctx.mounted) Navigator.pop(ctx);
                    } catch (e) {
                      if (ctx.mounted)
                        refresh(() {
                          error = e.toString();
                          storing = false;
                        });
                    }
                  },
            child: Text(a.tr('Save')),
          ),
        ],
      ),
    ),
  );
  name.dispose();
  return selected;
}

class WalletScreen extends ConsumerWidget {
  const WalletScreen({super.key});
  @override
  Widget build(BuildContext c, WidgetRef ref) {
    final a = ref.watch(appProvider), list = wallets(a);
    return Frame(
      title: 'Payment accounts',
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          pair(a.tr('Cash'), money(a.balance('money:cash'))),
          pair(a.tr('Bank & wallet'), money(a.balance('money:bank'))),
          const SizedBox(height: 14),
          if (a.canPost('people'))
            FilledButton.icon(
              onPressed: () => walletDialog(c, a, create: true),
              icon: const Icon(Icons.add),
              label: Text(a.tr('Add bank / wallet')),
            ),
          const SizedBox(height: 14),
          for (final w in list)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Tile(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      w['name'],
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 18,
                      ),
                    ),
                    if (a.canPost('people'))
                      Wrap(
                        children: [
                          TextButton.icon(
                            onPressed: () =>
                                walletDialog(c, a, channel: w['name']),
                            icon: const Icon(Icons.edit_outlined),
                            label: Text(a.tr('Edit')),
                          ),
                          TextButton.icon(
                            onPressed: () =>
                                removeProfileDialog(c, a, w, false),
                            icon: const Icon(Icons.delete_outline),
                            label: Text(a.tr('Delete')),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            ),
          if (list.isEmpty)
            Text(a.tr('Add a bank or wallet name to use in entries.')),
          ListTile(
            leading: const Icon(Icons.history),
            title: Text(a.tr('Bank history')),
            onTap: () => c.push('/reports?module=bank'),
          ),
        ],
      ),
    );
  }
}
