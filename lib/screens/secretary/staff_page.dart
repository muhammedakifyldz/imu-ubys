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
      showMessage(context, 'Akademisyen eklendi; giriş bilgisi e-postayla gönderildi.');
      setState(() => _future = _load());
    }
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
                Builder(builder: (context) {
                  final courses =
                      data.courses.where((c) => c.teacherId == t.id).toList();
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
                      children: [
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
                }),
            ],
          ),
        );
      },
    );
  }
}

class _TeacherDialog extends StatefulWidget {
  const _TeacherDialog({required this.senderName});

  final String senderName;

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
  final _name = TextEditingController();
  final _username = TextEditingController();
  String _title = 'Dr. Öğr. Üyesi';
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _username.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final service = context.read<IDataService>();
    final parts = _name.text.trim().split(RegExp(r'\s+'));
    final user = User(
      id: Helpers.newId('h'),
      name: _name.text.trim(),
      username: _username.text.trim().toLowerCase(),
      passwordHash: '',
      role: UserRole.hoca,
      title: _title,
      email: '${parts.map(Helpers.asciiSlug).join('.')}@imu.edu.tr',
    );
    try {
      await service.addUser(user);
      await service.issueCredentials([user.id], senderName: widget.senderName);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      setState(() => _error = '$e'.replaceFirst('Bad state: ', ''));
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Akademisyen ekle'),
      content: SizedBox(
        width: 420,
        child: Form(
          key: _formKey,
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
                decoration: const InputDecoration(
                  labelText: 'Ad Soyad',
                ),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Ad soyad girin' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _username,
                decoration: const InputDecoration(
                  labelText: 'Kullanıcı adı',
                ),
                validator: (v) => (v == null || v.trim().length < 3)
                    ? 'En az 3 karakter'
                    : null,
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
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Vazgeç'),
        ),
        FilledButton(onPressed: _save, child: const Text('Kaydet ve gönder')),
      ],
    );
  }
}
