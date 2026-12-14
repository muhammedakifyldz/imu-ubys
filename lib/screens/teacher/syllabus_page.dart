import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../models/app_models.dart';
import '../../providers/auth_provider.dart';
import '../../services/data_service.dart';
import '../../widgets/common_widgets.dart';

/// Ders izlencesi (Bologna ders tanım formu) ve ofis saatleri.
///
/// Yönetmelik: dersin değerlendirme ölçütleri ve içeriği yarıyıl başında
/// öğrencilere açıklanır. Öğrenci bu bilgileri "Derslerim" ekranında görür.
class SyllabusPage extends StatefulWidget {
  const SyllabusPage({super.key, required this.user});

  final User user;

  @override
  State<SyllabusPage> createState() => _SyllabusPageState();
}

class _SyllabusPageState extends State<SyllabusPage> {
  late final IDataService _service = context.read<IDataService>();
  List<Course> _courses = [];
  Course? _course;
  bool _loading = true;
  final _office = TextEditingController();
  final _objective = TextEditingController();
  final _content = TextEditingController();
  final _outcomes = TextEditingController();
  final _weekly = TextEditingController();
  final _resources = TextEditingController();

  @override
  void initState() {
    super.initState();
    _init();
  }

  @override
  void dispose() {
    for (final c in [_office, _objective, _content, _outcomes, _weekly, _resources]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _init() async {
    final me = await _service.getUser(widget.user.id);
    final courses = await _service.getCourses(teacherId: widget.user.id);
    if (!mounted) return;
    _office.text = me?.officeHours ?? '';
    setState(() {
      _courses = courses;
      _loading = false;
    });
    if (courses.isNotEmpty) _open(courses.first);
  }

  void _open(Course c) {
    final s = Syllabus.decode(c.syllabus);
    _objective.text = s.objective;
    _content.text = s.content;
    _outcomes.text = s.outcomes.join('\n');
    _weekly.text = s.weekly.join('\n');
    _resources.text = s.resources;
    setState(() => _course = c);
  }

  List<String> _lines(TextEditingController c) => c.text
      .split('\n')
      .map((l) => l.trim())
      .where((l) => l.isNotEmpty)
      .toList();

  Future<void> _saveSyllabus() async {
    final c = _course!;
    final s = Syllabus(
      objective: _objective.text.trim(),
      content: _content.text.trim(),
      outcomes: _lines(_outcomes),
      weekly: _lines(_weekly),
      resources: _resources.text.trim(),
    );
    final ok = await runGuarded(context, () => _service.saveSyllabus(c.id, s),
        success: '${c.code} ders izlencesi kaydedildi.');
    if (ok) {
      c.syllabus = s.encode();
    }
  }

  Future<void> _saveOffice() async {
    final auth = context.read<AuthProvider>();
    final ok = await runGuarded(context, () => _service.updateOfficeHours(_office.text),
        success: 'Ofis saatleri güncellendi.');
    if (ok) await auth.refreshUser();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    InputDecoration deco(String label, {String? hint}) => InputDecoration(
          labelText: label,
          hintText: hint,
          alignLabelWithHint: true,
        );
    return PageBody(
      maxWidth: 900,
      children: [
        const SectionHeader('Ofis saatleri', icon: Icons.access_time),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _office,
                    maxLength: 200,
                    decoration: deco('Ofis saatleri ve yeri',
                        hint: 'Ör. Salı 14:00-16:00 • Mühendislik B-204'),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(onPressed: _saveOffice, child: const Text('Kaydet')),
              ],
            ),
          ),
        ),
        const SectionHeader('Ders izlencesi (Bologna)', icon: Icons.menu_book_outlined),
        if (_courses.isEmpty)
          const EmptyState(icon: Icons.menu_book_outlined, message: 'Size atanmış ders yok.')
        else ...[
          CourseSelector(courses: _courses, selected: _course!, onChanged: _open),
          const SizedBox(height: 12),
          TextField(controller: _objective, maxLines: 2, decoration: deco('Dersin amacı')),
          const SizedBox(height: 10),
          TextField(controller: _content, maxLines: 3, decoration: deco('Dersin içeriği')),
          const SizedBox(height: 10),
          TextField(
            controller: _outcomes,
            maxLines: 5,
            decoration: deco('Öğrenme çıktıları (her satıra bir tane)'),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _weekly,
            maxLines: 8,
            decoration: deco('Haftalık konular (her satır bir hafta, en çok 16)'),
          ),
          const SizedBox(height: 10),
          TextField(controller: _resources, maxLines: 2, decoration: deco('Kaynaklar')),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton.icon(
              onPressed: _saveSyllabus,
              icon: const Icon(Icons.save),
              label: const Text('İzlenceyi kaydet'),
            ),
          ),
        ],
      ],
    );
  }
}
