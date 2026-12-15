import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../models/app_models.dart';
import '../../services/data_service.dart';
import '../../utils/helpers.dart';
import '../../utils/registration_rules.dart';
import '../../widgets/common_widgets.dart';
import '../../widgets/role_shell.dart';
import '../common/profile_page.dart';
import '../common/academic_calendar_page.dart';
import '../common/announcements_page.dart';
import '../common/catalog_page.dart';
import '../common/exam_schedule_page.dart';
import '../common/messages_page.dart';
import '../common/petitions_page.dart';
import '../common/portal_home.dart';
import '../common/today_card.dart';
import 'card_page.dart';
import 'course_selection_page.dart';
import 'my_courses_page.dart';
import 'obs_hub_page.dart';
import 'schedule_page.dart';
import 'student_attendance_page.dart';
import 'student_exams_page.dart';
import 'student_services_pages.dart';
import 'student_snapshot.dart';
import 'transcript_page.dart';

/// Öğrenci paneli — İMÜ ÜBYS menü yapısına benzer.
class StudentHome extends StatelessWidget {
  const StudentHome({super.key, required this.user});

  final User user;

  @override
  Widget build(BuildContext context) {
    const obs = 'Öğrenci Bilgi Sistemi';
    const olcme = 'Ölçme Değerlendirme';
    const sks = 'SKS İşlemleri';
    const staj = 'Staj';
    const basvuru = 'Başvuru İşlemleri';
    ShellDestination d(String id, IconData icon, String label, String? group,
            WidgetBuilder builder, {String? short}) =>
        ShellDestination(
          id: id,
          icon: icon,
          label: label,
          group: group,
          builder: builder,
          shortLabel: short,
        );
    return RoleShell(
      user: user,
      bottomNav: const ['portal', 'derslerim', 'program', 'mesajlar'],
      destinations: [
        d('portal', Icons.home_outlined, 'Ana Sayfa', null,
            short: 'Ana Sayfa',
            (_) => PortalHome(
                  user: user,
                  summary: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _StudentAlerts(user: user),
                      const SizedBox(height: 14),
                      TodayClassesCard(user: user),
                    ],
                  ),
                  defaultShortcuts: const [
                    'obs', 'derslerim', 'program', 'sinavprogrami', 'devamsizlik',
                    'transkript', 'basvurular', 'kart', //
                  ],
                )),
        d('takvim', Icons.event_note, 'Akademik Takvim', null,
            (_) => const AcademicCalendarPage()),
        d('duyurular', Icons.campaign_outlined, 'Duyurular', null,
            (_) => AnnouncementsPage(user: user)),
        d('mesajlar', Icons.chat_bubble_outline, 'Mesajlar', null,
            short: 'Mesajlar', (_) => MessagesPage(user: user)),
        d('profil', Icons.account_circle_outlined, 'Profilim', obs,
            short: 'Profil', (_) => const ProfilePage()),
        d('obs', Icons.dashboard_outlined, 'Öğrenci Bilgi Ekranı', obs,
            short: 'ÖBS',
            (_) => ObsHubPage(user: user)),
        d('secim', Icons.sync, 'Ders İşlemleri (Ders Seçimi)', obs,
            (_) => CourseSelectionPage(user: user)),
        d('derslerim', Icons.menu_book, 'Derslerim ve Notlar', obs,
            short: 'Derslerim', (_) => MyCoursesPage(user: user)),
        d('program', Icons.calendar_view_week, 'Haftalık Ders Programı', obs,
            short: 'Program', (_) => SchedulePage(user: user)),
        d('devamsizlik', Icons.fact_check_outlined, 'Devamsızlık', obs,
            short: 'Devamsızlık',
            (_) => StudentAttendancePage(user: user)),
        d('transkript', Icons.description_outlined, 'Transkript', obs,
            short: 'Transkript',
            (_) => TranscriptPage(user: user)),
        d('katalog', Icons.account_tree_outlined, 'Eğitim Kataloğu', obs,
            (_) => const CatalogPage()),
        d('diploma', Icons.workspace_premium_outlined, 'Diploma Kontrol', obs,
            (_) => DiplomaCheckPage(user: user)),
        d('anket', Icons.list_alt, 'Anketler', obs, (_) => SurveysPage(user: user)),
        d('canli', Icons.laptop, 'Canlı Derslerim', obs,
            (_) => LiveClassesPage(user: user)),
        d('belge', Icons.file_present_outlined, 'Belge Talebi', obs,
            (_) => DocumentRequestPage(user: user)),
        d('sinavlar', Icons.quiz_outlined, 'Sınavlarım (Online)', olcme,
            (_) => StudentExamsPage(user: user)),
        d('sinavprogrami', Icons.event_available_outlined, 'Sınav Programı', olcme,
            short: 'Sınavlar',
            (_) => ExamSchedulePage(user: user)),
        d('basvurular', Icons.assignment_late_outlined,
            'Dilekçe / Başvurularım', basvuru,
            short: 'Dilekçeler',
            (_) => PetitionsPage(user: user)),
        d('kart', Icons.credit_card, 'Kartım & Yemekhane', sks,
            short: 'Kart & Yemek',
            (_) => CardPage(user: user)),
        d('staj', Icons.work_outline, 'Staj Başvurusu', staj,
            (_) => ApplicationPage(user: user, kind: 'staj')),
        d('cap', Icons.share, 'ÇAP / YANDAL Başvurusu', basvuru,
            (_) => ApplicationPage(user: user, kind: 'cap')),
        d('erasmus', Icons.flight_takeoff, 'Erasmus Başvurusu', basvuru,
            (_) => ApplicationPage(user: user, kind: 'erasmus')),
      ],
    );
  }
}

/// Ana portalda öğrenciye özel uyarılar: kayıt dönemi, alınamayan ders,
/// alttan zorunlu ders, devamsızlık sınırı, düşük kart bakiyesi.
class _StudentAlerts extends StatefulWidget {
  const _StudentAlerts({required this.user});

  final User user;

  @override
  State<_StudentAlerts> createState() => _StudentAlertsState();
}

class _StudentAlertsState extends State<_StudentAlerts> {
  late final Future<StudentSnapshot> _future =
      StudentSnapshot.load(context.read<IDataService>(), widget.user);

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<StudentSnapshot>(
      future: _future,
      builder: (context, snapshot) {
        if (!snapshot.hasData) return const LinearProgressIndicator();
        final snap = snapshot.requireData;
        final alerts = <AlertItem>[];
        if (snap.settings.phase != RegistrationPhase.kapali) {
          alerts.add(AlertItem(Icons.event_available, const Color(0xFF007799),
              '${snap.settings.phase.label} açık', 'secim'));
        }
        for (final e in snap.current.where((e) => e.status == EnrollmentStatus.reddedildi)) {
          alerts.add(AlertItem(Icons.block, Colors.red,
              'Alınamadı: ${snap.courses[e.courseId]?.code} (${e.statusNote ?? ''})',
              'secim'));
        }
        final chosen = snap.current
            .where((e) => e.status.isActive || e.status.isPending)
            .map((e) => e.courseId)
            .toSet();
        for (final id in RegistrationRules.failedCourseIds(snap.enrollments)) {
          if (!chosen.contains(id) && snap.courses.containsKey(id)) {
            alerts.add(AlertItem(Icons.replay, Colors.red,
                'Alttan zorunlu: ${snap.courses[id]!.code} seçilmeli', 'secim'));
          }
        }
        for (final c in snap.activeCourses) {
          final a = snap.absences(c.id);
          final limit = Helpers.maxAbsenceFor(c.practical);
          if (a >= limit) {
            alerts.add(AlertItem(Icons.warning_amber, Colors.orange,
                '${c.code}: $a hafta devamsızlık '
                '${a > limit ? '(sınır aşıldı)' : '(sınırda)'}',
                'devamsizlik'));
          }
        }
        if (snap.student.cardBalance < snap.settings.mealPrice) {
          alerts.add(AlertItem(Icons.account_balance_wallet_outlined, Colors.orange,
              'Kart bakiyesi düşük: ${Helpers.money(snap.student.cardBalance)}',
              'kart'));
        }
        final gano = snap.hasHistory ? snap.gano.toStringAsFixed(2) : '-';
        return AlertsCard(
          items: alerts,
          trailing: Tag('GANO $gano', color: Theme.of(context).colorScheme.secondary),
          emptyText: 'Her şey yolunda, bekleyen bir işiniz yok.',
        );
      },
    );
  }
}
