// PostgreSQL deposu: iş kurallarının kullandığı "satır" biçimini
// (ör. users: {id, name, studentNo, ...}) database/schema.sql'deki
// normalleştirilmiş tablolara çevirir.
//
// * Okuma: her uygulama tablosu için tabloları birleştiren (JOIN) bir SELECT
//   vardır; sütun adları uygulamanın beklediği adlarla döner.
// * Yazma: her tablo için bir "yazıcı" satırı ilgili tablolara dağıtır
//   (ör. bir kullanıcı -> users + students; bir ders kaydı -> enrollments
//   + grades). Her put/putAll tek bir işlemdir (transaction): yarım kalmaz.
//
// Uygulama (telefon) veritabanına doğrudan BAĞLANMAZ; bu dosya yalnızca
// sunucuda çalışır.
import 'dart:convert';

import 'package:postgres/postgres.dart';

import '../../../lib/models/grading.dart';
import '../../../lib/services/row_store.dart';

/// Veritabanı bağlantı bilgileri (server/veri/veritabani.json ya da ortam
/// değişkenleri). Şifre koda yazılmaz.
class DbConfig {
  DbConfig({
    this.host = '127.0.0.1',
    this.port = 5432,
    this.database = 'ubys',
    this.username = 'ubys_app',
    this.password = '',
  });

  final String host;
  final int port;
  final String database;
  final String username;
  final String password;

  factory DbConfig.fromJson(Map<String, dynamic> j) => DbConfig(
        host: (j['host'] as String?) ?? '127.0.0.1',
        port: (j['port'] as num?)?.toInt() ?? 5432,
        database: (j['database'] as String?) ?? 'ubys',
        username: (j['username'] as String?) ?? 'ubys_app',
        password: (j['password'] as String?) ?? '',
      );

  String get label => '$username@$host:$port/$database';

  Endpoint get endpoint => Endpoint(
        host: host,
        port: port,
        database: database,
        username: username,
        password: password,
      );
}

typedef _Writer = Future<void> Function(Session s, Map<String, dynamic> row);

class _Table {
  const _Table(this.select, this.write, this.deleteById);

  /// Uygulama sütunlarını üreten SELECT (içinde WHERE yok).
  final String select;
  final _Writer write;

  /// $1 = uygulamadaki id.
  final String deleteById;
}

/// Zaman damgası -> uygulamanın kullandığı ISO metni.
String _ts(String col) => "to_char($col, 'YYYY-MM-DD\"T\"HH24:MI:SS.US')";
String _day(String col) => "to_char($col, 'YYYY-MM-DD')";
String _hm(String col) => "to_char($col, 'HH24:MI')";

/// Boş metni NULL yapar (tarih/saat sütunlarına yazarken).
Object? _nz(Object? v) => v is String && v.trim().isEmpty ? null : v;

bool _flag(Object? v) => v == true || v == 1;

List<dynamic> _jsonList(Object? v) {
  if (v is List) return v;
  if (v is String && v.isNotEmpty) return jsonDecode(v) as List;
  return const [];
}

Map<String, dynamic> _jsonMap(Object? v) {
  if (v is Map) return Map<String, dynamic>.from(v);
  if (v is String && v.isNotEmpty) {
    return Map<String, dynamic>.from(jsonDecode(v) as Map);
  }
  return {};
}

/// "2026-2027 Güz" -> "2026-2027-guz"
String termSlug(String name) {
  const tr = {'ç': 'c', 'ğ': 'g', 'ı': 'i', 'i̇': 'i', 'ö': 'o', 'ş': 's', 'ü': 'u'};
  var s = name.replaceAll('İ', 'i').replaceAll('I', 'ı').toLowerCase();
  tr.forEach((k, v) => s = s.replaceAll(k, v));
  s = s.replaceAll(RegExp(r'[^a-z0-9]+'), '-').replaceAll(RegExp(r'^-+|-+$'), '');
  return s.isEmpty ? 'donem' : s;
}

class PostgresRowStore implements RowStore {
  PostgresRowStore(this.config);

  final DbConfig config;
  Connection? _conn;

  Future<Connection> _connection() async {
    final c = _conn;
    if (c != null && c.isOpen) return c;
    final opened = await Connection.open(
      config.endpoint,
      settings: ConnectionSettings(
        sslMode: SslMode.disable,
        applicationName: 'ubys_sunucu',
        connectTimeout: const Duration(seconds: 10),
        onOpen: (c) async {
          await c.execute('SET search_path TO ubys');
        },
      ),
    );
    return _conn = opened;
  }

  @override
  Future<void> open() async {
    await _connection();
  }

  Future<void> close() async {
    await _conn?.close();
    _conn = null;
  }

  /// Şema kurulmuş mu, kaç kullanıcı var? (Sunucu açılışındaki denetim.)
  Future<int?> userCount() async {
    final c = await _connection();
    final exists = await c.execute(
        "SELECT to_regclass('ubys.users') IS NOT NULL");
    if (exists.first.first != true) return null;
    final r = await c.execute('SELECT count(*)::int FROM users');
    return r.first.first as int;
  }

  /// Birden çok komut içeren bir SQL dosyasını çalıştırır (schema.sql,
  /// seed.sql). psql'e özel "\" satırları atlanır.
  Future<void> runScript(String sql) async {
    final c = await _connection();
    final clean = sql
        .split('\n')
        .where((l) => !l.trimLeft().startsWith(r'\'))
        .join('\n');
    await c.execute(clean, queryMode: QueryMode.simple);
    await c.execute('SET search_path TO ubys');
  }

  // -------------------------------------------------------------------
  // RowStore
  // -------------------------------------------------------------------

  _Table _table(String name) {
    final t = _tables[name];
    if (t == null) throw StateError('Bilinmeyen tablo: $name');
    return t;
  }

  @override
  Future<List<Map<String, dynamic>>> rows(
    String table, {
    Map<String, Object?> where = const {},
  }) async {
    final t = _table(table);
    final params = <Object?>[];
    final conds = <String>[];
    where.forEach((k, v) {
      if (!RegExp(r'^[A-Za-z]+$').hasMatch(k)) {
        throw ArgumentError('Geçersiz alan: $k');
      }
      if (v == null) {
        conds.add('t."$k" IS NULL');
      } else {
        params.add(v is bool ? (v ? 1 : 0) : v);
        conds.add('t."$k" = \$${params.length}');
      }
    });
    final sql = StringBuffer('SELECT * FROM (${t.select}) t');
    if (conds.isNotEmpty) sql.write(' WHERE ${conds.join(' AND ')}');
    final c = await _connection();
    final result = await c.execute(sql.toString(), parameters: params);
    return [for (final r in result) Map<String, dynamic>.of(r.toColumnMap())];
  }

  @override
  Future<void> put(String table, Map<String, dynamic> row) =>
      putAll(table, [row]);

  @override
  Future<void> putAll(String table, List<Map<String, dynamic>> rows) async {
    if (rows.isEmpty) return;
    final t = _table(table);
    final c = await _connection();
    await c.runTx((s) async {
      for (final row in rows) {
        await t.write(s, row);
      }
    });
  }

  @override
  Future<void> remove(String table, Map<String, Object?> where) async {
    final t = _table(table);
    final ids = [for (final r in await rows(table, where: where)) r['id']];
    if (ids.isEmpty) return;
    final c = await _connection();
    await c.runTx((s) async {
      for (final id in ids) {
        await s.execute(t.deleteById, parameters: [id]);
      }
    });
  }

  // -------------------------------------------------------------------
  // Yardımcı yazıcılar
  // -------------------------------------------------------------------

  /// Dönem adını (2026-2027 Güz) terms tablosuna ekler, kimliğini döndürür.
  static Future<String?> _term(Session s, Object? name) async {
    if (name is! String || name.trim().isEmpty) return null;
    final id = termSlug(name);
    await s.execute(
      r'INSERT INTO terms (id, name) VALUES ($1, $2) ON CONFLICT DO NOTHING',
      parameters: [id, name],
    );
    return id;
  }

  /// Dersin değerlendirme planı yoksa varsayılan planı yazar (uygulama da
  /// plan girilmemiş derste varsayılanı kullanır).
  static Future<void> _ensureScheme(Session s, String courseId) async {
    final r = await s.execute(
      r'SELECT 1 FROM grading_schemes WHERE course_id = $1',
      parameters: [courseId],
    );
    if (r.isEmpty) {
      await _writeGrading(s, GradingScheme.defaults(courseId).toMap());
    }
  }

  static Future<void> _writeUser(Session s, Map<String, dynamic> u) async {
    final id = u['id'] as String;
    final role = u['role'] as String;
    // Rol değiştiyse eski alt kayıt silinir.
    if (role != 'ogrenci') {
      await s.execute(r'DELETE FROM students WHERE user_id = $1', parameters: [id]);
    }
    if (role != 'hoca') {
      await s.execute(r'DELETE FROM academics WHERE user_id = $1', parameters: [id]);
    }
    await s.execute(
      r'''
      INSERT INTO users (id, username, password_hash, role, full_name, department,
          email, card_balance, credentials_sent_at, must_change_password,
          failed_logins, locked_until, last_login_at, phone, personal_email, address,
          emergency_name, emergency_phone, photo_updated_at)
      VALUES ($1, $2, $3, $4::user_role, $5, $6, $7, $8::numeric,
          $9::timestamp, $10::boolean, $11::smallint, $12::timestamp, $13::timestamp,
          $14, $15, $16, $17, $18, $19::timestamp)
      ON CONFLICT (id) DO UPDATE SET
          username = EXCLUDED.username, password_hash = EXCLUDED.password_hash,
          role = EXCLUDED.role, full_name = EXCLUDED.full_name,
          department = EXCLUDED.department, email = EXCLUDED.email,
          card_balance = EXCLUDED.card_balance,
          credentials_sent_at = EXCLUDED.credentials_sent_at,
          must_change_password = EXCLUDED.must_change_password,
          failed_logins = EXCLUDED.failed_logins,
          locked_until = EXCLUDED.locked_until,
          last_login_at = EXCLUDED.last_login_at,
          phone = EXCLUDED.phone, personal_email = EXCLUDED.personal_email,
          address = EXCLUDED.address, emergency_name = EXCLUDED.emergency_name,
          emergency_phone = EXCLUDED.emergency_phone,
          photo_updated_at = EXCLUDED.photo_updated_at
      ''',
      parameters: [
        id,
        u['username'],
        u['passwordHash'] ?? '',
        role,
        u['name'],
        u['department'] ?? '',
        u['email'] ?? '',
        (u['cardBalance'] as num?) ?? 0,
        _nz(u['credentialsSentAt']),
        _flag(u['mustChangePassword']),
        (u['failedLogins'] as num?) ?? 0,
        _nz(u['lockedUntil']),
        _nz(u['lastLoginAt']),
        u['phone'] ?? '',
        u['personalEmail'] ?? '',
        u['address'] ?? '',
        u['emergencyName'] ?? '',
        u['emergencyPhone'] ?? '',
        _nz(u['photoUpdatedAt']),
      ],
    );
    if (role == 'ogrenci') {
      final year = (u['classYear'] as num?)?.toInt() ?? 1;
      await s.execute(
        r'''
        INSERT INTO students (user_id, student_no, class_year, advisor_id, status, frozen_terms)
        VALUES ($1, $2, $3::smallint, $4, $5::student_status, $6::smallint)
        ON CONFLICT (user_id) DO UPDATE SET
            student_no = EXCLUDED.student_no, class_year = EXCLUDED.class_year,
            advisor_id = EXCLUDED.advisor_id, status = EXCLUDED.status,
            frozen_terms = EXCLUDED.frozen_terms
        ''',
        parameters: [
          id,
          _nz(u['studentNo']) ?? id,
          year < 1 ? 1 : (year > 4 ? 4 : year),
          _nz(u['advisorId']),
          (u['status'] as String?) ?? 'aktif',
          (u['frozenTerms'] as num?) ?? 0,
        ],
      );
    } else if (role == 'hoca') {
      await s.execute(
        r'''
        INSERT INTO academics (user_id, title, office_hours) VALUES ($1, $2, $3)
        ON CONFLICT (user_id) DO UPDATE SET
            title = EXCLUDED.title, office_hours = EXCLUDED.office_hours
        ''',
        parameters: [id, u['title'], u['officeHours'] ?? ''],
      );
    }
  }

  static Future<void> _writeGrading(Session s, Map<String, dynamic> g) async {
    final courseId = g['id'] as String;
    final published = _jsonMap(g['publishedComponents']);
    await s.execute(
      r'''
      INSERT INTO grading_schemes (course_id, final_min, average_min, published, published_at)
      VALUES ($1, $2::numeric, $3::numeric, $4::boolean, $5::timestamp)
      ON CONFLICT (course_id) DO UPDATE SET
          final_min = EXCLUDED.final_min, average_min = EXCLUDED.average_min,
          published = EXCLUDED.published, published_at = EXCLUDED.published_at
      ''',
      parameters: [
        courseId,
        (g['finalMin'] as num?) ?? 50,
        (g['averageMin'] as num?) ?? 40,
        _flag(g['published']),
        _nz(g['publishedAt']),
      ],
    );
    final comps = [
      for (final c in _jsonList(g['components'])) Map<String, dynamic>.from(c as Map),
      {
        'id': GradingScheme.butunlemeId,
        'type': 'butunleme',
        'name': 'Bütünleme',
        'weight': 0,
      },
    ];
    final codes = [for (final c in comps) c['id'] as String];
    await s.execute(
      r'DELETE FROM grade_components WHERE course_id = $1 AND NOT (code = ANY($2::text[]))',
      parameters: [courseId, codes],
    );
    for (var i = 0; i < comps.length; i++) {
      final c = comps[i];
      await s.execute(
        r'''
        INSERT INTO grade_components (course_id, code, type, name, weight, position, published_at)
        VALUES ($1, $2, $3, $4, $5::numeric, $6::smallint, $7::timestamp)
        ON CONFLICT (course_id, code) DO UPDATE SET
            type = EXCLUDED.type, name = EXCLUDED.name, weight = EXCLUDED.weight,
            position = EXCLUDED.position, published_at = EXCLUDED.published_at
        ''',
        parameters: [
          courseId,
          c['id'],
          c['type'],
          c['name'],
          c['weight'] as num,
          c['type'] == 'butunleme' ? 99 : i + 1,
          _nz(published[c['id']]),
        ],
      );
    }
    await s.execute(r'DELETE FROM letter_scales WHERE course_id = $1',
        parameters: [courseId]);
    final scale = _jsonList(g['scale']);
    for (var i = 0; i < scale.length; i++) {
      final r = scale[i] as Map;
      await s.execute(
        r'''INSERT INTO letter_scales (course_id, letter, min_score, position)
            VALUES ($1, $2, $3::numeric, $4::smallint)''',
        parameters: [courseId, r['letter'], r['min'] as num, i + 1],
      );
    }
  }

  static Future<void> _writeEnrollment(Session s, Map<String, dynamic> e) async {
    final id = e['id'] as String;
    final courseId = e['courseId'] as String;
    final termId = await _term(s, e['term']);
    await _ensureScheme(s, courseId);
    await s.execute(
      r'''
      INSERT INTO enrollments (id, student_id, course_id, term_id, status, average,
          letter_grade, result_note, status_note, created_at)
      VALUES ($1, $2, $3, $4, $5::enrollment_status, $6::numeric, $7, $8, $9, $10::timestamp)
      ON CONFLICT (id) DO UPDATE SET
          status = EXCLUDED.status, average = EXCLUDED.average,
          letter_grade = EXCLUDED.letter_grade, result_note = EXCLUDED.result_note,
          status_note = EXCLUDED.status_note, created_at = EXCLUDED.created_at
      ''',
      parameters: [
        id,
        e['studentId'],
        courseId,
        termId,
        e['status'] ?? 'kayitli',
        e['average'] as num?,
        _nz(e['letterGrade']),
        e['resultNote'],
        e['statusNote'],
        _nz(e['createdAt']),
      ],
    );
    // Notlar: {bileşen: "85" | "G"} ve mazeret hakkı olan bileşenler.
    final scores = _jsonMap(e['scores']);
    final makeups = {for (final m in _jsonList(e['makeups'])) m as String};
    final valid = {
      for (final r in await s.execute(
        r'SELECT code FROM grade_components WHERE course_id = $1',
        parameters: [courseId],
      ))
        r.first as String,
    };
    final codes = {...scores.keys, ...makeups}.where(valid.contains).toList();
    await s.execute(
      r'DELETE FROM grades WHERE enrollment_id = $1 AND NOT (component_code = ANY($2::text[]))',
      parameters: [id, codes],
    );
    for (final code in codes) {
      final raw = (scores[code] as String?)?.trim().toUpperCase() ?? '';
      final absent = raw == 'G';
      final score = absent || raw.isEmpty ? null : double.tryParse(raw.replaceAll(',', '.'));
      await s.execute(
        r'''
        INSERT INTO grades (enrollment_id, course_id, component_code, score, absent, is_makeup)
        VALUES ($1, $2, $3, $4::numeric, $5::boolean, $6::boolean)
        ON CONFLICT (enrollment_id, component_code) DO UPDATE SET
            score = EXCLUDED.score, absent = EXCLUDED.absent, is_makeup = EXCLUDED.is_makeup
        ''',
        parameters: [id, courseId, code, score, absent, makeups.contains(code)],
      );
    }
  }

  static Future<void> _writeExamSlot(Session s, Map<String, dynamic> x) async {
    final id = x['id'] as String;
    await s.execute(
      r'''
      INSERT INTO exam_schedule (id, course_id, kind, exam_date, start_time, end_time, note)
      VALUES ($1, $2, $3, $4::date, $5::time, $6::time, $7)
      ON CONFLICT (id) DO UPDATE SET
          course_id = EXCLUDED.course_id, kind = EXCLUDED.kind,
          exam_date = EXCLUDED.exam_date, start_time = EXCLUDED.start_time,
          end_time = EXCLUDED.end_time, note = EXCLUDED.note
      ''',
      parameters: [
        id, x['courseId'], x['kind'], x['date'], x['startTime'], x['endTime'], x['note'] ?? '',
      ],
    );
    await s.execute(r'DELETE FROM exam_rooms WHERE exam_id = $1', parameters: [id]);
    final rooms = _jsonList(x['roomIds']);
    for (var i = 0; i < rooms.length; i++) {
      await s.execute(
        r'''INSERT INTO exam_rooms (exam_id, classroom_id, position)
            VALUES ($1, $2, $3::smallint) ON CONFLICT DO NOTHING''',
        parameters: [id, rooms[i], i + 1],
      );
    }
  }

  static Future<void> _writeExam(Session s, Map<String, dynamic> x) async {
    final id = x['id'] as String;
    await s.execute(
      r'''
      INSERT INTO online_exams (id, course_id, title, description, start_at, end_at,
          duration_minutes, component_code, show_results, created_at)
      VALUES ($1, $2, $3, $4, $5::timestamp, $6::timestamp, $7::int, $8, $9::boolean, $10::timestamp)
      ON CONFLICT (id) DO UPDATE SET
          course_id = EXCLUDED.course_id, title = EXCLUDED.title,
          description = EXCLUDED.description, start_at = EXCLUDED.start_at,
          end_at = EXCLUDED.end_at, duration_minutes = EXCLUDED.duration_minutes,
          component_code = EXCLUDED.component_code,
          show_results = EXCLUDED.show_results, created_at = EXCLUDED.created_at
      ''',
      parameters: [
        id,
        x['courseId'],
        x['title'],
        x['description'] ?? '',
        x['startAt'],
        x['endAt'],
        x['durationMinutes'],
        _nz(x['componentId']),
        _flag(x['showResults']),
        _nz(x['createdAt']),
      ],
    );
    await s.execute(r'DELETE FROM exam_questions WHERE exam_id = $1', parameters: [id]);
    final qs = _jsonList(x['questions']);
    for (var i = 0; i < qs.length; i++) {
      final q = qs[i] as Map;
      await s.execute(
        r'''INSERT INTO exam_questions (exam_id, position, question, options, correct_index, points)
            VALUES ($1, $2::smallint, $3, $4::text[], $5::smallint, $6::numeric)''',
        parameters: [
          id,
          i + 1,
          q['text'],
          [for (final o in q['options'] as List) o as String],
          q['correctIndex'],
          q['points'] as num,
        ],
      );
    }
  }

  /// Basit tek tablolu upsert: [cols] uygulama alanı -> "sütun::tür".
  static _Writer _simple(String table, String pk, Map<String, String> cols,
      {Map<String, Object? Function(Map<String, dynamic>)> compute = const {}}) {
    final names = <String>[];
    final values = <String>[];
    final keys = <String>[];
    var i = 0;
    cols.forEach((appKey, spec) {
      final parts = spec.split('::');
      names.add(parts[0]);
      i++;
      values.add(parts.length > 1 ? '\$$i::${parts[1]}' : '\$$i');
      keys.add(appKey);
    });
    final updates = [
      for (final n in names)
        if (n != pk) '$n = EXCLUDED.$n',
    ];
    final sql = 'INSERT INTO $table (${names.join(', ')}) VALUES (${values.join(', ')}) '
        'ON CONFLICT ($pk) DO '
        '${updates.isEmpty ? 'NOTHING' : 'UPDATE SET ${updates.join(', ')}'}';
    return (s, row) async {
      final params = <Object?>[];
      for (var k = 0; k < keys.length; k++) {
        final key = keys[k];
        final type = cols[key]!.contains('::') ? cols[key]!.split('::')[1] : '';
        var v = compute.containsKey(key) ? compute[key]!(row) : row[key];
        if (type == 'boolean') v = _flag(v);
        if (type.startsWith('timestamp') || type == 'date' || type == 'time') v = _nz(v);
        params.add(v);
      }
      await s.execute(sql, parameters: params);
    };
  }

  /// Var olmayan kullanıcıya bağlanmaması gereken alanlar için (ör. işlem
  /// kaydı, e-posta): kullanıcı yoksa NULL yazılır.
  static Future<String?> _existingUser(Session s, Object? id) async {
    if (id is! String || id.isEmpty) return null;
    final r = await s.execute(r'SELECT 1 FROM users WHERE id = $1', parameters: [id]);
    return r.isEmpty ? null : id;
  }

  static final Map<String, _Table> _tables = {
    'settings': _Table(
      '''
      SELECT 'system' AS id, s.registration_phase::text AS phase, t.name AS term,
             s.upper_min_gano::float8 AS "upperMinGano", s.meal_price::float8 AS "mealPrice",
             s.grade_phase::text AS "gradePhase", ${_day('t.start_date')} AS "termStart",
             s.enforce_final_weight::int AS "enforceFinalWeight"
      FROM system_settings s JOIN terms t ON t.id = s.current_term_id
      ''',
      (s, r) async {
        final termId = await _term(s, r['term']);
        if (_nz(r['termStart']) != null) {
          await s.execute(r'UPDATE terms SET start_date = $2::date WHERE id = $1',
              parameters: [termId, r['termStart']]);
        }
        await s.execute(
          r'''
          INSERT INTO system_settings (id, current_term_id, registration_phase, grade_phase,
              upper_min_gano, meal_price, enforce_final_weight)
          VALUES ('system', $1, $2::registration_phase, $3::grade_entry_phase,
              $4::numeric, $5::numeric, $6::boolean)
          ON CONFLICT (id) DO UPDATE SET
              current_term_id = EXCLUDED.current_term_id,
              registration_phase = EXCLUDED.registration_phase,
              grade_phase = EXCLUDED.grade_phase, upper_min_gano = EXCLUDED.upper_min_gano,
              meal_price = EXCLUDED.meal_price,
              enforce_final_weight = EXCLUDED.enforce_final_weight
          ''',
          parameters: [
            termId,
            r['phase'],
            r['gradePhase'],
            r['upperMinGano'] as num,
            r['mealPrice'] as num,
            _flag(r['enforceFinalWeight']),
          ],
        );
      },
      r"DELETE FROM system_settings WHERE id = 'system' AND $1::text IS NOT NULL",
    ),
    'users': _Table(
      '''
      SELECT u.id, u.full_name AS name, u.username, u.password_hash AS "passwordHash",
             u.role::text AS role, u.department, u.email, s.student_no AS "studentNo",
             a.title, COALESCE(s.class_year, 0)::int AS "classYear",
             s.advisor_id AS "advisorId", u.card_balance::float8 AS "cardBalance",
             ${_ts('u.credentials_sent_at')} AS "credentialsSentAt",
             u.must_change_password::int AS "mustChangePassword",
             u.failed_logins::int AS "failedLogins",
             ${_ts('u.locked_until')} AS "lockedUntil",
             ${_ts('u.last_login_at')} AS "lastLoginAt",
             COALESCE(s.status::text, 'aktif') AS status,
             COALESCE(s.frozen_terms, 0)::int AS "frozenTerms",
             COALESCE(a.office_hours, '') AS "officeHours",
             u.phone, u.personal_email AS "personalEmail", u.address,
             u.emergency_name AS "emergencyName", u.emergency_phone AS "emergencyPhone",
             ${_ts('u.photo_updated_at')} AS "photoUpdatedAt"
      FROM users u
      LEFT JOIN students s ON s.user_id = u.id
      LEFT JOIN academics a ON a.user_id = u.id
      ''',
      _writeUser,
      r'DELETE FROM users WHERE id = $1',
    ),
    'user_photos': _Table(
      '''
      SELECT user_id AS id, translate(encode(image, 'base64'), E'\\n', '') AS image,
             ${_ts('updated_at')} AS "updatedAt"
      FROM user_photos
      ''',
      (s, r) async {
        await s.execute(
          r'''
          INSERT INTO user_photos (user_id, image, updated_at)
          VALUES ($1, decode($2, 'base64'), $3::timestamp)
          ON CONFLICT (user_id) DO UPDATE SET
              image = EXCLUDED.image, updated_at = EXCLUDED.updated_at
          ''',
          parameters: [r['id'], r['image'], r['updatedAt']],
        );
      },
      r'DELETE FROM user_photos WHERE user_id = $1',
    ),
    'demo_accounts': _Table(
      'SELECT user_id AS id, label, position::int AS position FROM demo_accounts',
      _simple('demo_accounts', 'user_id', {
        'id': 'user_id',
        'label': 'label',
        'position': 'position::smallint',
      }),
      r'DELETE FROM demo_accounts WHERE user_id = $1',
    ),
    'classrooms': _Table(
      'SELECT id, name, building, capacity::int AS capacity, type FROM classrooms',
      _simple('classrooms', 'id', {
        'id': 'id',
        'name': 'name',
        'building': 'building',
        'capacity': 'capacity::int',
        'type': 'type',
      }),
      r'DELETE FROM classrooms WHERE id = $1',
    ),
    'courses': _Table(
      '''
      SELECT id, code, name, credit::int AS credit, ects::int AS ects,
             class_year::int AS "classYear", course_type AS type, teacher_id AS "teacherId",
             COALESCE(classroom_id, '') AS "classroomId", day::int AS day,
             ${_hm('start_time')} AS "startTime", ${_hm('end_time')} AS "endTime",
             quota::int AS quota, practical::int AS practical,
             COALESCE(syllabus::text, '') AS syllabus
      FROM courses
      ''',
      _simple('courses', 'id', {
        'id': 'id',
        'code': 'code',
        'name': 'name',
        'credit': 'credit::smallint',
        'ects': 'ects::smallint',
        'classYear': 'class_year::smallint',
        'type': 'course_type',
        'teacherId': 'teacher_id',
        'classroomId': 'classroom_id',
        'day': 'day::smallint',
        'startTime': 'start_time::time',
        'endTime': 'end_time::time',
        'quota': 'quota::int',
        'practical': 'practical::boolean',
        'syllabus': 'syllabus::jsonb',
      }, compute: {
        'classroomId': (r) => _nz(r['classroomId']),
        'syllabus': (r) => _nz(r['syllabus']),
      }),
      r'DELETE FROM courses WHERE id = $1',
    ),
    'calendar_events': _Table(
      '''
      SELECT e.id, t.name AS term, e.title, e.type,
             ${_day('e.start_date')} AS start, ${_day('e.end_date')} AS "end"
      FROM calendar_events e LEFT JOIN terms t ON t.id = e.term_id
      ''',
      (s, r) async {
        final termId = await _term(s, r['term']);
        await _simple('calendar_events', 'id', {
          'id': 'id',
          'term': 'term_id',
          'title': 'title',
          'type': 'type',
          'start': 'start_date::date',
          'end': 'end_date::date',
        }, compute: {
          'term': (_) => termId,
        })(s, r);
      },
      r'DELETE FROM calendar_events WHERE id = $1',
    ),
    'registrations': _Table(
      '''
      SELECT r.id, r.student_id AS "studentId", t.name AS term, r.stage::text AS stage,
             r.note, ${_ts('r.updated_at')} AS "updatedAt"
      FROM term_registrations r JOIN terms t ON t.id = r.term_id
      ''',
      (s, r) async {
        final termId = await _term(s, r['term']);
        await _simple('term_registrations', 'id', {
          'id': 'id',
          'studentId': 'student_id',
          'term': 'term_id',
          'stage': 'stage::registration_stage',
          'note': 'note',
          'updatedAt': 'updated_at::timestamp',
        }, compute: {
          'term': (_) => termId,
        })(s, r);
      },
      r'DELETE FROM term_registrations WHERE id = $1',
    ),
    'enrollments': _Table(
      '''
      SELECT e.id, e.student_id AS "studentId", e.course_id AS "courseId", t.name AS term,
             e.status::text AS status,
             COALESCE((SELECT json_object_agg(g.component_code,
                         CASE WHEN g.absent THEN 'G' ELSE trim_scale(g.score)::text END)
                       FROM grades g
                       WHERE g.enrollment_id = e.id AND (g.absent OR g.score IS NOT NULL)),
                      '{}'::json)::text AS scores,
             e.average::float8 AS average, e.letter_grade AS "letterGrade",
             e.result_note AS "resultNote", e.status_note AS "statusNote",
             ${_ts('e.created_at')} AS "createdAt",
             COALESCE((SELECT json_agg(g.component_code ORDER BY g.component_code)
                       FROM grades g WHERE g.enrollment_id = e.id AND g.is_makeup),
                      '[]'::json)::text AS makeups
      FROM enrollments e JOIN terms t ON t.id = e.term_id
      ''',
      _writeEnrollment,
      r'DELETE FROM enrollments WHERE id = $1',
    ),
    'advisor_notes': _Table(
      '''
      SELECT n.id, n.student_id AS "studentId", n.advisor_id AS "advisorId",
             COALESCE(concat_ws(' ', NULLIF(a.title, ''), u.full_name), '') AS "advisorName", n.body AS text,
             ${_ts('n.created_at')} AS "createdAt"
      FROM advisor_notes n LEFT JOIN users u ON u.id = n.advisor_id
      LEFT JOIN academics a ON a.user_id = n.advisor_id
      ''',
      _simple('advisor_notes', 'id', {
        'id': 'id',
        'studentId': 'student_id',
        'advisorId': 'advisor_id',
        'text': 'body',
        'createdAt': 'created_at::timestamp',
      }),
      r'DELETE FROM advisor_notes WHERE id = $1',
    ),
    'grading': _Table(
      '''
      SELECT g.course_id AS id,
             COALESCE((SELECT json_agg(json_build_object('id', c.code, 'type', c.type,
                         'name', c.name, 'weight', c.weight::float8) ORDER BY c.position)
                       FROM grade_components c
                       WHERE c.course_id = g.course_id AND c.type <> 'butunleme'),
                      '[]'::json)::text AS components,
             COALESCE((SELECT json_agg(json_build_object('letter', l.letter,
                         'min', l.min_score::float8) ORDER BY l.position)
                       FROM letter_scales l WHERE l.course_id = g.course_id),
                      '[]'::json)::text AS scale,
             g.final_min::float8 AS "finalMin", g.average_min::float8 AS "averageMin",
             g.published::int AS published, ${_ts('g.published_at')} AS "publishedAt",
             COALESCE((SELECT json_object_agg(c.code, ${_ts('c.published_at')})
                       FROM grade_components c
                       WHERE c.course_id = g.course_id AND c.published_at IS NOT NULL),
                      '{}'::json)::text AS "publishedComponents"
      FROM grading_schemes g
      ''',
      _writeGrading,
      r'DELETE FROM grading_schemes WHERE course_id = $1',
    ),
    'attendance_sessions': _Table(
      '''
      SELECT id, course_id AS "courseId", ${_day('session_date')} AS date,
             COALESCE(${_hm('start_time')}, '') AS "startTime",
             COALESCE(${_hm('end_time')}, '') AS "endTime",
             photo, COALESCE(note, '') AS note, ${_ts('created_at')} AS "createdAt"
      FROM attendance_sessions
      ''',
      _simple('attendance_sessions', 'id', {
        'id': 'id',
        'courseId': 'course_id',
        'date': 'session_date::date',
        'startTime': 'start_time::time',
        'endTime': 'end_time::time',
        'photo': 'photo',
        'note': 'note',
        'createdAt': 'created_at::timestamp',
      }),
      r'DELETE FROM attendance_sessions WHERE id = $1',
    ),
    'attendance': _Table(
      '''
      SELECT id, course_id AS "courseId", student_id AS "studentId",
             ${_day('attendance_date')} AS date, is_present::int AS "isPresent"
      FROM attendance_records
      ''',
      _simple('attendance_records', 'id', {
        'id': 'id',
        'courseId': 'course_id',
        'studentId': 'student_id',
        'date': 'attendance_date::date',
        'isPresent': 'is_present::boolean',
      }),
      r'DELETE FROM attendance_records WHERE id = $1',
    ),
    'exam_schedule': _Table(
      '''
      SELECT x.id, x.course_id AS "courseId", x.kind, ${_day('x.exam_date')} AS date,
             ${_hm('x.start_time')} AS "startTime", ${_hm('x.end_time')} AS "endTime",
             COALESCE((SELECT json_agg(r.classroom_id ORDER BY r.position)
                       FROM exam_rooms r WHERE r.exam_id = x.id), '[]'::json)::text AS "roomIds",
             COALESCE(x.note, '') AS note
      FROM exam_schedule x
      ''',
      _writeExamSlot,
      r'DELETE FROM exam_schedule WHERE id = $1',
    ),
    'exams': _Table(
      '''
      SELECT x.id, x.course_id AS "courseId", x.title, COALESCE(x.description, '') AS description,
             ${_ts('x.start_at')} AS "startAt", ${_ts('x.end_at')} AS "endAt",
             x.duration_minutes AS "durationMinutes",
             COALESCE((SELECT json_agg(json_build_object('text', q.question,
                         'options', to_json(q.options), 'correctIndex', q.correct_index,
                         'points', q.points::float8) ORDER BY q.position)
                       FROM exam_questions q WHERE q.exam_id = x.id), '[]'::json)::text AS questions,
             x.component_code AS "componentId", x.show_results::int AS "showResults",
             ${_ts('x.created_at')} AS "createdAt"
      FROM online_exams x
      ''',
      _writeExam,
      r'DELETE FROM online_exams WHERE id = $1',
    ),
    'submissions': _Table(
      '''
      SELECT id, exam_id AS "examId", student_id AS "studentId",
             to_json(answers)::text AS answers, score::float8 AS score,
             max_score::float8 AS "maxScore", ${_ts('started_at')} AS "startedAt",
             ${_ts('submitted_at')} AS "submittedAt"
      FROM exam_submissions
      ''',
      _simple('exam_submissions', 'id', {
        'id': 'id',
        'examId': 'exam_id',
        'studentId': 'student_id',
        'answers': 'answers::smallint[]',
        'score': 'score::numeric',
        'maxScore': 'max_score::numeric',
        'startedAt': 'started_at::timestamp',
        'submittedAt': 'submitted_at::timestamp',
      }, compute: {
        'answers': (r) => [for (final a in _jsonList(r['answers'])) (a as num).toInt()],
      }),
      r'DELETE FROM exam_submissions WHERE id = $1',
    ),
    'messages': _Table(
      '''
      SELECT m.id, m.sender_id AS "senderId", COALESCE(concat_ws(' ', NULLIF(a.title, ''), u.full_name), '') AS "senderName",
             m.receiver_id AS "receiverId", m.body AS content,
             ${_ts('m.sent_at')} AS timestamp
      FROM messages m LEFT JOIN users u ON u.id = m.sender_id
      LEFT JOIN academics a ON a.user_id = m.sender_id
      ''',
      _simple('messages', 'id', {
        'id': 'id',
        'senderId': 'sender_id',
        'receiverId': 'receiver_id',
        'content': 'body',
        'timestamp': 'sent_at::timestamp',
      }),
      r'DELETE FROM messages WHERE id = $1',
    ),
    'announcements': _Table(
      '''
      SELECT id, author_id AS "authorId", author_name AS "authorName",
             author_role AS "authorRole", course_id AS "courseId", title, body AS content,
             to_json(channels)::text AS channels, ${_ts('created_at')} AS timestamp
      FROM announcements
      ''',
      (s, r) async {
        final author = await _existingUser(s, r['authorId']);
        await _simple('announcements', 'id', {
          'id': 'id',
          'authorId': 'author_id',
          'authorName': 'author_name',
          'authorRole': 'author_role',
          'courseId': 'course_id',
          'title': 'title',
          'content': 'body',
          'channels': 'channels::text[]',
          'timestamp': 'created_at::timestamp',
        }, compute: {
          'authorId': (_) => author,
          'courseId': (r) => _nz(r['courseId']),
          'channels': (r) => [for (final c in _jsonList(r['channels'])) c as String],
        })(s, r);
      },
      r'DELETE FROM announcements WHERE id = $1',
    ),
    'notifications': _Table(
      '''
      SELECT id, user_id AS "userId", title, body, type,
             ${_ts('created_at')} AS "createdAt", is_read::int AS "isRead"
      FROM notifications
      ''',
      _simple('notifications', 'id', {
        'id': 'id',
        'userId': 'user_id',
        'title': 'title',
        'body': 'body',
        'type': 'type',
        'createdAt': 'created_at::timestamp',
        'isRead': 'is_read::boolean',
      }),
      r'DELETE FROM notifications WHERE id = $1',
    ),
    'emails': _Table(
      '''
      SELECT id, to_user_id AS "toUserId", to_address AS "toAddress", from_name AS "fromName",
             subject, body, category, ${_ts('created_at')} AS "createdAt"
      FROM emails
      ''',
      (s, r) async {
        final to = await _existingUser(s, r['toUserId']);
        await _simple('emails', 'id', {
          'id': 'id',
          'toUserId': 'to_user_id',
          'toAddress': 'to_address',
          'fromName': 'from_name',
          'subject': 'subject',
          'body': 'body',
          'category': 'category',
          'createdAt': 'created_at::timestamp',
        }, compute: {
          'toUserId': (_) => to,
        })(s, r);
      },
      r'DELETE FROM emails WHERE id = $1',
    ),
    'petitions': _Table(
      '''
      SELECT p.id, p.type::text AS type, p.status::text AS status, p.student_id AS "studentId",
             p.requester_id AS "requesterId", COALESCE(concat_ws(' ', NULLIF(a.title, ''), u.full_name), '') AS "requesterName",
             p.course_id AS "courseId", p.component_code AS "componentId",
             COALESCE(p.reason, '') AS reason, COALESCE(p.category, '') AS category,
             p.attachment, COALESCE(p.semesters, 0)::int AS semesters,
             p.old_value AS "oldValue", p.new_value AS "newValue",
             COALESCE(p.teacher_note, '') AS "teacherNote",
             COALESCE(p.decision_note, '') AS "decisionNote", p.decided_by AS "decidedBy",
             ${_ts('p.created_at')} AS "createdAt", ${_ts('p.decided_at')} AS "decidedAt"
      FROM petitions p LEFT JOIN users u ON u.id = p.requester_id
      LEFT JOIN academics a ON a.user_id = p.requester_id
      ''',
      _simple('petitions', 'id', {
        'id': 'id',
        'type': 'type::petition_type',
        'status': 'status::petition_status',
        'studentId': 'student_id',
        'requesterId': 'requester_id',
        'courseId': 'course_id',
        'componentId': 'component_code',
        'reason': 'reason',
        'category': 'category',
        'attachment': 'attachment',
        'semesters': 'semesters::smallint',
        'oldValue': 'old_value',
        'newValue': 'new_value',
        'teacherNote': 'teacher_note',
        'decisionNote': 'decision_note',
        'decidedBy': 'decided_by',
        'createdAt': 'created_at::timestamp',
        'decidedAt': 'decided_at::timestamp',
      }, compute: {
        'courseId': (r) => _nz(r['courseId']),
      }),
      r'DELETE FROM petitions WHERE id = $1',
    ),
    'student_requests': _Table(
      '''
      SELECT id, student_id AS "studentId", kind, subject, COALESCE(details, '') AS details,
             status::text AS status, COALESCE(decision_note, '') AS "decisionNote",
             decided_by AS "decidedBy", document_code AS code,
             ${_ts('created_at')} AS "createdAt", ${_ts('decided_at')} AS "decidedAt"
      FROM student_requests
      ''',
      _simple('student_requests', 'id', {
        'id': 'id',
        'studentId': 'student_id',
        'kind': 'kind',
        'subject': 'subject',
        'details': 'details',
        'status': 'status::request_status',
        'decisionNote': 'decision_note',
        'decidedBy': 'decided_by',
        'code': 'document_code',
        'createdAt': 'created_at::timestamp',
        'decidedAt': 'decided_at::timestamp',
      }),
      r'DELETE FROM student_requests WHERE id = $1',
    ),
    'card_tx': _Table(
      '''
      SELECT id, user_id AS "userId", amount::float8 AS amount, type,
             COALESCE(description, '') AS description,
             COALESCE(${_day('tx_date')}, '') AS date, ${_ts('created_at')} AS "createdAt"
      FROM card_transactions
      ''',
      _simple('card_transactions', 'id', {
        'id': 'id',
        'userId': 'user_id',
        'amount': 'amount::numeric',
        'type': 'type',
        'description': 'description',
        'date': 'tx_date::date',
        'createdAt': 'created_at::timestamp',
      }),
      r'DELETE FROM card_transactions WHERE id = $1',
    ),
    'meal_menus': _Table(
      '''
      SELECT ${_day('menu_date')} AS id, soup, main_dish AS main, side_dish AS side,
             dessert, calories
      FROM meal_menus
      ''',
      _simple('meal_menus', 'menu_date', {
        'id': 'menu_date::date',
        'soup': 'soup',
        'main': 'main_dish',
        'side': 'side_dish',
        'dessert': 'dessert',
        'calories': 'calories::int',
      }),
      r'DELETE FROM meal_menus WHERE menu_date = $1::date',
    ),
    'survey_questions': _Table(
      'SELECT id, position::int AS position, question AS text FROM survey_questions',
      _simple('survey_questions', 'id', {
        'id': 'id',
        'position': 'position::smallint',
        'text': 'question',
      }),
      r'DELETE FROM survey_questions WHERE id = $1',
    ),
    'survey_responses': _Table(
      '''
      SELECT r.id, r.course_id AS "courseId", t.name AS term,
             to_json(r.answers)::text AS answers, ${_day('r.created_on')} AS "createdOn"
      FROM survey_responses r JOIN terms t ON t.id = r.term_id
      ''',
      (s, r) async {
        final termId = await _term(s, r['term']);
        await _simple('survey_responses', 'id', {
          'id': 'id',
          'courseId': 'course_id',
          'term': 'term_id',
          'answers': 'answers::smallint[]',
          'createdOn': 'created_on::date',
        }, compute: {
          'term': (_) => termId,
          'answers': (r) => [for (final a in _jsonList(r['answers'])) (a as num).toInt()],
        })(s, r);
      },
      r'DELETE FROM survey_responses WHERE id = $1',
    ),
    'survey_completions': _Table(
      '''
      SELECT c.student_id || '|' || c.course_id || '|' || t.name AS id,
             c.student_id AS "studentId", c.course_id AS "courseId", t.name AS term
      FROM survey_completions c JOIN terms t ON t.id = c.term_id
      ''',
      (s, r) async {
        final termId = await _term(s, r['term']);
        await s.execute(
          r'''INSERT INTO survey_completions (student_id, course_id, term_id)
              VALUES ($1, $2, $3) ON CONFLICT DO NOTHING''',
          parameters: [r['studentId'], r['courseId'], termId],
        );
      },
      r'''DELETE FROM survey_completions c USING terms t
          WHERE t.id = c.term_id AND c.student_id || '|' || c.course_id || '|' || t.name = $1''',
    ),
    'audit_log': _Table(
      '''
      SELECT id, ${_ts('at')} AS at, user_id AS "userId", COALESCE(user_name, '') AS "userName",
             COALESCE(role, '') AS role, action, COALESCE(detail, '') AS detail
      FROM audit_log
      ''',
      (s, r) async {
        final user = await _existingUser(s, r['userId']);
        await _simple('audit_log', 'id', {
          'id': 'id',
          'at': 'at::timestamp',
          'userId': 'user_id',
          'userName': 'user_name',
          'role': 'role',
          'action': 'action',
          'detail': 'detail',
        }, compute: {
          'userId': (_) => user,
        })(s, r);
      },
      r'DELETE FROM audit_log WHERE id = $1',
    ),
  };

  /// Toplu yüklemede (seed) tabloların yazılma sırası: önce bağlanılan
  /// tablolar (kullanıcı, ders, değerlendirme planı), sonra bağlananlar.
  static const loadOrder = [
    'settings',
    'users',
    'user_photos',
    'demo_accounts',
    'classrooms',
    'courses',
    'grading',
    'calendar_events',
    'registrations',
    'enrollments',
    'advisor_notes',
    'attendance_sessions',
    'attendance',
    'exam_schedule',
    'exams',
    'submissions',
    'messages',
    'announcements',
    'notifications',
    'emails',
    'petitions',
    'student_requests',
    'card_tx',
    'meal_menus',
    'survey_questions',
    'survey_responses',
    'survey_completions',
    'audit_log',
  ];

  static Set<String> get tableNames => _tables.keys.toSet();
}
