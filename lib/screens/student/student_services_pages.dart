import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../models/app_models.dart';
import '../../services/data_service.dart';
import '../../utils/grade_calculator.dart';
import '../../utils/graduation.dart';
import '../../utils/helpers.dart';
import '../../widgets/common_widgets.dart';
import 'student_snapshot.dart';

/// Öğrenciye başvuru/talep onayı e-postası gönderir (E-posta kutusunda görünür).
Future<void> _confirmationMail(
  BuildContext context,
  User user,
  String subject,
  String body,
) {
  return context.read<IDataService>().sendEmails([
    EmailMessage(
      id: Helpers.newId('mail'),
      toUserId: user.id,
      toAddress: user.email,
      fromName: 'İMÜ ÜBYS',
      subject: subject,
      body: body,
      category: 'basvuru',
      createdAt: DateTime.now().toIso8601String(),
    ),
  ]);
}

// =====================================================================
// Diploma Kontrol
// =====================================================================

/// Mezuniyet şartlarının kontrolü: 240 AKTS, GANO >= 2.00, FF/GR/DZ yok.
class DiplomaCheckPage extends StatelessWidget {
  const DiplomaCheckPage({super.key, required this.user});

  final User user;
  static const int requiredEcts = 240;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<StudentSnapshot>(
      future: StudentSnapshot.load(context.read<IDataService>(), user),
      builder: (context, snapshot) {
        final state = buildAsyncState(snapshot);
        if (state != null) return state;
        final snap = snapshot.requireData;
        // İMÜ: tekrar edilen derste son not geçerli; DC/DD yalnızca AGNO
        // 1,80'in üzerindeyse geçer sayılır (GraduationCheck).
        final check = GraduationCheck.of(snap.history, snap.courses);
        final passedIds = snap.history
            .where((e) => GradeCalculator.isPassing(e.letterGrade))
            .map((e) => e.courseId)
            .toSet();
        final ects = check.completedEcts;
        final mandatory = snap.courses.values.where((c) => c.type == 'Zorunlu').toList()
          ..sort((a, b) => a.code.compareTo(b.code));

        Widget rule(String title, bool ok, String detail) => Card(
              margin: const EdgeInsets.only(bottom: 6),
              child: ListTile(
                leading: Icon(ok ? Icons.check_circle : Icons.cancel,
                    color: ok ? Colors.green : Colors.red),
                title: Text(title),
                subtitle: Text(detail),
              ),
            );

        return PageBody(
          maxWidth: 820,
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Tamamlanan AKTS: $ects / $requiredEcts',
                        style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: 8),
                    LinearProgressIndicator(
                      value: ects / requiredEcts,
                      minHeight: 10,
                      borderRadius: BorderRadius.circular(6),
                    ),
                  ],
                ),
              ),
            ),
            const SectionHeader('Mezuniyet şartları', icon: Icons.workspace_premium),
            rule('240 AKTS tamamlanmalı', ects >= requiredEcts,
                '${max(0, requiredEcts - ects)} AKTS eksik'),
            rule('GANO en az 2.00 olmalı', snap.gano >= 2,
                'GANO: ${snap.gano.toStringAsFixed(2)}'),
            rule('Başarısız (FF/GR/DZ) ders kalmamalı', check.failedCodes.isEmpty,
                check.failedCodes.isEmpty
                    ? 'Başarısız ders yok'
                    : check.failedCodes.join(', ')),
            if (check.honor != null)
              rule(check.honor!, true, 'AGNO 3,00-3,49 onur; 3,50 ve üzeri yüksek onur'),
            const SectionHeader('Zorunlu dersler', icon: Icons.checklist),
            for (final c in mandatory)
              ListTile(
                dense: true,
                leading: Icon(
                  passedIds.contains(c.id)
                      ? Icons.check_box
                      : snap.active.any((e) => e.courseId == c.id)
                          ? Icons.timelapse
                          : Icons.check_box_outline_blank,
                  color: passedIds.contains(c.id) ? Colors.green : null,
                ),
                title: Text(c.fullName),
                trailing: Text(passedIds.contains(c.id)
                    ? 'Tamamlandı'
                    : snap.active.any((e) => e.courseId == c.id)
                        ? 'Alıyor'
                        : 'Alınmadı'),
              ),
          ],
        );
      },
    );
  }
}

// =====================================================================
// Anketler
// =====================================================================

/// Ders değerlendirme anketleri (dönem sonu).
class SurveysPage extends StatefulWidget {
  const SurveysPage({super.key, required this.user});

  final User user;

  @override
  State<SurveysPage> createState() => _SurveysPageState();
}

class _SurveysPageState extends State<SurveysPage> {
  /// Oturum boyunca doldurulan anketler (anonim; kişiyle eşleştirilmez).
  static final Set<String> _done = {};

  late final Future<StudentSnapshot> _future =
      StudentSnapshot.load(context.read<IDataService>(), widget.user);

  static const _questions = [
    'Dersin amacı ve içeriği dönem başında açıkça anlatıldı.',
    'Öğretim elemanı derse hazırlıklı geldi.',
    'Ders materyalleri öğrenmeme yardımcı oldu.',
    'Sınavlar ders içeriğiyle uyumluydu.',
    'Bu dersi diğer öğrencilere tavsiye ederim.',
  ];

  Future<void> _fill(Course c) async {
    final answers = List<int>.filled(_questions.length, 0);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text('${c.code} değerlendirme anketi'),
          content: SizedBox(
            width: 520,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('1 = Kesinlikle katılmıyorum, 5 = Kesinlikle katılıyorum'),
                  for (var i = 0; i < _questions.length; i++) ...[
                    const SizedBox(height: 12),
                    Text('${i + 1}. ${_questions[i]}'),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 6,
                      children: [
                        for (var v = 1; v <= 5; v++)
                          ChoiceChip(
                            label: Text('$v'),
                            selected: answers[i] == v,
                            onSelected: (_) => setLocal(() => answers[i] = v),
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Vazgeç'),
            ),
            FilledButton(
              onPressed: answers.contains(0) ? null : () => Navigator.pop(ctx, true),
              child: const Text('Gönder'),
            ),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _done.add('${widget.user.id}_${c.id}'));
    showMessage(context, 'Teşekkürler! Anketiniz anonim olarak kaydedildi.');
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<StudentSnapshot>(
      future: _future,
      builder: (context, snapshot) {
        final state = buildAsyncState(snapshot);
        if (state != null) return state;
        final courses = snapshot.requireData.activeCourses;
        return PageBody(
          maxWidth: 760,
          children: [
            const Card(
              child: ListTile(
                leading: Icon(Icons.privacy_tip_outlined),
                title: Text('Anketler anonimdir; cevaplarınız öğretim '
                    'elemanıyla kimliğiniz olmadan paylaşılır.'),
              ),
            ),
            for (final c in courses)
              Card(
                margin: const EdgeInsets.only(bottom: 6),
                child: ListTile(
                  leading: const Icon(Icons.list_alt),
                  title: Text(c.fullName),
                  subtitle: const Text('Ders değerlendirme anketi'),
                  trailing: _done.contains('${widget.user.id}_${c.id}')
                      ? const Tag('Dolduruldu', color: Colors.green, icon: Icons.check)
                      : FilledButton.tonal(
                          onPressed: () => _fill(c),
                          child: const Text('Doldur'),
                        ),
                ),
              ),
          ],
        );
      },
    );
  }
}

// =====================================================================
// Başvurular (Staj, ÇAP/YANDAL, Erasmus, Belge Talebi)
// =====================================================================

/// Basit başvuru formu: gönderince onay e-postası gelir.
class ApplicationPage extends StatefulWidget {
  const ApplicationPage({
    super.key,
    required this.user,
    required this.kind,
  });

  final User user;

  /// 'staj', 'cap', 'erasmus'
  final String kind;

  @override
  State<ApplicationPage> createState() => _ApplicationPageState();
}

class _ApplicationPageState extends State<ApplicationPage> {
  final _a = TextEditingController();
  final _b = TextEditingController();
  String _choice = '';
  bool _sent = false;

  ({String title, String info, String aLabel, String bLabel, List<String> choices})
      get _config => switch (widget.kind) {
            'staj' => (
                title: 'Staj Başvurusu',
                info: 'Bilgisayar Mühendisliği öğrencileri 2. ve 3. sınıf '
                    'sonunda toplam 40 iş günü staj yapar. Başvuru, bölüm '
                    'staj komisyonunun onayından sonra kesinleşir.',
                aLabel: 'Kurum / şirket adı',
                bLabel: 'Şehir ve başlangıç tarihi',
                choices: ['20 iş günü (Staj I)', '20 iş günü (Staj II)'],
              ),
            'cap' => (
                title: 'ÇAP / YANDAL Başvurusu',
                info: 'Çift ana dal için GANO en az 3.00, yandal için en az '
                    '2.50 olmalı ve sınıfının ilk %20\'sinde bulunmalıdır.',
                aLabel: 'Başvurulan program',
                bLabel: 'Açıklama / gerekçe',
                choices: ['Çift Ana Dal (ÇAP)', 'Yandal'],
              ),
            _ => (
                title: 'Erasmus+ Başvurusu',
                info: 'Erasmus+ öğrenim hareketliliği için GANO en az 2.20 '
                    've yabancı dil sınavı gereklidir.',
                aLabel: 'Tercih edilen üniversite',
                bLabel: 'Yabancı dil puanı',
                choices: ['Güz dönemi', 'Bahar dönemi', 'Tüm yıl'],
              ),
          };

  @override
  void dispose() {
    _a.dispose();
    _b.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final cfg = _config;
    if (_a.text.trim().isEmpty || _choice.isEmpty) {
      showMessage(context, 'Lütfen formu doldurun.', error: true);
      return;
    }
    await _confirmationMail(
      context,
      widget.user,
      '${cfg.title} alındı',
      'Sayın ${widget.user.name},\n\n${cfg.title} talebiniz alınmıştır.\n'
          'Tür: $_choice\n${cfg.aLabel}: ${_a.text.trim()}\n'
          '${cfg.bLabel}: ${_b.text.trim()}\n\n'
          'Sonuç e-posta ile bildirilecektir.',
    );
    if (!mounted) return;
    setState(() => _sent = true);
    showMessage(context, 'Başvurunuz alındı; onay e-postası gönderildi.');
  }

  @override
  Widget build(BuildContext context) {
    final cfg = _config;
    return PageBody(
      maxWidth: 680,
      children: [
        Card(
          child: ListTile(
            leading: const Icon(Icons.info_outline),
            title: Text(cfg.title),
            subtitle: Text(cfg.info),
          ),
        ),
        const SizedBox(height: 12),
        if (_sent)
          const Card(
            child: ListTile(
              leading: Icon(Icons.check_circle, color: Colors.green),
              title: Text('Başvurunuz değerlendirmeye alındı.'),
              subtitle: Text('Onay e-postası E-posta Kutusu\'nuzda.'),
            ),
          )
        else ...[
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final c in cfg.choices)
                ChoiceChip(
                  label: Text(c),
                  selected: _choice == c,
                  onSelected: (_) => setState(() => _choice = c),
                ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _a,
            decoration: InputDecoration(
              labelText: cfg.aLabel,
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _b,
            decoration: InputDecoration(
              labelText: cfg.bLabel,
            ),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _submit,
            icon: const Icon(Icons.send),
            label: const Text('Başvur'),
          ),
        ],
      ],
    );
  }
}

/// Belge talebi: öğrenci belgesi vb. anında doğrulama kodlu olarak üretilir.
class DocumentRequestPage extends StatelessWidget {
  const DocumentRequestPage({super.key, required this.user});

  final User user;

  static const _docs = {
    'Öğrenci Belgesi': Icons.badge_outlined,
    'Transkript (onaylı)': Icons.description_outlined,
    'Askerlik Durum Belgesi': Icons.shield_outlined,
    'Disiplin Belgesi': Icons.gavel_outlined,
  };

  Future<void> _request(BuildContext context, String doc) async {
    final code =
        List.generate(4, (_) => Random().nextInt(9000) + 1000).join('-');
    await _confirmationMail(
      context,
      user,
      '$doc hazır',
      '$doc belgeniz oluşturuldu.\nDoğrulama kodu: $code\n'
          '(Ders projesi — örnek belge)',
    );
    if (!context.mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(doc),
        content: SizedBox(
          width: 460,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Center(
                child: Text(
                  'T.C.\nİSTANBUL MEDENİYET ÜNİVERSİTESİ',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                '${user.studentNo} numaralı ${user.name}, Mühendislik ve Doğa '
                'Bilimleri Fakültesi Bilgisayar Mühendisliği bölümü '
                '${user.classYear}. sınıf öğrencisidir.',
              ),
              const SizedBox(height: 12),
              Text('Tarih: ${Helpers.formatDate(DateTime.now())}'),
              Text('Doğrulama kodu: $code'),
              const SizedBox(height: 8),
              const Text(
                'Ders projesi kapsamında üretilmiş örnek belgedir.',
                style: TextStyle(fontSize: 11, fontStyle: FontStyle.italic),
              ),
            ],
          ),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Kapat'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PageBody(
      maxWidth: 680,
      children: [
        for (final d in _docs.entries)
          Card(
            margin: const EdgeInsets.only(bottom: 6),
            child: ListTile(
              leading: Icon(d.value),
              title: Text(d.key),
              subtitle: const Text('e-İmzalı, doğrulama kodlu'),
              trailing: FilledButton.tonal(
                onPressed: () => _request(context, d.key),
                child: const Text('Talep et'),
              ),
            ),
          ),
      ],
    );
  }
}

// =====================================================================
// Canlı Derslerim
// =====================================================================

/// Canlı (uzaktan) ders bağlantıları: ders saatinde "Derse katıl" açılır.
class LiveClassesPage extends StatelessWidget {
  const LiveClassesPage({super.key, required this.user});

  final User user;

  static int _min(String t) =>
      int.parse(t.split(':')[0]) * 60 + int.parse(t.split(':')[1]);

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<StudentSnapshot>(
      future: StudentSnapshot.load(context.read<IDataService>(), user),
      builder: (context, snapshot) {
        final state = buildAsyncState(snapshot);
        if (state != null) return state;
        final snap = snapshot.requireData;
        final now = DateTime.now();
        final nowMin = now.hour * 60 + now.minute;
        return PageBody(
          maxWidth: 760,
          children: [
            for (final c in snap.activeCourses)
              Builder(builder: (context) {
                final live = c.day == now.weekday &&
                    nowMin >= _min(c.startTime) - 10 &&
                    nowMin <= _min(c.endTime);
                return Card(
                  margin: const EdgeInsets.only(bottom: 6),
                  child: ListTile(
                    leading: Icon(Icons.laptop,
                        color: live ? Colors.green : null),
                    title: Text(c.fullName),
                    subtitle: Text('${c.dayName} ${c.timeRange} • ${snap.teacherName(c)}'
                        '${live ? '' : '\nBağlantı ders saatinde açılır'}'),
                    isThreeLine: !live,
                    trailing: live
                        ? FilledButton.icon(
                            onPressed: () => showMessage(
                              context,
                              'Canlı ders bağlantısı açılıyor (demo).',
                            ),
                            icon: const Icon(Icons.videocam),
                            label: const Text('Katıl'),
                          )
                        : null,
                  ),
                );
              }),
          ],
        );
      },
    );
  }
}
