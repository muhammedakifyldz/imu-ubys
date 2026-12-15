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

class _SurveyData {
  _SurveyData(this.snapshot, this.questions, this.done);
  final StudentSnapshot snapshot;
  final List<String> questions;
  final Set<String> done;
}

class _SurveysPageState extends State<SurveysPage> {
  late final IDataService _service = context.read<IDataService>();

  /// Sorular ve "doldurdum" bilgisi veritabanından gelir; cevaplar sunucuda
  /// ANONİM saklanır (öğrenciyle eşleştirilmez).
  late Future<_SurveyData> _future = _load();

  Future<_SurveyData> _load() async => _SurveyData(
        await StudentSnapshot.load(_service, widget.user),
        await _service.getSurveyQuestions(),
        (await _service.getCompletedSurveys(widget.user.id)).toSet(),
      );

  Future<void> _fill(Course c, List<String> questions) async {
    final answers = List<int>.filled(questions.length, 0);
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
                  for (var i = 0; i < questions.length; i++) ...[
                    const SizedBox(height: 12),
                    Text('${i + 1}. ${questions[i]}'),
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
    final saved = await runGuarded(
      context,
      () => _service.submitSurvey(c.id, answers),
      success: 'Teşekkürler! Anketiniz anonim olarak kaydedildi.',
    );
    if (saved && mounted) setState(() => _future = _load());
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<_SurveyData>(
      future: _future,
      builder: (context, snapshot) {
        final state = buildAsyncState(snapshot);
        if (state != null) return state;
        final data = snapshot.requireData;
        final courses = data.snapshot.activeCourses;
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
                  trailing: data.done.contains(c.id)
                      ? const Tag('Dolduruldu', color: Colors.green, icon: Icons.check)
                      : FilledButton.tonal(
                          onPressed: data.questions.isEmpty
                              ? null
                              : () => _fill(c, data.questions),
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

Color _requestColor(RequestStatus s) => switch (s) {
      RequestStatus.beklemede => Colors.orange,
      RequestStatus.onaylandi => Colors.green,
      RequestStatus.hazirlandi => Colors.green,
      RequestStatus.reddedildi => Colors.red,
    };

/// Öğrencinin bir türdeki talepleri ve durumları (Öğrenci İşleri'nin kararı).
class _MyRequests extends StatelessWidget {
  const _MyRequests({
    required this.requests,
    required this.title,
    this.onOpen,
  });

  final List<StudentRequest> requests;
  final String title;
  final ValueChanged<StudentRequest>? onOpen;

  @override
  Widget build(BuildContext context) {
    if (requests.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(title, icon: Icons.history),
        for (final r in requests)
          Card(
            margin: const EdgeInsets.only(bottom: 6),
            child: ListTile(
              onTap: onOpen == null || r.status != RequestStatus.hazirlandi
                  ? null
                  : () => onOpen!(r),
              title: Text(r.subject),
              subtitle: Text([
                Helpers.formatDate(DateTime.parse(r.createdAt)),
                if (r.code != null) 'Doğrulama kodu: ${r.code}',
                if (r.decisionNote.isNotEmpty) 'Açıklama: ${r.decisionNote}',
              ].join('\n')),
              trailing: Tag(r.status.label, color: _requestColor(r.status)),
            ),
          ),
      ],
    );
  }
}

/// Staj / ÇAP-yandal / Erasmus başvurusu: Öğrenci İşleri'ne kaydedilir,
/// sonuç bildirim olarak gelir.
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
  late Future<List<StudentRequest>> _future = _load();

  Future<List<StudentRequest>> _load() async =>
      (await context.read<IDataService>().getStudentRequests(studentId: widget.user.id))
          .where((r) => r.kind == widget.kind)
          .toList();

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
                    '2.50 olmalıdır (başvuruda otomatik kontrol edilir).',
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
    final ok = await runGuarded(
      context,
      () => context.read<IDataService>().submitStudentRequest(StudentRequest(
            id: '',
            studentId: widget.user.id,
            kind: widget.kind,
            subject: _choice,
            details: '${cfg.aLabel}: ${_a.text.trim()}\n'
                '${cfg.bLabel}: ${_b.text.trim()}',
          )),
      success: 'Başvurunuz Öğrenci İşleri\'ne iletildi.',
    );
    if (!ok || !mounted) return;
    _a.clear();
    _b.clear();
    setState(() {
      _choice = '';
      _future = _load();
    });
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
          decoration: InputDecoration(labelText: cfg.aLabel),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _b,
          decoration: InputDecoration(labelText: cfg.bLabel),
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: _submit,
          icon: const Icon(Icons.send),
          label: const Text('Başvur'),
        ),
        const SizedBox(height: 8),
        FutureBuilder<List<StudentRequest>>(
          future: _future,
          builder: (context, snapshot) =>
              buildAsyncState(snapshot) ??
              _MyRequests(requests: snapshot.requireData, title: 'Başvurularım'),
        ),
      ],
    );
  }
}

/// Belge talebi: öğrenci belgesi anında doğrulama kodlu üretilir; onaylı
/// transkript, askerlik ve disiplin belgesini Öğrenci İşleri hazırlar.
class DocumentRequestPage extends StatefulWidget {
  const DocumentRequestPage({super.key, required this.user});

  final User user;

  @override
  State<DocumentRequestPage> createState() => _DocumentRequestPageState();
}

class _DocumentRequestPageState extends State<DocumentRequestPage> {
  static const _docs = {
    StudentRequest.instantDocument: Icons.badge_outlined,
    'Transkript (onaylı)': Icons.description_outlined,
    'Askerlik Durum Belgesi': Icons.shield_outlined,
    'Disiplin Belgesi': Icons.gavel_outlined,
  };

  late Future<List<StudentRequest>> _future = _load();

  Future<List<StudentRequest>> _load() async =>
      (await context.read<IDataService>().getStudentRequests(studentId: widget.user.id))
          .where((r) => r.kind == 'belge')
          .toList();

  Future<void> _request(String doc) async {
    StudentRequest? created;
    final ok = await runGuarded(context, () async {
      created = await context.read<IDataService>().submitStudentRequest(
            StudentRequest(id: '', studentId: widget.user.id, kind: 'belge', subject: doc),
          );
    });
    if (!ok || !mounted) return;
    setState(() => _future = _load());
    final r = created!;
    if (r.status == RequestStatus.hazirlandi) {
      await _show(r);
    } else {
      showMessage(context, '$doc talebiniz Öğrenci İşleri\'ne iletildi; '
          'hazırlanınca bildirim alacaksınız.');
    }
  }

  Future<void> _show(StudentRequest r) {
    final user = widget.user;
    return showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(r.subject),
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
              Text('Tarih: ${Helpers.formatDate(DateTime.parse(r.decidedAt ?? r.createdAt))}'),
              Text('Doğrulama kodu: ${r.code ?? '-'}'),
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
              subtitle: Text(d.key == StudentRequest.instantDocument
                  ? 'Anında, doğrulama kodlu'
                  : 'Öğrenci İşleri hazırlar'),
              trailing: FilledButton.tonal(
                onPressed: () => _request(d.key),
                child: const Text('Talep et'),
              ),
            ),
          ),
        FutureBuilder<List<StudentRequest>>(
          future: _future,
          builder: (context, snapshot) =>
              buildAsyncState(snapshot) ??
              _MyRequests(
                requests: snapshot.requireData,
                title: 'Belge taleplerim',
                onOpen: _show,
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
