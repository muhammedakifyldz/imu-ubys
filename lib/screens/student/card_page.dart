import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../models/app_models.dart';
import '../../providers/auth_provider.dart';
import '../../services/data_service.dart';
import '../../utils/helpers.dart';
import '../../widgets/common_widgets.dart';
import '../../utils/app_images.dart';
import '../../widgets/slot_image.dart';

/// Öğrenci kartı ve yemekhane: bakiye (TL), para yükleme, güncel yemek
/// ücreti, günün menüsü, aylık menü ve kart hareketleri.
class CardPage extends StatefulWidget {
  const CardPage({super.key, required this.user});

  final User user;

  @override
  State<CardPage> createState() => _CardPageState();
}

class _Data {
  final User user;
  final SystemSettings settings;
  final List<CardTransaction> transactions;

  /// Bugünün menüsü (veritabanında yoksa null).
  final DailyMenu? todayMenu;
  _Data(this.user, this.settings, this.transactions, this.todayMenu);
}

class _CardPageState extends State<CardPage> {
  late final IDataService _service = context.read<IDataService>();
  late Future<_Data> _future = _load();
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);

  static const _months = [
    'Ocak', 'Şubat', 'Mart', 'Nisan', 'Mayıs', 'Haziran', 'Temmuz', //
    'Ağustos', 'Eylül', 'Ekim', 'Kasım', 'Aralık',
  ];

  late Future<List<DailyMenu>> _menus = _loadMonth();

  Future<_Data> _load() async {
    final today = DateTime.now();
    final menu = await _service.getMenus(today, today);
    return _Data(
      await _service.getUser(widget.user.id) ?? widget.user,
      await _service.getSettings(),
      await _service.getCardTransactions(widget.user.id),
      menu.isEmpty ? null : menu.first,
    );
  }

  /// Seçili ayın menüsü (yemekhane menüleri veritabanından gelir).
  Future<List<DailyMenu>> _loadMonth() =>
      _service.getMenus(_month, DateTime(_month.year, _month.month + 1, 0));

  void _changeMonth(int delta) => setState(() {
    _month = DateTime(_month.year, _month.month + delta);
    _menus = _loadMonth();
  });

  void _reload() {
    setState(() => _future = _load());
    context.read<AuthProvider>().refreshUser();
  }

  Future<void> _topUp() async {
    final amount = await showDialog<double>(
      context: context,
      builder: (_) => const _TopUpDialog(),
    );
    if (amount == null || !mounted) return;
    try {
      final user = await _service.topUpCard(widget.user.id, amount);
      if (!mounted) return;
      showMessage(
        context,
        '${Helpers.money(amount)} yüklendi. Bakiye: ${Helpers.money(user.cardBalance)}',
      );
      _reload();
    } catch (e) {
      if (mounted) {
        showMessage(context, '$e'.replaceFirst('Bad state: ', ''), error: true);
      }
    }
  }

  Future<void> _payMeal(double price) async {
    final today = DateTime.now();
    if (today.weekday > 5) {
      showMessage(context, 'Yemekhane hafta sonu kapalıdır.', error: true);
      return;
    }
    final ok = await confirm(
      context,
      title: 'Yemekhane girişi',
      message:
          'Bugünkü yemek için kartınızdan ${Helpers.money(price)} düşülecek.',
      okText: 'Öde',
    );
    if (!ok) return;
    final error = await _service.payMeal(widget.user.id, today);
    if (!mounted) return;
    showMessage(
      context,
      error ?? 'Afiyet olsun! Ödeme alındı.',
      error: error != null,
    );
    if (error == null) _reload();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<_Data>(
      future: _future,
      builder: (context, snapshot) {
        final state = buildAsyncState(snapshot);
        if (state != null) return state;
        final data = snapshot.requireData;
        final today = DateTime.now();
        final todayMenu = data.todayMenu;
        final price = data.settings.mealPrice;
        final meals = (data.user.cardBalance / price).floor();

        return PageBody(
          maxWidth: 900,
          children: [
            const SlotBanner(ImageSlot.yemekhane),
            _StudentCard(user: data.user),
            const SizedBox(height: 12),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                FilledButton.icon(
                  onPressed: _topUp,
                  icon: const Icon(Icons.add_card),
                  label: const Text('Bakiye yükle'),
                ),
                FilledButton.tonalIcon(
                  onPressed: () => _payMeal(price),
                  icon: const Icon(Icons.restaurant),
                  label: const Text('Yemekhane girişi (bugün)'),
                ),
              ],
            ),
            const SizedBox(height: 12),
            StatGrid(
              children: [
                StatCard(
                  label: 'Güncel yemek ücreti',
                  value: Helpers.money(price),
                  icon: Icons.payments_outlined,
                ),
                StatCard(
                  label: 'Bakiye yeterli öğün',
                  value: '$meals öğün',
                  icon: Icons.lunch_dining_outlined,
                  color: meals < 2 ? Colors.red : Colors.green,
                ),
              ],
            ),
            SectionHeader(
              'Bugünün menüsü — ${Helpers.formatDate(today)}',
              icon: Icons.restaurant_menu,
            ),
            Card(
              child: today.weekday > 5
                  ? const ListTile(
                      title: Text('Hafta sonu yemekhane kapalıdır.'),
                    )
                  : todayMenu == null
                  ? const ListTile(
                      title: Text('Bugünün menüsü henüz girilmemiş.'),
                    )
                  : Padding(
                      padding: const EdgeInsets.all(16),
                      child: Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: [
                          for (final item in todayMenu.items)
                            Chip(
                              avatar: const Icon(Icons.circle, size: 10),
                              label: Text(item),
                            ),
                          Chip(
                            avatar: const Icon(
                              Icons.local_fire_department,
                              size: 16,
                            ),
                            label: Text('${todayMenu.calories} kcal'),
                          ),
                        ],
                      ),
                    ),
            ),
            SectionHeader(
              'Aylık menü — ${_months[_month.month - 1]} ${_month.year}',
              icon: Icons.calendar_month,
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    onPressed: () => _changeMonth(-1),
                    icon: const Icon(Icons.chevron_left),
                  ),
                  IconButton(
                    onPressed: () => _changeMonth(1),
                    icon: const Icon(Icons.chevron_right),
                  ),
                ],
              ),
            ),
            FutureBuilder<List<DailyMenu>>(
              future: _menus,
              builder: (context, snap) {
                final state = buildAsyncState(snap);
                if (state != null) return state;
                final menus = snap.requireData;
                if (menus.isEmpty) {
                  return const ListTile(
                    title: Text('Bu ay için menü girilmemiş.'),
                  );
                }
                return Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final m in menus)
                      SizedBox(
                        width: 210,
                        child: Card(
                          margin: EdgeInsets.zero,
                          color:
                              Helpers.dateKey(m.date) == Helpers.dateKey(today)
                              ? Theme.of(context).colorScheme.secondaryContainer
                              : null,
                          child: Padding(
                            padding: const EdgeInsets.all(10),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${Helpers.formatDate(m.date)} ${Helpers.weekdayName(m.date)}',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                for (final item in m.items)
                                  Text(
                                    '• $item',
                                    style: Theme.of(
                                      context,
                                    ).textTheme.bodySmall,
                                  ),
                                Text(
                                  '${m.calories} kcal',
                                  style: Theme.of(context).textTheme.labelSmall,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
            const SectionHeader('Kart hareketleri', icon: Icons.receipt_long),
            if (data.transactions.isEmpty)
              const Card(child: ListTile(title: Text('Hareket yok.'))),
            for (final t in data.transactions)
              Card(
                margin: const EdgeInsets.only(bottom: 4),
                child: ListTile(
                  dense: true,
                  leading: Icon(
                    t.amount > 0 ? Icons.arrow_downward : Icons.restaurant,
                    color: t.amount > 0 ? Colors.green : Colors.orange,
                  ),
                  title: Text(t.description),
                  subtitle: Text(Helpers.formatDateTime(t.createdAt)),
                  trailing: Text(
                    '${t.amount > 0 ? '+' : ''}${Helpers.money(t.amount)}',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: t.amount > 0 ? Colors.green : null,
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _StudentCard extends StatelessWidget {
  const _StudentCard({required this.user});

  final User user;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(maxWidth: 440),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        gradient: const LinearGradient(
          colors: [Color(0xFF003B5C), Color(0xFF007799)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: DefaultTextStyle.merge(
        style: const TextStyle(color: Colors.white),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.school, color: Colors.white),
                SizedBox(width: 8),
                Text(
                  'İMÜ ÖĞRENCİ KARTI',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1,
                  ),
                ),
                Spacer(),
                Icon(Icons.contactless, color: Colors.white),
              ],
            ),
            const SizedBox(height: 24),
            const Text('Bakiye', style: TextStyle(color: Colors.white70)),
            Text(
              Helpers.money(user.cardBalance),
              style: const TextStyle(fontSize: 32, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 16),
            Text(
              Helpers.upperTr(user.name),
              style: const TextStyle(letterSpacing: 1),
            ),
            Text(
              user.studentNo ?? '',
              style: const TextStyle(color: Colors.white70),
            ),
          ],
        ),
      ),
    );
  }
}

/// Bakiye yükleme. Gerçek sistemde banka sanal POS'una yönlendirilir; demo
/// olduğu için kart bilgisi istenmez, ödeme onaylanmış sayılır.
class _TopUpDialog extends StatefulWidget {
  const _TopUpDialog();

  @override
  State<_TopUpDialog> createState() => _TopUpDialogState();
}

class _TopUpDialogState extends State<_TopUpDialog> {
  final _custom = TextEditingController();
  double? _amount = 100;

  @override
  void dispose() {
    _custom.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Bakiye yükle'),
      content: SizedBox(
        width: 380,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final v in const [50.0, 100.0, 200.0, 500.0])
                  ChoiceChip(
                    label: Text(Helpers.money(v)),
                    selected: _amount == v && _custom.text.isEmpty,
                    onSelected: (_) => setState(() {
                      _custom.clear();
                      _amount = v;
                    }),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _custom,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Başka tutar (₺)'),
              onChanged: (v) => setState(
                () => _amount = double.tryParse(v.replaceAll(',', '.')),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Demo ödeme: gerçek sistemde bankanın güvenli ödeme sayfasına '
              'yönlendirilirsiniz.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Vazgeç'),
        ),
        FilledButton(
          onPressed: _amount == null || _amount! <= 0
              ? null
              : () => Navigator.pop(context, _amount),
          child: Text(
            'Yükle${_amount == null ? '' : ' (${Helpers.money(_amount!)})'}',
          ),
        ),
      ],
    );
  }
}
