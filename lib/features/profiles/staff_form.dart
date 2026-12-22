part of '../../ui/screens.dart';

String salaryPeriodLabel(AppStore a, String basis, String day) {
  final key = salaryPeriodFor(basis, day);
  if (basis == 'Weekly') {
    final start = DateTime.parse(key.substring(2));
    final end = start.add(const Duration(days: 6));
    return '${DateFormat('dd MMM').format(start)} – ${DateFormat('dd MMM yyyy').format(end)}';
  }
  return basis == 'Monthly' ? '${a.tr('Salary month')}  $key' : dateLabel(day);
}

Future<void> simpleProfileDialog(
  BuildContext c,
  AppStore a,
  String module, {
  Json? existing,
}) async {
  final id = existing?['id'] ?? const Uuid().v4();
  final name = TextEditingController(text: existing?['name'] ?? ''),
      phone = TextEditingController(text: existing?['phone'] ?? ''),
      notes = TextEditingController(text: existing?['notes'] ?? ''),
      salary = TextEditingController(text: existing?['rate']?.toString() ?? ''),
      due = TextEditingController(text: existing?['rate']?.toString() ?? '');
  final total = TextEditingController(
        text: existing?['totalAmount'] == null
            ? ''
            : '${existing!['totalAmount'] / 100}',
      ),
      qist = TextEditingController(
        text: existing?['installmentAmount'] == null
            ? ''
            : '${existing!['installmentAmount'] / 100}',
      );
  String frequency = existing?['frequency'] ?? 'Monthly',
      startDate = existing?['startDate'] ?? today();
  bool customDue = false;
  String salaryDay = today(), basis = staffBasis(existing);

  bool recordSalary = existing == null && module == 'salary', saving = false;
  String? error;
  final route = MaterialPageRoute<void>(
    builder: (_) => StatefulBuilder(
      builder: (ctx, set) => Scaffold(
        appBar: AppBar(
          title: Text(a.tr(existing != null ? 'Edit profile' : 'Add profile')),
        ),
        body: SafeArea(
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(18, 12, 18, 28),
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(18),
                        gradient: const LinearGradient(colors: [navy, blue]),
                      ),
                      child: Row(
                        children: [
                          CircleAvatar(
                            backgroundColor: Colors.white24,
                            foregroundColor: Colors.white,
                            radius: 25,
                            child: Icon(
                              icons[module] ?? Icons.person_add_alt_1_outlined,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  a.ur ? 'شیر فارمیسی' : 'Sher Pharmacy',
                                  style: const TextStyle(
                                    color: Colors.white70,
                                    fontSize: 13,
                                  ),
                                ),
                                Text(
                                  a.tr(
                                    profileCategories[module] ?? 'Add profile',
                                  ),
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 21,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 22),
                    if (existing == null) ...[
                      DropdownButtonFormField<String>(
                        key: ValueKey('profile-category-$module'),
                        initialValue: module.isEmpty ? null : module,
                        isExpanded: true,
                        decoration: InputDecoration(
                          labelText: a.tr('Profile type'),
                        ),
                        items: [
                          for (final cat in profileCategories.entries.where(
                            (e) => a.canPost(e.key),
                          ))
                            DropdownMenuItem(
                              value: cat.key,
                              child: Row(
                                children: [
                                  Icon(
                                    icons[cat.key] ?? Icons.person_outline,
                                    size: 19,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(child: Text(a.tr(cat.value))),
                                ],
                              ),
                            ),
                        ],
                        onChanged: saving
                            ? null
                            : (v) => set(() {
                                module = v!;
                                recordSalary = module == 'salary';
                              }),
                      ),
                      const SizedBox(height: 16),
                    ],
                    TextField(
                      autocorrect: false,
                      enableSuggestions: false,
                      enableIMEPersonalizedLearning: false,
                      smartDashesType: SmartDashesType.disabled,
                      smartQuotesType: SmartQuotesType.disabled,
                      key: const Key('profile-name'),
                      controller: name,
                      decoration: InputDecoration(
                        prefixIcon: const Icon(Icons.person_outline),
                        labelText: a.tr('Name *'),
                        hintText: a.ur ? 'مثلاً علی خان' : 'Ali Khan',
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      autocorrect: false,
                      enableSuggestions: false,
                      enableIMEPersonalizedLearning: false,
                      smartDashesType: SmartDashesType.disabled,
                      smartQuotesType: SmartQuotesType.disabled,
                      controller: phone,
                      keyboardType: TextInputType.phone,
                      decoration: InputDecoration(
                        prefixIcon: const Icon(Icons.phone_outlined),
                        labelText: a.tr('Phone (optional)'),
                      ),
                    ),
                    if (module == 'committee') ...[
                      const SizedBox(height: 12),
                      TextField(
                        controller: total,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: InputDecoration(
                          labelText: a.tr('Total amount (Rs)'),
                        ),
                        autocorrect: false,
                        enableSuggestions: false,
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: qist,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: InputDecoration(
                          labelText: a.tr('Installment amount (Rs)'),
                        ),
                        autocorrect: false,
                        enableSuggestions: false,
                      ),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<String>(
                        isExpanded: true,
                        initialValue: frequency,
                        decoration: InputDecoration(
                          labelText: a.tr('Schedule'),
                        ),
                        items: [
                          for (final f in ['Daily', 'Weekly', 'Monthly'])
                            DropdownMenuItem(value: f, child: Text(a.tr(f))),
                        ],
                        onChanged: (v) => set(() => frequency = v!),
                      ),
                      TextButton.icon(
                        onPressed: () async {
                          final d = await showDatePicker(
                            context: ctx,
                            initialDate: DateTime.parse(startDate),
                            firstDate: DateTime(2000),
                            lastDate: DateTime(2100),
                          );
                          if (d != null) {
                            set(
                              () => startDate = d.toIso8601String().substring(
                                0,
                                10,
                              ),
                            );
                          }
                        },
                        icon: const Icon(Icons.calendar_month),
                        label: Text(
                          '${a.tr('Start')}  ${dateLabel(startDate)}',
                        ),
                      ),
                    ],
                    if (module == 'salary') ...[
                      const SizedBox(height: 12),
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: Text(
                          a.tr('Salary basis'),
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                      const SizedBox(height: 8),
                      SegmentedButton<String>(
                        key: const Key('salary-basis'),
                        showSelectedIcon: false,
                        segments: [
                          for (final value in salaryBases)
                            ButtonSegment(
                              value: value,
                              label: Text(a.tr(value)),
                            ),
                        ],
                        selected: {basis},
                        onSelectionChanged: saving
                            ? null
                            : (values) => set(() {
                                basis = values.single;
                                customDue = false;
                                due.text = salary.text;
                                error = null;
                              }),
                      ),
                      const SizedBox(height: 14),
                      TextField(
                        autocorrect: false,
                        enableSuggestions: false,
                        enableIMEPersonalizedLearning: false,
                        smartDashesType: SmartDashesType.disabled,
                        smartQuotesType: SmartQuotesType.disabled,
                        key: const Key('profile-salary'),
                        controller: salary,
                        onChanged: (v) {
                          if (!customDue) due.text = v;
                        },
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: InputDecoration(
                          prefixIcon: const Icon(Icons.payments_outlined),
                          labelText: a.tr('$basis salary (Rs)'),
                        ),
                      ),
                      if (existing != null)
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const LocalizedText(
                            'Record salary for this period',
                          ),
                          value: recordSalary,
                          onChanged: saving
                              ? null
                              : (v) => set(() => recordSalary = v),
                        ),
                      if (recordSalary && existing != null)
                        TextField(
                          autocorrect: false,
                          enableSuggestions: false,
                          enableIMEPersonalizedLearning: false,
                          smartDashesType: SmartDashesType.disabled,
                          smartQuotesType: SmartQuotesType.disabled,
                          controller: due,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          onChanged: (_) => customDue = true,
                          decoration: InputDecoration(
                            labelText: a.tr('Salary due (Rs)'),
                          ),
                        ),
                      if (recordSalary)
                        TextButton.icon(
                          icon: const Icon(Icons.calendar_month),
                          label: Text(salaryPeriodLabel(a, basis, salaryDay)),
                          onPressed: () async {
                            final d = await showDatePicker(
                              context: ctx,
                              initialDate: DateTime.parse(salaryDay),
                              firstDate: DateTime(2000),
                              lastDate: DateTime.parse(today()),
                            );
                            if (d != null) {
                              set(
                                () => salaryDay = d.toIso8601String().substring(
                                  0,
                                  10,
                                ),
                              );
                            }
                          },
                        ),
                    ],
                    const SizedBox(height: 12),
                    TextField(
                      autocorrect: false,
                      enableSuggestions: false,
                      enableIMEPersonalizedLearning: false,
                      smartDashesType: SmartDashesType.disabled,
                      smartQuotesType: SmartQuotesType.disabled,
                      controller: notes,
                      maxLines: 2,
                      decoration: InputDecoration(
                        prefixIcon: const Icon(Icons.notes),
                        labelText: a.tr('Notes (optional)'),
                      ),
                    ),
                    if (error != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: Text(
                          error!,
                          style: const TextStyle(color: Colors.red),
                        ),
                      ),
                    const SizedBox(height: 20),
                    FilledButton(
                      onPressed: saving
                          ? null
                          : () async {
                              if (module.isEmpty) {
                                set(() => error = 'Select profile type');
                                return;
                              }
                              if (name.text.trim().isEmpty) {
                                set(() => error = 'Enter a name');
                                return;
                              }
                              int? amount;
                              try {
                                if (module == 'committee' &&
                                    (paisa(total.text) <= 0 ||
                                        paisa(qist.text) <= 0 ||
                                        paisa(qist.text) > paisa(total.text))) {
                                  throw StateError(
                                    'Enter a valid total and installment amount',
                                  );
                                }
                                if (module == 'salary') {
                                  if (paisa(salary.text) <= 0)
                                    throw StateError('Enter a positive salary');
                                  amount = recordSalary ? paisa(due.text) : 0;
                                  if (recordSalary && amount <= 0) {
                                    throw StateError('Enter a positive salary');
                                  }
                                }
                              } catch (e) {
                                set(
                                  () => error = e.toString().replaceFirst(
                                    'Bad state: ',
                                    '',
                                  ),
                                );
                                return;
                              }
                              set(() => saving = true);
                              final profile = <String, dynamic>{
                                ...existing ?? {},
                                'id': id,
                                'module': module,
                                if (module == 'committee') ...{
                                  'totalAmount': paisa(total.text),
                                  'installmentAmount': paisa(qist.text),
                                  'frequency': frequency,
                                  'startDate': startDate,
                                },
                                'active': true,
                                'deleted': false,
                                'name': name.text.trim(),
                                'phone': phone.text.trim(),
                                'notes': notes.text.trim(),
                                if (module == 'salary') 'rate': salary.text,
                                if (module == 'salary') 'basis': basis,
                                if (module == 'salary')
                                  'rateHistory': [
                                    ...existing?['rateHistory'] ?? [],
                                    if (existing?['rate'] != salary.text ||
                                        staffBasis(existing) != basis)
                                      {
                                        'rate': salary.text,
                                        'basis': basis,
                                        'effectiveDate': today(),
                                      },
                                  ],
                              };
                              try {
                                if (module == 'salary') {
                                  await a.saveStaffProfile(
                                    profile,
                                    salaryPeriod: recordSalary
                                        ? salaryPeriodFor(basis, salaryDay)
                                        : null,
                                    salaryDate: salaryDay,
                                    salaryAmount: amount,
                                  );
                                } else {
                                  await a.saveProfile(profile);
                                }
                                if (ctx.mounted) Navigator.pop(ctx);
                              } catch (e) {
                                if (ctx.mounted) {
                                  set(() {
                                    saving = false;
                                    error = e.toString().replaceFirst(
                                      'Bad state: ',
                                      '',
                                    );
                                  });
                                }
                              }
                            },
                      child: Text(
                        saving ? a.tr('Saving...') : a.tr('Save profile'),
                      ),
                    ),
                    TextButton(
                      onPressed: saving ? null : () => Navigator.pop(ctx),
                      child: const LocalizedText('Cancel'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await Navigator.of(c).push(route);
  await route.completed;
  for (final controller in [name, phone, notes, salary, due, total, qist]) {
    controller.dispose();
  }
}
