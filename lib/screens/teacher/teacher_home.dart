import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../models/app_models.dart';
import '../../services/data_service.dart';
import '../../widgets/role_shell.dart';
import '../common/academic_calendar_page.dart';
import '../common/announcements_page.dart';
import '../common/catalog_page.dart';
import '../common/exam_schedule_page.dart';
import '../common/messages_page.dart';
import '../common/petitions_page.dart';
import '../common/portal_home.dart';
import '../common/today_card.dart';
import 'advising_page.dart';
import 'attendance_page.dart';
import 'gradebook_page.dart';
import 'stats_page.dart';
import 'syllabus_page.dart';
import 'teacher_exams_page.dart';

/// Akademisyen paneli.
class TeacherHome extends StatelessWidget {
  const TeacherHome({super.key, required this.user});

  final User user;

  @override
  Widget build(BuildContext context) {
    const dersIslemleri = 'Ders İşlemleri';
    const olcme = 'Ölçme Değerlendirme';
    const iletisim = 'İletişim';
    return RoleShell(
      user: user,
      bottomNav: const ['portal', 'notlar', 'yoklama', 'mesajlar'],
      destinations: [
        ShellDestination(
          id: 'portal',
          icon: Icons.home_outlined,
          label: 'Ana Sayfa',
          shortLabel: 'Ana Sayfa',
          builder: (_) => PortalHome(
            user: user,
            summary: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _TeacherAlerts(user: user),
                const SizedBox(height: 14),
                TodayClassesCard(user: user),
              ],
            ),
            defaultShortcuts: const [
              'notlar', 'yoklama', 'danisman', 'basvurular', 'sinavprogrami',
              'istatistik', 'izlence', 'duyurular', //
            ],
          ),
        ),
        ShellDestination(
          id: 'takvim',
          icon: Icons.event_note,
          label: 'Akademik Takvim',
          builder: (_) => const AcademicCalendarPage(),
        ),
        ShellDestination(
          id: 'notlar',
          icon: Icons.grading,
          label: 'Not Girişi',
          shortLabel: 'Notlar',
          group: dersIslemleri,
          builder: (_) => GradebookPage(user: user),
        ),
        ShellDestination(
          id: 'yoklama',
          icon: Icons.fact_check_outlined,
          label: 'Yoklama',
          shortLabel: 'Yoklama',
          group: dersIslemleri,
          builder: (_) => AttendancePage(user: user),
        ),
        ShellDestination(
          id: 'danisman',
          icon: Icons.supervisor_account_outlined,
          label: 'Danışmanlık (Kayıt Onayı)',
          shortLabel: 'Danışmanlık',
          group: dersIslemleri,
          builder: (_) => AdvisingPage(user: user),
        ),
        ShellDestination(
          id: 'izlence',
          icon: Icons.menu_book_outlined,
          label: 'Ders İzlencesi ve Ofis Saatleri',
          shortLabel: 'İzlence',
          group: dersIslemleri,
          builder: (_) => SyllabusPage(user: user),
        ),
        ShellDestination(
          id: 'katalog',
          icon: Icons.account_tree_outlined,
          label: 'Eğitim Kataloğu',
          group: dersIslemleri,
          builder: (_) => const CatalogPage(),
        ),
        ShellDestination(
          id: 'basvurular',
          icon: Icons.report_outlined,
          label: 'Not İtirazları / Başvurular',
          shortLabel: 'İtirazlar',
          group: olcme,
          builder: (_) => PetitionsPage(user: user),
        ),
        ShellDestination(
          id: 'sinavprogrami',
          icon: Icons.event_available_outlined,
          label: 'Sınav Programı',
          group: olcme,
          builder: (_) => ExamSchedulePage(user: user),
        ),
        ShellDestination(
          id: 'sinav',
          icon: Icons.quiz_outlined,
          label: 'Online Sınav',
          group: olcme,
          builder: (_) => TeacherExamsPage(user: user),
        ),
        ShellDestination(
          id: 'istatistik',
          icon: Icons.insights_outlined,
          label: 'İstatistik Paneli',
          shortLabel: 'İstatistik',
          group: olcme,
          builder: (_) => StatsPage(user: user),
        ),
        ShellDestination(
          id: 'duyurular',
          icon: Icons.campaign_outlined,
          label: 'Duyurular',
          group: iletisim,
          builder: (_) => AnnouncementsPage(user: user),
        ),
        ShellDestination(
          id: 'mesajlar',
          icon: Icons.chat_bubble_outline,
          label: 'Mesajlar',
          shortLabel: 'Mesajlar',
          group: iletisim,
          builder: (_) => MessagesPage(user: user),
        ),
      ],
    );
  }
}

/// Akademisyenin ana sayfadaki yapılacakları: incelenecek itirazlar,
/// danışman onayı bekleyen kayıtlar ve ekle-bırak talepleri.
class _TeacherAlerts extends StatefulWidget {
  const _TeacherAlerts({required this.user});

  final User user;

  @override
  State<_TeacherAlerts> createState() => _TeacherAlertsState();
}

class _TeacherAlertsState extends State<_TeacherAlerts> {
  late final Future<List<AlertItem>> _future = _load();

  Future<List<AlertItem>> _load() async {
    final service = context.read<IDataService>();
    final me = widget.user.id;
    final settings = await service.getSettings();
    final objections = (await service.getPetitions())
        .where((p) =>
            p.type == PetitionType.notItiraz && p.status == PetitionStatus.hocaInceliyor)
        .length;
    final advisees = (await service.getUsers(role: UserRole.ogrenci))
        .where((u) => u.advisorId == me)
        .map((u) => u.id)
        .toSet();
    final waiting = (await service.getRegistrations())
        .where((r) =>
            advisees.contains(r.studentId) &&
            r.stage == RegistrationStage.danismanOnayinda)
        .length;
    final requests = (await service.getEnrollments())
        .where((e) =>
            advisees.contains(e.studentId) &&
            (e.status == EnrollmentStatus.ekleTalebi ||
                e.status == EnrollmentStatus.birakTalebi))
        .length;
    return [
      AlertItem(Icons.edit_note, const Color(0xFF007799),
          'Not giriş dönemi: ${settings.gradePhase.label}', 'notlar'),
      if (objections > 0)
        AlertItem(Icons.report_outlined, Colors.deepOrange,
            '$objections not itirazı incelemenizi bekliyor', 'basvurular'),
      if (waiting > 0)
        AlertItem(Icons.how_to_reg_outlined, Colors.red,
            '$waiting ders kaydı danışman onayınızı bekliyor', 'danisman'),
      if (requests > 0)
        AlertItem(Icons.swap_horiz, Colors.orange,
            '$requests ekle-bırak talebi onay bekliyor', 'danisman'),
    ];
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<AlertItem>>(
      future: _future,
      builder: (context, snapshot) {
        if (!snapshot.hasData) return const LinearProgressIndicator();
        return AlertsCard(items: snapshot.requireData);
      },
    );
  }
}
