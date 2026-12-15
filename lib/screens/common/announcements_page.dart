import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../models/app_models.dart';
import '../../services/data_queries.dart';
import '../../services/data_service.dart';
import '../../utils/helpers.dart';
import '../../widgets/common_widgets.dart';
import '../../utils/app_images.dart';
import '../../widgets/slot_image.dart';

/// Duyurular — üç rol de kullanır.
///
/// * Öğrenci: kendisini ilgilendiren duyuruları görür.
/// * Akademisyen: "Duyuru ekle" ile genel (tüm öğrencilerine) veya ders
///   duyurusu (sadece o dersin öğrencilerine) yayınlar.
/// * Sekreter: tüm öğrencilere genel duyuru yayınlar.
/// Kanallar: uygulama içi bildirim, e-posta, Classroom.
class AnnouncementsPage extends StatefulWidget {
  const AnnouncementsPage({super.key, required this.user});

  final User user;

  @override
  State<AnnouncementsPage> createState() => _AnnouncementsPageState();
}

class _AnnouncementsPageState extends State<AnnouncementsPage> {
  late final IDataService _service = context.read<IDataService>();
  late Future<_Data> _future;
  String _filter = 'tumu';

  bool get _canPost => widget.user.role != UserRole.ogrenci;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<_Data> _load() async {
    final courses = await _service.courseMap();
    final user = widget.user;
    List<Announcement> list;
    List<Course> myCourses = const [];
    switch (user.role) {
      case UserRole.ogrenci:
        list = await _service.announcementsForStudent(user.id);
      case UserRole.hoca:
        myCourses = await _service.getCourses(teacherId: user.id);
        final ids = myCourses.map((c) => c.id).toSet();
        list = (await _service.getAnnouncements())
            .where((a) =>
                a.authorId == user.id ||
                a.authorRole == UserRole.sekreter.name ||
                ids.contains(a.courseId))
            .toList();
      case UserRole.sekreter:
        list = await _service.getAnnouncements();
    }
    return _Data(list, courses, myCourses);
  }

  Future<void> _compose(_Data data) async {
    final count = await showDialog<int>(
      context: context,
      builder: (_) => Provider<IDataService>.value(
        value: _service,
        child: _ComposeDialog(user: widget.user, courses: data.myCourses),
      ),
    );
    if (count == null || !mounted) return;
    showMessage(context, 'Duyuru yayınlandı: $count öğrenciye ulaştırıldı.');
    setState(() => _future = _load());
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<_Data>(
      future: _future,
      builder: (context, snapshot) {
        final state = buildAsyncState(snapshot);
        if (state != null) return state;
        final data = snapshot.requireData;
        final list = data.items.where((a) {
          return switch (_filter) {
            'genel' => a.courseId == null,
            'ders' => a.courseId != null,
            'benim' => a.authorId == widget.user.id,
            _ => true,
          };
        }).toList();

        return Scaffold(
          floatingActionButton: _canPost
              ? FloatingActionButton.extended(
                  onPressed: () => _compose(data),
                  icon: const Icon(Icons.add_comment),
                  label: const Text('Duyuru ekle'),
                )
              : null,
          body: RefreshIndicator(
            onRefresh: () async {
              final f = _load();
              setState(() => _future = f);
              await f;
            },
            child: PageBody(
              maxWidth: 820,
              children: [
                const SlotBanner(ImageSlot.duyurular),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final f in {
                      'tumu': 'Tümü',
                      'genel': 'Genel',
                      'ders': 'Ders duyuruları',
                      if (_canPost) 'benim': 'Benim yayınladıklarım',
                    }.entries)
                      ChoiceChip(
                        label: Text(f.value),
                        selected: _filter == f.key,
                        onSelected: (_) => setState(() => _filter = f.key),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                if (list.isEmpty)
                  const EmptyState(
                    icon: Icons.campaign_outlined,
                    message: 'Duyuru bulunmuyor.',
                  ),
                for (final a in list)
                  _AnnouncementCard(
                    announcement: a,
                    course: data.courses[a.courseId],
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _Data {
  final List<Announcement> items;
  final Map<String, Course> courses;
  final List<Course> myCourses;
  _Data(this.items, this.courses, this.myCourses);
}

class _AnnouncementCard extends StatelessWidget {
  const _AnnouncementCard({required this.announcement, required this.course});

  final Announcement announcement;
  final Course? course;

  @override
  Widget build(BuildContext context) {
    final a = announcement;
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                Tag(
                  course == null ? 'Genel' : course!.code,
                  color: course == null ? scheme.tertiary : scheme.primary,
                  icon: course == null ? Icons.public : Icons.menu_book,
                ),
                for (final ch in a.channels)
                  Tag(
                    Announcement.channelLabels[ch] ?? ch,
                    color: scheme.secondary,
                    icon: switch (ch) {
                      'eposta' => Icons.mail_outline,
                      'classroom' => Icons.class_outlined,
                      _ => Icons.notifications_none,
                    },
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              a.title,
              style: textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 4),
            Text(a.content),
            const SizedBox(height: 8),
            Text(
              '${a.authorName} • ${Helpers.formatDateTime(a.timestamp)}',
              style: textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}

class _ComposeDialog extends StatefulWidget {
  const _ComposeDialog({required this.user, required this.courses});

  final User user;
  final List<Course> courses;

  @override
  State<_ComposeDialog> createState() => _ComposeDialogState();
}

class _ComposeDialogState extends State<_ComposeDialog> {
  final _formKey = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _content = TextEditingController();
  String? _courseId; // null = genel
  final Set<String> _channels = {'uygulama', 'eposta'};
  bool _saving = false;

  @override
  void dispose() {
    _title.dispose();
    _content.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate() || _channels.isEmpty) return;
    setState(() => _saving = true);
    final service = context.read<IDataService>();
    final user = widget.user;
    try {
      final count = await service.addAnnouncement(Announcement(
        id: Helpers.newId('a'),
        authorId: user.id,
        authorName: user.role == UserRole.sekreter
            ? '${user.name} (Öğrenci İşleri)'
            : user.displayName,
        authorRole: user.role.name,
        courseId: _courseId,
        title: _title.text.trim(),
        content: _content.text.trim(),
        channels: Announcement.channelLabels.keys
            .where(_channels.contains)
            .toList(),
        timestamp: DateTime.now().toIso8601String(),
      ));
      if (mounted) Navigator.pop(context, count);
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        showMessage(context, 'Duyuru yayınlanamadı: $e', error: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isTeacher = widget.user.role == UserRole.hoca;
    final targetText = _courseId == null
        ? (isTeacher
            ? 'Derslerinizi alan TÜM öğrencilere gider.'
            : 'Tüm öğrencilere gider.')
        : 'Sadece bu dersi alan öğrencilere gider.';
    return AlertDialog(
      title: const Text('Duyuru ekle'),
      content: SizedBox(
        width: 520,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (isTeacher) ...[
                  LabeledDropdown<String?>(
                    label: 'Hedef',
                    icon: Icons.group_outlined,
                    value: _courseId,
                    items: [
                      const DropdownMenuItem(
                        value: null,
                        child: Text('Genel (tüm derslerim)'),
                      ),
                      for (final c in widget.courses)
                        DropdownMenuItem(
                          value: c.id,
                          child: Text(
                            c.fullName,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: (v) => setState(() => _courseId = v),
                  ),
                  const SizedBox(height: 4),
                ],
                Text(
                  targetText,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _title,
                  decoration: const InputDecoration(
                    labelText: 'Başlık',
                  ),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Başlık girin' : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _content,
                  minLines: 3,
                  maxLines: 6,
                  decoration: const InputDecoration(
                    labelText: 'Duyuru metni',
                    alignLabelWithHint: true,
                  ),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Metin girin' : null,
                ),
                const SizedBox(height: 12),
                Text(
                  'Gönderim kanalları',
                  style: Theme.of(context).textTheme.labelLarge,
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final ch in Announcement.channelLabels.entries)
                      FilterChip(
                        label: Text(ch.value),
                        selected: _channels.contains(ch.key),
                        onSelected: (on) => setState(() {
                          on ? _channels.add(ch.key) : _channels.remove(ch.key);
                        }),
                      ),
                  ],
                ),
                if (_channels.contains('classroom'))
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      'Classroom: duyuru dersin Classroom akışına da '
                      'işaretlenir (gerçek entegrasyon Google hesabı ve '
                      'API izni gerektirir).',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                if (_channels.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      'En az bir kanal seçin.',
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
          onPressed: _saving ? null : () => Navigator.pop(context),
          child: const Text('Vazgeç'),
        ),
        FilledButton.icon(
          onPressed: _saving ? null : _submit,
          icon: const Icon(Icons.send),
          label: const Text('Yayınla'),
        ),
      ],
    );
  }
}
