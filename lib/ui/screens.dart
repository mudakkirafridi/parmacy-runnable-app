import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:uuid/uuid.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import '../core/ledger.dart';
import '../core/bilingual.dart';
import 'localized_text.dart';
import '../core/committee.dart';
import 'app_back_scope.dart';
import 'credential_editing.dart';
import 'native_credentials.dart';
import '../core/ownership.dart';
import '../features/security/app_lock.dart';
import '../data/app_store.dart';
import '../features/reports/export.dart';

part '../features/registers/simple_forms.dart';
part '../features/profiles/profiles_screen.dart';
part '../features/home/simple_home.dart';
part '../features/reports/simple_reports.dart';
part '../features/orders/orders_screen.dart';
part '../features/profiles/staff_form.dart';
part '../features/entries/notebook_entry.dart';
part '../features/entries/funds.dart';
part '../features/committee/committee_screen.dart';

const expenseCategories = [
  'Expense',
  'Rent',
  'Dinner',
  'Lunch',
  'Tea',
  'Other',
  'Electricity',
  'Gas',
  'Water',
  'Internet / phone',
  'Transport',
  'Repairs',
  'Cleaning',
  'Stationery',
  'Miscellaneous',
];

const navy = Color(0xff071943),
    blue = Color(0xff284a84),
    green = Color(0xff00b78b),
    orange = Color(0xffff741b),
    pale = Color(0xffedf3ff);
const modules = {
  'committee': 'Installment',
  'orders': 'Orders',
  'suppliers': 'Companies',
  'profiles': 'Profiles',
  'salary': 'Salary',
  'loans': 'Loans',
  'zakat': 'Zakat',
  'sales': 'Daily sales',
  'expenses': 'Expenses',
  'cashbook': 'Cashbook',
  'owner': 'Owner',
};
const icons = {
  'committee': Icons.event_repeat,
  'orders': Icons.shopping_bag_outlined,
  'suppliers': Icons.local_shipping_rounded,
  'profiles': Icons.groups_rounded,
  'people': Icons.person_outline,
  'zakat_companies': Icons.business,
  'salary': Icons.badge_rounded,
  'rent': Icons.storefront_rounded,
  'loans': Icons.handshake_rounded,
  'zakat': Icons.volunteer_activism_rounded,
  'sales': Icons.point_of_sale_rounded,
  'expenses': Icons.description_outlined,
  'cashbook': Icons.account_balance_wallet_rounded,
  'owner': Icons.person_rounded,
};
String dateLabel(String date) =>
    DateFormat('dd MMM yyyy').format(DateTime.parse(date));
void toast(BuildContext c, String s) =>
    ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(s)));
Future<void> perform(BuildContext c, Future<void> Function() action) async {
  try {
    await action();
    if (c.mounted) {
      toast(
        c,
        ProviderScope.containerOf(c).read(appProvider).tr('Saved successfully'),
      );
    }
  } catch (e) {
    if (c.mounted) toast(c, e.toString().replaceFirst('Bad state: ', ''));
  }
}

Widget big(String s, {double size = 28, Color? color}) => LocalizedText(
  s,
  style: TextStyle(
    fontSize: size,
    fontWeight: FontWeight.w800,
    color: color,
    letterSpacing: -.7,
  ),
);
Widget pair(String label, String value, {Color? color, bool bold = false}) =>
    Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(
            child: LocalizedText(
              label,
              style: TextStyle(
                fontSize: 15,
                fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Flexible(
            flex: 2,
            child: Text(
              value,
              textDirection: TextDirection.ltr,
              textAlign: TextAlign.end,
              softWrap: true,
              style: TextStyle(
                fontSize: bold ? 21 : 17,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );

class Tile extends StatelessWidget {
  final Widget child;
  final Color? color;
  final EdgeInsets padding;
  final VoidCallback? onTap;
  const Tile({
    super.key,
    required this.child,
    this.color,
    this.padding = const EdgeInsets.all(17),
    this.onTap,
  });
  @override
  Widget build(BuildContext c) => Container(
    decoration: BoxDecoration(
      color: color ?? Theme.of(c).colorScheme.surface,
      borderRadius: BorderRadius.circular(12),
      border: color == null
          ? Border.all(color: Theme.of(c).dividerColor.withValues(alpha: .18))
          : null,
    ),
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(padding: padding, child: child),
    ),
  );
}

Widget pharmacyLogo(double size) => ClipRRect(
  borderRadius: BorderRadius.circular(size * .22),
  child: Container(
    width: size,
    height: size,
    padding: EdgeInsets.all(size * .08),
    color: Colors.white,
    child: Image.asset('assets/sher.png', fit: BoxFit.contain),
  ),
);

class Frame extends ConsumerWidget {
  final String title;
  final Widget body;
  final double maxWidth;
  final int? tab;
  final String? tabDate;
  final Widget? bottom;
  final VoidCallback? onBack;
  final List<Widget> actions;
  const Frame({
    super.key,
    required this.title,
    required this.body,
    this.maxWidth = 480,
    this.tab,
    this.tabDate,
    this.bottom,
    this.onBack,
    this.actions = const [],
  });
  @override
  Widget build(BuildContext c, WidgetRef ref) {
    final a = ref.watch(appProvider);
    final headingStyle =
        (Theme.of(c).appBarTheme.titleTextStyle ?? const TextStyle()).copyWith(
          fontSize: 24,
          fontFamilyFallback: const ['NotoUrdu', 'NotoArabic', 'Inter'],
        );
    final available = max(
      90.0,
      min(maxWidth, MediaQuery.sizeOf(c).width) -
          (tab == null ? 56 : 0) -
          actions.length * 48 -
          90 -
          32,
    );
    final heading = TextPainter(
      text: TextSpan(text: a.tr(title), style: headingStyle),
      textDirection: Directionality.of(c),
      textScaler: MediaQuery.textScalerOf(c),
    )..layout(maxWidth: available);
    final headingHeight = max(58.0, heading.height + 20);
    final navigation = GoRouter.maybeOf(c);
    return AppBackScope(
      goHome:
          onBack ??
          (navigation == null
              ? null
              : navigation.canPop()
              ? () => navigation.pop()
              : navigation.routerDelegate.currentConfiguration.uri.path == '/'
              ? null
              : () => navigation.go('/')),
      child: ColoredBox(
        color: a.dark ? const Color(0xff091020) : const Color(0xffeef2f8),
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: maxWidth),
            child: Scaffold(
              appBar: title.isEmpty
                  ? null
                  : AppBar(
                      automaticallyImplyLeading: false,
                      leading: tab == null
                          ? IconButton(
                              onPressed:
                                  onBack ??
                                  () => c.canPop() ? c.pop() : c.go('/'),
                              icon: const Icon(Icons.arrow_back),
                            )
                          : null,
                      toolbarHeight: headingHeight,
                      title: Text(
                        a.tr(title),
                        style: headingStyle,
                        softWrap: true,
                        overflow: TextOverflow.visible,
                      ),
                      actions: [
                        ...actions,
                        SizedBox(
                          width: 90,
                          child: TextButton(
                            onPressed: a.toggleLanguage,
                            child: Text(
                              a.ur ? 'English' : 'اردو',
                              style: const TextStyle(fontSize: 12),
                            ),
                          ),
                        ),
                      ],
                    ),
              body: Column(
                children: [
                  if (a.live && a.pendingCount > 0 && a.uploadIssues.isEmpty)
                    Material(
                      color: a.dark
                          ? const Color(0xff19243b)
                          : const Color(0xffedf3ff),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.cloud_upload_outlined, size: 18),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                a.ur
                                    ? 'فون پر محفوظ · اپ لوڈ باقی ${a.pendingCount}'
                                    : 'Saved locally · ${a.pendingCount} pending upload',
                                style: const TextStyle(fontSize: 13),
                              ),
                            ),
                            IconButton(
                              tooltip: a.tr('Retry'),
                              onPressed: a.syncUploads,
                              visualDensity: VisualDensity.compact,
                              icon: const Icon(Icons.sync, size: 18),
                            ),
                          ],
                        ),
                      ),
                    ),
                  if (a.live && (a.cached || a.error != null))
                    MaterialBanner(
                      content: Text(
                        [
                          if (a.cached) a.tr('Read cached data'),
                          if (a.error != null) a.error!,
                        ].join('\n'),
                      ),
                      actions: [
                        if (a.uploadIssues.isNotEmpty)
                          TextButton(
                            onPressed: () => uploadIssuesDialog(c, a),
                            child: const LocalizedText('Review'),
                          ),
                        TextButton(
                          onPressed: a.syncing
                              ? null
                              : () async {
                                  await a.retryUploads();
                                  await a.refresh();
                                },
                          child: Text(a.tr('Retry')),
                        ),
                      ],
                    ),
                  if (a.busy || a.syncing)
                    const LinearProgressIndicator(minHeight: 2),
                  Expanded(
                    child: title.isEmpty
                        ? SafeArea(bottom: false, child: body)
                        : body,
                  ),
                ],
              ),
              bottomNavigationBar:
                  bottom ??
                  (tab != null
                      ? BottomNavigationBar(
                          currentIndex: tab!,
                          type: BottomNavigationBarType.fixed,
                          selectedItemColor: blue,
                          unselectedItemColor: const Color(0xff60718f),
                          selectedFontSize: 11,
                          unselectedFontSize: 11,
                          onTap: (i) {
                            if (i == tab) return;
                            if (i == 4) {
                              c.push('/more');
                              return;
                            }
                            final dest = tabDate == null
                                ? '/'
                                : '/day/$tabDate';
                            if (i == 0) {
                              c.go(dest);
                              return;
                            }
                            final path = '$dest?section=$i';
                            if (tab == 0) {
                              c.push(path);
                            } else {
                              c.pushReplacement(path);
                            }
                          },
                          items: [
                            for (final pair in [
                              (Icons.home_rounded, 'Home'),
                              (Icons.receipt_long_outlined, 'Expenses'),
                              (Icons.handshake_outlined, 'Loans'),
                              (Icons.groups_outlined, 'Staff'),
                              (Icons.more_horiz, 'More'),
                            ])
                              BottomNavigationBarItem(
                                icon: Icon(pair.$1, size: 27),
                                label: a.tr(pair.$2),
                              ),
                          ],
                        )
                      : null),
            ),
          ),
        ),
      ),
    );
  }
}

class RegisterScreen extends ConsumerStatefulWidget {
  final String module;
  const RegisterScreen({super.key, required this.module});
  @override
  ConsumerState<RegisterScreen> createState() => _RegisterState();
}

class _RegisterState extends ConsumerState<RegisterScreen> {
  String query = '', party = '';
  @override
  Widget build(BuildContext c) {
    final a = ref.watch(appProvider), module = widget.module;
    if (module == 'orders') return const OrdersScreen();
    if (module == 'committee') return const CommitteeScreen();
    if (module == 'profiles' || module == 'customers') {
      return const ProfilesScreen();
    }
    if (module == 'zakat_companies')
      return const ReportsScreen(initialModule: 'zakat');
    final people = module == 'zakat'
        ? <Json>[]
        : a
              .people(module)
              .where(
                (p) => '${p['name']} ${p['phone']} ${p['notes']}'
                    .toLowerCase()
                    .contains(query.toLowerCase()),
              )
              .toList();
    final all =
        a.entries
            .where(
              (e) =>
                  a.entryVisible(e) &&
                  (e['module'] == module ||
                      (module == 'cashbook' &&
                          (e['effects'] as Json).keys.any(
                            (k) => k.startsWith('money:'),
                          ))) &&
                  (party.isEmpty || party == e['party']) &&
                  '${a.name(e['party'])} ${e['reference']} ${e['notes']}'
                      .toLowerCase()
                      .contains(query.toLowerCase()),
            )
            .toList()
          ..sort(
            (x, y) => '${y['date']} ${y['createdAt'] ?? ''} ${y['id']}'
                .compareTo('${x['date']} ${x['createdAt'] ?? ''} ${x['id']}'),
          );
    final prefix = {
      'suppliers': 'supplier:',
      'customers': 'customer:',
      'salary': 'salary:',
      'rent': 'expense:rent',
      'loans': 'loanAsset:',
      'zakat': 'zakat',
      'zakat_companies': 'zakat:company',
      'cashbook': 'money:',
      'expenses': 'expense:',
      'owner': 'capital',
      'sales': 'sales',
    }[module]!;
    final entryChoices = a.ledger.types.entries
        .where(
          (e) =>
              e.value['module'] == module &&
              e.value['retired'] != true &&
              e.value['menuHidden'] != true &&
              (e.value['owner'] != true || a.owner),
        )
        .toList();
    final entryLabel = entryChoices.length == 1
        ? a.typeLabel(entryChoices.single.key)
        : a.tr('Add entry');
    final sign = ['suppliers', 'salary', 'sales', 'owner'].contains(module)
        ? -1
        : 1;
    return Frame(
      onBack: party.isEmpty ? null : () => setState(() => party = ''),
      title: modules[module] ?? module,
      bottom: a.canPost(module) && entryChoices.isNotEmpty
          ? SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: FilledButton.icon(
                  key: const Key('register-add-entry'),
                  onPressed: () => chooseType(c, a, module, party: party),
                  icon: const Icon(Icons.add),
                  label: Text(entryLabel),
                ),
              ),
            )
          : null,
      body: ListView(
        padding: const EdgeInsets.all(17),
        children: [
          TextField(
            autocorrect: false,
            enableSuggestions: false,
            enableIMEPersonalizedLearning: false,
            smartDashesType: SmartDashesType.disabled,
            smartQuotesType: SmartQuotesType.disabled,
            onChanged: (s) => setState(() => query = s),
            decoration: InputDecoration(
              hintText: a.tr('Search name or reference'),
              prefixIcon: const Icon(Icons.search),
              fillColor: a.dark ? null : pale,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide.none,
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          const SizedBox(height: 13),
          Tile(
            color: a.dark ? null : pale,
            child: Row(
              children: [
                Icon(icons[module], color: blue, size: 39),
                const SizedBox(width: 27),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        a.tr(
                          module == 'suppliers'
                              ? 'Total payable'
                              : module == 'sales'
                              ? 'Net daily sale'
                              : module == 'rent'
                              ? 'Rent paid'
                              : module == 'salary'
                              ? 'Remaining salary'
                              : 'Balance',
                        ),
                      ),
                      big(
                        money(
                          module == 'salary'
                              ? people.fold<int>(
                                  0,
                                  (sum, p) => sum + a.salaryDue(p['id']),
                                )
                              : (module == 'sales'
                                        ? a.netSalesTotal
                                        : module == 'loans'
                                        ? loanTotal(a.state['balances'])
                                        : a.total(prefix)) *
                                    (module == 'sales' ? 1 : sign),
                        ),
                        size: 33,
                        color: const Color(0xff124ac4),
                      ),
                      if (module == 'salary')
                        Text(
                          'Advance: ${money(people.fold<int>(0, (sum, p) => sum + a.salaryCredit(p['id'])))}',
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          if (module == 'zakat')
            Tile(
              child: Column(
                children: [
                  pair(
                    a.tr('Annual zakat target'),
                    money(a.settings['zakatTarget'] ?? 0),
                  ),
                  pair(
                    a.tr('Remaining target'),
                    money(
                      max(
                        0,
                        (a.settings['zakatTarget'] as int? ?? 0) -
                            a.entries
                                .where(
                                  (e) => e['date'].toString().startsWith(
                                    today().substring(0, 4),
                                  ),
                                )
                                .fold<int>(
                                  0,
                                  (s, e) =>
                                      s +
                                      ((e['effects'] as Json)['zakat']
                                              as int? ??
                                          0),
                                ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          for (final p in people)
            Padding(
              padding: const EdgeInsets.only(bottom: 13),
              child: module == 'suppliers'
                  ? supplierCard(c, a, p)
                  : Tile(
                      onTap: () => setState(
                        () => party = party == p['id'] ? '' : p['id'],
                      ),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  p['name'],
                                  style: const TextStyle(
                                    fontSize: 20,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              IconButton(
                                onPressed: () =>
                                    profileDialog(c, a, module, existing: p),
                                icon: const Icon(Icons.edit_outlined, size: 20),
                              ),
                            ],
                          ),
                          pair(
                            a.tr(
                              module == 'loans'
                                  ? ((a.balance('loanAsset:${p['id']}') +
                                                a.balance(
                                                  'loanDebt:${p['id']}',
                                                )) <
                                            0
                                        ? 'Jama'
                                        : 'Baqaya')
                                  : module == 'rent'
                                  ? 'Rent paid'
                                  : [
                                      'zakat',
                                      'zakat_companies',
                                    ].contains(module)
                                  ? 'Amount paid'
                                  : 'Outstanding',
                            ),
                            money(
                              [
                                    'rent',
                                    'zakat',
                                    'zakat_companies',
                                  ].contains(module)
                                  ? a.amountForPerson(module, p['id'])
                                  : module == 'loans'
                                  ? (a.balance('loanAsset:${p['id']}') +
                                            a.balance('loanDebt:${p['id']}'))
                                        .abs()
                                  : module == 'salary'
                                  ? a.salaryDue(p['id'])
                                  : a.balance('$prefix${p['id']}') * sign,
                            ),
                          ),
                          if (module == 'salary')
                            pair(
                              a.tr('Advance / credit'),
                              money(a.salaryCredit(p['id'])),
                            ),
                        ],
                      ),
                    ),
            ),
          if ([
            'suppliers',
            'customers',
            'salary',
            'rent',
            'loans',
          ].contains(module))
            TextButton.icon(
              onPressed: () => profileDialog(c, a, module),
              icon: const Icon(Icons.person_add_alt_1),
              label: Text(a.tr('Add person')),
            ),
          if (party.isNotEmpty)
            OutlinedButton.icon(
              onPressed: () => c.push('/reports?module=$module&party=$party'),
              icon: const Icon(Icons.picture_as_pdf_outlined),
              label: const LocalizedText('Person / company report'),
            ),
          const SizedBox(height: 5),
          Row(
            children: [
              Expanded(
                child: Text(
                  a.tr(
                    module == 'suppliers'
                        ? 'Payment history'
                        : 'Account statement',
                  ),
                  style: const TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              if (party.isNotEmpty)
                TextButton(
                  onPressed: () => setState(() => party = ''),
                  child: Text(a.tr('All')),
                ),
            ],
          ),
          const SizedBox(height: 10),
          if (all.isEmpty)
            Padding(
              padding: const EdgeInsets.all(25),
              child: Text(a.tr('No matching records')),
            ),
          for (final e in all) entryTile(c, a, e),
          const SizedBox(height: 16),
        ],
      ),
    );
  }

  Widget supplierCard(BuildContext c, AppStore a, Json p) {
    final bills = a.bills('suppliers', p['id']);
    final amount = bills.fold<int>(0, (s, b) => s + (b['original'] as int));
    final related = a.entries.where(
      (e) => e['party'] == p['id'] && e['reversedBy'] == null,
    );
    final paid = related
        .where((e) => e['type'] == 'supplier_payment')
        .fold<int>(0, (s, e) => s + (e['amount'] as int));
    final returned = related
        .where((e) => e['type'] == 'supplier_return')
        .fold<int>(0, (s, e) => s + (e['amount'] as int));
    return Tile(
      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
      onTap: () => setState(() => party = party == p['id'] ? '' : p['id']),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  p['name'],
                  style: const TextStyle(
                    fontSize: 23,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -.5,
                  ),
                ),
              ),
              IconButton(
                onPressed: () => profileDialog(c, a, 'suppliers', existing: p),
                icon: const Icon(Icons.chevron_right),
              ),
            ],
          ),
          const SizedBox(height: 8),
          pair(
            '${a.tr('Bill')} ${bills.map((b) => b['reference']).join(', ')}',
            money(amount),
          ),
          pair(a.tr('Paid'), money(paid)),
          pair(a.tr('Confirmed return credit'), money(returned)),
          const Divider(height: 16),
          pair(
            a.tr('Outstanding'),
            money(-a.balance('supplier:${p['id']}')),
            color: Colors.deepOrange,
            bold: true,
          ),
        ],
      ),
    );
  }
}

Widget entryTile(BuildContext c, AppStore a, Json e) {
  final reversed = e['reversedBy'] != null || e['type'] == 'reversal';
  final returned = e['type'].toString().contains('return');
  final out =
      (Json.from(e['effects'] ?? {}).entries
          .where((x) => x.key.startsWith('money:'))
          .fold<int>(0, (sum, x) => sum + (x.value as int))) <
      0;
  return Tile(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
    onTap: () => entryDetails(c, a, e),
    child: Row(
      children: [
        CircleAvatar(
          radius: 17,
          backgroundColor: reversed
              ? Colors.red
              : returned || out
              ? orange
              : green,
          child: Icon(
            returned
                ? Icons.undo
                : out
                ? Icons.arrow_downward
                : Icons.arrow_upward,
            color: Colors.white,
            size: 22,
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                (a.entryName(e)).toString().isNotEmpty
                    ? (a.entryName(e))
                    : a.typeLabel(e['type']),
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                '${a.typeLabel(e['type'])} | ${dateLabel(e['date'])}',
                style: const TextStyle(fontSize: 12, color: Color(0xff52698c)),
              ),
            ],
          ),
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(
              money(e['amount']),
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: reversed ? Colors.red : null,
              ),
            ),
            if (e['syncStatus'] == 'Pending upload')
              const Icon(
                Icons.cloud_upload_outlined,
                size: 14,
                color: Color(0xff60718f),
              ),
            if (returned)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: const Color(0xffc4fae0),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  a.tr('Confirmed'),
                  style: const TextStyle(
                    color: Color(0xff005629),
                    fontSize: 11,
                  ),
                ),
              ),
            if (e['reversedBy'] != null)
              Text(
                a.tr('Reversed'),
                style: const TextStyle(color: Colors.red, fontSize: 11),
              ),
          ],
        ),
        const SizedBox(width: 8),
        const Icon(Icons.chevron_right, size: 21, color: Color(0xff60718f)),
      ],
    ),
  );
}

Future<void> chooseType(
  BuildContext c,
  AppStore a,
  String module, {
  String party = '',
}) async {
  final type = switch (module) {
    'sales' => 'daily_sale_cash',
    'expenses' => 'expense',
    'suppliers' => 'supplier_bill',
    'salary' => 'salary_payment',
    'loans' => 'loan_lend',
    'committee' => 'committee_pay',
    'zakat' => 'zakat',
    'owner' => 'capital',
    'cashbook' => 'opening_cash',
    _ => '',
  };
  c.push(
    '/entry?type=$type${party.isEmpty ? '' : '&party=${Uri.encodeComponent(party)}'}',
  );
}

Future<void> uploadIssuesDialog(BuildContext c, AppStore a) async {
  await showSafeDialog(
    context: c,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => AlertDialog(
        title: const LocalizedText('Entries to review'),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final issue in a.uploadIssues)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      '${issue['operation'] == 'correctExpense'
                          ? issue['value']['entry']['amount'] == null
                                ? ''
                                : money(issue['value']['entry']['amount'])
                          : issue['key'] == 'entry'
                          ? money(issue['value']['amount'])
                          : issue['value']['name'] ?? 'Entry'}',
                    ),
                    subtitle: Text(issue['failure'] ?? 'Change rejected'),
                    trailing: IconButton(
                      tooltip: 'Discard rejected change',
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () async {
                        final ok = await showDialog<bool>(
                          context: ctx,
                          builder: (d) => AlertDialog(
                            title: const LocalizedText(
                              'Discard rejected change?',
                            ),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(d, false),
                                child: const LocalizedText('Cancel'),
                              ),
                              FilledButton(
                                onPressed: () => Navigator.pop(d, true),
                                child: const LocalizedText('Discard'),
                              ),
                            ],
                          ),
                        );
                        if (ok == true && ctx.mounted) {
                          try {
                            await a.discardFailedUpload(issue['id']);
                            if (ctx.mounted) set(() {});
                          } catch (e) {
                            if (ctx.mounted) toast(ctx, e.toString());
                          }
                        }
                      },
                    ),
                  ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const LocalizedText('Close'),
          ),
          FilledButton(
            onPressed: () async {
              await a.retryUploads();
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const LocalizedText('Retry'),
          ),
        ],
      ),
    ),
  );
}

Future<void> entryDetails(BuildContext c, AppStore a, Json e) async {
  final reversed = e['reversedBy'] != null, reversal = e['type'] == 'reversal';
  final original = reversal
      ? a.entries.where((x) => x['id'] == e['reference']).firstOrNull
      : null;
  final source = original ?? e;
  await showModalBottomSheet(
    context: c,
    isScrollControlled: true,
    builder: (ctx) => SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(ctx).height * .86,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              big(
                reversal
                    ? 'Reversal · ${a.typeLabel(source['type'])}'
                    : a.typeLabel(e['type']),
                size: 24,
              ),
              if (reversed || reversal)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Text(
                    reversal ? 'Reversal' : 'Reversed',
                    style: const TextStyle(
                      color: Colors.red,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              const SizedBox(height: 12),
              big(
                money(e['amount']),
                color: reversed || reversal ? Colors.red : blue,
              ),
              if (a.entryName(source).isNotEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: big(a.entryName(source), size: 20),
                ),
              pair(a.tr('Date'), dateLabel(e['date'])),
              if (source['channel'] != null)
                pair(a.tr('Bank & wallet'), source['channel']),
              if ((source['reference'] ?? '').toString().isNotEmpty &&
                  source['type'] != 'reversal')
                pair(
                  source['type'] == 'supplier_bill'
                      ? 'Bill no.'
                      : a.tr('Reference'),
                  billLabel(source),
                ),
              if ((e['notes'] ?? '').toString().isNotEmpty)
                Text('${e['notes']}'),
              const Divider(),
              OutlinedButton.icon(
                onPressed: () => exportReport(
                  a,
                  [e],
                  e['date'],
                  e['date'],
                  'Receipt',
                  pdf: true,
                ),
                icon: const Icon(Icons.ios_share),
                label: Text(a.tr('Receipt')),
              ),
              if (a.owner && !reversed && !reversal) ...[
                TextButton.icon(
                  onPressed: () {
                    Navigator.pop(ctx);
                    editEntryDialog(c, a, e);
                  },
                  icon: const Icon(Icons.edit_outlined),
                  label: const LocalizedText('Edit'),
                ),
                TextButton.icon(
                  onPressed: () async {
                    Navigator.pop(ctx);
                    await reverseDialog(c, a, e);
                  },
                  icon: const Icon(Icons.undo, color: Colors.red),
                  label: const LocalizedText(
                    'Remove / reverse entry',
                    style: TextStyle(color: Colors.red),
                  ),
                ),
              ],
              if ((e['replaces'] ?? e['editedFrom']) != null)
                TextButton(
                  onPressed: () {
                    final previous = a.entries
                        .where(
                          (x) => x['id'] == (e['replaces'] ?? e['editedFrom']),
                        )
                        .firstOrNull;
                    if (previous != null) {
                      Navigator.pop(ctx);
                      entryDetails(c, a, previous);
                    }
                  },
                  child: const LocalizedText('Previous version'),
                ),
              if (reversal && original != null)
                TextButton(
                  onPressed: () {
                    Navigator.pop(ctx);
                    entryDetails(c, a, original);
                  },
                  child: const LocalizedText('Original entry'),
                ),
              if (reversed)
                TextButton(
                  onPressed: () {
                    final rev = a.entries
                        .where((x) => x['id'] == e['reversedBy'])
                        .firstOrNull;
                    if (rev != null) {
                      Navigator.pop(ctx);
                      entryDetails(c, a, rev);
                    }
                  },
                  child: const LocalizedText('View reversal'),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}

Future<void> editEntryDialog(BuildContext c, AppStore a, Json original) async {
  final amount = TextEditingController(text: amountText(original['amount']));
  final reference = TextEditingController(
    text: '${original['reference'] ?? ''}',
  );
  final notes = TextEditingController(text: '${original['notes'] ?? ''}');
  var date = original['date'] as String,
      account = original['account'] as String? ?? 'cash';
  var party = original['party'] as String? ?? '',
      category = original['category'] as String? ?? 'Expense';
  String? error;
  bool saving = false;
  await showSafeDialog(
    context: c,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => AlertDialog(
        title: const LocalizedText('Edit entry'),
        content: SizedBox(
          width: 380,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  key: const Key('edit-entry-amount'),
                  controller: amount,
                  autocorrect: false,
                  enableSuggestions: false,
                  enableIMEPersonalizedLearning: false,
                  smartDashesType: SmartDashesType.disabled,
                  smartQuotesType: SmartQuotesType.disabled,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: InputDecoration(
                    labelText: a.tr('Amount'),
                    prefixText: 'Rs ',
                  ),
                ),
                const SizedBox(height: 14),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.calendar_month, color: blue),
                  title: Text(dateLabel(date)),
                  trailing: const Icon(Icons.expand_more),
                  onTap: () async {
                    final d = await showDatePicker(
                      context: ctx,
                      initialDate: DateTime.parse(date),
                      firstDate: DateTime(2000),
                      lastDate: DateTime.parse(today()),
                    );
                    if (d != null) {
                      set(() => date = d.toIso8601String().substring(0, 10));
                    }
                  },
                ),
                if (party.isNotEmpty &&
                    ![
                      'owner',
                      'zakat',
                      'zakat_companies',
                    ].contains(original['module']))
                  DropdownButtonFormField<String>(
                    initialValue: party,
                    isExpanded: true,
                    decoration: InputDecoration(labelText: a.tr('Name')),
                    items: [
                      for (final p in a.profiles.where(
                        (p) =>
                            p['module'] == original['module'] ||
                            p['id'] == party,
                      ))
                        DropdownMenuItem(
                          value: p['id'] as String,
                          child: Text(p['name']),
                        ),
                    ],
                    onChanged: (v) => party = v!,
                  ),
                const SizedBox(height: 14),
                if ((original['effects'] as Json).keys.any(
                  (k) => k.startsWith('money:'),
                ))
                  DropdownButtonFormField<String>(
                    isExpanded: true,
                    initialValue: account,
                    decoration: InputDecoration(
                      labelText: a.tr('Payment account'),
                    ),
                    items: [
                      for (final acc in a.state['accounts'])
                        DropdownMenuItem(
                          value: acc as String,
                          child: Text(acc),
                        ),
                    ],
                    onChanged: (v) => account = v!,
                  ),
                if (original['type'] == 'expense' &&
                    original['category'] != 'Outside medicine') ...[
                  const SizedBox(height: 14),
                  DropdownButtonFormField<String>(
                    isExpanded: true,
                    initialValue: category,
                    decoration: InputDecoration(labelText: a.tr('Category')),
                    items: [
                      for (final cat in {...expenseCategories, category})
                        DropdownMenuItem(value: cat, child: Text(cat)),
                    ],
                    onChanged: (v) => category = v!,
                  ),
                ],
                const SizedBox(height: 14),
                TextField(
                  controller: reference,
                  autocorrect: false,
                  enableSuggestions: false,
                  enableIMEPersonalizedLearning: false,
                  smartDashesType: SmartDashesType.disabled,
                  smartQuotesType: SmartQuotesType.disabled,
                  decoration: InputDecoration(
                    labelText: original['type'] == 'supplier_bill'
                        ? 'Bill no.'
                        : 'Reference',
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: notes,
                  autocorrect: false,
                  enableSuggestions: false,
                  enableIMEPersonalizedLearning: false,
                  smartDashesType: SmartDashesType.disabled,
                  smartQuotesType: SmartQuotesType.disabled,
                  decoration: InputDecoration(labelText: a.tr('Notes')),
                ),
                if (error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 14),
                    child: Text(
                      error!,
                      style: const TextStyle(color: Colors.red),
                    ),
                  ),
              ],
            ),
          ),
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
                    set(() {
                      saving = true;
                      error = null;
                    });
                    try {
                      final replacement = a.replacementInput(
                        original,
                        amount: paisa(amount.text),
                        date: date,
                        reference: reference.text.trim(),
                        notes: notes.text,
                        account: account,
                        party: party,
                        category: category,
                      );
                      await a.correctExpense(
                        original,
                        replacement,
                        'Entry edited',
                      );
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
            child: const LocalizedText('Save'),
          ),
        ],
      ),
    ),
  );
  amount.dispose();
  reference.dispose();
  notes.dispose();
}

Future<T?> showSafeDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
}) async {
  final navigator = Navigator.of(context, rootNavigator: true);
  final route = DialogRoute<T>(
    context: context,
    builder: builder,
    themes: InheritedTheme.capture(from: context, to: navigator.context),
  );
  final result = await navigator.push(route);
  // showDialog's result completes at pop, before its exit animation removes
  // TextFields. Keep their controllers alive until the overlay is gone.
  await route.completed;
  return result;
}

Future<String?> inputDialog(
  BuildContext c,
  String label, {
  String value = '',
}) async {
  final controller = TextEditingController(text: value);
  final result = await showDialog<String>(
    context: c,
    builder: (ctx) => AlertDialog(
      title: Text(label),
      content: TextField(
        autocorrect: false,
        enableSuggestions: false,
        enableIMEPersonalizedLearning: false,
        smartDashesType: SmartDashesType.disabled,
        smartQuotesType: SmartQuotesType.disabled,
        controller: controller,
        autofocus: true,
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const LocalizedText('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, controller.text),
          child: const LocalizedText('Save'),
        ),
      ],
    ),
  );
  return result;
}

Future<void> profileDialog(
  BuildContext c,
  AppStore a,
  String module, {
  Json? existing,
}) => simpleProfileDialog(c, a, module, existing: existing);

class EntryScreen extends ConsumerStatefulWidget {
  final String type;
  final String? party;
  final Json? draft;
  const EntryScreen({super.key, required this.type, this.party, this.draft});
  @override
  ConsumerState<EntryScreen> createState() => _EntryState();
}

class _EntryState extends ConsumerState<EntryScreen> {
  final form = GlobalKey<FormState>();
  final fields = <String, TextEditingController>{};
  late String id, date, party;
  String account = 'cash',
      target = 'bank',
      category = 'Expense',
      basis = 'Monthly',
      proration = 'Calendar days';
  bool advance = false;
  String returnStatus = 'Confirmed';
  final allocations = <String, TextEditingController>{};
  final List<Json> creditRows = [];
  @override
  void initState() {
    super.initState();
    final d = widget.draft;
    id = d?['id'] ?? const Uuid().v4();
    date = d?['date'] ?? today();
    party = d?['party'] ?? widget.party ?? '';
    account = d?['account'] ?? 'cash';
    target = d?['target'] ?? 'bank';
    category = d?['category'] ?? 'Expense';
    advance = d?['allowAdvance'] ?? false;
    for (final key in [
      'amount',
      'reference',
      'notes',
      'due',
      'cash',
      'bank',
      'credit',
      'returns',
      'refundCash',
      'refundBank',
      'reduction',
      'retained',
      'rate',
      'days',
      'allowance',
      'deduction',
      'deductionReason',
      'installment',
    ]) {
      final v = d?[key];
      fields[key] = TextEditingController(
        text: v == null
            ? ''
            : v is int
            ? (v / 100).toString()
            : v.toString(),
      );
    }
    if (widget.type == 'supplier_bill' &&
        fields['reference']!.text.trim().isEmpty) {
      final a = ref.read(appProvider);
      fields['reference']!.text = a.nextBillNumber(party);
    }
    if (d != null) {
      for (final row in (d['credits'] as List? ?? []).skip(1)) {
        creditRows.add({
          'party': row['party'],
          'text': (row['amount'] / 100).toString(),
        });
      }
      for (final al in d['allocations'] ?? []) {
        allocations[al['id']] = TextEditingController(
          text: (al['amount'] / 100).toString(),
        );
      }
      if ((d['credits'] as List? ?? []).isNotEmpty) {
        party = d['credits'][0]['party'];
        fields['credit']!.text = (d['credits'][0]['amount'] / 100).toString();
      }
      if ((d['reductions'] as List? ?? []).isNotEmpty) {
        party = d['reductions'][0]['party'];
        fields['reduction']!.text = (d['reductions'][0]['amount'] / 100)
            .toString();
      }
    }
  }

  @override
  void dispose() {
    for (final x in [...fields.values, ...allocations.values]) {
      x.dispose();
    }
    super.dispose();
  }

  int val(String k) =>
      fields[k]!.text.trim().isEmpty ? 0 : paisa(fields[k]!.text);
  Widget field(
    AppStore a,
    String key,
    String label, {
    bool amount = false,
    bool required = false,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 18),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(a.tr(label), style: const TextStyle(fontSize: 15)),
        const SizedBox(height: 7),
        TextFormField(
          autocorrect: false,
          enableSuggestions: false,
          enableIMEPersonalizedLearning: false,
          smartDashesType: SmartDashesType.disabled,
          smartQuotesType: SmartQuotesType.disabled,
          key: ValueKey('entry-$key'),
          controller: fields[key],
          keyboardType: amount
              ? const TextInputType.numberWithOptions(decimal: true)
              : TextInputType.text,
          style: TextStyle(
            fontSize: key == 'amount' ? 26 : 16,
            fontWeight: key == 'amount' ? FontWeight.w800 : FontWeight.w400,
          ),
          onChanged: (_) => setState(() {}),
          validator: (s) {
            if (required && (s ?? '').trim().isEmpty) return a.tr('Amount');
            if (amount && (s ?? '').isNotEmpty) {
              try {
                paisa(s!);
              } catch (e) {
                return e.toString();
              }
            }
            return null;
          },
          decoration: InputDecoration(
            prefixText: key == 'amount' ? 'Rs ' : null,
            hintText: key == 'notes'
                ? (a.ur
                      ? 'حوالہ یا کوئی نوٹ'
                      : 'e.g. Cheque no. 123, or any note...')
                : null,
          ),
        ),
      ],
    ),
  );
  Widget select(
    AppStore a,
    String label,
    String value,
    List<(String, String)> items,
    void Function(String) change, {
    IconData? icon,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 18),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(a.tr(label), style: const TextStyle(fontSize: 15)),
        const SizedBox(height: 7),
        DropdownButtonFormField<String>(
          initialValue: items.any((x) => x.$1 == value) ? value : null,
          isExpanded: true,
          hint: Text(a.tr(label)),
          validator: label.startsWith('Select ')
              ? (v) => (v == null || v.isEmpty) ? a.tr(label) : null
              : null,
          decoration: InputDecoration(
            prefixIcon: icon == null
                ? null
                : Icon(icon, color: const Color(0xff52698c)),
          ),
          items: [
            for (final item in items)
              DropdownMenuItem(
                value: item.$1,
                child: Text(a.tr(item.$2), overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged: (v) {
            if (v != null) setState(() => change(v));
          },
        ),
      ],
    ),
  );
  int previewAmount() {
    try {
      return val('amount');
    } catch (_) {
      return 0;
    }
  }

  Json buildEntry(AppStore a) {
    final type = a.ledger.types[widget.type] as Json;
    if (widget.type == 'supplier_payment' &&
        !advance &&
        val('amount') > max(0, -a.balance('supplier:$party'))) {
      throw StateError('Amount exceeds remaining balance');
    }
    if (type['allocate'] == true) {
      final rows = a.allocateOldest(
        type['module'],
        party,
        val('amount'),
        allowExcess:
            advance ||
            widget.type == 'salary_payment' ||
            type['creditReturn'] == true,
      );
      for (final c in allocations.values) {
        c.dispose();
      }
      allocations.clear();
      for (final row in rows) {
        allocations[row['id']] = TextEditingController(
          text: '${row['amount'] / 100}',
        );
      }
    }
    final x = <String, dynamic>{
      'id': id,
      if (widget.draft?['orderId'] != null) 'orderId': widget.draft!['orderId'],
      'type': widget.type,
      'date': date,
      'party': party,
      'account': account,
      'target': target,
      'category': category,
      'amount': val('amount'),
      'reference': fields['reference']!.text.trim(),
      'notes': fields['notes']!.text.trim(),
      'allowAdvance': advance || widget.type == 'salary_payment',
      'allocations': [
        for (final e
            in (widget.type == 'salary_payment' && advance
                    ? <String, TextEditingController>{}
                    : allocations)
                .entries)
          if (e.value.text.isNotEmpty && paisa(e.value.text) > 0)
            {'id': e.key, 'amount': paisa(e.value.text)},
      ],
    };
    if (widget.type != 'supplier_bill' && fields['due']!.text.isNotEmpty) {
      final d = DateTime.parse(fields['due']!.text);
      x['due'] = d.toIso8601String().substring(0, 10);
    }
    if (widget.type == 'supplier_bill') {
      x['scheduleAmount'] = val('installment');
      x['frequency'] = basis;
    }
    if (widget.type == 'salary_accrual') {
      final rate = val('rate'), days = int.tryParse(fields['days']!.text) ?? 0;
      final divisor = basis == 'Monthly'
          ? (proration == 'Fixed 30 days'
                ? 30
                : DateTime(
                    DateTime.parse(date).year,
                    DateTime.parse(date).month + 1,
                    0,
                  ).day)
          : basis == 'Weekly'
          ? 7
          : 1;
      if (days <= 0) throw StateError('Enter explicit payable days');
      if (val('deduction') > 0 &&
          fields['deductionReason']!.text.trim().isEmpty) {
        throw StateError('Deduction reason required');
      }
      x['amount'] =
          (rate * days + divisor ~/ 2) ~/ divisor +
          val('allowance') -
          val('deduction');
      x['salaryCalculation'] = {
        'rate': rate,
        'days': days,
        'basis': basis,
        'proration': proration,
        'allowance': val('allowance'),
        'deduction': val('deduction'),
        'deductionReason': fields['deductionReason']!.text,
      };
    }
    if (widget.type == 'daily_sales') {
      for (final k in [
        'cash',
        'bank',
        'returns',
        'refundCash',
        'refundBank',
        'retained',
      ]) {
        x[k] = val(k);
      }
      x['credits'] = [
        if (val('credit') > 0) {'party': party, 'amount': val('credit')},
      ];
      x['credits'].addAll(
        creditRows.map(
          (row) => {'party': row['party'], 'amount': paisa(row['text'])},
        ),
      );
      x['reductions'] = [
        if (val('reduction') > 0) {'party': party, 'amount': val('reduction')},
      ];
    }
    return x;
  }

  Future<void> review(AppStore a) async {
    if (!form.currentState!.validate()) return;
    try {
      final x = buildEntry(a);
      if (widget.type == 'supplier_return' && returnStatus != 'Confirmed') {
        await a.saveDraft({
          ...x,
          'returnStatus': returnStatus,
        }, status: returnStatus);
        if (mounted) toast(context, a.tr('Draft saved locally'));
        return;
      }
      a.previewEntry(x);
      final preview = widget.type == 'salary_payment'
          ? {
              ...x,
              'effects': {'money:$account': -x['amount']},
            }
          : a.ledger.post(a.state, x)['entry'] as Json;
      final ok = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(a.tr('Review entry')),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(a.typeLabel(widget.type)),
                const SizedBox(height: 12),
                big(money(preview['amount']), color: blue),
                Text(a.name(party)),
                Text(dateLabel(date)),
                const SizedBox(height: 12),
                for (final e in (preview['effects'] as Json).entries.where(
                  (e) => e.key.startsWith('money:'),
                ))
                  pair(e.key.replaceFirst('money:', ''), money(e.value)),
                if (!(preview['effects'] as Json).keys.any(
                  (k) => k.startsWith('money:'),
                ))
                  Text(a.tr('No cash movement')),
                if (widget.type == 'salary_accrual')
                  Text(
                    '${a.tr('Payable days')}: ${fields['days']!.text}\n${a.tr('Rate')}: ${fields['rate']!.text}\n${a.tr(proration)}',
                  ),
                if (advance) Text(a.tr('Unallocated advance')),
                if (a.live) Text(a.tr('Pending submission')),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: Text(a.tr('Cancel')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: Text(a.tr('Confirm and post')),
            ),
          ],
        ),
      );
      if (ok == true) {
        await a.submit(x);
        if (mounted) {
          toast(context, a.tr('Saved successfully'));
          if (context.canPop()) {
            context.pop();
          } else {
            context.go('/register/${a.ledger.types[widget.type]['module']}');
          }
        }
      }
    } catch (e) {
      if (mounted) toast(context, e.toString().replaceFirst('Bad state: ', ''));
    }
  }

  @override
  Widget build(BuildContext c) {
    final a = ref.watch(appProvider),
        t = a.ledger.types[widget.type] as Json,
        module = t['module'] as String;
    final isPay = widget.type == 'supplier_payment';
    final people = a.people(
      widget.type == 'daily_sales' ? 'customers' : module,
    );
    final requiresParty =
        ('${t['debit']}${t['credit']}'.contains('{party}') ||
            t['partyRequired'] == true) ||
        ['daily_sales', 'zakat'].contains(widget.type);
    final hasCash =
        '${t['debit']}${t['credit']}'.contains('money:') ||
        widget.type == 'daily_sales';
    return Frame(
      title: isPay ? 'Pay company / Ograi' : a.typeLabel(widget.type),
      bottom: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(17, 8, 17, 14),
          child: FilledButton.icon(
            onPressed: a.busy ? null : () => review(a),
            icon: const Icon(Icons.check_circle, color: Colors.white, size: 26),
            label: Text(a.tr(isPay ? 'Review payment' : 'Review entry')),
          ),
        ),
      ),
      body: Form(
        key: form,
        child: ListView(
          padding: const EdgeInsets.all(17),
          children: [
            if (isPay && party.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 17),
                child: Tile(
                  color: a.dark ? null : pale,
                  child: Row(
                    children: [
                      const Icon(Icons.local_shipping, color: blue, size: 36),
                      const SizedBox(width: 20),
                      Expanded(
                        child: Text(
                          a.name(party),
                          style: const TextStyle(
                            fontSize: 23,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            if (requiresParty)
              select(
                a,
                module == 'suppliers'
                    ? 'Select company'
                    : module == 'salary'
                    ? 'Select staff'
                    : module == 'owner'
                    ? 'Select owner'
                    : 'Select person',
                party,
                [
                  for (final p in people)
                    (p['id'] as String, p['name'] as String),
                ],
                (v) {
                  party = v;
                  for (final controller in allocations.values) {
                    controller.dispose();
                  }
                  allocations.clear();
                  if (widget.type == 'supplier_bill') {
                    fields['reference']!.text = a.nextBillNumber(party);
                  }
                },
                icon: icons[module],
              ),
            if (requiresParty && people.isEmpty)
              TextButton.icon(
                onPressed: () => profileDialog(
                  c,
                  a,
                  widget.type == 'daily_sales' ? 'customers' : module,
                ),
                icon: const Icon(Icons.person_add),
                label: Text(a.tr('Add person')),
              ),
            if (isPay && party.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: Tile(
                  color: a.dark ? null : pale,
                  child: pair(
                    'Total remaining balance',
                    money(-a.balance('supplier:$party')),
                    bold: true,
                  ),
                ),
              ),
            if (widget.type == 'loan_collect' && party.isNotEmpty)
              Tile(
                color: a.dark ? null : pale,
                child: pair(
                  'Qarz baqaya',
                  money(
                    a.balance('loanAsset:$party') +
                        a.balance('loanDebt:$party'),
                  ),
                  bold: true,
                ),
              ),
            if (widget.type == 'salary_payment') ...[
              Tile(
                color: a.dark ? null : pale,
                child: Column(
                  children: [
                    pair(
                      'Remaining salary',
                      money(a.salaryDue(party)),
                      bold: true,
                    ),
                    pair('Advance', money(a.salaryCredit(party))),
                  ],
                ),
              ),
              pair(
                'Remaining salary after payment',
                money(max(0, a.salaryDue(party) - previewAmount())),
              ),
              pair(
                'Advance after payment',
                money(
                  a.salaryCredit(party) +
                      max(0, previewAmount() - a.salaryDue(party)),
                ),
              ),
            ],
            if (!['daily_sales', 'salary_accrual'].contains(widget.type))
              field(a, 'amount', 'Amount', amount: true, required: true),
            Text(a.tr('Date')),
            const SizedBox(height: 7),
            Padding(
              padding: const EdgeInsets.only(bottom: 18),
              child: InkWell(
                onTap: () async {
                  final d = await showDatePicker(
                    context: c,
                    initialDate: DateTime.parse(date),
                    firstDate: DateTime(2000),
                    lastDate: DateTime(2100),
                  );
                  if (d != null) {
                    setState(() => date = d.toIso8601String().substring(0, 10));
                  }
                },
                child: InputDecorator(
                  decoration: const InputDecoration(
                    prefixIcon: Icon(
                      Icons.calendar_month,
                      color: Color(0xff52698c),
                    ),
                    suffixIcon: Icon(Icons.expand_more),
                  ),
                  child: Text(dateLabel(date)),
                ),
              ),
            ),
            if (hasCash)
              select(
                a,
                'Payment account',
                account,
                [
                  for (final acc in a.state['accounts'] ?? ['cash', 'bank'])
                    (
                      acc as String,
                      acc == 'cash'
                          ? 'Cash drawer'
                          : acc == 'bank'
                          ? 'Bank / digital'
                          : acc,
                    ),
                ],
                (v) => account = v,
                icon: Icons.account_balance_wallet,
              ),
            if (['transfer', 'daily_sales'].contains(widget.type))
              select(a, 'Target account', target, [
                for (final acc in a.state['accounts'] ?? ['cash', 'bank'])
                  (
                    acc as String,
                    acc == 'cash'
                        ? 'Cash drawer'
                        : acc == 'bank'
                        ? 'Bank / digital'
                        : acc,
                  ),
              ], (v) => target = v),
            if (isPay) ...[
              Tile(
                color: a.dark ? null : pale,
                child: pair(
                  'Remaining after payment',
                  money(-a.balance('supplier:$party') - previewAmount()),
                  color: blue,
                  bold: true,
                ),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const LocalizedText('Pay advance / extra'),
                value: advance,
                onChanged: (v) => setState(() => advance = v),
              ),
            ],
            if (widget.type == 'customer_collection')
              SwitchListTile(
                value: advance,
                onChanged: (v) => setState(() => advance = v),
                title: Text(a.tr('Allow intentional advance / excess')),
              ),
            if (t['obligation'] == true || t['period'] == true)
              field(
                a,
                'reference',
                widget.type == 'supplier_bill'
                    ? 'Bill number'
                    : t['period'] == true
                    ? 'Shift / period reference'
                    : 'Reference',
                required: true,
              ),
            if (t['obligation'] == true && widget.type != 'supplier_bill')
              field(a, 'due', 'Due date'),
            if (widget.type == 'supplier_bill') ...[
              field(a, 'installment', 'Installment amount', amount: true),
              select(a, 'Payment frequency', basis, [
                ('Daily', 'Daily'),
                ('Weekly', 'Weekly'),
                ('Monthly', 'Monthly'),
                ('Irregular', 'Irregular'),
              ], (v) => basis = v),
            ],
            if (widget.type == 'supplier_return') ...[
              select(a, 'Return credit', returnStatus, [
                ('Confirmed', 'Confirmed'),
                ('Draft / requested return', 'Draft / requested return'),
                ('Rejected return', 'Rejected return'),
              ], (v) => returnStatus = v),
              const SizedBox(height: 15),
            ],
            if (widget.type == 'salary_accrual') ...[
              select(a, 'Salary basis', basis, [
                ('Daily', 'Daily'),
                ('Weekly', 'Weekly'),
                ('Monthly', 'Monthly'),
              ], (v) => basis = v),
              field(a, 'rate', 'Rate', amount: true, required: true),
              field(a, 'days', 'Payable days', required: true),
              if (basis == 'Monthly')
                select(a, 'Monthly proration', proration, [
                  ('Calendar days', 'Calendar days'),
                  ('Fixed 30 days', 'Fixed 30 days'),
                ], (v) => proration = v),
              field(a, 'allowance', 'Allowances / bonus', amount: true),
              field(a, 'deduction', 'Deductions', amount: true),
              field(a, 'deductionReason', 'Deduction reason'),
            ],
            if (widget.type == 'daily_sales') ...[
              for (final item in [
                ('cash', 'Cash sales'),
                ('bank', 'Bank sales'),
                ('credit', 'Named customer credit'),
                ('returns', 'Customer returns'),
                ('refundCash', 'Cash refund now'),
                ('refundBank', 'Bank refund now'),
                ('reduction', 'Customer debt reduction'),
                ('retained', 'Retained customer credit'),
              ])
                field(a, item.$1, item.$2, amount: true),
            ],
            if (widget.type == 'daily_sales') ...[
              for (final row in creditRows)
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: row['party'],
                        isExpanded: true,
                        items: [
                          for (final person in people)
                            DropdownMenuItem(
                              value: person['id'] as String,
                              child: Text(person['name']),
                            ),
                        ],
                        onChanged: (v) => row['party'] = v,
                      ),
                    ),
                    const SizedBox(width: 10),
                    SizedBox(
                      width: 110,
                      child: TextFormField(
                        autocorrect: false,
                        enableSuggestions: false,
                        enableIMEPersonalizedLearning: false,
                        smartDashesType: SmartDashesType.disabled,
                        smartQuotesType: SmartQuotesType.disabled,
                        initialValue: row['text'],
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: const InputDecoration(prefixText: 'Rs '),
                        onChanged: (v) => row['text'] = v,
                      ),
                    ),
                    IconButton(
                      onPressed: () => setState(() => creditRows.remove(row)),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
              TextButton.icon(
                onPressed: people.isEmpty
                    ? null
                    : () => setState(
                        () => creditRows.add({
                          'party': people.first['id'],
                          'text': '',
                        }),
                      ),
                icon: const Icon(Icons.add),
                label: Text(a.tr('Named customer credit')),
              ),
            ],
            if (widget.type == 'expense')
              select(a, 'Category', category, [
                for (final s in expenseCategories) (s, s),
              ], (v) => category = v),
            const SizedBox(height: 14),
            field(a, 'notes', 'Reference / notes (optional)'),
            TextButton.icon(
              onPressed: () async {
                try {
                  await a.saveDraft(buildEntry(a));
                  if (c.mounted) toast(c, a.tr('Draft saved locally'));
                } catch (e) {
                  if (c.mounted) toast(c, e.toString());
                }
              },
              icon: const Icon(Icons.save_outlined),
              label: Text(a.tr('Save local draft')),
            ),
            const SizedBox(height: 10),
          ],
        ),
      ),
    );
  }
}

class DraftsScreen extends ConsumerWidget {
  const DraftsScreen({super.key});
  @override
  Widget build(BuildContext c, WidgetRef ref) {
    final a = ref.watch(appProvider);
    return Frame(
      title: 'Offline drafts',
      body: ListView(
        padding: const EdgeInsets.all(17),
        children: [
          const SizedBox(height: 15),
          if (a.drafts.isEmpty) Text(a.tr('No entries yet')),
          for (final d
              in ([...a.drafts]..sort(
                (a, b) => '${b['date']} ${b['updatedAt'] ?? ''}'.compareTo(
                  '${a['date']} ${a['updatedAt'] ?? ''}',
                ),
              )))
            Card(
              child: ListTile(
                title: Text(a.typeLabel(d['type'])),
                subtitle: Text(
                  '${a.tr(d['syncStatus'] ?? 'Draft saved locally')}\n${d['rejection'] ?? ''}',
                ),
                onTap: () => c.push('/entry/${d['type']}', extra: d),
                trailing: IconButton(
                  tooltip: a.tr('Delete draft'),
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () => a.discardDraft(d['id']),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class MoreScreen extends ConsumerWidget {
  const MoreScreen({super.key});
  @override
  Widget build(BuildContext c, WidgetRef ref) {
    final a = ref.watch(appProvider);
    return Frame(
      title: 'More',
      tab: 4,
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 28),
        children: [
          Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xff0068ff), Color(0xff003ca8)],
              ),
              borderRadius: BorderRadius.circular(22),
              boxShadow: [
                BoxShadow(
                  color: blue.withValues(alpha: .18),
                  blurRadius: 20,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(13),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: .17),
                    borderRadius: BorderRadius.circular(17),
                  ),
                  child: pharmacyLogo(46),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        a.settings['name'] ?? 'Pharmacy Hisab',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 23,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 9),
                      Row(
                        children: [
                          const Icon(
                            Icons.verified_user_outlined,
                            size: 15,
                            color: Colors.white70,
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              a.tr(
                                a.live
                                    ? '${a.member['role'] ?? 'staff'}'
                                    : 'Demo mode',
                              ),
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 13,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          _MoreGroup(
            title: a.ur ? 'ترجیحات' : 'Preferences',
            children: [
              _MoreRow(
                leading: const Icon(Icons.dark_mode_outlined),
                title: Text(a.tr('Dark mode')),
                trailing: Switch(
                  value: a.dark,
                  onChanged: (_) => a.toggleDark(),
                ),
                onTap: () => a.toggleDark(),
              ),
              _MoreRow(
                leading: const Icon(Icons.translate_rounded),
                title: Text(a.tr('Language')),
                subtitle: const LocalizedText('English'),
                trailing: Switch(
                  value: a.ur,
                  onChanged: (_) => a.toggleLanguage(),
                ),
                onTap: () => a.toggleLanguage(),
              ),
              _MoreRow(
                leading: const Icon(Icons.history),
                title: Text(a.tr('Show previous days on Home')),
                trailing: Switch(
                  value: a.showPreviousDays,
                  onChanged: a.setPreviousDays,
                ),
                onTap: () => a.setPreviousDays(!a.showPreviousDays),
              ),
            ],
          ),
          if (a.owner)
            _MoreGroup(
              title: a.ur ? 'فارمیسی' : 'Pharmacy',
              children: [
                if (a.owner)
                  _MoreRow(
                    leading: const Icon(Icons.storefront),
                    title: Text(a.tr('Pharmacy name')),
                    subtitle: Text(a.settings['name'] ?? ''),
                    onTap: () async {
                      final s = await inputDialog(
                        c,
                        a.tr('Pharmacy name'),
                        value: a.settings['name'],
                      );
                      if (s != null && s.isNotEmpty && c.mounted) {
                        await perform(
                          c,
                          () => a.saveSettings({...a.settings, 'name': s}),
                        );
                      }
                    },
                  ),
                if (a.owner)
                  _MoreRow(
                    leading: const Icon(Icons.volunteer_activism),
                    title: Text(a.tr('Annual zakat target')),
                    onTap: () async {
                      final s = await inputDialog(
                        c,
                        a.tr('Annual zakat target'),
                      );
                      if (s != null && c.mounted) {
                        await perform(
                          c,
                          () => a.saveSettings({
                            ...a.settings,
                            'zakatTarget': paisa(s),
                          }),
                        );
                      }
                    },
                  ),
                if (a.owner)
                  _MoreRow(
                    leading: const Icon(Icons.savings_outlined),
                    title: Text(a.tr('Pharmacy funds')),
                    subtitle: Text(a.tr('Starting money and owner deposits')),
                    onTap: () => c.push('/funds'),
                  ),
                _MoreRow(
                  leading: const Icon(Icons.account_balance),
                  title: Text(a.tr('Payment accounts')),
                  onTap: () => c.push('/accounts'),
                ),
              ],
            ),
          _MoreGroup(
            title: a.ur ? 'ریکارڈ' : 'Records',
            children: [
              _MoreRow(
                leading: const Icon(Icons.groups_outlined),
                title: Text(a.tr('All profiles')),
                onTap: () => c.push('/profiles'),
              ),
              _MoreRow(
                leading: const Icon(Icons.recycling),
                title: Text(a.tr('Recycle bin')),
                onTap: () => c.push('/recycle-bin'),
              ),
              _MoreRow(
                leading: const Icon(Icons.save_outlined),
                title: Text(a.tr('Offline drafts')),
                trailing: Text('${a.drafts.length}'),
                onTap: () => c.push('/drafts'),
              ),
              _MoreRow(
                leading: const Icon(Icons.history),
                title: Text(a.tr('Audit history')),
                onTap: () => c.push('/reports?module=all'),
              ),
              if (a.live && a.owner)
                _MoreRow(
                  leading: const Icon(Icons.manage_accounts),
                  title: Text(a.tr('User access')),
                  onTap: () => memberDialog(c, a),
                ),
            ],
          ),
          _MoreGroup(
            title: a.ur ? 'سیکیورٹی اور رسائی' : 'Security & access',
            children: [
              if (a.owner)
                _MoreRow(
                  leading: const Icon(Icons.pie_chart),
                  title: Text(a.tr('Owners & shares')),
                  onTap: () => c.push('/owners'),
                ),
              _MoreRow(
                leading: const Icon(Icons.fingerprint),
                title: Text(a.tr('PIN & fingerprint')),
                onTap: () async {
                  final lock = ref.read(appLockProvider);
                  if (!lock.enabled) {
                    if (!a.live) {
                      await a.prefs.setBool('demo-lock-enabled', true);
                    }
                    await lock.bind(
                      a.live ? FirebaseAuth.instance.currentUser!.uid : 'demo',
                    );
                  }
                  if (c.mounted) {
                    c.push('/security');
                  }
                },
              ),
              if (ref.watch(appLockProvider).hasPin)
                _MoreRow(
                  leading: const Icon(Icons.lock_outline),
                  title: Text(a.tr('Lock app')),
                  onTap: () => ref.read(appLockProvider).lock(),
                ),
              if (a.live)
                _MoreRow(
                  leading: const Icon(Icons.logout),
                  title: Text(a.tr('Sign out')),
                  onTap: () async {
                    ref.read(appLockProvider).clearSession();
                    await a.signOut();
                  },
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MoreGroup extends StatelessWidget {
  const _MoreGroup({required this.title, required this.children});
  final String title;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(5, 25, 5, 10),
        child: Text(
          title,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ),
      Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: Theme.of(
              context,
            ).colorScheme.outlineVariant.withValues(alpha: .55),
          ),
        ),
        child: Material(
          color: Colors.transparent,
          child: Column(
            children: [
              for (var i = 0; i < children.length; i++) ...[
                if (i > 0) const Divider(height: 1, indent: 70, endIndent: 16),
                children[i],
              ],
            ],
          ),
        ),
      ),
    ],
  );
}

class _MoreRow extends StatelessWidget {
  const _MoreRow({
    required this.leading,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onTap,
  });
  final Widget leading, title;
  final Widget? subtitle, trailing;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
    minVerticalPadding: 12,
    leading: Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: blue.withValues(
          alpha: Theme.of(context).brightness == Brightness.dark ? .20 : .08,
        ),
        borderRadius: BorderRadius.circular(12),
      ),
      child: IconTheme(
        data: const IconThemeData(color: blue, size: 22),
        child: Center(child: leading),
      ),
    ),
    title: DefaultTextStyle.merge(
      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
      child: title,
    ),
    subtitle: subtitle == null
        ? null
        : Padding(padding: const EdgeInsets.only(top: 4), child: subtitle!),
    trailing:
        trailing ??
        const Icon(
          Icons.chevron_right_rounded,
          size: 21,
          color: Color(0xff8390aa),
        ),
    onTap: onTap,
  );
}

Future<void> memberDialog(BuildContext c, AppStore a) async {
  final uid = TextEditingController(), permissions = TextEditingController();
  String role = 'staff';
  bool active = true;
  await showDialog(
    context: c,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => AlertDialog(
        title: Text(a.tr('User access')),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                autocorrect: false,
                enableSuggestions: false,
                enableIMEPersonalizedLearning: false,
                smartDashesType: SmartDashesType.disabled,
                smartQuotesType: SmartQuotesType.disabled,
                controller: uid,
                decoration: InputDecoration(labelText: a.tr('User UID')),
              ),
              DropdownButton<String>(
                value: role,
                isExpanded: true,
                items: [
                  for (final s in ['staff', 'manager', 'owner'])
                    DropdownMenuItem(value: s, child: Text(a.tr(s))),
                ],
                onChanged: (s) => set(() => role = s!),
              ),
              TextField(
                autocorrect: false,
                enableSuggestions: false,
                enableIMEPersonalizedLearning: false,
                smartDashesType: SmartDashesType.disabled,
                smartQuotesType: SmartQuotesType.disabled,
                controller: permissions,
                decoration: InputDecoration(
                  labelText: a.tr('Permissions'),
                  hintText: 'suppliers:read,suppliers:post,cashbook:read',
                ),
              ),
              SwitchListTile(
                title: Text(a.tr('Active')),
                value: active,
                onChanged: (v) => set(() => active = v),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(a.tr('Cancel')),
          ),
          FilledButton(
            onPressed: () => perform(c, () async {
              await a.call('setMember', {
                'uid': uid.text.trim(),
                'role': role,
                'active': active,
                'permissions': permissions.text
                    .split(',')
                    .map((s) => s.trim())
                    .where((s) => s.isNotEmpty)
                    .toList(),
              });
              if (ctx.mounted) Navigator.pop(ctx);
            }),
            child: Text(a.tr('Save')),
          ),
        ],
      ),
    ),
  );
}

class LoginScreen extends ConsumerStatefulWidget {
  final VoidCallback? onSignedIn;
  final Future<String> Function(String email, String password)? authenticate;
  const LoginScreen({super.key, this.onSignedIn, this.authenticate});
  @override
  ConsumerState<LoginScreen> createState() => _LoginState();
}

class _LoginState extends ConsumerState<LoginScreen> {
  final email = TextEditingController(
        text: const String.fromEnvironment('PHARMACY_LOGIN_EMAIL'),
      ),
      password = TextEditingController(),
      newPin = TextEditingController(),
      confirmPin = TextEditingController();
  bool loading = false, showPassword = false;
  bool pinMode = false, useFingerprint = false;
  String? verifiedUid;
  int inputSession = 0;
  @override
  void initState() {
    super.initState();
    pinMode = ref.read(appLockProvider).resetUser != null;
  }

  String? error;
  @override
  void dispose() {
    email.dispose();
    password.dispose();
    newPin.dispose();
    confirmPin.dispose();
    super.dispose();
  }

  Future<void> signIn() async {
    if (loading) return;
    // The lock notification can replace this page while authentication finishes.
    // Capture dependencies/navigation before awaiting; never read a disposed ref.
    final a = ref.read(appProvider), lock = ref.read(appLockProvider);
    final route = GoRouter.maybeOf(context);
    final goHome = widget.onSignedIn ?? () => route?.go('/');
    final authenticate = widget.authenticate;
    if (pinMode &&
        (!RegExp(r'^\d{4}$').hasMatch(newPin.text) ||
            newPin.text != confirmPin.text)) {
      newPin.clear();
      confirmPin.clear();
      setState(() => error = 'Enter matching 4-digit PINs');
      return;
    }
    lock.beginPasswordLogin();
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final uid =
          verifiedUid ??
          (authenticate != null
              ? await authenticate(email.text.trim(), password.text)
              : (await FirebaseAuth.instance.signInWithEmailAndPassword(
                  email: email.text.trim(),
                  password: password.text,
                )).user!.uid);
      if (mounted) password.clear();
      if (verifiedUid == null) {
        await lock.resetAfterPasswordLogin(uid, replacePin: pinMode);
        if (mounted) verifiedUid = uid;
      }
      if (mounted && pinMode && lock.needsSetup) {
        await lock.setup(
          newPin.text,
          confirmPin.text,
          useBiometric: useFingerprint,
        );
        if (mounted) {
          newPin.clear();
          confirmPin.clear();
        }
      }
      await a.connect(
        a.prefs.getString('last-store-$uid') ??
            const String.fromEnvironment(
              'STORE_ID',
              defaultValue: 'family-pharmacy',
            ),
        refreshNow: false,
      );
      unawaited(a.refresh());
      goHome();
    } catch (e) {
      // Data/secure-storage/network errors are not an explicit sign-out.
      if (mounted) {
        password.value = TextEditingValue.empty;
        email.value = email.value.copyWith(
          composing: TextRange.empty,
          selection: TextSelection.collapsed(offset: email.text.length),
        );
        TextInput.finishAutofillContext(shouldSave: false);
        setState(() {
          inputSession++;
          error = e is FirebaseAuthException
              ? a.tr(switch (e.code) {
                  'network-request-failed' => 'Check your internet connection.',
                  'too-many-requests' =>
                    'Too many attempts. Please try again later.',
                  _ => 'Incorrect email or password',
                })
              : e is StateError
              ? e.message
              : a.tr('Unable to sign in. Please try again.');
        });
      }
    } finally {
      if (!(pinMode &&
          verifiedUid != null &&
          lock.needsSetup &&
          mounted &&
          error != null))
        lock.finishPasswordLogin();
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext c) {
    final lock = ref.watch(appLockProvider);
    final a = ref.watch(appProvider),
        configured = widget.authenticate != null || Firebase.apps.isNotEmpty;
    return AppBackScope(
      child: Scaffold(
        backgroundColor: a.dark
            ? const Color(0xff101e22)
            : const Color(0xffeaf3ed),
        body: SafeArea(
          child: Center(
            child: Container(
              constraints: const BoxConstraints(maxWidth: 440),
              margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 18),
              decoration: BoxDecoration(
                color: Theme.of(c).colorScheme.surface,
                borderRadius: BorderRadius.circular(26),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x180f4735),
                    blurRadius: 36,
                    offset: Offset(0, 12),
                  ),
                ],
              ),
              clipBehavior: Clip.antiAlias,
              child: Material(
                color: Colors.transparent,
                child: ListView(
                  shrinkWrap: true,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 22,
                  ),
                  children: [
                    Center(child: pharmacyLogo(92)),
                    const SizedBox(height: 12),
                    Text(
                      'Sher Pharmacy',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 28,
                        color: a.dark ? Colors.white : const Color(0xff164c3d),
                        letterSpacing: -.7,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      a.tr(
                        verifiedUid == null
                            ? 'Sign in to your daily register'
                            : 'Create 4-digit PIN',
                      ),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: a.dark
                            ? Colors.white70
                            : const Color(0xff597169),
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(height: 28),
                    if (verifiedUid == null)
                      KeyedSubtree(
                        key: ValueKey('login-inputs-$inputSession'),
                        child: Column(
                          children: [
                            credentialInput(
                              key: const Key('login-email'),
                              controller: email,
                              readOnly: loading || verifiedUid != null,
                              // Raw text variation avoids vendor email-domain prediction restoring
                              // a deleted suffix. Keep the same mode when revealing a password.
                              keyboardType: TextInputType.visiblePassword,
                              textInputAction: TextInputAction.next,
                              textDirection: TextDirection.ltr,
                              autofillHints: null,
                              autocorrect: false,
                              enableSuggestions: false,
                              enableIMEPersonalizedLearning: false,
                              textCapitalization: TextCapitalization.none,
                              smartDashesType: SmartDashesType.disabled,
                              smartQuotesType: SmartQuotesType.disabled,
                              decoration: InputDecoration(
                                prefixIcon: const Icon(Icons.mail_outline),
                                labelText: a.tr('Email'),
                              ),
                            ),
                            const SizedBox(height: 18),
                            credentialInput(
                              key: const Key('login-password'),
                              controller: password,
                              readOnly: loading || verifiedUid != null,
                              keyboardType: TextInputType.visiblePassword,
                              textInputAction: TextInputAction.done,
                              textDirection: TextDirection.ltr,
                              obscureText: !showPassword,
                              autofillHints: null,
                              autocorrect: false,
                              enableSuggestions: false,
                              enableIMEPersonalizedLearning: false,
                              smartDashesType: SmartDashesType.disabled,
                              smartQuotesType: SmartQuotesType.disabled,
                              onSubmitted: (_) {
                                if (configured && !loading) signIn();
                              },
                              decoration: InputDecoration(
                                prefixIcon: const Icon(Icons.lock_outline),
                                labelText: a.tr('Password'),
                                suffixIcon: IconButton(
                                  tooltip: showPassword
                                      ? 'Hide password'
                                      : 'Show password',
                                  onPressed: loading
                                      ? null
                                      : () => setState(
                                          () => showPassword = !showPassword,
                                        ),
                                  icon: Icon(
                                    showPassword
                                        ? Icons.visibility_off
                                        : Icons.visibility,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    const SizedBox(height: 14),
                    if (verifiedUid == null)
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const LocalizedText('Set / reset PIN'),
                        value: pinMode,
                        onChanged: loading
                            ? null
                            : (v) => setState(() => pinMode = v),
                      ),
                    if (pinMode) ...[
                      Ink(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: a.dark
                              ? Theme.of(c).colorScheme.surface
                              : pale,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const LocalizedText(
                              'Create 4-digit PIN',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 18,
                              ),
                            ),
                            const SizedBox(height: 14),
                            for (final field in [
                              (newPin, 'New PIN', 'login-new-pin'),
                              (confirmPin, 'Confirm PIN', 'login-confirm-pin'),
                            ]) ...[
                              TextField(
                                key: Key(field.$3),
                                controller: field.$1,
                                enabled: !loading,
                                obscureText: true,
                                keyboardType: TextInputType.number,
                                textInputAction: field.$1 == newPin
                                    ? TextInputAction.next
                                    : TextInputAction.done,
                                maxLength: 4,
                                autocorrect: false,
                                enableSuggestions: false,
                                enableIMEPersonalizedLearning: false,
                                inputFormatters: [
                                  FilteringTextInputFormatter.digitsOnly,
                                  LengthLimitingTextInputFormatter(4),
                                ],
                                decoration: InputDecoration(
                                  labelText: a.tr(field.$2),
                                  counterText: '',
                                ),
                              ),
                              const SizedBox(height: 12),
                            ],
                            if (verifiedUid != null && lock.biometricAvailable)
                              SwitchListTile(
                                contentPadding: EdgeInsets.zero,
                                title: const LocalizedText('Fingerprint'),
                                value: useFingerprint,
                                onChanged: loading
                                    ? null
                                    : (v) => setState(() => useFingerprint = v),
                              ),
                          ],
                        ),
                      ),
                    ],
                    if (error != null)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        child: Text(
                          error!,
                          style: TextStyle(
                            color: Theme.of(c).colorScheme.error,
                          ),
                        ),
                      ),
                    const SizedBox(height: 25),
                    FilledButton(
                      onPressed: configured && !loading ? signIn : null,
                      child: LocalizedText(
                        loading
                            ? 'Please wait...'
                            : verifiedUid != null && lock.needsSetup
                            ? 'Save PIN'
                            : a.tr('Sign in'),
                      ),
                    ),
                    const SizedBox(height: 18),
                    if (!configured)
                      const Text('Sign-in is unavailable. Reopen the app.'),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

Map<String, int> aging(AppStore a, String asOf, String module) {
  final result = {'Current': 0, '1–30': 0, '31–60': 0, '61–90': 0, '90+': 0};
  final obligations = <String, Json>{};
  final customerLots = <String, List<Json>>{};
  final credits = <String, int>{};
  final history =
      a.entries
          .where((e) => (e['date'] as String).compareTo(asOf) <= 0)
          .toList()
        ..sort((x, y) {
          final d = (x['date'] as String).compareTo(y['date']);
          return d != 0
              ? d
              : a.entries.indexOf(y).compareTo(a.entries.indexOf(x));
        });
  for (final e in history) {
    final t = a.ledger.types[e['type']];
    if (t?['obligation'] == true) {
      obligations[e['id']] = {
        'remaining': e['amount'],
        'module': e['module'],
        'due': e['due'] ?? e['date'],
      };
    }
    for (final al in e['allocations'] ?? []) {
      if (obligations[al['id']] != null) {
        obligations[al['id']]!['remaining'] -= al['amount'];
      }
    }
    if (e['type'] == 'reversal') {
      final original = a.entries
          .where((x) => x['id'] == e['reference'])
          .firstOrNull;
      if (original != null) {
        obligations.remove(original['id']);
        for (final al in original['allocations'] ?? []) {
          if (obligations[al['id']] != null) {
            obligations[al['id']]!['remaining'] += al['amount'];
          }
        }
      }
    }
    for (final effect in (e['effects'] as Json).entries.where(
      (x) => x.key.startsWith('customer:'),
    )) {
      var amount = effect.value as int;
      final lots = customerLots.putIfAbsent(effect.key, () => []);
      if (amount > 0) {
        final available = credits[effect.key] ?? 0;
        final use = min(amount, available);
        amount -= use;
        credits[effect.key] = available - use;
        if (amount > 0) {
          lots.add({
            'remaining': amount,
            'module': 'customers',
            'due': e['due'] ?? e['date'],
          });
        }
      } else {
        var remaining = -amount;
        for (final lot in lots) {
          final use = min(remaining, lot['remaining'] as int);
          lot['remaining'] -= use;
          remaining -= use;
        }
        credits[effect.key] = (credits[effect.key] ?? 0) + remaining;
      }
    }
  }
  for (final b in [
    ...obligations.values,
    ...customerLots.values.expand((x) => x),
  ]) {
    if (module != 'all' && b['module'] != module) continue;
    if (b['remaining'] <= 0) continue;
    final days = DateTime.parse(
      asOf,
    ).difference(DateTime.parse(b['due'])).inDays;
    final key = days <= 0
        ? 'Current'
        : days <= 30
        ? '1–30'
        : days <= 60
        ? '31–60'
        : days <= 90
        ? '61–90'
        : '90+';
    result[key] = result[key]! + (b['remaining'] as int);
  }
  return result;
}
