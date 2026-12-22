part of '../../ui/screens.dart';

class FundsScreen extends ConsumerWidget {
  const FundsScreen({super.key});

  @override
  Widget build(BuildContext c, WidgetRef ref) {
    final a = ref.watch(appProvider);
    if (!a.owner)
      return const Frame(
        title: 'Pharmacy funds',
        body: Center(child: Icon(Icons.lock_outline)),
      );
    const labels = {
      'opening_cash': 'Starting money',
      'capital': 'Owner deposit',
      'withdrawal': 'Owner withdrawal',
    };
    final rows =
        a.entries
            .where(
              (e) =>
                  labels.containsKey(e['type']) &&
                  e['reversedBy'] == null &&
                  a.entryVisible(e),
            )
            .toList()
          ..sort(
            (x, y) => '${y['date']} ${y['createdAt']}'.compareTo(
              '${x['date']} ${x['createdAt']}',
            ),
          );
    int sum(String type) => rows
        .where((e) => e['type'] == type)
        .fold<int>(0, (v, e) => v + (e['amount'] as int));
    final opening = rows.where((e) => e['type'] == 'opening_cash').toList();
    final net = sum('opening_cash') + sum('capital') - sum('withdrawal');
    void post(String type) => c.push('/entry?type=$type');
    return Frame(
      title: 'Pharmacy funds',
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 30),
        children: [
          Tile(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  a.tr('Net funding'),
                  style: Theme.of(c).textTheme.titleMedium,
                ),
                Text(
                  money(net),
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 28,
                    color: Theme.of(c).colorScheme.primary,
                  ),
                ),
                const SizedBox(height: 12),
                for (final item in labels.entries)
                  pair(a.tr(item.value), money(sum(item.key))),
                const Divider(height: 24),
                pair(
                  a.tr('Cash and bank now'),
                  money(a.balance('money:cash') + a.balance('money:bank')),
                  bold: true,
                ),
                const SizedBox(height: 16),
                if (opening.length < 2)
                  OutlinedButton.icon(
                    onPressed: () => opening.isEmpty
                        ? post('opening_cash')
                        : editEntryDialog(c, a, opening.single),
                    icon: Icon(
                      opening.isEmpty
                          ? Icons.savings_outlined
                          : Icons.edit_outlined,
                    ),
                    label: Text(
                      a.tr(
                        opening.isEmpty
                            ? 'Opening cash / bank'
                            : 'Edit starting money',
                      ),
                    ),
                  ),
                const SizedBox(height: 8),
                FilledButton.icon(
                  onPressed: () => post('capital'),
                  icon: const Icon(Icons.add),
                  label: Text(a.tr('Add funds')),
                ),
                TextButton(
                  onPressed: () => post('withdrawal'),
                  child: Text(a.tr('Owner withdrawal')),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text(
              a.tr('Fund history'),
              style: Theme.of(c).textTheme.titleLarge,
            ),
          ),
          for (final e in rows)
            Card.outlined(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                onTap: () => entryDetails(c, a, e),
                title: Text(
                  a.tr(labels[e['type']]!),
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (e['type'] != 'opening_cash') Text(a.name(e['party'])),
                    Text(
                      "${e['date']} · ${e['account'] == 'bank' ? (e['channel'] ?? a.tr('Bank & wallet')) : a.tr('Cash')}",
                    ),
                  ],
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      money(
                        e['type'] == 'withdrawal'
                            ? -(e['amount'] as int)
                            : e['amount'],
                      ),
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    IconButton(
                      tooltip: a.tr('Edit'),
                      icon: const Icon(Icons.edit_outlined, size: 20),
                      onPressed: () => editEntryDialog(c, a, e),
                    ),
                  ],
                ),
              ),
            ),
          for (final link in [
            ('Owners & shares', '/owners', Icons.people_outline),
            ('Payment accounts', '/accounts', Icons.account_balance_outlined),
          ])
            ListTile(
              leading: Icon(link.$3),
              title: Text(a.tr(link.$1)),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => c.push(link.$2),
            ),
        ],
      ),
    );
  }
}
