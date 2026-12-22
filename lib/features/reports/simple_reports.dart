part of '../../ui/screens.dart';

const reportMenus = {
  'all': 'All reports',
  'committee': 'Installment',
  'company_bills': 'Company bills',
  'ograi': 'Ograei',
  'company_history': 'Company history',
  'loans': 'Loans',
  'expenses': 'Expenses',
  'outside': 'Outside medicine',
  'suppliers': 'Companies',
  'orders': 'Orders',
  'sales': 'Sales',
  'salary': 'Salary',
  'zakat': 'Zakat',
  'bank': 'Bank & wallet',
  'cashbook': 'Cashbook',
  'owner': 'Owners',
};
const reportIcons = <String, IconData>{
  'all': Icons.summarize_outlined,
  'committee': Icons.event_repeat,
  'company_bills': Icons.receipt_long_outlined,
  'ograi': Icons.payments_outlined,
  'company_history': Icons.business_outlined,
  'loans': Icons.handshake_outlined,
  'expenses': Icons.receipt_outlined,
  'outside': Icons.medication_outlined,
  'suppliers': Icons.storefront,
  'orders': Icons.shopping_bag_outlined,
  'sales': Icons.point_of_sale,
  'salary': Icons.badge_outlined,
  'zakat': Icons.volunteer_activism_outlined,
  'bank': Icons.account_balance_outlined,
  'cashbook': Icons.menu_book_outlined,
  'owner': Icons.groups_outlined,
};
String reportModule(String module) => module == 'outside'
    ? 'expenses'
    : module == 'bank'
    ? 'cashbook'
    : ['ograi', 'company_bills', 'company_history'].contains(module)
    ? 'suppliers'
    : module;

class ReportsScreen extends ConsumerStatefulWidget {
  final String? initialModule, initialParty, start, end;
  const ReportsScreen({
    super.key,
    this.initialModule,
    this.initialParty,
    this.start,
    this.end,
  });
  @override
  ConsumerState<ReportsScreen> createState() => _ReportsState();
}

class _ReportsState extends ConsumerState<ReportsScreen> {
  String? module;
  String party = '', from = '2000-01-01', to = today(), search = '';
  bool sharing = false, filters = false;
  void changeReport(String value) => setState(() {
    module = value;
    party = '';
    search = '';
    filters = false;
  });
  @override
  void initState() {
    super.initState();
    from = widget.start ?? from;
    to = widget.end ?? to;
    module = widget.initialModule == 'rent'
        ? 'expenses'
        : widget.initialModule ?? 'all';
    party = widget.initialParty ?? '';
  }

  @override
  void didUpdateWidget(covariant ReportsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialModule != widget.initialModule ||
        oldWidget.initialParty != widget.initialParty) {
      module = widget.initialModule == 'rent'
          ? 'expenses'
          : widget.initialModule ?? 'all';
      party = widget.initialParty ?? '';
    }
  }

  @override
  Widget build(BuildContext c) {
    final a = ref.watch(appProvider);
    if (widget.initialModule == null && widget.initialParty == null) {
      return const HomeScreen(report: true);
    }
    const menus = reportMenus;
    final raw = <Json>[
      if (module != 'orders') ...a.entries,
      if (module == 'orders' || module == 'all')
        ...a.orders.map(
          (o) => <String, dynamic>{
            ...o,
            'module': 'orders',
            'type': 'order',
            'partyName': o['companyName'],
            'effects': <String, dynamic>{},
          },
        ),
    ];
    final hidden = a.hiddenEntryIds;
    final byId = {for (final entry in a.entries) entry['id']: entry};
    final ordersById = {for (final order in a.orders) order['id']: order};
    final periodRecords = raw
        .where(
          (e) =>
              e['correctionReversal'] != true &&
              !hidden.contains(e['id']) &&
              (module == 'all' ||
                  (module == 'bank'
                      ? e['effects']['money:bank'] != null
                      : module == 'cashbook'
                      ? (e['effects'] as Json).keys.any(
                          (k) => k.startsWith('money:'),
                        )
                      : module == 'outside'
                      ? e['effects']['expense:Outside medicine'] != null
                      : module == 'zakat'
                      ? ['zakat', 'zakat_companies'].contains(e['module'])
                      : module == 'expenses'
                      ? e['effects']['expense:Outside medicine'] == null &&
                            e['module'] != 'salary' &&
                            (e['effects'] as Json).keys.any(
                              (k) => k.startsWith('expense:'),
                            )
                      : module == 'company_bills'
                      ? e['type'] == 'supplier_bill'
                      : e['module'] == reportModule(module!))) &&
              e['date'].compareTo(from) >= 0 &&
              e['date'].compareTo(to) <= 0 &&
              (party.isEmpty || e['party'] == party) &&
              '${a.name(e['party'])} ${e['reference']} ${e['category']} ${e['channel']} ${e['notes']}'
                  .toLowerCase()
                  .contains(search.toLowerCase()),
        )
        .toList();
    final people = {
      for (final p in a.profiles.where(
        (p) =>
            !['zakat', 'zakat_companies'].contains(p['module']) &&
            (module == 'all' ||
                p['module'] ==
                    (module == 'orders' ? 'suppliers' : reportModule(module!))),
      ))
        p['id'].toString(): p['name'].toString(),
    };
    if (party.isNotEmpty) people.putIfAbsent(party, () => a.name(party));
    final data = buildReportData(
      a,
      periodRecords,
      from,
      to,
      menus[module] ?? 'Report',
      module: module!,
      party: party,
    );
    final display = latestReportData(data);
    Future<void> share(bool picture, [String? action]) async {
      if (sharing) return;
      setState(() => sharing = true);
      try {
        if (action == null) {
          await shareReport(display, picture: picture);
        } else {
          final status = await saveHistory(display, action);
          if (c.mounted && status.isNotEmpty) toast(c, status);
        }
      } catch (e) {
        if (c.mounted) toast(c, e.toString());
      } finally {
        if (mounted) setState(() => sharing = false);
      }
    }

    return Frame(
      title: menus[module] ?? 'Reports',
      maxWidth: module == 'company_history' ? 780 : 480,
      onBack: () => c.canPop() ? c.pop() : c.go('/reports'),
      body: ListView.builder(
        padding: const EdgeInsets.all(17),
        itemCount: data.rows.length + 2,
        itemBuilder: (context, index) {
          if (index == data.rows.length + 1)
            return Padding(
              padding: const EdgeInsets.only(top: 14),
              child: Column(
                children: [
                  Tile(
                    color: a.dark ? null : pale,
                    child: Column(
                      children: [
                        for (final e in data.summary.entries)
                          pair(
                            {
                                  'Remaining salary': 'Salary remaining',
                                  'Remaining company payments':
                                      'Remaining company payments',
                                }[e.key] ??
                                e.key,
                            e.value,
                            bold:
                                e.key.contains('Closing') ||
                                e.key.contains('Remaining'),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
              ),
            );
          if (index > 0) {
            final row = display.rows[index - 1];
            final id = index <= display.recordIds.length
                ? display.recordIds[index - 1]
                : null;
            final entry = byId[id];
            final order = ordersById[id];
            final dateCol = display.headers.indexOf('Date');
            final newDay =
                dateCol >= 0 &&
                (index == 1 ||
                    display.rows[index - 2][dateCol] != row[dateCol]);
            final tile = InkWell(
              onTap: index <= display.personIds.length
                  ? () => c.push(
                      '/reports?module=loans&party=${Uri.encodeComponent(display.personIds[index - 1])}',
                    )
                  : order != null
                  ? () => orderDetails(c, a, order)
                  : entry == null
                  ? null
                  : () => entryDetails(c, a, entry),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
                decoration: BoxDecoration(
                  color: index.isOdd
                      ? (a.dark ? const Color(0xff142441) : pale)
                      : null,
                  border: Border(
                    bottom: BorderSide(
                      color: Colors.blueGrey.withValues(alpha: .15),
                    ),
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (var col = 0; col < data.headers.length; col++)
                      if (data.headers[col] != 'Date')
                        Expanded(
                          flex: col == 0 ? 3 : 2,
                          child: Padding(
                            padding: const EdgeInsets.only(right: 5),
                            child: Text(
                              data.headers[col] == 'Date'
                                  ? DateFormat(
                                      'dd/MM/yy',
                                    ).format(DateTime.parse(row[col]))
                                  : row[col],
                              style: TextStyle(
                                fontSize: col == 0 && data.headers.length <= 4
                                    ? 14
                                    : 11,
                                fontWeight: col < 2
                                    ? FontWeight.w700
                                    : FontWeight.w400,
                                color:
                                    entry?['reversedBy'] != null ||
                                        entry?['type'] == 'reversal' ||
                                        negativeMoney(row[col])
                                    ? Colors.red
                                    : null,
                              ),
                            ),
                          ),
                        ),
                  ],
                ),
              ),
            );
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (newDay)
                  Container(
                    key: ValueKey('day-heading-${row[dateCol]}'),
                    padding: const EdgeInsets.symmetric(
                      vertical: 5,
                      horizontal: 9,
                    ),
                    color: a.dark
                        ? const Color(0xff213559)
                        : const Color(0xffe5ecf8),
                    child: Text(
                      reportDayLabel(row[dateCol], urdu: a.ur),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: a.ur ? 13 : 12,
                        fontWeight: FontWeight.w600,
                        color: a.dark ? Colors.white : navy,
                      ),
                    ),
                  ),
                tile,
              ],
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      key: ValueKey('report-type-$module'),
                      initialValue: module,
                      isExpanded: true,
                      menuMaxHeight: 410,
                      decoration: const InputDecoration(
                        isDense: true,
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 11,
                        ),
                      ),
                      items: [
                        for (final e in menus.entries.where(
                          (e) =>
                              e.key == module ||
                              e.key == 'all' ||
                              ([
                                    'company_history',
                                    'ograi',
                                    'orders',
                                    'expenses',
                                    'loans',
                                    'salary',
                                    'zakat',
                                  ].contains(e.key) &&
                                  a.can(reportModule(e.key))),
                        ))
                          DropdownMenuItem(
                            value: e.key,
                            child: Row(
                              children: [
                                Icon(reportIcons[e.key], size: 19),
                                const SizedBox(width: 9),
                                Expanded(
                                  child: Text(
                                    a.tr(e.value),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                      onChanged: (v) => changeReport(v!),
                    ),
                  ),
                  PopupMenuButton<String>(
                    tooltip: a.tr('More'),
                    icon: const Icon(Icons.more_horiz),
                    onSelected: changeReport,
                    itemBuilder: (_) => [
                      for (final key in [
                        'company_bills',
                        'committee',
                        'outside',
                        'sales',
                        'bank',
                        'cashbook',
                        'owner',
                      ])
                        if (a.can(reportModule(key)))
                          PopupMenuItem(
                            value: key,
                            child: Row(
                              children: [
                                Icon(reportIcons[key], size: 19),
                                const SizedBox(width: 10),
                                Text(a.tr(menus[key]!)),
                              ],
                            ),
                          ),
                    ],
                  ),
                  IconButton(
                    tooltip: a.tr('Date / search'),
                    onPressed: () => setState(() => filters = !filters),
                    icon: Icon(filters ? Icons.expand_less : Icons.tune),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      key: ValueKey('report-search-$module'),
                      onChanged: (v) => setState(() => search = v),
                      decoration: InputDecoration(
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(
                          vertical: 10,
                        ),
                        prefixIcon: const Icon(Icons.search, size: 19),
                        hintText: a.tr('Search'),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  TextButton.icon(
                    icon: const Icon(Icons.date_range_outlined, size: 18),
                    onPressed: () => setState(() => filters = !filters),
                    label: Text(
                      from == '2000-01-01' && to == today()
                          ? a.tr('All time')
                          : '${from.substring(5)} – ${to.substring(5)}',
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                ],
              ),
              if (filters) ...[
                Wrap(
                  spacing: 7,
                  children: [
                    for (final preset in [
                      'All time',
                      'Today',
                      'This month',
                      'This year',
                    ])
                      ActionChip(
                        label: Text(preset),
                        onPressed: () {
                          final now = DateTime.parse(today());
                          setState(() {
                            to = today();
                            from = preset == 'All time'
                                ? '2000-01-01'
                                : preset == 'Today'
                                ? today()
                                : preset == 'This month'
                                ? '${today().substring(0, 7)}-01'
                                : '${now.year}-01-01';
                          });
                        },
                      ),
                  ],
                ),
                Row(
                  children: [
                    Expanded(
                      child: TextButton.icon(
                        icon: const Icon(Icons.calendar_month),
                        label: Text(
                          from == '2000-01-01' ? 'First record' : from,
                        ),
                        onPressed: () async {
                          final d = await showDatePicker(
                            context: c,
                            initialDate: DateTime.parse(from),
                            firstDate: DateTime(2000),
                            lastDate: DateTime.parse(to),
                          );
                          if (d != null) {
                            setState(
                              () => from = d.toIso8601String().substring(0, 10),
                            );
                          }
                        },
                      ),
                    ),
                    Expanded(
                      child: TextButton.icon(
                        icon: const Icon(Icons.calendar_month),
                        label: Text(to),
                        onPressed: () async {
                          final d = await showDatePicker(
                            context: c,
                            initialDate: DateTime.parse(to),
                            firstDate: DateTime.parse(from),
                            lastDate: DateTime.parse(today()),
                          );
                          if (d != null) {
                            setState(
                              () => to = d.toIso8601String().substring(0, 10),
                            );
                          }
                        },
                      ),
                    ),
                  ],
                ),
                if (people.isNotEmpty)
                  DropdownButtonFormField<String>(
                    key: ValueKey('$module-$party'),
                    initialValue: party,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: a.tr('Person / company'),
                    ),
                    items: [
                      const DropdownMenuItem(
                        value: '',
                        child: LocalizedText('All people / companies'),
                      ),
                      for (final p in people.entries)
                        DropdownMenuItem(
                          value: p.key,
                          child: Text(p.value, overflow: TextOverflow.ellipsis),
                        ),
                    ],
                    onChanged: (v) => setState(() => party = v!),
                  ),
              ],
              if (party.isNotEmpty)
                InputChip(
                  label: Text(a.name(party)),
                  onDeleted: () => setState(() => party = ''),
                ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${data.rows.length} ${a.tr('Records')}',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                    ),
                  ),
                  for (final opt in [
                    ('pdf', 'Save PDF', Icons.picture_as_pdf_outlined),
                    ('png', 'Save picture', Icons.image_outlined),
                    ('print', 'Print', Icons.print_outlined),
                  ])
                    IconButton(
                      tooltip: a.tr(opt.$2),
                      visualDensity: VisualDensity.compact,
                      onPressed: sharing ? null : () => share(false, opt.$1),
                      icon: Icon(opt.$3, size: 20),
                    ),
                  PopupMenuButton<bool>(
                    enabled: !sharing,
                    icon: const Icon(Icons.share_outlined, size: 20),
                    onSelected: (picture) => share(picture),
                    itemBuilder: (_) => [
                      for (final picture in [false, true])
                        PopupMenuItem(
                          value: picture,
                          child: Text(
                            a.tr(picture ? 'Share picture' : 'Share PDF'),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
              if (sharing)
                const Padding(
                  padding: EdgeInsets.all(12),
                  child: LinearProgressIndicator(),
                ),
              Container(
                padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
                color: blue,
                child: Row(
                  children: [
                    for (var col = 0; col < data.headers.length; col++)
                      if (data.headers[col] != 'Date')
                        Expanded(
                          flex: col == 0 ? 3 : 2,
                          child: Text(
                            a.tr(data.headers[col]),
                            style: TextStyle(
                              fontSize: data.headers.length > 4 ? 11 : 13,
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                  ],
                ),
              ),

              if (data.rows.isEmpty)
                const LocalizedText('No records in this period.'),
            ],
          );
        },
      ),
    );
  }
}

String reportDayLabel(String date, {String? currentDate, bool urdu = false}) {
  final d = DateTime.parse(date);
  final day = localizedLabel(DateFormat('EEEE').format(d), urdu: urdu);
  return "$day · ${DateFormat('dd MMM yyyy').format(d)}";
}
