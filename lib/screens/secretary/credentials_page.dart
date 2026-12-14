import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../models/app_models.dart';
import '../../services/data_service.dart';
import '../../utils/helpers.dart';
import '../../widgets/common_widgets.dart';

/// Sekreterin ilk ekranı: Öğrenci Giriş Bilgileri.
///
/// Süreç: öğrenci kaydı (tek tek veya veri setinden toplu) -> sistem geçici
/// şifre üretir -> kullanıcı adı + şifre öğrencinin e-postasına gönderilir.
/// Veritabanında şifrenin kendisi değil tuzlanmış PBKDF2 özeti tutulur;
/// öğrenci ilk girişte şifresini değiştirmek zorundadır. Kilitlenen
/// hesapların kilidi ve öğrencinin kayıt durumu (aktif, kayıt dondurdu,
/// mezun, kaydı silindi) da buradan yönetilir.
class CredentialsPage extends StatefulWidget {
  const CredentialsPage({super.key, required this.user});

  final User user;

  @override
  State<CredentialsPage> createState() => _CredentialsPageState();
}

class _CredentialsData {
  final List<User> students;
  final Map<String, User> teachers;
  _CredentialsData(this.students, this.teachers);
}

class _CredentialsPageState extends State<CredentialsPage> {
  late final IDataService _service = context.read<IDataService>();
  late Future<_CredentialsData> _future;
  final Set<String> _selected = {};
  String _filter = 'tumu';
  String _query = '';

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<_CredentialsData> _load() async {
    final students = await _service.getUsers(role: UserRole.ogrenci);
    final teachers = await _service.getUsers(role: UserRole.hoca);
    students.sort((a, b) => (a.studentNo ?? '').compareTo(b.studentNo ?? ''));
    return _CredentialsData(students, {for (final t in teachers) t.id: t});
  }

  void _reload() => setState(() => _future = _load());

  Future<void> _send(List<User> users) async {
    if (users.isEmpty) return;
    final ok = await confirm(
      context,
      title: 'Giriş bilgisi gönder',
      message: '${users.length} öğrenci için yeni geçici şifre üretilecek ve '
          'kullanıcı adı + şifre e-posta adreslerine gönderilecek. '
          'Daha önce gönderilmiş şifreler geçersiz olur.',
      okText: 'Gönder',
    );
    if (!ok || !mounted) return;
    List<IssuedCredential> issued = [];
    final done = await runGuarded(context, () async {
      issued = await _service.issueCredentials(
        users.map((u) => u.id).toList(),
        senderName: widget.user.name,
      );
    });
    if (!done || !mounted) return;
    _selected.clear();
    _reload();
    await showDialog<void>(
      context: context,
      builder: (_) => _IssuedDialog(issued: issued),
    );
  }

  Future<void> _edit({User? student, required _CredentialsData data}) async {
    final changed = await showDialog<bool>(
      context: context,
      builder: (_) => _StudentFormDialog(
        student: student,
        teachers: data.teachers.values.toList(),
        senderName: widget.user.name,
      ),
    );
    if (changed == true) _reload();
  }

  Future<void> _import(_CredentialsData data) async {
    final result = await showDialog<List<User>>(
      context: context,
      builder: (_) => _ImportDialog(teachers: data.teachers.values.toList()),
    );
    if (result == null || !mounted) return;
    var count = 0;
    final done = await runGuarded(
        context, () async => count = await _service.importUsers(result));
    if (!done || !mounted) return;
    showMessage(
      context,
      '$count öğrenci eklendi'
      '${count < result.length ? ' (${result.length - count} kayıt zaten vardı)' : ''}.',
    );
    _reload();
  }

  Future<void> _delete(User s) async {
    final ok = await confirm(
      context,
      title: 'Öğrenciyi sil',
      message: '${s.name} (${s.studentNo}) ve tüm ders kayıtları silinecek.',
      okText: 'Sil',
    );
    if (!ok || !mounted) return;
    await runGuarded(context, () => _service.deleteUser(s.id), success: 'Öğrenci silindi.');
    _reload();
  }

  Future<void> _unlock(User s) async {
    await runGuarded(context, () => _service.unlockUser(s.id),
        success: '${s.name}: hesap kilidi açıldı.');
    _reload();
  }

  Future<void> _changeStatus(User s) async {
    final result = await showDialog<(StudentStatus, String)>(
      context: context,
      builder: (_) => _StatusDialog(student: s),
    );
    if (result == null || !mounted) return;
    await runGuarded(
      context,
      () => _service.setStudentStatus(s.id, result.$1, note: result.$2),
      success: '${s.name}: ${result.$1.label}',
    );
    _reload();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<_CredentialsData>(
      future: _future,
      builder: (context, snapshot) {
        final state = buildAsyncState(snapshot);
        if (state != null) return state;
        final data = snapshot.requireData;
        final students = data.students;
        final sent = students.where((s) => s.credentialsSentAt != null).length;
        final pending = students.where((s) => s.credentialsSentAt == null);
        final q = Helpers.normalize(_query);
        final visible = students.where((s) {
          if (_filter == 'bekleyen' && s.credentialsSentAt != null) {
            return false;
          }
          if (_filter == 'gonderildi' && s.credentialsSentAt == null) {
            return false;
          }
          if (q.isEmpty) return true;
          return Helpers.normalize(s.name).contains(q) ||
              (s.studentNo ?? '').contains(q) ||
              s.email.toLowerCase().contains(q);
        }).toList();
        final selectedUsers =
            students.where((s) => _selected.contains(s.id)).toList();

        return PageBody(
          children: [
            StatGrid(
              children: [
                StatCard(
                  label: 'Kayıtlı öğrenci',
                  value: '${students.length}',
                  icon: Icons.groups,
                ),
                StatCard(
                  label: 'Giriş bilgisi gönderildi',
                  value: '$sent',
                  icon: Icons.mark_email_read_outlined,
                  color: Colors.green,
                ),
                StatCard(
                  label: 'Gönderilmeyi bekliyor',
                  value: '${pending.length}',
                  icon: Icons.pending_actions,
                  color: Colors.orange,
                ),
              ],
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  onPressed: () => _edit(data: data),
                  icon: const Icon(Icons.person_add_alt_1),
                  label: const Text('Öğrenci ekle'),
                ),
                OutlinedButton.icon(
                  onPressed: () => _import(data),
                  icon: const Icon(Icons.upload_file),
                  label: const Text('Veri setinden içe aktar'),
                ),
                OutlinedButton.icon(
                  onPressed: pending.isEmpty
                      ? null
                      : () => _send(pending.toList()),
                  icon: const Icon(Icons.forward_to_inbox),
                  label: Text('Bekleyenlerin hepsine gönder (${pending.length})'),
                ),
              ],
            ),
            const SizedBox(height: 16),
            TextField(
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'Ad, numara veya e-posta ile ara',
                isDense: true,
              ),
              onChanged: (v) => setState(() => _query = v),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                for (final f in const {
                  'tumu': 'Tümü',
                  'bekleyen': 'Gönderilmedi',
                  'gonderildi': 'Gönderildi',
                }.entries)
                  ChoiceChip(
                    label: Text(f.value),
                    selected: _filter == f.key,
                    onSelected: (_) => setState(() => _filter = f.key),
                  ),
                TextButton(
                  onPressed: () => setState(() {
                    final ids = visible.map((s) => s.id);
                    if (ids.every(_selected.contains)) {
                      _selected.removeAll(ids);
                    } else {
                      _selected.addAll(ids);
                    }
                  }),
                  child: const Text('Görünenleri seç / bırak'),
                ),
              ],
            ),
            if (_selected.isNotEmpty)
              Card(
                color: Theme.of(context).colorScheme.secondaryContainer,
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: Row(
                    children: [
                      const SizedBox(width: 8),
                      Expanded(child: Text('${_selected.length} öğrenci seçili')),
                      FilledButton.icon(
                        onPressed: () => _send(selectedUsers),
                        icon: const Icon(Icons.send),
                        label: const Text('E-posta ile gönder'),
                      ),
                    ],
                  ),
                ),
              ),
            const SizedBox(height: 8),
            if (visible.isEmpty)
              const EmptyState(
                icon: Icons.person_search,
                message: 'Öğrenci bulunamadı.',
              ),
            for (final s in visible)
              _StudentTile(
                student: s,
                advisor: data.teachers[s.advisorId],
                selected: _selected.contains(s.id),
                onSelected: (v) => setState(() {
                  v ? _selected.add(s.id) : _selected.remove(s.id);
                }),
                onEdit: () => _edit(student: s, data: data),
                onSend: () => _send([s]),
                onDelete: () => _delete(s),
                onUnlock: () => _unlock(s),
                onStatus: () => _changeStatus(s),
              ),
          ],
        );
      },
    );
  }
}

class _StudentTile extends StatelessWidget {
  const _StudentTile({
    required this.student,
    required this.advisor,
    required this.selected,
    required this.onSelected,
    required this.onEdit,
    required this.onSend,
    required this.onDelete,
    required this.onUnlock,
    required this.onStatus,
  });

  final User student;
  final User? advisor;
  final bool selected;
  final ValueChanged<bool> onSelected;
  final VoidCallback onEdit;
  final VoidCallback onSend;
  final VoidCallback onDelete;
  final VoidCallback onUnlock;
  final VoidCallback onStatus;

  @override
  Widget build(BuildContext context) {
    final s = student;
    final sent = s.credentialsSentAt != null;
    return Card(
      margin: const EdgeInsets.only(bottom: 6),
      child: ListTile(
        leading: Checkbox(
          value: selected,
          onChanged: (v) => onSelected(v ?? false),
        ),
        title: Text(s.name),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${s.studentNo} • ${s.classYear}. sınıf • '
              'Kullanıcı adı: ${s.username}',
            ),
            Text(
              '${s.email}${advisor == null ? '' : ' • Danışman: ${advisor!.displayName}'}',
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 4),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                Tag(
                  sent
                      ? 'Gönderildi: ${Helpers.formatDateTime(s.credentialsSentAt!)}'
                      : 'Giriş bilgisi gönderilmedi',
                  color: sent ? Colors.green : Colors.orange,
                  icon: sent ? Icons.check_circle : Icons.schedule,
                ),
                if (s.status != StudentStatus.aktif)
                  Tag(s.status.label, color: Colors.brown, icon: Icons.info_outline),
                if (s.isLocked)
                  const Tag('Hesap kilitli', color: Colors.red, icon: Icons.lock),
                if (sent && s.mustChangePassword)
                  const Tag('İlk giriş bekleniyor', color: Colors.blueGrey,
                      icon: Icons.hourglass_empty),
                if (s.lastLoginAt != null)
                  Tag('Son giriş: ${Helpers.formatDateTime(s.lastLoginAt!)}',
                      color: Colors.teal, icon: Icons.login),
              ],
            ),
          ],
        ),
        isThreeLine: true,
        onTap: () => onSelected(!selected),
        trailing: PopupMenuButton<String>(
          onSelected: (v) => switch (v) {
            'edit' => onEdit(),
            'send' => onSend(),
            'unlock' => onUnlock(),
            'status' => onStatus(),
            _ => onDelete(),
          },
          itemBuilder: (_) => [
            const PopupMenuItem(value: 'edit', child: Text('Düzenle')),
            PopupMenuItem(
              value: 'send',
              child: Text(sent ? 'Şifreyi yenile ve gönder' : 'Giriş bilgisi gönder'),
            ),
            if (s.isLocked)
              const PopupMenuItem(value: 'unlock', child: Text('Kilidi aç')),
            const PopupMenuItem(value: 'status', child: Text('Kayıt durumu')),
            const PopupMenuItem(value: 'delete', child: Text('Sil')),
          ],
        ),
      ),
    );
  }
}

/// Gönderim sonrası üretilen kullanıcı adı / şifre listesi.
class _IssuedDialog extends StatelessWidget {
  const _IssuedDialog({required this.issued});

  final List<IssuedCredential> issued;

  @override
  Widget build(BuildContext context) {
    final text = issued
        .map((i) => '${i.user.studentNo}\t${i.user.name}\t'
            '${i.user.username}\t${i.password}')
        .join('\n');
    return AlertDialog(
      icon: const Icon(Icons.mark_email_read, color: Colors.green, size: 36),
      title: Text('${issued.length} e-posta gönderildi'),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Giriş bilgileri öğrencilerin e-posta adreslerine gönderildi. '
                'Öğrenci ilk girişte şifresini değiştirmek zorundadır.',
              ),
              const SizedBox(height: 6),
              Text(
                'Not: Şifreler yalnızca DEMO için burada bir kez gösterilir; '
                'gerçek sistemde Öğrenci İşleri de şifreyi göremez (e-posta '
                'kayıtlarında maskelidir).',
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
              const SizedBox(height: 12),
              for (final i in issued)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.key),
                  title: Text(i.user.name),
                  subtitle: SelectableText(
                    'Kullanıcı adı: ${i.user.username}   Şifre: ${i.password}\n'
                    '${i.user.email}',
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton.icon(
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: text));
            if (context.mounted) showMessage(context, 'Liste kopyalandı.');
          },
          icon: const Icon(Icons.copy),
          label: const Text('Listeyi kopyala'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Tamam'),
        ),
      ],
    );
  }
}

/// Tek öğrenci ekleme / düzenleme formu.
class _StudentFormDialog extends StatefulWidget {
  const _StudentFormDialog({
    required this.student,
    required this.teachers,
    required this.senderName,
  });

  final User? student;
  final List<User> teachers;
  final String senderName;

  @override
  State<_StudentFormDialog> createState() => _StudentFormDialogState();
}

class _StudentFormDialogState extends State<_StudentFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.student?.name);
  late final _no = TextEditingController(text: widget.student?.studentNo);
  late final _email = TextEditingController(text: widget.student?.email);
  late int _year = widget.student?.classYear ?? 1;
  late String? _advisor = widget.student?.advisorId ??
      (widget.teachers.isEmpty ? null : widget.teachers.first.id);
  bool _sendNow = true;
  String? _error;

  bool get _isNew => widget.student == null;

  @override
  void dispose() {
    _name.dispose();
    _no.dispose();
    _email.dispose();
    super.dispose();
  }

  void _suggestEmail() {
    if (!_isNew) return;
    final parts = _name.text.trim().split(RegExp(r'\s+'));
    if (parts.length < 2) return;
    _email.text =
        '${parts.map(Helpers.asciiSlug).join('.')}@ogr.imu.edu.tr';
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final service = context.read<IDataService>();
    final user = widget.student ??
        User(
          id: Helpers.newId('o'),
          name: '',
          username: '',
          passwordHash: '',
          role: UserRole.ogrenci,
        );
    user
      ..name = _name.text.trim()
      ..studentNo = _no.text.trim()
      ..username = _no.text.trim()
      ..email = _email.text.trim()
      ..classYear = _year
      ..advisorId = _advisor;
    try {
      await service.addUser(user);
      if (_isNew && _sendNow) {
        await service.issueCredentials(
          [user.id],
          senderName: widget.senderName,
        );
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      setState(() => _error = '$e'.replaceFirst('Bad state: ', ''));
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(_isNew ? 'Öğrenci ekle' : 'Öğrenciyi düzenle'),
      content: SizedBox(
        width: 460,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: _name,
                  decoration: const InputDecoration(
                    labelText: 'Ad Soyad',
                  ),
                  onChanged: (_) => _suggestEmail(),
                  validator: (v) => (v == null || v.trim().split(' ').length < 2)
                      ? 'Ad ve soyad girin'
                      : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _no,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Öğrenci numarası (kullanıcı adı olur)',
                  ),
                  validator: (v) => (v == null || !RegExp(r'^\d{6,12}$')
                          .hasMatch(v.trim()))
                      ? '6-12 haneli numara girin'
                      : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _email,
                  decoration: const InputDecoration(
                    labelText: 'E-posta',
                  ),
                  validator: (v) => (v == null || !v.contains('@'))
                      ? 'Geçerli e-posta girin'
                      : null,
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: LabeledDropdown<int>(
                        label: 'Sınıf',
                        value: _year,
                        items: [
                          for (var y = 1; y <= 4; y++)
                            DropdownMenuItem(value: y, child: Text('$y. sınıf')),
                        ],
                        onChanged: (v) => setState(() => _year = v ?? 1),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 2,
                      child: LabeledDropdown<String>(
                        label: 'Danışman',
                        value: _advisor,
                        items: [
                          for (final t in widget.teachers)
                            DropdownMenuItem(
                              value: t.id,
                              child: Text(
                                t.displayName,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                        ],
                        onChanged: (v) => setState(() => _advisor = v),
                      ),
                    ),
                  ],
                ),
                if (_isNew)
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    value: _sendNow,
                    onChanged: (v) => setState(() => _sendNow = v ?? false),
                    title: const Text(
                      'Kaydedince giriş bilgilerini e-posta ile gönder',
                    ),
                  ),
                if (_error != null)
                  Text(
                    _error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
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
        FilledButton(onPressed: _save, child: const Text('Kaydet')),
      ],
    );
  }
}

/// CSV / Excel'den kopyalanan veri setini içe aktarma.
class _ImportDialog extends StatefulWidget {
  const _ImportDialog({required this.teachers});

  final List<User> teachers;

  @override
  State<_ImportDialog> createState() => _ImportDialogState();
}

class _ImportDialogState extends State<_ImportDialog> {
  final _text = TextEditingController();
  List<User> _parsed = [];
  List<String> _errors = [];

  static const _sample = 'ogrenciNo;Ad Soyad;Sınıf;E-posta;Danışman\n'
      '250101010;Yusuf Karaca;1;;hoca3\n'
      '250101011;Melis Demirtaş;1;melis.d@ogr.imu.edu.tr;hoca3\n'
      '240101012;Onur Bulut;2;;hoca2';

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  /// Ayraç olarak ; , veya TAB (Excel'den kopyalama) kabul edilir.
  void _parse(String raw) {
    final users = <User>[];
    final errors = <String>[];
    final lines = raw.split(RegExp(r'\r?\n'));
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i].trim();
      if (line.isEmpty) continue;
      final cols = line.split(RegExp(r'[;\t,]')).map((c) => c.trim()).toList();
      if (i == 0 && !RegExp(r'^\d').hasMatch(cols.first)) continue; // başlık
      if (cols.length < 3) {
        errors.add('Satır ${i + 1}: en az 3 sütun gerekli');
        continue;
      }
      final no = cols[0];
      final name = cols[1];
      final year = int.tryParse(cols[2]);
      if (!RegExp(r'^\d{6,12}$').hasMatch(no)) {
        errors.add('Satır ${i + 1}: numara hatalı ($no)');
        continue;
      }
      if (name.split(' ').length < 2 || year == null || year < 1 || year > 4) {
        errors.add('Satır ${i + 1}: ad soyad veya sınıf hatalı');
        continue;
      }
      final email = cols.length > 3 && cols[3].contains('@')
          ? cols[3]
          : '${name.split(RegExp(r'\s+')).map(Helpers.asciiSlug).join('.')}'
              '@ogr.imu.edu.tr';
      final advisorKey = cols.length > 4 ? cols[4] : '';
      final advisor = widget.teachers
          .where((t) => t.username == advisorKey || t.id == advisorKey)
          .firstOrNull;
      users.add(User(
        id: Helpers.newId('o'),
        name: name,
        username: no,
        passwordHash: '',
        role: UserRole.ogrenci,
        studentNo: no,
        email: email,
        classYear: year,
        advisorId: advisor?.id,
      ));
    }
    setState(() {
      _parsed = users;
      _errors = errors;
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Veri setinden içe aktar'),
      content: SizedBox(
        width: 620,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Excel / CSV dosyasındaki satırları kopyalayıp yapıştırın. '
                'Sütunlar: ogrenciNo; Ad Soyad; Sınıf; E-posta (ops.); '
                'Danışman kullanıcı adı (ops.)',
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _text,
                minLines: 6,
                maxLines: 10,
                style: const TextStyle(fontSize: 13, letterSpacing: 0.3),
                decoration: const InputDecoration(
                  hintText: '250101010;Yusuf Karaca;1;;hoca3',
                ),
                onChanged: _parse,
              ),
              TextButton.icon(
                onPressed: () {
                  _text.text = _sample;
                  _parse(_sample);
                },
                icon: const Icon(Icons.auto_fix_high),
                label: const Text('Örnek veriyi doldur'),
              ),
              if (_parsed.isNotEmpty || _errors.isNotEmpty) ...[
                const Divider(),
                Text(
                  'Önizleme: ${_parsed.length} geçerli, '
                  '${_errors.length} hatalı satır',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                for (final u in _parsed)
                  InfoRow(
                    Icons.person_outline,
                    '${u.studentNo} • ${u.name} • ${u.classYear}. sınıf • '
                    '${u.email}',
                  ),
                for (final e in _errors)
                  InfoRow(Icons.error_outline, e),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Vazgeç'),
        ),
        FilledButton.icon(
          onPressed: _parsed.isEmpty ? null : () => Navigator.pop(context, _parsed),
          icon: const Icon(Icons.upload),
          label: Text('${_parsed.length} öğrenciyi ekle'),
        ),
      ],
    );
  }
}

/// Öğrencinin kayıt durumunu değiştirme (mezuniyet şartları servis
/// tarafından kontrol edilir).
class _StatusDialog extends StatefulWidget {
  const _StatusDialog({required this.student});

  final User student;

  @override
  State<_StatusDialog> createState() => _StatusDialogState();
}

class _StatusDialogState extends State<_StatusDialog> {
  late StudentStatus _status = widget.student.status;
  final _note = TextEditingController();

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('${widget.student.name} — kayıt durumu'),
      content: SizedBox(
        width: 400,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final st in StudentStatus.values)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(_status == st
                    ? Icons.radio_button_checked
                    : Icons.radio_button_unchecked),
                title: Text(st.label),
                onTap: () => setState(() => _status = st),
              ),
            const SizedBox(height: 8),
            TextField(
              controller: _note,
              decoration: const InputDecoration(
                labelText: 'Açıklama / karar no',
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              '"Mezun" için tüm derslerin geçilmiş, 240 AKTS ve AGNO en az 2,00 '
              'olması gerekir. "Kaydı silindi" öğrencinin girişini engeller; '
              'transkript korunur.',
              style: TextStyle(fontSize: 12),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Vazgeç')),
        FilledButton(
          onPressed: () => Navigator.pop(context, (_status, _note.text.trim())),
          child: const Text('Kaydet'),
        ),
      ],
    );
  }
}
