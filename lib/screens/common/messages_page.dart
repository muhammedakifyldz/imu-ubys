import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../models/app_models.dart';
import '../../services/data_queries.dart';
import '../../services/data_service.dart';
import '../../utils/helpers.dart';
import '../../widgets/common_widgets.dart';
import 'chat_screen.dart';

/// Mesajlar: konuşma listesi + "Yeni mesaj".
///
/// * Akademisyen: önce dersi, sonra o dersteki öğrenciyi seçer.
/// * Öğrenci: dersini seçer, mesaj dersin hocasına gider.
class MessagesPage extends StatefulWidget {
  const MessagesPage({super.key, required this.user});

  final User user;

  @override
  State<MessagesPage> createState() => _MessagesPageState();
}

class _Conversation {
  final User partner;
  final Message last;
  final int count;
  _Conversation(this.partner, this.last, this.count);
}

class _MessagesPageState extends State<MessagesPage> {
  late final IDataService _service = context.read<IDataService>();
  late Future<List<_Conversation>> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<List<_Conversation>> _load() async {
    final users = await _service.userMap();
    final messages = await _service.getMessagesForUser(widget.user.id);
    final byPartner = <String, List<Message>>{};
    for (final m in messages) {
      final partner = m.senderId == widget.user.id ? m.receiverId : m.senderId;
      byPartner.putIfAbsent(partner, () => []).add(m);
    }
    final list = <_Conversation>[];
    byPartner.forEach((id, msgs) {
      final u = users[id];
      if (u != null) list.add(_Conversation(u, msgs.last, msgs.length));
    });
    list.sort((a, b) => b.last.timestamp.compareTo(a.last.timestamp));
    return list;
  }

  Future<void> _openChat(User partner) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ChatScreen(me: widget.user, partner: partner),
      ),
    );
    if (mounted) setState(() => _future = _load());
  }

  Future<void> _newMessage() async {
    final partner = await showDialog<User>(
      context: context,
      builder: (_) => Provider<IDataService>.value(
        value: _service,
        child: _RecipientPicker(user: widget.user),
      ),
    );
    if (partner != null && mounted) await _openChat(partner);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _newMessage,
        icon: const Icon(Icons.edit),
        label: const Text('Yeni mesaj'),
      ),
      body: FutureBuilder<List<_Conversation>>(
        future: _future,
        builder: (context, snapshot) {
          final state = buildAsyncState(snapshot);
          if (state != null) return state;
          final list = snapshot.requireData;
          if (list.isEmpty) {
            return const EmptyState(
              icon: Icons.forum_outlined,
              message: 'Henüz mesajlaşma yok.\n"Yeni mesaj" ile başlayın.',
            );
          }
          return PageBody(
            maxWidth: 760,
            children: [
              for (final c in list)
                Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    leading: CircleAvatar(child: Text(c.partner.initials)),
                    title: Text(c.partner.displayName),
                    subtitle: Text(
                      '${c.last.senderId == widget.user.id ? 'Siz: ' : ''}'
                      '${c.last.content}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: Text(
                      Helpers.formatDateTime(c.last.timestamp),
                      style: Theme.of(context).textTheme.labelSmall,
                    ),
                    onTap: () => _openChat(c.partner),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

/// Ders -> öğrenci (hoca için) veya ders -> hoca (öğrenci için) seçimi.
class _RecipientPicker extends StatefulWidget {
  const _RecipientPicker({required this.user});

  final User user;

  @override
  State<_RecipientPicker> createState() => _RecipientPickerState();
}

class _RecipientPickerState extends State<_RecipientPicker> {
  late final IDataService _service = context.read<IDataService>();
  late Future<List<Course>> _courses;
  Course? _course;
  Future<List<RosterEntry>>? _roster;

  bool get _isTeacher => widget.user.role == UserRole.hoca;

  @override
  void initState() {
    super.initState();
    _courses = _isTeacher
        ? _service.getCourses(teacherId: widget.user.id)
        : _service.activeCoursesOf(widget.user.id);
  }

  Future<void> _pickCourse(Course c) async {
    if (_isTeacher) {
      setState(() {
        _course = c;
        _roster = _service.roster(c.id);
      });
    } else {
      final teacher = await _service.getUser(c.teacherId);
      if (mounted && teacher != null) Navigator.pop(context, teacher);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(_course == null ? 'Ders seçin' : '${_course!.code} öğrencileri'),
      content: SizedBox(
        width: 460,
        height: 420,
        child: _course == null ? _courseList() : _studentList(),
      ),
      actions: [
        if (_course != null)
          TextButton(
            onPressed: () => setState(() => _course = null),
            child: const Text('Geri'),
          ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Kapat'),
        ),
      ],
    );
  }

  Widget _courseList() => FutureBuilder<List<Course>>(
        future: _courses,
        builder: (context, snapshot) {
          final state = buildAsyncState(snapshot);
          if (state != null) return state;
          final list = snapshot.requireData;
          if (list.isEmpty) {
            return const EmptyState(
              icon: Icons.menu_book,
              message: 'Ders bulunamadı.',
            );
          }
          return ListView(
            children: [
              for (final c in list)
                ListTile(
                  leading: const Icon(Icons.menu_book),
                  title: Text(c.fullName),
                  subtitle: Text(_isTeacher
                      ? '${c.dayName} ${c.timeRange}'
                      : 'Mesaj dersin öğretim elemanına gider'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _pickCourse(c),
                ),
            ],
          );
        },
      );

  Widget _studentList() => FutureBuilder<List<RosterEntry>>(
        future: _roster,
        builder: (context, snapshot) {
          final state = buildAsyncState(snapshot);
          if (state != null) return state;
          final list = snapshot.requireData;
          if (list.isEmpty) {
            return const EmptyState(
              icon: Icons.people_outline,
              message: 'Bu derste öğrenci yok.',
            );
          }
          return ListView(
            children: [
              for (final r in list)
                ListTile(
                  leading: CircleAvatar(child: Text(r.student.initials)),
                  title: Text(r.student.name),
                  subtitle: Text(
                    '${r.student.studentNo} • ${r.student.classYear}. sınıf',
                  ),
                  onTap: () => Navigator.pop(context, r.student),
                ),
            ],
          );
        },
      );
}
