import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../models/app_models.dart';
import '../../services/data_service.dart';
import '../../utils/helpers.dart';
import '../../widgets/common_widgets.dart';

/// Akademik personel: hangi hoca hangi dersleri veriyor, kaç danışmanlık
/// öğrencisi var. Yeni akademisyen eklenebilir.
class StaffPage extends StatefulWidget {
  const StaffPage({super.key, required this.user});

  final User user;

  @override
  State<StaffPage> createState() => _StaffPageState();
}

class _StaffData {
  final List<User> teachers;
  final List<Course> courses;
  final List<User> students;
  _StaffData(this.teachers, this.courses, this.students);
}

class _StaffPageState extends State<StaffPage> {
  late final IDataService _service = context.read<IDataService>();
  late Future<_StaffData> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<_StaffData> _load() async => _StaffData(
    await _service.getUsers(role: UserRole.hoca),
    await _service.getCourses(),
    await _service.getUsers(role: UserRole.ogrenci),
  );

  Future<void> _add() async {
    final added = await showDialog<bool>(
      context: context,
      builder: (_) => _TeacherDialog(senderName: widget.user.name),
    );
    if (added == true && mounted) {
      showMessage(
        context,
        'Akademisyen eklendi; giriş bilgisi e-postayla gönderildi.',
      );
      setState(() => _future = _load());
    }
  }

  Future<void> _edit(User t) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _TeacherDialog(senderName: widget.user.name, teacher: t),
    );
    if (saved == true && mounted) {
      showMessage(context, 'Akademisyen bilgileri güncellendi.');
      setState(() => _future = _load());
    }
  }

  Future<void> _delete(User t) async {
    final yes = await confirm(
      context,
      title: 'Akademisyeni sil',
      message:
          '${t.displayName} silinsin mi? Dersi olan akademisyen silinemez; '
          'önce dersleri başka bir hocaya atanmalıdır.',
      okText: 'Sil',
    );
    if (!yes || !mounted) return;
    final ok = await runGuarded(
      context,
      () => _service.deleteUser(t.id),
      success: 'Akademisyen silindi.',
    );
    if (ok) setState(() => _future = _load());
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<_StaffData>(
      future: _future,
      builder: (context, snapshot) {
        final state = buildAsyncState(snapshot);
        if (state != null) return state;
        final data = snapshot.requireData;
        return Scaffold(
          floatingActionButton: FloatingActionButton.extended(
            onPressed: _add,
            icon: const Icon(Icons.person_add),
            label: const Text('Akademisyen ekle'),
          ),
          body: PageBody(
            maxWidth: 900,
            children: [
              for (final t in data.teachers)
                Builder(
                  builder: (context) {
                    final courses = data.courses
                        .where((c) => c.teacherId == t.id)
                        .toList();
                    final advisees = data.students
                        .where((s) => s.advisorId == t.id)
                        .length;
                    final hours = courses.fold<int>(0, (s, c) => s + c.credit);
                    return Card(
                      margin: const EdgeInsets.only(bottom: 10),
                      child: ExpansionTile(
                        leading: CircleAvatar(child: Text(t.initials)),
                        title: Text(t.displayName),
                        subtitle: Text(
                          '${courses.length} ders • $hours saat/hafta • '
                          '$advisees danışman öğrencisi\n${t.email}',
                        ),
                        trailing: PopupMenuButton<String>(
                          tooltip: 'İşlemler',
                          onSelected: (v) =>
                              v == 'edit' ? _edit(t) : _delete(t),
                          itemBuilder: (_) => const [
                            PopupMenuItem(
                              value: 'edit',
                              child: Text('Düzenle'),
                            ),
                            PopupMenuItem(value: 'delete', child: Text('Sil')),
                          ],
                        ),
                        children: [
                          if (t.officeHours.isNotEmpty)
                            ListTile(
                              dense: true,
                              leading: const Icon(Icons.schedule),
                              title: Text('Ofis saatleri: ${t.officeHours}'),
                            ),
                          for (final c in courses)
                            ListTile(
                              dense: true,
                              leading: const Icon(Icons.menu_book_outlined),
                              title: Text(c.fullName),
                              subtitle: Text('${c.dayName} ${c.timeRange}'),
                            ),
                          if (courses.isEmpty)
                            const ListTile(title: Text('Atanmış ders yok')),
                        ],
                      ),
                    );
                  },
                ),
            ],
          ),
        );
      },
    );
  }
}

class _TeacherDialog extends StatefulWidget {
  const _TeacherDialog({required this.senderName, this.teacher});

  final String senderName;

  /// Düzenlenen akademisyen; null ise yeni kayıt.
  final User? teacher;

  @override
  State<_TeacherDialog> createState() => _TeacherDialogState();
}

class _TeacherDialogState extends State<_TeacherDialog> {
  static const _titles = [
    'Prof. Dr.',
    'Doç. Dr.',
    'Dr. Öğr. Üyesi',
    'Öğr. Gör.',
    'Arş. Gör.',
  ];
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.teacher?.name);
  late final _username = TextEditingController(text: widget.teacher?.username);
  late final _email = TextEditingController(text: widget.teacher?.email);
  late final _department = TextEditingController(
    text: widget.teacher?.department ?? 'Bilgisayar Mühendisliği',
  );
  late final _office = TextEditingController(text: widget.teacher?.officeHours);
  late String _title = _titles.contains(widget.teacher?.title)
      ? widget.teacher!.title!
      : 'Dr. Öğr. Üyesi';
  String? _error;

  bool get _isNew => widget.teacher == null;

  @override
  void dispose() {
    _name.dispose();
    _username.dispose();
    _email.dispose();
    _department.dispose();
    _office.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final service = context.read<IDataService>();
    final parts = _name.text.trim().split(RegExp(r'\s+'));
    final email = _email.text.trim().isNotEmpty
        ? _email.text.trim()
        : '${parts.map(Helpers.asciiSlug).join('.')}@imu.edu.tr';
    // Düzenlemede şifre / kilit bilgisi servis tarafında korunur.
    final user =
        (widget.teacher ??
              User(
                id: Helpers.newId('h'),
                name: '',
                username: '',
                passwordHash: '',
                role: UserRole.hoca,
              ))
          ..name = _name.text.trim()
          ..username = _username.text.trim().toLowerCase()
          ..title = _title
          ..email = email
          ..department = _department.text.trim()
          ..officeHours = _office.text.trim();
    try {
      await service.addUser(user);
      if (_isNew) {
        await service.issueCredentials([
          user.id,
        ], senderName: widget.senderName);
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      setState(() => _error = '$e'.replaceFirst('Bad state: ', ''));
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(_isNew ? 'Akademisyen ekle' : 'Akademisyeni düzenle'),
      content: SizedBox(
        width: 420,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                LabeledDropdown<String>(
                  label: 'Unvan',
                  value: _title,
                  items: [
                    for (final t in _titles)
                      DropdownMenuItem(value: t, child: Text(t)),
                  ],
                  onChanged: (v) => setState(() => _title = v ?? _title),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _name,
                  decoration: const InputDecoration(labelText: 'Ad Soyad'),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Ad soyad girin' : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _username,
                  decoration: const InputDecoration(labelText: 'Kullanıcı adı'),
                  validator: (v) => (v == null || v.trim().length < 3)
                      ? 'En az 3 karakter'
                      : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _email,
                  keyboardType: TextInputType.emailAddress,
                  decoration: InputDecoration(
                    labelText: 'Kurumsal e-posta',
                    helperText: _isNew
                        ? 'Boş bırakılırsa ad.soyad@imu.edu.tr'
                        : null,
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _department,
                  decoration: const InputDecoration(labelText: 'Bölüm'),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _office,
                  decoration: const InputDecoration(
                    labelText: 'Ofis saatleri',
                    hintText: 'ör. Salı 14:00-16:00 • B-205',
                  ),
                ),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      _error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Vazgeç'),
        ),
        FilledButton(
          onPressed: _save,
          child: Text(_isNew ? 'Kaydet ve gönder' : 'Kaydet'),
        ),
      ],
    );
  }
}
