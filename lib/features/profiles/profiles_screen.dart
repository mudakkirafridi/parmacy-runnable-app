part of '../../ui/screens.dart';

const profileCategories = {
  'committee': 'Installment',
  'people': 'General profiles',
  'loans': 'Loan people',
  'salary': 'Staff profiles',

  'rent': 'Rent',
  'suppliers': 'Companies',
};

class ProfilesScreen extends ConsumerStatefulWidget {
  final String? category;
  final bool recycleBin;
  const ProfilesScreen({super.key, this.category, this.recycleBin = false});
  @override
  ConsumerState<ProfilesScreen> createState() => _ProfilesState();
}

class _ProfilesState extends ConsumerState<ProfilesScreen> {
  String search = '', selectedCategory = '';
  Future<void> add(BuildContext c, AppStore a) async {
    await profileDialog(c, a, widget.category ?? selectedCategory);
  }

  @override
  Widget build(BuildContext c) {
    final a = ref.watch(appProvider);
    final categories = profileCategories.entries
        .where((e) => a.can(e.key == 'people' ? 'profiles' : e.key))
        .toList();
    final records =
        a.profiles
            .where(
              (p) =>
                  p['purged'] != true &&
                  (widget.category == null || p['module'] == widget.category) &&
                  (selectedCategory.isEmpty ||
                      p['module'] == selectedCategory) &&
                  categories.any((e) => e.key == p['module']) &&
                  (widget.recycleBin
                      ? !AppStore.profileVisible(p)
                      : AppStore.profileVisible(p)) &&
                  '${p['name']} ${p['phone'] ?? ''}'.toLowerCase().contains(
                    search.toLowerCase(),
                  ),
            )
            .toList()
          ..sort(
            (x, y) => x['name'].toString().toLowerCase().compareTo(
              y['name'].toString().toLowerCase(),
            ),
          );
    return Frame(
      title: widget.recycleBin
          ? 'Recycle bin'
          : widget.category == null
          ? 'All profiles'
          : profileCategories[widget.category] ?? 'Profiles',
      bottom:
          !widget.recycleBin &&
              (widget.category == null
                  ? categories.any((cat) => a.canPost(cat.key))
                  : a.canPost(widget.category!))
          ? SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: FilledButton.icon(
                  key: const Key('register-add-entry'),
                  onPressed: () => add(c, a),
                  icon: const Icon(Icons.person_add_alt_1),
                  label: Text(a.tr('Add profile')),
                ),
              ),
            )
          : null,
      body: ListView(
        padding: const EdgeInsets.all(17),
        children: [
          if (!widget.recycleBin) ...[
            OutlinedButton.icon(
              onPressed: () => c.push('/recycle-bin'),
              icon: const Icon(Icons.recycling),
              label: Text(a.tr('Recycle bin')),
            ),
            const SizedBox(height: 16),
            if (widget.category == null)
              DropdownButtonFormField<String>(
                initialValue: selectedCategory,
                isExpanded: true,
                decoration: InputDecoration(labelText: a.tr('Profile type')),
                items: [
                  DropdownMenuItem(
                    value: '',
                    child: Text(a.tr('All profiles')),
                  ),
                  for (final cat in categories)
                    DropdownMenuItem(
                      value: cat.key,
                      child: Text(a.tr(cat.value)),
                    ),
                ],
                onChanged: (v) => setState(() => selectedCategory = v!),
              ),
            const SizedBox(height: 14),
          ],
          TextField(
            autocorrect: false,
            enableSuggestions: false,
            enableIMEPersonalizedLearning: false,
            smartDashesType: SmartDashesType.disabled,
            smartQuotesType: SmartQuotesType.disabled,
            onChanged: (v) => setState(() => search = v),
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search),
              hintText: a.tr('Search name or reference'),
            ),
          ),
          const SizedBox(height: 14),
          if (records.isEmpty)
            Padding(
              padding: const EdgeInsets.all(24),
              child: Text(a.tr('No matching records')),
            ),
          for (final record in records)
            profileCard(c, a, record, bin: widget.recycleBin),
        ],
      ),
    );
  }
}

Future<void> removeProfileDialog(
  BuildContext c,
  AppStore a,
  Json record,
  bool purge,
) async {
  final balances = a.profileBalances(record['id']);

  final ok = await showDialog<bool>(
    context: c,
    builder: (ctx) => AlertDialog(
      title: Text(a.tr(purge ? 'Delete permanently?' : 'Move to recycle bin?')),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            record['name'],
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          for (final b in balances.entries)
            pair(a.tr(b.key), money(b.value), color: orange),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const LocalizedText('Cancel'),
        ),
        if (!purge && balances.isNotEmpty)
          TextButton(
            onPressed: () {
              Navigator.pop(ctx, false);
              c.push('/register/${record['module']}');
            },
            child: const LocalizedText('Clear balance'),
          ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(
            a.tr(
              purge
                  ? 'Delete permanently'
                  : balances.isEmpty
                  ? 'Move to bin'
                  : 'Force move to bin',
            ),
          ),
        ),
      ],
    ),
  );
  if (ok == true && c.mounted) {
    await perform(
      c,
      () => purge
          ? a.purgeProfile(record)
          : a.removeProfile(record, force: balances.isNotEmpty),
    );
  }
}

int staffNet(AppStore a, String id, PadPeriod? period) => period == null
    ? a.salaryNet(id)
    : -period.balance('salary:$id') - period.balance('salaryAdvance:$id');

Widget profileValue(String title, String value, {bool bold = false}) => Padding(
  padding: const EdgeInsets.symmetric(vertical: 5),
  child: Row(
    children: [
      Expanded(
        flex: 5,
        child: Text(
          title,
          style: TextStyle(
            fontSize: 15,
            fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
      ),
      const SizedBox(width: 8),
      Expanded(
        flex: 5,
        child: Align(
          alignment: AlignmentDirectional.centerEnd,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              textDirection: TextDirection.ltr,
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: bold ? 19 : 16,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
      ),
    ],
  ),
);

Widget staffDirectory(BuildContext c, AppStore a, PadPeriod period) {
  final staff = a.people('salary')
    ..sort((x, y) => x['name'].toString().compareTo(y['name'].toString()));
  final due = staff.fold<int>(
    0,
    (sum, p) => sum + max(0, staffNet(a, p['id'], period)),
  );
  return Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: blue.withValues(alpha: .10),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          children: [
            profileValue(
              '${a.tr('Staff')} (${staff.length})',
              a.ur
                  ? MaterialLocalizations.of(
                      c,
                    ).formatCompactDate(DateTime.parse(period.to))
                  : dateLabel(period.to),
            ),
            profileValue(a.tr('Total salary due'), money(due), bold: true),
          ],
        ),
      ),
      const SizedBox(height: 10),
      for (final p in staff) profileCard(c, a, p, period: period),
      if (a.canPost('salary'))
        OutlinedButton.icon(
          onPressed: () => profileDialog(c, a, 'salary'),
          icon: const Icon(Icons.person_add_alt),
          label: Text(a.tr('Add staff')),
        ),
    ],
  );
}

Widget profileCard(
  BuildContext c,
  AppStore a,
  Json record, {
  bool bin = false,
  PadPeriod? period,
}) {
  final id = record['id'] as String, module = record['module'] as String;
  final staff = module == 'salary', canEdit = a.canPost(module);
  final net = staff ? staffNet(a, id, period) : 0;
  final rate = record['rate']?.toString().trim() ?? '';
  String monthly = a.tr('Not set');
  Json? lastSalary;
  if (staff && rate.isEmpty) {
    for (final e in a.entries) {
      if (e['party'] != id ||
          e['type'] != 'salary_accrual' ||
          e['reversedBy'] != null)
        continue;
      if (period != null && e['date'].compareTo(period.to) > 0) continue;
      if (lastSalary == null || e['date'].compareTo(lastSalary['date']) > 0)
        lastSalary = e;
    }
    if (lastSalary != null) monthly = money(lastSalary['amount']);
  }
  if (rate.isNotEmpty) {
    try {
      monthly = money(paisa(rate));
    } on FormatException {
      monthly = rate;
    }
  }
  void edit() => profileDialog(c, a, module, existing: record);
  void history() =>
      c.push('/reports?module=salary&party=${Uri.encodeComponent(id)}');
  return Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Tile(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 6),
      onTap: bin
          ? null
          : staff
          ? history
          : canEdit
          ? edit
          : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              CircleAvatar(
                backgroundColor: blue.withValues(alpha: .10),
                foregroundColor: a.dark ? Colors.white : blue,
                child: Icon(icons[module] ?? Icons.person_outline),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      record['name'],
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (period == null || (record['phone'] ?? '').isNotEmpty)
                      Text(
                        [
                          if (period == null)
                            a.tr(
                              record['kind'] == 'wallet'
                                  ? 'Bank & wallet'
                                  : profileCategories[module] ?? 'Profile',
                            ),
                          if ((record['phone'] ?? '').isNotEmpty)
                            record['phone'],
                        ].join(' · '),
                        style: const TextStyle(fontSize: 13),
                      ),
                  ],
                ),
              ),
              if (staff && !bin)
                IconButton(
                  tooltip: a.tr('Staff history'),
                  onPressed: history,
                  icon: const Icon(Icons.history),
                ),
            ],
          ),
          if (staff) ...[
            profileValue(
              a.tr(
                lastSalary == null
                    ? '${staffBasis(record)} salary'
                    : 'Last salary recorded',
              ),
              monthly,
            ),
            profileValue(
              a.tr('Remaining salary'),
              money(max(0, net)),
              bold: true,
            ),
            if (net < 0) profileValue(a.tr('Advance'), money(-net)),
          ] else
            for (final b in a.profileBalances(id).entries)
              profileValue(a.tr(b.key), money(b.value)),
          if (canEdit) ...[
            const Divider(height: 8),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              children: [
                TextButton.icon(
                  key: Key('profile-edit-$id'),
                  onPressed: bin
                      ? () => perform(c, () => a.restoreProfile(record))
                      : edit,
                  icon: Icon(
                    bin ? Icons.restore : Icons.edit_outlined,
                    size: 19,
                  ),
                  label: Text(a.tr(bin ? 'Restore' : 'Edit')),
                ),
                if (!bin || a.owner)
                  TextButton.icon(
                    key: Key('profile-delete-$id'),
                    onPressed: () => removeProfileDialog(c, a, record, bin),
                    style: TextButton.styleFrom(
                      foregroundColor: Theme.of(c).colorScheme.error,
                    ),
                    icon: const Icon(Icons.delete_outline, size: 19),
                    label: Text(a.tr(bin ? 'Delete permanently' : 'Delete')),
                  ),
              ],
            ),
          ],
        ],
      ),
    ),
  );
}

class OwnersScreen extends ConsumerWidget {
  const OwnersScreen({super.key});
  @override
  Widget build(BuildContext c, WidgetRef ref) {
    final a = ref.watch(appProvider);
    return Frame(
      title: 'Owners & shares',
      actions: [
        if (a.owner)
          IconButton(
            onPressed: () => editOwners(c, a),
            icon: const Icon(Icons.edit_outlined),
          ),
      ],
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Tile(
            color: a.dark ? null : pale,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                big(a.settings['name'] ?? 'Pharmacy', size: 24),
                const SizedBox(height: 8),
                Text(a.tr('Owners & shares')),
                pair(a.tr('Total shares'), '100%', bold: true),
              ],
            ),
          ),
          const SizedBox(height: 18),
          for (final o in a.owners)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Tile(
                child: Row(
                  children: [
                    const CircleAvatar(
                      backgroundColor: blue,
                      child: Icon(Icons.person, color: Colors.white),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Text(
                        o['name'],
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    big(
                      '${(o['shareBps'] / 100).toStringAsFixed(o['shareBps'] % 100 == 0 ? 0 : 2)}%',
                      color: blue,
                      size: 27,
                    ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 20),
          if (a.owner)
            FilledButton.icon(
              onPressed: () => editOwners(c, a),
              icon: const Icon(Icons.edit),
              label: Text(a.tr('Edit owners')),
            ),
        ],
      ),
    );
  }
}

Future<void> editOwners(BuildContext c, AppStore a) async {
  final rows = [
    for (final o in a.owners)
      {
        'id': o['id'],
        'editing': CredentialEditingFormatter(),
        'name': TextEditingController(text: o['name']),
        'share': TextEditingController(
          text: (o['shareBps'] / 100).toStringAsFixed(
            o['shareBps'] % 100 == 0 ? 0 : 2,
          ),
        ),
      },
  ];
  bool saving = false;
  String? error;
  final allControllers = <TextEditingController>[
    for (final row in rows) row['name'] as TextEditingController,
    for (final row in rows) row['share'] as TextEditingController,
  ];
  await showSafeDialog(
    context: c,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => AlertDialog(
        title: Text(a.tr('Edit owners')),
        content: SizedBox(
          width: 430,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final row in rows)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: Row(
                      children: [
                        Expanded(
                          child: TextField(
                            autocorrect: false,
                            enableSuggestions: false,
                            enableIMEPersonalizedLearning: false,
                            smartDashesType: SmartDashesType.disabled,
                            smartQuotesType: SmartQuotesType.disabled,
                            controller: row['name'] as TextEditingController,
                            decoration: InputDecoration(
                              labelText: a.tr('Name'),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        SizedBox(
                          width: 110,
                          child: TextField(
                            smartDashesType: SmartDashesType.disabled,
                            smartQuotesType: SmartQuotesType.disabled,
                            key: ValueKey('owner-share-${row['id']}'),
                            inputFormatters: [
                              row['editing'] as CredentialEditingFormatter,
                            ],
                            controller: row['share'] as TextEditingController,
                            autocorrect: false,
                            enableSuggestions: false,
                            enableIMEPersonalizedLearning: false,
                            onChanged: (_) => set(() => error = null),
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            decoration: const InputDecoration(suffixText: '%'),
                          ),
                        ),
                        IconButton(
                          onPressed: saving
                              ? null
                              : () => set(() => rows.remove(row)),
                          icon: const Icon(Icons.delete_outline, color: orange),
                        ),
                      ],
                    ),
                  ),
                TextButton.icon(
                  onPressed: saving
                      ? null
                      : () => set(() {
                          final name = TextEditingController(),
                              share = TextEditingController();
                          allControllers.addAll([name, share]);
                          rows.add({
                            'id': const Uuid().v4(),
                            'name': name,
                            'share': share,
                            'editing': CredentialEditingFormatter(),
                          });
                        }),
                  icon: const Icon(Icons.add),
                  label: Text(a.tr('Add owner')),
                ),
                if (error != null)
                  Text(error!, style: const TextStyle(color: Colors.red)),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: saving ? null : () => Navigator.pop(ctx),
            child: Text(a.tr('Cancel')),
          ),
          FilledButton(
            onPressed: saving
                ? null
                : () async {
                    try {
                      final owners = [
                        for (final row in rows)
                          {
                            'id': row['id'],
                            'name': (row['name'] as TextEditingController).text
                                .trim(),
                            'shareBps': parseOwnerShare(
                              (row['share'] as TextEditingController).text,
                            ),
                          },
                      ];
                      validateOwners(owners);
                      set(() => saving = true);
                      await a.saveSettings({...a.settings, 'owners': owners});
                      if (ctx.mounted) Navigator.pop(ctx);
                    } catch (e) {
                      if (ctx.mounted) {
                        set(() {
                          saving = false;
                          error = e
                              .toString()
                              .replaceFirst('Bad state: ', '')
                              .replaceFirst('FormatException: ', '');
                        });
                      }
                    }
                  },
            child: Text(a.tr('Save')),
          ),
        ],
      ),
    ),
  );
  for (final controller in allControllers) {
    controller.dispose();
  }
}
