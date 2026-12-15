# İMÜ ÜBYS — Veritabanı Anlatımı (sunum için)

Bu belge PostgreSQL veritabanımızı sade bir dille anlatır: her tablo ne işe yarar,
tablolar birbirine nasıl bağlanır, neden böyle tasarladık. Sonda ER diyagramı,
canlı gösterim için örnek sorgular ve hocanın sorabileceği sorular var.

Şemanın kendisi: [`schema.sql`](schema.sql). Örnek veriler: [`seed.sql`](seed.sql).

---

## 1. Tek cümleyle

Üniversitedeki **kişileri** (öğrenci, akademisyen, sekreter), **dersleri**, **kimin hangi
derse kayıtlı olduğunu**, **notları**, **yoklamayı**, **sınav programını**, **takvimi** ve
**mesajlaşmayı** 36 tabloda tutan, birbirine **yabancı anahtarlarla** (foreign key) bağlı
ilişkisel bir veritabanıdır.

## 2. Büyük resim: veri nereden nereye gidiyor?

```
 Telefon (Flutter)  ──HTTP/JSON──▶  ÜBYS sunucusu (Dart)  ──SQL──▶  PostgreSQL "ubys"
   ekranlar                          iş kuralları + yetki              36 tablo
```

* Telefon veritabanına **doğrudan bağlanmaz**. Bağlansaydı veritabanı şifresi APK'nın
  içinde olurdu ve APK'yı açan herkes tüm notları okuyabilirdi.
* Arada sunucu var: "Bu kişi öğrenci mi? Bu notu görmeye yetkisi var mı?" gibi
  kontrolleri sunucu yapar, sonra veritabanına sorar.
* PostgreSQL yalnızca bu bilgisayardan (`localhost:5432`) bağlantı kabul eder.

## 3. Tablolar: hangisi ne işe yarıyor?

Tabloları 8 gruba ayırdık. Her tablonun bir **birincil anahtarı** (PK, satırı tek başına
tanıtan sütun) vardır.

### 3.1 Kişiler

| Tablo | Ne tutar? | Sade açıklama |
|---|---|---|
| `users` | Herkes: ad, kullanıcı adı, şifre özeti, rol, e-posta, telefon, adres | "Sisteme giriş yapabilen her insan bir satır." Sekreterin ek bilgisi olmadığı için sekreter sadece buradadır (`role = 'sekreter'`). |
| `students` | Öğrenci no, sınıf, danışman, durum (aktif / dondurdu / mezun) | Öğrenciye özgü bilgiler. `users` ile **bire bir**. |
| `academics` | Unvan, ofis saatleri | Akademisyene özgü bilgiler. `users` ile **bire bir**. |
| `user_photos` | Profil fotoğrafı (ikili veri, en fazla 512 KB) | Ayrı tablo: kullanıcı listesi çekilirken fotoğraflar boşuna taşınmasın. |
| `demo_accounts` | Giriş ekranındaki "Sekreter / Akademisyen / Öğrenci" düğmeleri | Sunumda hızlı giriş için hangi hesabın kullanılacağı. |

### 3.2 Akademik yapı

| Tablo | Ne tutar? | Sade açıklama |
|---|---|---|
| `terms` | Dönemler (2026-2027 Güz...) | Her kayıt ve takvim olayı bir döneme aittir. |
| `system_settings` | Aktif dönem, ders seçimi açık mı, not giriş dönemi, yemek ücreti | **Tek satırlık** ayar tablosu (`id = 'system'` dışında satır eklenemez). |
| `classrooms` | Derslikler, kapasite | Ders ve sınav salonu için. |
| `courses` | Ders kodu, adı, kredi, AKTS, kontenjan, gün-saat, hocası, dersliği, izlence | Dersin "kimlik kartı". |
| `calendar_events` | Akademik takvim (kayıt haftası, sınavlar, tatiller) | Sekreter ekler, herkes görür. |

### 3.3 Ders kaydı ve danışmanlık

| Tablo | Ne tutar? | Sade açıklama |
|---|---|---|
| `enrollments` | Hangi öğrenci, hangi derse, hangi dönemde kayıtlı; ortalama ve harf notu | **Öğrenci ↔ ders** bağlantısı. Ders kayıtlarının kalbi. |
| `term_registrations` | Öğrencinin o dönemki kayıtlanma aşaması (hazırlanıyor → danışman onayında → onaylandı) | Danışman onayı akışı. Bir öğrencinin bir dönemde **tek** kaydı olur. |
| `advisor_notes` | Danışmanın öğrenci hakkında aldığı notlar | Danışmanlık görüşmeleri. |

### 3.4 Notlar (vize / final)

| Tablo | Ne tutar? | Sade açıklama |
|---|---|---|
| `grading_schemes` | Dersin değerlendirme planı: final barajı, sonuçlandırıldı mı | Her dersin **bir** planı vardır. |
| `grade_components` | Planın parçaları: Vize %40, Final %60, Ödev %10... | "Vize" ve "Final" sabit sütun değil, **satırdır**: hoca istediği kadar sınav/ödev ekleyebilir. |
| `letter_scales` | Harf aralıkları: AA ≥ 90, BA ≥ 85... | Dersin harf notu tablosu. |
| `grades` | Öğrencinin bir bileşenden aldığı not; "G" (girmedi), mazeret | Bir satır = "Ali, MAT101 vizesinden 72 aldı". |

### 3.5 Yoklama

| Tablo | Ne tutar? | Sade açıklama |
|---|---|---|
| `attendance_sessions` | Hocanın açtığı ders oturumu (tarih, saat, not) | "15 Aralık MAT101 dersi yapıldı." |
| `attendance_records` | Öğrencinin o günkü durumu (geldi / gelmedi) | Aynı öğrenci, aynı ders, aynı gün için **tek** satır olabilir. |

### 3.6 Sınav programı ve online sınav

| Tablo | Ne tutar? | Sade açıklama |
|---|---|---|
| `exam_schedule` | Vize / final / bütünleme tarihleri ve saatleri | Sekreterin hazırladığı sınav programı. |
| `exam_rooms` | Sınavın yapıldığı salonlar | Bir sınav birden çok salonda olabilir (**çoka çok**). |
| `online_exams` | Hocanın hazırladığı online sınav | Başlangıç-bitiş, süre. |
| `exam_questions` | Soru, şıklar, doğru şık, puan | Şıklar PostgreSQL dizisi (`TEXT[]`). |
| `exam_submissions` | Öğrencinin cevapları ve puanı | |

### 3.7 İletişim

| Tablo | Ne tutar? | Sade açıklama |
|---|---|---|
| `messages` | Gönderen, alıcı, mesaj, zaman | Kişiden kişiye mesaj. Kendine mesaj atılamaz (CHECK). |
| `announcements` | Duyurular (genel ya da derse ait) | Yazarın adı da saklanır: yazar silinse de duyuru kalır. |
| `notifications` | Uygulama içi bildirimler | "Notunuz ilan edildi" gibi. |
| `emails` | Uygulama içi e-posta kutusu | Gerçek e-posta gönderilmez. |

### 3.8 Başvurular, kampüs hizmetleri, anket, kayıt

| Tablo | Ne tutar? | Sade açıklama |
|---|---|---|
| `petitions` | Dilekçeler: kayıt dondurma, mazeret, not itirazı, not düzeltme | Yönetim Kurulu kararı gerekenler. |
| `student_requests` | Staj, ÇAP/yandal, Erasmus, belge talepleri | Öğrenci İşleri'nin sonuçlandırdıkları. Belgeye doğrulama kodu verilir. |
| `card_transactions` | Kampüs kartı yükleme ve yemek ödemeleri | |
| `meal_menus` | Günlük yemek menüsü | Birincil anahtar **tarihin kendisi** (günde bir menü). |
| `survey_questions` | Ders değerlendirme anketi soruları | |
| `survey_responses` | Anket cevapları | **Anonim**: öğrenci bilgisi yok. |
| `survey_completions` | "Bu öğrenci bu dersin anketini doldurdu" | Tekrar doldurmayı engeller; hangi cevabı verdiği bilinmez. |
| `audit_log` | Kim, ne zaman, ne yaptı (giriş, not girişi, şifre...) | İşlem kaydı. Kullanıcı silinse de kayıt kalır. |

## 4. Tablolar birbirine nasıl bağlı?

### 4.1 Üç ilişki türü (örneklerle)

* **Bire bir (1:1)**: Her öğrencinin `users` tablosunda **bir** satırı, `students`
  tablosunda **bir** satırı vardır. Bağlantı: `students.user_id` → `users.id`.
  Aynı şekilde `academics`, `user_photos`, `grading_schemes` (ders başına bir plan).
* **Bire çok (1:N)**: Bir akademisyen **çok** ders verir, her dersin **bir** hocası vardır:
  `courses.teacher_id` → `academics.user_id`. Bir hocanın **çok** danışmanı öğrencisi
  olur: `students.advisor_id` → `academics.user_id`.
* **Çoka çok (N:M)**: Bir öğrenci çok derse, bir derse çok öğrenci kayıt olur. SQL'de
  bu doğrudan yazılamaz; araya **ara tablo** koyarız: `enrollments`
  (`student_id` + `course_id` + `term_id`). Aynı şekilde sınav ↔ derslik için `exam_rooms`.

### 4.2 Bir notun yolculuğu (en önemli zincir)

```
users ──1:1── students ──1:N── enrollments ──N:1── courses ──1:1── grading_schemes
                                    │                                   │
                                    └────1:N──── grades ────N:1──── grade_components
```

"Ali Çelik'in MAT101 vize notu" şöyle bulunur: Ali'nin `users` satırı → `students`
satırı → MAT101 için `enrollments` satırı → o kaydın `grades` satırları →
`grade_components` tablosunda kodu `vize1` olan bileşen.

### 4.3 Silince ne olur? (`ON DELETE`)

| Davranış | Anlamı | Nerede? |
|---|---|---|
| `CASCADE` | Ana kayıt silinince bağlı kayıtlar da silinir | Öğrenci silinirse kayıtları, notları, yoklaması, mesajları gider |
| `RESTRICT` | Bağlı kayıt varsa ana kayıt **silinemez** | Dersi olan hoca, öğrencisi olan ders, dönemi kullanılan dönem silinemez |
| `SET NULL` | Kayıt kalır, bağlantı boşalır | İşlem kaydı, duyuru yazarı, e-posta: geçmiş silinmesin |

## 5. ER diyagramı

![ER diyagramı](er_diyagrami.png)

Resim yalnızca ana 20 tabloyu gösteriyor (sunumda okunabilsin diye). Tüm 36 tablonun
ilişkileri aşağıdaki Mermaid diyagramında. GitHub'da kendiliğinden çizilir; VS Code'da
görmek için "Markdown Preview Mermaid Support" eklentisi gerekir.

```mermaid
erDiagram
    users ||--o| students : "öğrenci bilgisi"
    users ||--o| academics : "akademisyen bilgisi"
    users ||--o| user_photos : "profil fotoğrafı"
    users ||--o| demo_accounts : "demo düğmesi"
    academics |o--o{ students : "danışmanıdır"
    academics ||--o{ courses : "verir"
    classrooms |o--o{ courses : "dersin yeri"
    terms ||--o{ calendar_events : "içerir"
    terms ||--|| system_settings : "aktif dönem"
    students ||--o{ enrollments : "kayıt olur"
    courses ||--o{ enrollments : "kaydı alır"
    terms ||--o{ enrollments : "dönemi"
    students ||--o{ term_registrations : "dönem kaydı"
    terms ||--o{ term_registrations : "dönemi"
    students ||--o{ advisor_notes : "hakkında"
    academics ||--o{ advisor_notes : "yazar"
    courses ||--|| grading_schemes : "değerlendirme planı"
    grading_schemes ||--o{ grade_components : "vize, final, ödev"
    grading_schemes ||--o{ letter_scales : "harf aralıkları"
    enrollments ||--o{ grades : "notları"
    grade_components ||--o{ grades : "hangi sınav"
    courses ||--o{ attendance_sessions : "oturumlar"
    courses ||--o{ attendance_records : "yoklama"
    students ||--o{ attendance_records : "katılım"
    courses ||--o{ exam_schedule : "sınavları"
    exam_schedule ||--o{ exam_rooms : "salonlar"
    classrooms ||--o{ exam_rooms : "kullanılır"
    courses ||--o{ online_exams : "online sınav"
    online_exams ||--o{ exam_questions : "sorular"
    online_exams ||--o{ exam_submissions : "cevaplar"
    students ||--o{ exam_submissions : "gönderir"
    users ||--o{ messages : "gönderen / alıcı"
    users |o--o{ announcements : "yazar"
    courses |o--o{ announcements : "ders duyurusu"
    users ||--o{ notifications : "alır"
    users |o--o{ emails : "alır"
    students ||--o{ petitions : "dilekçe"
    users ||--o{ petitions : "başvuran"
    courses |o--o{ petitions : "ilgili ders"
    students ||--o{ student_requests : "talep"
    users ||--o{ card_transactions : "kart hareketi"
    courses ||--o{ survey_responses : "anonim cevap"
    terms ||--o{ survey_responses : "dönemi"
    students ||--o{ survey_completions : "doldurdu"
    courses ||--o{ survey_completions : "anket"
    terms ||--o{ survey_completions : "dönemi"
    users |o--o{ audit_log : "işlem yapan"
```

(`meal_menus` ve `survey_questions` hiçbir tabloya bağlı değildir: bağımsız listelerdir.)

## 6. Neden böyle tasarladık?

1. **Kişiler tek tabloda, ayrıntılar ayrı tabloda.** Giriş, şifre, mesaj, bildirim
   herkes için aynıdır; bunlar `users`'a bağlanır. Öğrenci no ve danışman sadece
   öğrencide vardır; bunlar `students`'tadır. Hepsini tek tabloya koysaydık hocanın
   satırında "öğrenci no" gibi boş sütunlar olurdu.
2. **Rol uyumu veritabanında da korunur.** `students` tablosunda `role` sütunu var ve
   sadece `'ogrenci'` olabilir; yabancı anahtar `(user_id, role)` çiftiyle
   `users (id, role)`'e bağlanır. Böylece bir **hocayı** yanlışlıkla `students`
   tablosuna eklemek **imkânsızdır**: veritabanı reddeder.
3. **Vize ve final sütun değil, satır.** `grades` tablosunda "vize", "final" sütunları
   yok; her not bir satır ve hangi sınava ait olduğu `grade_components`'tan gelir.
   Hoca "Ödev 3" eklediğinde tabloyu değiştirmeye (ALTER TABLE) gerek kalmaz.
4. **Not yanlış derse bağlanamaz.** `grades` iki yabancı anahtar kullanır ve ikisinde de
   `course_id` ortaktır: kaydın dersi ile sınavın dersi **aynı olmak zorunda**. Yani
   "MAT101 kaydına BIL301 vizesinin notu" yazılamaz. (`course_id` bunun için bilerek
   tekrar tutuluyor.)
5. **Tekrarı veritabanı engeller (UNIQUE).** Aynı öğrenci aynı dönemde aynı derse iki
   kez kayıt olamaz `(student_id, course_id, term_id)`; aynı gün için iki yoklama
   satırı olamaz `(course_id, student_id, attendance_date)`.
6. **Doğru veri tipleri.** Not ve para `NUMERIC` (0,1 + 0,2 = 0,30000000004 hatası
   olmasın), tarih `DATE`, saat `TIME`, sabit seçenekler `ENUM` (ör. öğrenci durumu
   sadece aktif / kayitDondurdu / mezun / kayitSilindi olabilir).
7. **Kurallar CHECK ile.** Not 0-100 arası, sınıf 1-4 arası, bakiye negatif olamaz,
   bitiş tarihi başlangıçtan önce olamaz, "G" (girmedi) olan notun puanı olamaz.
8. **Gizlilik tasarımda.** Anket cevapları öğrenciye bağlanmaz (`survey_responses`'ta
   öğrenci sütunu yok); sadece "doldurdu" bilgisi ayrı tabloda. Şifreler düz metin
   değil, PBKDF2 özeti olarak saklanır.
9. **Geçmiş silinmez.** İşlem kaydı ve duyurularda yazar silinirse `SET NULL`: kayıt
   kalır, kimin yaptığı adıyla birlikte saklanmıştır.
10. **Hız için indeksler.** Sık aranan sütunlarda indeks var: öğrencinin kayıtları,
    dersin yoklaması, kullanıcının mesajları ve bildirimleri.
11. **Kimlikler metin.** `o1`, `bil301`, `2026-2027-guz` gibi okunabilir kimlikler
    kullandık; sunumda ve hata ayıklamada hangi satırın ne olduğu hemen anlaşılır.

## 7. Canlı gösterim: örnek sorgular

Sunucu ve veritabanı açıkken (`UBYS_Baslat.bat`), VS Code'da **Terminal → New Terminal**
açıp şunu yazın (şifre `server\veri\veritabani.json` dosyasındaki `password`):

```
C:\pgsql\bin\psql -h 127.0.0.1 -U ubys_app -d ubys
```

Sonra önce `SET search_path TO ubys;` yazın. Örnek sorgular:

```sql
-- Bir öğrencinin bu dönemki dersleri ve hocaları (4 tabloyu birleştirir)
SELECT c.code, c.name, u.full_name AS hoca, e.status
FROM enrollments e
JOIN courses   c ON c.id = e.course_id
JOIN users     u ON u.id = c.teacher_id
JOIN students  s ON s.user_id = e.student_id
WHERE s.student_no = '220101001' AND e.term_id = '2026-2027-guz';

-- Ali Çelik'in notları: hangi sınavdan kaç aldı
SELECT c.code, gc.name AS sinav, gc.weight AS agirlik, g.score, g.absent AS girmedi
FROM grades g
JOIN enrollments e       ON e.id = g.enrollment_id
JOIN courses c           ON c.id = g.course_id
JOIN grade_components gc ON gc.course_id = g.course_id AND gc.code = g.component_code
WHERE e.student_id = 'o1'
ORDER BY c.code, gc.position;

-- Hangi hocanın kaç danışman öğrencisi var
SELECT u.full_name, count(s.user_id) AS ogrenci_sayisi
FROM academics a
JOIN users u ON u.id = a.user_id
LEFT JOIN students s ON s.advisor_id = a.user_id
GROUP BY u.full_name ORDER BY ogrenci_sayisi DESC;

-- Kuralı veritabanı nasıl koruyor? (hata verir: not 100'den büyük olamaz)
UPDATE grades SET score = 120 WHERE enrollment_id LIKE '%o1%' AND component_code = 'vize1';
```

Son sorgu `violates check constraint` hatası verir: kural uygulamada değil
**veritabanında** da korunuyor, bunu göstermek için iyi bir örnek.

## 8. Hocanın sorabileceği sorular ve cevapları

**Kaç tablo var, neden bu kadar çok?**
36 tablo. Her tablo tek bir şeyi tutuyor (normalizasyon). Örneğin harf aralıklarını
derse sütun olarak ekleseydik "AA, BA, BB..." için 9 sütun gerekirdi ve ders ders
değiştirilemezdi; ayrı tablo (`letter_scales`) olunca her dersin kendi ölçeği olur.

**Normalizasyon yaptınız mı? Hangi normal form?**
Evet, tablolar genel olarak 3. normal formda: her sütun yalnızca kendi tablosunun
anahtarına bağlı, tekrar eden bilgi yok (hocanın adı derste değil, `users`'ta).
Bilerek yaptığımız iki istisna var: `grades.course_id` (notun yanlış derse
bağlanmasını engellemek için) ve `announcements.author_name` (yazar silinse de duyuru
kimin olduğunu göstersin diye).

**Birincil anahtar ile yabancı anahtar arasındaki fark ne?**
Birincil anahtar satırı tek başına tanıtır (öğrencinin `user_id`'si). Yabancı anahtar
başka tablodaki bir birincil anahtarı gösterir (`enrollments.student_id` →
`students.user_id`); olmayan bir öğrenciye kayıt yazılmasını veritabanı engeller.

**Bileşik (composite) anahtar kullandınız mı?**
Evet. `grade_components`'ın anahtarı `(course_id, code)`: "vize1" kodu her derste
vardır ama ders + kod birlikte tektir. `grades`'in anahtarı `(enrollment_id,
component_code)`: bir kaydın bir sınavdan tek notu olur. `exam_rooms` ve
`survey_completions` da bileşik anahtarlı.

**Çoka çok ilişkiyi nasıl kurdunuz?**
Ara tabloyla. Öğrenci ↔ ders için `enrollments`; ara tablo ilişkiye ait bilgileri
de tutar (dönem, durum, ortalama, harf notu). Sınav ↔ derslik için `exam_rooms`.

**Sekreter tablosu neden yok?**
Sekreterin öğrenci ya da hocadan farklı ek bilgisi yok. Ayrı tablo boş olurdu;
sekreter `users` tablosunda `role = 'sekreter'` olan satırdır.

**Bir öğrenciyi silersem ne olur?**
`ON DELETE CASCADE` sayesinde ders kayıtları, notları, yoklaması, dilekçeleri
kendiliğinden silinir; ortada sahipsiz kayıt kalmaz. Ama işlem kaydında (`audit_log`)
`SET NULL` var: geçmiş korunur. Gerçek bir sistemde öğrenci silinmez, durumu
`kayitSilindi` yapılır; uygulamamız da böyle yapıyor.

**Hocayı silebilir miyim?**
Dersi varsa hayır: `courses.teacher_id` `RESTRICT`. Önce dersleri başka hocaya
devredilmeli. Bu, "dersi hocasız kalmasın" kuralını veritabanının kendisinin
korumasıdır.

**Aynı öğrenci aynı derse iki kez kaydolursa?**
Olamaz: `enrollments` tablosunda `UNIQUE (student_id, course_id, term_id)` var.
Uygulamada bir hata olsa bile veritabanı ikinci satırı reddeder. Ama alttan alan
öğrenci aynı dersi **başka dönemde** tekrar alabilir, çünkü dönem de anahtarın parçası.

**Not girişinde 120 yazılırsa?**
`CHECK (score BETWEEN 0 AND 100)` reddeder. Ayrıca "girmedi" işaretli bir notun puanı
olamaz: `CHECK (NOT (absent AND score IS NOT NULL))`.

**Neden ENUM kullandınız?**
Öğrenci durumu, ders kaydı durumu, dilekçe türü gibi alanların değerleri sabit. ENUM
sayesinde "aktf" gibi yanlış yazılmış bir değer kaydedilemez.

**Neden id'ler sayı değil de metin?**
Uygulamadaki kimliklerle (`o1`, `bil301`) birebir aynı olsun, örnek veriler ve
hata ayıklama okunabilir olsun diye. Büyük bir sistemde `BIGINT` ya da `UUID`
tercih edilebilir; bu bir tasarım tercihi.

**Uygulama veritabanına neden doğrudan bağlanmıyor?**
Güvenlik. Doğrudan bağlansaydı veritabanı şifresi APK'nın içinde olurdu. Arada sunucu
olunca şifre sadece bilgisayarda kalır, yetki kontrolünü sunucu yapar (öğrenci
başkasının notunu isteyemez), veritabanı da dış ağa kapalıdır.

**SQL injection'a karşı ne yaptınız?**
Sunucu sorguları parametreli yazıyor (`WHERE id = $1`): kullanıcının yazdığı değer
SQL komutunun parçası olarak değil, veri olarak gönderilir. Ayrıca uygulama SQL
yazamaz; sadece "notları getir" gibi izin verilen işlemleri çağırabilir.

**Transaction kullanıyor musunuz?**
Evet. Örneğin bir ders kaydı yazılırken `enrollments` satırı ve ona bağlı `grades`
satırları tek bir işlemde (transaction) yazılır: yarısı yazılıp yarısı kalmaz.

**İndeks nedir, nerede kullandınız?**
Kitabın arkasındaki dizin gibi: aramayı hızlandırır. Öğrencinin kayıtları
(`enrollments.student_id`), dersin yoklaması, kullanıcının mesajları ve bildirimleri
gibi sık aranan sütunlarda var. Birincil anahtar ve UNIQUE sütunlar zaten
kendiliğinden indekslenir.

**Profil fotoğrafını nasıl saklıyorsunuz?**
`user_photos` tablosunda `BYTEA` (ikili veri) olarak, en fazla 512 KB (CHECK).
`users` tablosuna koymadık; yoksa her kullanıcı listesinde fotoğraflar da taşınırdı.

**Anket gerçekten anonim mi?**
Evet. `survey_responses` tablosunda öğrenci sütunu yok. "Doldurdu mu?" bilgisi ayrı
tabloda (`survey_completions`) ve iki tablo arasında bağlantı yok; hangi cevabın kime
ait olduğu veritabanından bile bulunamaz.

**Danışman ilişkisindeki `DEFERRABLE` ne demek?**
Normalde yabancı anahtar her satır eklenirken hemen kontrol edilir. Örnek veriler
yüklenirken bir öğrenci, danışmanı olan hocadan önce gelebilir. `DEFERRABLE
INITIALLY DEFERRED` ile kontrol işlemin sonunda yapılır; sonuçta yine tutarlıdır.

**Ders izlencesi neden JSONB?**
İzlence (amaç, içerik, haftalık konular) derse göre değişen, iç içe bir metin. Sadece
dersle birlikte okunuyor, üzerinde sorgu yapmıyoruz; bu yüzden ayrı tablolar yerine
PostgreSQL'in JSONB tipini kullandık.

**Veritabanını nasıl kurdunuz, sıfırlayabilir misiniz?**
`UBYS_Veritabani_Kur.bat` PostgreSQL'i kurar, `schema.sql` ile tabloları ve
`seed.sql` ile örnek verileri yükler. `UBYS_Veritabani_Kur.bat sifirla` tüm
değişiklikleri silip örnek verilere döner.
