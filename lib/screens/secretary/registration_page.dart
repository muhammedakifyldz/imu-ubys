import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../models/app_models.dart';
import '../../services/data_queries.dart';
import '../../services/data_service.dart';
import '../../utils/helpers.dart';
import '../../widgets/common_widgets.dart';

/// Kayıt dönemi yönetimi (UBYS "Ders Kayıt" ayarları).
///
/// 1. Sekreter "Ders seçimi" aşamasını açar; öğrenciler ders seçer.
/// 2. "Yerleştirmeyi çalıştır": kontenjana göre öncelik sırasıyla
///    (alttan > kendi sınıfı > üstten, eşitlikte yüksek GANO) yerleştirilir.
///    Alamayanlara bildirim, herkese ders programı e-postası gider.
/// 3. "Ekle-bırak" aşaması: değişiklikler danışman onayına düşer.
///
/// Ayrıca not giriş dönemi (yıl içi / yarıyıl sonu / bütünleme / kapalı)
/// buradan açılıp kapatılır; hocalar yalnızca açık dönemin notunu girebilir.
class RegistrationPage extends StatefulWidget {
  const RegistrationPage({super.key});

  @override
  State<RegistrationPage> createState() => _RegistrationPageState();
}

class _Data {
  final SystemSettings settings;
  final List<Enrollment> current;
  final Map<String, User> users;
  final Map<String, Course> courses;
  final List<TermRegistration> registrations;
  _Data(this.settings, this.current, this.users, this.courses, this.registrations);

  int stage(RegistrationStage s) => registrations.where((r) => r.stage == s).length;

  Iterable<Enrollment> withStatus(EnrollmentStatus s) =>
      current.where((e) => e.status == s);
}

class _RegistrationPageState extends State<RegistrationPage> {
  late final IDataService _service = context.read<IDataService>();
  late Future<_Data> _future;
  final _gano = TextEditingController();
  final _meal = TextEditingController();
  final _term = TextEditingController();
  bool _running = false;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  @override
  void dispose() {
    _gano.dispose();
    _meal.dispose();
    _term.dispose();
    super.dispose();
  }

  Future<_Data> _load() async {
    final settings = await _service.getSettings();
    _gano.text = settings.upperMinGano.toStringAsFixed(2);
    _meal.text = Helpers.fmtScore(settings.mealPrice);
    _term.text = settings.term;
    final current = (await _service.getEnrollments())
        .where((e) => e.term == settings.term)
        .toList();
    return _Data(
      settings,
      current,
      await _service.userMap(),
      await _service.courseMap(),
      await _service.getRegistrations(),
    );
  }

  Future<void> _save(SystemSettings s, String message) async {
    await runGuarded(context, () => _service.saveSettings(s), success: message);
    if (mounted) _reload();
  }

  Future<void> _setGradePhase(SystemSettings s, GradeEntryPhase phase) async {
    final ok = await confirm(
      context,
      title: 'Not giriş dönemi',
      message: '"${phase.label}" dönemine geçilecek. Tüm akademisyenlere '
          'bildirim gönderilir.',
      okText: 'Değiştir',
    );
    if (!ok) return;
    s.gradePhase = phase;
    await _save(s, 'Not giriş dönemi: ${phase.short}');
  }

  Future<void> _pickTermStart(SystemSettings s) async {
    final current = DateTime.tryParse(s.termStart) ?? DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: DateTime(current.year - 1),
      lastDate: DateTime(current.year + 2),
    );
    if (picked == null) return;
    s.termStart = Helpers.dateKey(picked);
    await _save(s, 'Dönem başlangıcı: ${Helpers.formatDate(picked)}');
  }

  void _reload() => setState(() => _future = _load());

  Future<void> _setPhase(SystemSettings s, RegistrationPhase phase) async {
    s.phase = phase;
    await _save(s, 'Kayıt aşaması: ${phase.label}');
  }

  Future<void> _saveRules(SystemSettings s) async {
    final gano = double.tryParse(_gano.text.replaceAll(',', '.'));
    final meal = double.tryParse(_meal.text.replaceAll(',', '.'));
    if (gano == null || gano < 0 || gano > 4 || meal == null || meal < 0) {
      showMessage(context, 'Geçerli değerler girin.', error: true);
      return;
    }
    s
      ..upperMinGano = gano
      ..mealPrice = meal
      ..term = _term.text.trim().isEmpty ? s.term : _term.text.trim();
    await _save(s, 'Ayarlar kaydedildi.');
  }

  Future<void> _runPlacement(int waiting) async {
    final ok = await confirm(
      context,
      title: 'Kontenjan yerleştirmesi',
      message: '$waiting ders seçimi kontenjana göre yerleştirilecek. '
          'Yalnızca danışmanı onaylamış öğrencilerin seçimleri işlenir.\n\n'
          'Öncelik: alttan dersler > kendi sınıfının dersleri > üstten '
          'dersler; eşitlikte GANO yüksek olan, sonra erken seçen.\n\n'
          'Dersi alamayan öğrencilere bildirim, tüm öğrencilere ders '
          'programı e-postası gönderilecek.',
      okText: 'Çalıştır',
    );
    if (!ok || !mounted) return;
    setState(() => _running = true);
    PlacementReport? report;
    await runGuarded(context, () async => report = await _service.runPlacement());
    if (!mounted) return;
    setState(() => _running = false);
    final r = report;
    if (r == null) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const Icon(Icons.task_alt, size: 36, color: Colors.green),
        title: const Text('Yerleştirme tamamlandı'),
        content: Text(
          'Yerleşen: ${r.placed}\n'
          'Kontenjan dolu (alınamadı): ${r.rejected}\n'
          'Bildirim + e-posta gönderilen öğrenci: ${r.notifiedStudents}\n'
          'Danışman onayı bekleyen (yerleştirilmedi): ${r.waitingApproval}',
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Tamam'),
          ),
        ],
      ),
    );
    _reload();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<_Data>(
      future: _future,
      builder: (context, snapshot) {
        final state = buildAsyncState(snapshot);
        if (state != null) return state;
        final data = snapshot.requireData;
        final s = data.settings;
        final waiting = data.withStatus(EnrollmentStatus.secildi).length;
        final requests = data.current
            .where((e) =>
                e.status == EnrollmentStatus.ekleTalebi ||
                e.status == EnrollmentStatus.birakTalebi)
            .toList();
        final rejected = data.withStatus(EnrollmentStatus.reddedildi).toList();
        final registeredStudents = data.current
            .where((e) => e.status.isActive)
            .map((e) => e.studentId)
            .toSet()
            .length;

        return PageBody(
          maxWidth: 960,
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${s.term} — kayıt aşaması',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 12),
                    ChoiceSegments<RegistrationPhase>(
                      options: const [
                        (RegistrationPhase.kapali, Icons.lock_outline, 'Kapalı'),
                        (RegistrationPhase.dersSecimi, Icons.checklist, 'Ders seçimi'),
                        (RegistrationPhase.ekleBirak, Icons.swap_horiz, 'Ekle-bırak'),
                      ],
                      selected: s.phase,
                      onChanged: (p) => _setPhase(s, p),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      switch (s.phase) {
                        RegistrationPhase.kapali =>
                          'Öğrenciler ders ekleyip bırakamaz.',
                        RegistrationPhase.dersSecimi =>
                          'Öğrenciler ders seçer; kesin kayıt yerleştirme '
                              'ile yapılır.',
                        RegistrationPhase.ekleBirak =>
                          'Öğrencilerin ekleme / bırakma talepleri danışman '
                              'onayına düşer.',
                      },
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ),
            _GradePhaseCard(
              settings: s,
              onPhase: (p) => _setGradePhase(s, p),
              onFinalRule: (v) {
                s.enforceFinalWeight = v;
                _save(s, v
                    ? 'Final %40-%60 kuralı uygulanıyor.'
                    : 'Final ağırlık kuralı kapatıldı.');
              },
              onTermStart: () => _pickTermStart(s),
            ),
            const SizedBox(height: 8),
            StatGrid(
              children: [
                StatCard(
                  label: 'Danışman onayında',
                  value: '${data.stage(RegistrationStage.danismanOnayinda)}',
                  icon: Icons.hourglass_top,
                  color: Colors.red,
                ),
                StatCard(
                  label: 'Kayıtlanması tamam',
                  value: '${data.stage(RegistrationStage.onaylandi)}',
                  icon: Icons.verified,
                  color: Colors.green,
                ),
                StatCard(
                  label: 'Yerleştirme bekleyen seçim',
                  value: '$waiting',
                  icon: Icons.hourglass_top,
                  color: Colors.orange,
                ),
                StatCard(
                  label: 'Kayıtlı öğrenci',
                  value: '$registeredStudents',
                  icon: Icons.how_to_reg,
                  color: Colors.green,
                ),
                StatCard(
                  label: 'Danışman onayı bekleyen',
                  value: '${requests.length}',
                  icon: Icons.supervisor_account,
                ),
                StatCard(
                  label: 'Alınamayan ders',
                  value: '${rejected.length}',
                  icon: Icons.block,
                  color: Colors.red,
                ),
              ],
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: waiting == 0 || _running
                  ? null
                  : () => _runPlacement(waiting),
              icon: _running
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.play_arrow),
              label: Text(waiting == 0
                  ? 'Yerleştirilecek seçim yok'
                  : 'Kontenjan yerleştirmesini çalıştır ($waiting seçim)'),
            ),
            const SectionHeader('Kurallar ve ücretler', icon: Icons.tune),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    SizedBox(
                      width: 200,
                      child: TextField(
                        controller: _term,
                        decoration: const InputDecoration(
                          labelText: 'Aktif dönem',
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 200,
                      child: TextField(
                        controller: _gano,
                        decoration: const InputDecoration(
                          labelText: 'Üstten ders için min. GANO',
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 200,
                      child: TextField(
                        controller: _meal,
                        decoration: const InputDecoration(
                          labelText: 'Öğrenci yemek ücreti (₺)',
                          prefixIcon: Icon(Icons.restaurant),
                        ),
                      ),
                    ),
                    FilledButton.tonal(
                      onPressed: () => _saveRules(s),
                      child: const Text('Kaydet'),
                    ),
                  ],
                ),
              ),
            ),
            SectionHeader(
              'Danışman onayı bekleyen talepler',
              icon: Icons.pending_actions,
              trailing: Text('${requests.length}'),
            ),
            if (requests.isEmpty)
              const Card(
                child: ListTile(title: Text('Bekleyen talep yok.')),
              ),
            for (final e in requests)
              Card(
                margin: const EdgeInsets.only(bottom: 6),
                child: ListTile(
                  leading: Icon(e.status == EnrollmentStatus.ekleTalebi
                      ? Icons.add_circle_outline
                      : Icons.remove_circle_outline),
                  title: Text(
                    '${data.users[e.studentId]?.name ?? ''} — '
                    '${data.courses[e.courseId]?.fullName ?? ''}',
                  ),
                  subtitle: Text(
                    '${e.status.label} • Danışman: '
                    '${data.users[data.users[e.studentId]?.advisorId]?.displayName ?? '—'}',
                  ),
                ),
              ),
            SectionHeader(
              'Kontenjan nedeniyle alınamayan dersler',
              icon: Icons.block,
              trailing: Text('${rejected.length}'),
            ),
            if (rejected.isEmpty)
              const Card(child: ListTile(title: Text('Kayıt yok.'))),
            for (final e in rejected)
              Card(
                margin: const EdgeInsets.only(bottom: 6),
                child: ListTile(
                  leading: const Icon(Icons.person_off_outlined),
                  title: Text(data.users[e.studentId]?.name ?? ''),
                  subtitle: Text(
                    '${data.courses[e.courseId]?.fullName ?? ''} • '
                    '${e.statusNote ?? ''}',
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// Not giriş dönemi kartı (akademik takvime göre Öğrenci İşleri açar).
class _GradePhaseCard extends StatelessWidget {
  const _GradePhaseCard({
    required this.settings,
    required this.onPhase,
    required this.onFinalRule,
    required this.onTermStart,
  });

  final SystemSettings settings;
  final ValueChanged<GradeEntryPhase> onPhase;
  final ValueChanged<bool> onFinalRule;
  final VoidCallback onTermStart;

  @override
  Widget build(BuildContext context) {
    final s = settings;
    final start = DateTime.tryParse(s.termStart);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Not giriş dönemi', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 12),
            ChoiceSegments<GradeEntryPhase>(
              options: const [
                (GradeEntryPhase.kapali, Icons.lock_outline, 'Kapalı'),
                (GradeEntryPhase.yilIci, Icons.edit_note, 'Yıl içi'),
                (GradeEntryPhase.donemSonu, Icons.flag_outlined, 'Final'),
                (GradeEntryPhase.butunleme, Icons.replay, 'Bütünleme'),
              ],
              selected: s.gradePhase,
              onChanged: onPhase,
            ),
            const SizedBox(height: 8),
            Text(
              switch (s.gradePhase) {
                GradeEntryPhase.kapali => 'Hiçbir not girilemez.',
                GradeEntryPhase.yilIci =>
                  'Ara sınav, ödev, proje ve quiz notları girilip ilan edilir.',
                GradeEntryPhase.donemSonu =>
                  'Final notları girilir (yıl içi notları ilan edilmiş derslerde); '
                      'hocalar dersi sonuçlandırır.',
                GradeEntryPhase.butunleme =>
                  'Sonuçlandırılmış derslerde bütünleme notu girilir; final '
                      'notunun yerine geçer.',
              },
              style: Theme.of(context).textTheme.bodySmall,
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: s.enforceFinalWeight,
              onChanged: onFinalRule,
              title: const Text('Finalin katkısı %40-%60 arasında olsun'),
              subtitle: const Text('İMÜ Lisans Eğitim-Öğretim ve Sınav Yönetmeliği'),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.event),
              title: Text('Dönem başlangıcı: '
                  '${start == null ? s.termStart : Helpers.formatDate(start)}'),
              subtitle: const Text('Kayıt dondurma başvurusu ilk iki hafta içinde '
                  'yapılır; yoklama bu tarihten önce girilemez.'),
              trailing: IconButton(
                tooltip: 'Değiştir',
                onPressed: onTermStart,
                icon: const Icon(Icons.edit_calendar),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
