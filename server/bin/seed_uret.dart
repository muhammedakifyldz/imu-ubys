// database/seed.sql dosyasını üretir (geliştirici aracı; normal kurulumda
// gerekmez, hazır seed.sql kullanılır).
//
//   cd server
//   dart run bin/seed_uret.dart --pg-bin C:\pgsql\bin
//
// 1. database/schema.sql ile şemayı sıfırdan kurar.
// 2. database/demo_data.dart'taki örnek verileri sunucunun kullandığı
//    PostgresRowStore üzerinden yazar (uygulamayla aynı yol).
// 3. Her tabloyu geri okuyup yazılanla karşılaştırır (doğrulama).
// 4. pg_dump ile verileri database/seed.sql dosyasına döker.
import 'dart:convert';
import 'dart:io';

import '../../database/demo_data.dart';
import 'src/postgres_row_store.dart';

Future<void> main(List<String> args) async {
  var pgBin = r'C:\pgsql\bin';
  for (var i = 0; i < args.length; i++) {
    if (args[i] == '--pg-bin') pgBin = args[++i];
  }
  final serverDir = File.fromUri(Platform.script).parent.parent;
  final root = serverDir.parent.path;
  final sep = Platform.pathSeparator;
  final config = DbConfig.fromJson(jsonDecode(
          File('${serverDir.path}${sep}veri${sep}veritabani.json').readAsStringSync())
      as Map<String, dynamic>);

  final store = PostgresRowStore(config);
  await store.open();
  stdout.writeln('Şema kuruluyor (${config.label})...');
  await store.runScript(File('$root${sep}database${sep}schema.sql').readAsStringSync());

  final generatedAt = DateTime.now();
  final data = DemoData.build();
  final unknown = data.keys.toSet().difference(PostgresRowStore.tableNames);
  if (unknown.isNotEmpty) throw StateError('Eşlenmemiş tablolar: $unknown');

  for (final table in PostgresRowStore.loadOrder) {
    final rows = _rowsOf(data[table]);
    await store.putAll(table, rows);
    stdout.writeln('  ${table.padRight(20)} ${rows.length} satır');
  }

  // Doğrulama: yazılan her satır aynı biçimde geri okunmalı.
  var problems = 0;
  for (final table in PostgresRowStore.loadOrder) {
    final written = {for (final r in _rowsOf(data[table])) r['id'] as String: r};
    final read = {for (final r in await store.rows(table)) r['id'] as String: r};
    if (written.length != read.length) {
      stdout.writeln('FARK $table: ${written.length} yazıldı, ${read.length} okundu');
      problems++;
    }
    for (final e in written.entries) {
      final back = read[e.key];
      if (back == null) {
        stdout.writeln('FARK $table/${e.key}: geri okunamadı');
        problems++;
        continue;
      }
      for (final k in e.value.keys) {
        final a = _norm(e.value[k]);
        final b = _norm(back[k]);
        if (jsonEncode(a) != jsonEncode(b)) {
          if (problems < 40) {
            stdout.writeln('FARK $table/${e.key}.$k: ${jsonEncode(a)} <> ${jsonEncode(b)}');
          }
          problems++;
        }
      }
    }
  }
  stdout.writeln(problems == 0
      ? 'Doğrulama: tüm tablolar yazıldığı gibi okundu.'
      : 'Doğrulama: $problems fark bulundu!');
  await store.close();
  if (problems > 0) exit(1);

  final dump = await Process.run(
    '$pgBin${sep}pg_dump.exe',
    [
      '--data-only', '--column-inserts', '--rows-per-insert=100',
      '--schema=ubys', '--no-owner', '--no-privileges',
      '-h', config.host, '-p', '${config.port}', '-U', config.username, config.database,
    ],
    environment: {'PGPASSWORD': config.password, 'PGCLIENTENCODING': 'UTF8'},
    stdoutEncoding: utf8,
  );
  if (dump.exitCode != 0) throw StateError('pg_dump: ${dump.stderr}');
  final body = (dump.stdout as String)
      .split('\n')
      .where((l) => !l.startsWith(r'\'))
      .map((l) => l.trimRight())
      .join('\n')
      .replaceAll(RegExp(r'\n{3,}'), '\n\n');
  final stamp = generatedAt.toIso8601String().substring(0, 19).replaceAll('T', ' ');
  final out = StringBuffer()
    ..writeln('-- =====================================================================')
    ..writeln('-- İMÜ ÜBYS (ders projesi) — örnek (demo) veriler')
    ..writeln('-- =====================================================================')
    ..writeln('-- Önce schema.sql çalıştırılmalıdır:')
    ..writeln('--   psql -U ubys_app -d ubys -f database/schema.sql')
    ..writeln('--   psql -U ubys_app -d ubys -f database/seed.sql')
    ..writeln('--')
    ..writeln('-- Kişiler, numaralar ve notlar UYDURMADIR (gerçek öğrenci bilgisi yoktur).')
    ..writeln('-- Tüm demo hesaplarının şifresi: ${DemoData.demoPassword}')
    ..writeln('-- (Şifreler veritabanında PBKDF2 özeti olarak durur, açık hâli tutulmaz.)')
    ..writeln('--')
    ..writeln('-- Bu dosya server/bin/seed_uret.dart ile üretildi ($stamp).')
    ..writeln('-- =====================================================================')
    ..writeln()
    ..writeln(body.trim())
    ..writeln()
    ..writeln('-- ---------------------------------------------------------------------')
    ..writeln('-- Demo senaryosu "bugüne" göre ayarlanır: açık online sınav, yaklaşan')
    ..writeln('-- sınav ve dün ilan edilen BIL301 vizesi (itiraz süresi açık) bu dosyanın')
    ..writeln('-- üretildiği ana göre kaydedildi; yükleme anına kaydırılır.')
    ..writeln('-- ---------------------------------------------------------------------')
    ..writeln(r'DO $$')
    ..writeln('DECLARE')
    ..writeln("    d interval := date_trunc('second', localtimestamp) - TIMESTAMP '$stamp';")
    ..writeln('BEGIN')
    ..writeln('    UPDATE ubys.online_exams SET start_at = start_at + d, end_at = end_at + d,')
    ..writeln('           created_at = created_at + d;')
    ..writeln('    UPDATE ubys.exam_submissions SET started_at = started_at + d,')
    ..writeln('           submitted_at = submitted_at + d;')
    ..writeln('    UPDATE ubys.grade_components SET published_at = published_at + d')
    ..writeln("     WHERE course_id = 'bil301' AND code = 'vize1';")
    ..writeln(r'END $$;');
  final file = File('$root${sep}database${sep}seed.sql');
  await file.writeAsString(out.toString());
  stdout.writeln('Yazıldı: ${file.path} (${(file.lengthSync() / 1024).round()} KB)');
}

List<Map<String, dynamic>> _rowsOf(Object? v) {
  if (v == null) return const [];
  if (v is Map) return [Map<String, dynamic>.from(v)];
  return [for (final r in v as List) Map<String, dynamic>.from(r as Map)];
}

final _isoTime = RegExp(r'^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}');

/// Karşılaştırma için biçim farklarını giderir (1 = true, "" = null,
/// "85" = 85.0, ISO zaman = milisaniye, JSON metni = çözülmüş hâli).
Object? _norm(Object? v) {
  if (v == null) return null;
  if (v is bool) return v ? 1.0 : 0.0;
  if (v is num) return v.toDouble();
  if (v is List) return [for (final x in v) _norm(x)];
  if (v is Map) {
    final keys = v.keys.map((k) => '$k').toList()..sort();
    return {for (final k in keys) k: _norm(v[k])};
  }
  final s = v as String;
  if (s.isEmpty) return null;
  final t = s.trimLeft();
  if (t.startsWith('[') || t.startsWith('{')) {
    try {
      return _norm(jsonDecode(s));
    } on FormatException {
      return s;
    }
  }
  if (_isoTime.hasMatch(s)) {
    final d = DateTime.tryParse(s);
    if (d != null) return d.millisecondsSinceEpoch.toDouble();
  }
  final n = double.tryParse(s.replaceAll(',', '.'));
  if (n != null && RegExp(r'^-?[\d.,]+$').hasMatch(s)) return n;
  return s;
}
