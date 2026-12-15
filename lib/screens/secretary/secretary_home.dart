import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../models/app_models.dart';
import '../../services/data_service.dart';
import '../../widgets/role_shell.dart';
import '../common/academic_calendar_page.dart';
import '../common/announcements_page.dart';
import '../common/catalog_page.dart';
import '../common/email_inbox_screen.dart';
import '../common/exam_schedule_page.dart';
import '../common/petitions_page.dart';
import '../common/portal_home.dart';
import 'audit_log_page.dart';
import 'classrooms_page.dart';
import 'course_planning_page.dart';
import 'credentials_page.dart';
import 'graduation_page.dart';
import 'registration_page.dart';
import 'staff_page.dart';
import 'student_assignment_page.dart';
import 'student_requests_page.dart';

/// Sekreter (Öğrenci İşleri) paneli. Süreç buradan başlar:
/// öğrenci kaydı + giriş bilgisi gönderimi -> derslik/kontenjan ->
/// ders planlama -> kayıt dönemi ve yerleştirme.
class SecretaryHome extends StatelessWidget {
  const SecretaryHome({super.key, required this.user});

  final User user;

  @override
  Widget build(BuildContext context) {
    const ogrenciIsleri = 'Öğrenci İşleri';
    const planlama = 'Ders Planlama';
    const sinav = 'Takvim, Sınav ve Mezuniyet';
    const iletisim = 'İletişim';
    const sistem = 'Sistem';
    return RoleShell(
      user: user,
      showInbox: false,
      bottomNav: const ['portal', 'giris', 'talepler', 'atama'],
      destinations: [
        // İlk açılan ekran: öğrencilerin giriş bilgileri.
        ShellDestination(
          id: 'giris',
          icon: Icons.key,
          label: 'Öğrenciler ve Giriş Bilgileri',
          shortLabel: 'Öğrenciler',
          group: ogrenciIsleri,
          builder: (_) => CredentialsPage(user: user),
        ),
        ShellDestination(
          id: 'portal',
          icon: Icons.home_outlined,
          label: 'Ana Sayfa',
          shortLabel: 'Ana Sayfa',
          builder: (_) => PortalHome(
            user: user,
            summary: _SecretaryAlerts(user: user),
            defaultShortcuts: const [
              'giris', 'akademisyen', 'talepler', 'atama', 'planlama',
              'sinavprogrami', 'takvim', 'duyurular', //
            ],
          ),
        ),
        ShellDestination(
          id: 'kayit',
          icon: Icons.how_to_reg_outlined,
          label: 'Kayıt Dönemi ve Yerleştirme',
          shortLabel: 'Kayıt',
          group: ogrenciIsleri,
          builder: (_) => const RegistrationPage(),
        ),
        ShellDestination(
          id: 'talepler',
          icon: Icons.inbox_outlined,
          label: 'Öğrenci Talepleri',
          shortLabel: 'Talepler',
          group: ogrenciIsleri,
          builder: (_) => const StudentRequestsPage(),
        ),
        ShellDestination(
          id: 'atama',
          icon: Icons.assignment_ind_outlined,
          label: 'Ders & Danışman Atama',
          shortLabel: 'Atama',
          group: ogrenciIsleri,
          builder: (_) => const StudentAssignmentPage(),
        ),
        ShellDestination(
          id: 'basvurular',
          icon: Icons.gavel_outlined,
          label: 'Başvurular (Yönetim Kurulu)',
          shortLabel: 'Başvurular',
          group: ogrenciIsleri,
          builder: (_) => PetitionsPage(user: user),
        ),
        ShellDestination(
          id: 'sinavprogrami',
          icon: Icons.event_available_outlined,
          label: 'Sınav Programı',
          shortLabel: 'Sınavlar',
          group: sinav,
          builder: (_) => ExamSchedulePage(user: user),
        ),
        ShellDestination(
          id: 'mezuniyet',
          icon: Icons.school_outlined,
          label: 'Mezuniyet Kontrolü',
          shortLabel: 'Mezuniyet',
          group: sinav,
          builder: (_) => const GraduationPage(),
        ),
        ShellDestination(
          id: 'kontenjan',
          icon: Icons.meeting_room_outlined,
          label: 'Derslik & Kontenjan',
          shortLabel: 'Derslikler',
          group: planlama,
          builder: (_) => const ClassroomsPage(),
        ),
        ShellDestination(
          id: 'planlama',
          icon: Icons.calendar_month_outlined,
          label: 'Ders - Hoca - Derslik Atama',
          shortLabel: 'Ders Planı',
          group: planlama,
          builder: (_) => const CoursePlanningPage(),
        ),
        ShellDestination(
          id: 'akademisyen',
          icon: Icons.badge_outlined,
          label: 'Akademisyenler',
          group: planlama,
          builder: (_) => StaffPage(user: user),
        ),
        ShellDestination(
          id: 'katalog',
          icon: Icons.account_tree_outlined,
          label: 'Eğitim Kataloğu',
          group: planlama,
          builder: (_) => const CatalogPage(),
        ),
        ShellDestination(
          id: 'takvim',
          icon: Icons.event_note,
          label: 'Akademik Takvim',
          group: sinav,
          builder: (_) => const AcademicCalendarPage(canEdit: true),
        ),
        ShellDestination(
          id: 'duyurular',
          icon: Icons.campaign_outlined,
          label: 'Duyurular',
          group: iletisim,
          builder: (_) => AnnouncementsPage(user: user),
        ),
        ShellDestination(
          id: 'eposta',
          icon: Icons.outgoing_mail,
          label: 'E-posta Kayıtları',
          group: iletisim,
          builder: (_) => EmailList(user: user),
        ),
        ShellDestination(
          id: 'islemkaydi',
          icon: Icons.policy_outlined,
          label: 'İşlem Kayıtları (Log)',
          shortLabel: 'İşlem Kaydı',
          group: sistem,
          builder: (_) => const AuditLogPage(),
        ),
      ],
    );
  }
}

/// Öğrenci İşleri'nin ana sayfadaki yapılacakları.
class _SecretaryAlerts extends StatefulWidget {
  const _SecretaryAlerts({required this.user});

  final User user;

  @override
  State<_SecretaryAlerts> createState() => _SecretaryAlertsState();
}

class _SecretaryAlertsState extends State<_SecretaryAlerts> {
  late final Future<List<AlertItem>> _future = _load();

  Future<List<AlertItem>> _load() async {
    final service = context.read<IDataService>();
    final settings = await service.getSettings();
    final decisions = (await service.getPetitions())
        .where((p) => p.status == PetitionStatus.beklemede)
        .length;
    final requests = (await service.getStudentRequests())
        .where((r) => r.status.isOpen)
        .length;
    final students = await service.getUsers(role: UserRole.ogrenci);
    final noCredentials = students
        .where((s) => s.credentialsSentAt == null)
        .length;
    final locked = (await service.getUsers()).where((u) => u.isLocked).length;
    return [
      AlertItem(
        Icons.event_note,
        const Color(0xFF007799),
        'Kayıt: ${settings.phase.label} • Not girişi: ${settings.gradePhase.short}',
        'kayit',
      ),
      if (requests > 0)
        AlertItem(
          Icons.inbox_outlined,
          Colors.indigo,
          '$requests öğrenci talebi (staj, belge, Erasmus...) bekliyor',
          'talepler',
        ),
      if (decisions > 0)
        AlertItem(
          Icons.gavel_outlined,
          Colors.deepOrange,
          '$decisions başvuru Yönetim Kurulu kararı bekliyor',
          'basvurular',
        ),
      if (noCredentials > 0)
        AlertItem(
          Icons.key_outlined,
          Colors.orange,
          '$noCredentials öğrenciye giriş bilgisi gönderilmedi',
          'giris',
        ),
      if (locked > 0)
        AlertItem(
          Icons.lock_outline,
          Colors.red,
          '$locked hesap kilitli',
          'giris',
        ),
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
