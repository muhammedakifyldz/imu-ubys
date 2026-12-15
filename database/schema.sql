-- =====================================================================
-- İMÜ ÜBYS (ders projesi) — PostgreSQL şeması
-- =====================================================================
-- Kurulum:  psql -U ubys_app -d ubys -f database/schema.sql
-- Ardından: psql -U ubys_app -d ubys -f database/seed.sql
-- (ya da proje klasöründeki UBYS_Veritabani_Kur.bat)
--
-- Kimlikler (id) metindir: uygulamanın kullandığı "o1", "bil301" gibi
-- kimliklerle birebir uyuşur. Tarih ve saatler DATE / TIME / TIMESTAMP,
-- para ve notlar NUMERIC (yuvarlama hatası olmasın) tutulur.
--
-- Silme davranışı:
--   CASCADE  : bağımlı kayıt sahibiyle silinir (kayıt -> notları, oturum -> yoklama)
--   RESTRICT : ana kayıt korunur (öğrencisi olan ders, dersi olan hoca silinemez)
--   SET NULL : geçmiş kayıt kalır, bağlantı boşalır (işlem kaydı, e-posta)
--
-- Bu dosya her çalıştırıldığında şemayı SIFIRDAN kurar (eski veriler silinir).
-- =====================================================================

DROP SCHEMA IF EXISTS ubys CASCADE;
CREATE SCHEMA ubys;
SET search_path TO ubys;

-- ---------------------------------------------------------------------
-- Sabit değer kümeleri (ENUM)
-- ---------------------------------------------------------------------
CREATE TYPE user_role          AS ENUM ('sekreter', 'hoca', 'ogrenci');
CREATE TYPE student_status     AS ENUM ('aktif', 'kayitDondurdu', 'mezun', 'kayitSilindi');
CREATE TYPE enrollment_status  AS ENUM ('secildi', 'kayitli', 'reddedildi', 'ekleTalebi',
                                        'birakTalebi', 'birakildi', 'tamamlandi');
CREATE TYPE registration_stage AS ENUM ('hazirlaniyor', 'danismanOnayinda',
                                        'ogrenciOnayinda', 'onaylandi');
CREATE TYPE registration_phase AS ENUM ('kapali', 'dersSecimi', 'ekleBirak');
CREATE TYPE grade_entry_phase  AS ENUM ('kapali', 'yilIci', 'donemSonu', 'butunleme');
CREATE TYPE petition_type      AS ENUM ('kayitDondurma', 'mazeret', 'notItiraz', 'notDuzeltme');
CREATE TYPE petition_status    AS ENUM ('hocaInceliyor', 'beklemede', 'onaylandi', 'reddedildi');
CREATE TYPE request_status     AS ENUM ('beklemede', 'onaylandi', 'reddedildi', 'hazirlandi');

-- =====================================================================
-- 1) KİŞİLER
-- =====================================================================

-- Tüm kullanıcılar (sekreter, akademisyen, öğrenci). Sekreterin ek bilgisi
-- olmadığı için ayrı tablosu yoktur: role = 'sekreter' olan satırdır.
CREATE TABLE users (
    id                   VARCHAR(40)  PRIMARY KEY,
    username             VARCHAR(32)  NOT NULL UNIQUE
                         CHECK (username ~ '^[a-z0-9._-]{3,32}$'),
    -- PBKDF2-HMAC-SHA256 özeti; boş = giriş bilgisi henüz gönderilmedi
    password_hash        TEXT         NOT NULL DEFAULT '',
    role                 user_role    NOT NULL,
    full_name            VARCHAR(120) NOT NULL CHECK (length(trim(full_name)) >= 3),
    department           VARCHAR(120),
    email                VARCHAR(160),
    card_balance         NUMERIC(10,2) NOT NULL DEFAULT 0 CHECK (card_balance >= 0),
    credentials_sent_at  TIMESTAMP,
    must_change_password BOOLEAN      NOT NULL DEFAULT FALSE,
    failed_logins        SMALLINT     NOT NULL DEFAULT 0 CHECK (failed_logins >= 0),
    locked_until         TIMESTAMP,
    last_login_at        TIMESTAMP,
    -- İletişim bilgileri (kişinin kendisi düzenler; kişisel veri)
    phone                VARCHAR(20)  NOT NULL DEFAULT '',
    personal_email       VARCHAR(160) NOT NULL DEFAULT '',
    address              VARCHAR(300) NOT NULL DEFAULT '',
    emergency_name       VARCHAR(120) NOT NULL DEFAULT '',
    emergency_phone      VARCHAR(20)  NOT NULL DEFAULT '',
    -- Profil fotoğrafının son değiştiği an (fotoğraf user_photos tablosunda)
    photo_updated_at     TIMESTAMP,
    -- Alt tabloların (students, academics) rol uyumunu denetlemesi için
    UNIQUE (id, role)
);
CREATE UNIQUE INDEX users_email_uq ON users (lower(email)) WHERE email <> '';

-- Profil fotoğrafı (users ile 1:1). Ayrı tablodadır: kullanıcı listeleri
-- her sorguda resim verisi taşımasın.
CREATE TABLE user_photos (
    user_id    VARCHAR(40) PRIMARY KEY REFERENCES users (id) ON DELETE CASCADE,
    image      BYTEA       NOT NULL CHECK (octet_length(image) <= 524288),  -- en fazla 512 KB
    updated_at TIMESTAMP   NOT NULL
);

-- Akademisyen ayrıntıları (users ile 1:1). Yalnızca role = 'hoca' bağlanabilir.
CREATE TABLE academics (
    user_id      VARCHAR(40) PRIMARY KEY,
    role         user_role   NOT NULL DEFAULT 'hoca' CHECK (role = 'hoca'),
    title        VARCHAR(60),
    office_hours VARCHAR(200),
    FOREIGN KEY (user_id, role) REFERENCES users (id, role)
        ON DELETE CASCADE ON UPDATE CASCADE
);

-- Öğrenci ayrıntıları (users ile 1:1). Yalnızca role = 'ogrenci' bağlanabilir.
CREATE TABLE students (
    user_id      VARCHAR(40)    PRIMARY KEY,
    role         user_role      NOT NULL DEFAULT 'ogrenci' CHECK (role = 'ogrenci'),
    student_no   VARCHAR(20)    NOT NULL UNIQUE,
    class_year   SMALLINT       NOT NULL CHECK (class_year BETWEEN 1 AND 4),
    -- Danışman: bir hocanın birden çok danışmanı olur (N:1)
    -- DEFERRABLE: toplu yüklemede öğrenci, danışmanından önce gelebilir;
    -- denetim işlem (transaction) sonunda yapılır.
    advisor_id   VARCHAR(40)    REFERENCES academics (user_id) ON DELETE SET NULL
                                DEFERRABLE INITIALLY DEFERRED,
    status       student_status NOT NULL DEFAULT 'aktif',
    frozen_terms SMALLINT       NOT NULL DEFAULT 0 CHECK (frozen_terms >= 0),
    FOREIGN KEY (user_id, role) REFERENCES users (id, role)
        ON DELETE CASCADE ON UPDATE CASCADE
);
CREATE INDEX students_advisor_idx ON students (advisor_id);

-- Giriş ekranındaki demo düğmelerinin bağlandığı hesaplar.
CREATE TABLE demo_accounts (
    user_id  VARCHAR(40) PRIMARY KEY REFERENCES users (id) ON DELETE CASCADE,
    label    VARCHAR(40) NOT NULL,
    position SMALLINT    NOT NULL DEFAULT 0
);

-- =====================================================================
-- 2) AKADEMİK YAPI
-- =====================================================================

CREATE TABLE terms (
    id         VARCHAR(40) PRIMARY KEY,          -- ör. 2026-2027-guz
    name       VARCHAR(60) NOT NULL UNIQUE,      -- ör. 2026-2027 Güz
    start_date DATE,
    end_date   DATE,
    CHECK (end_date IS NULL OR start_date IS NULL OR end_date >= start_date)
);

-- Sistem ayarları: tek satırlık tablo (aktif dönem, kayıt ve not aşaması).
CREATE TABLE system_settings (
    id                   VARCHAR(10)  PRIMARY KEY DEFAULT 'system' CHECK (id = 'system'),
    current_term_id      VARCHAR(40)  NOT NULL REFERENCES terms (id),
    registration_phase   registration_phase NOT NULL DEFAULT 'dersSecimi',
    grade_phase          grade_entry_phase  NOT NULL DEFAULT 'yilIci',
    upper_min_gano       NUMERIC(3,2) NOT NULL CHECK (upper_min_gano BETWEEN 0 AND 4),
    meal_price           NUMERIC(8,2) NOT NULL CHECK (meal_price BETWEEN 0 AND 1000),
    enforce_final_weight BOOLEAN      NOT NULL DEFAULT TRUE
);

CREATE TABLE classrooms (
    id       VARCHAR(40) PRIMARY KEY,
    name     VARCHAR(60) NOT NULL UNIQUE,
    building VARCHAR(80),
    capacity INTEGER     NOT NULL CHECK (capacity BETWEEN 1 AND 1000),
    type     VARCHAR(30)
);

CREATE TABLE courses (
    id           VARCHAR(40)  PRIMARY KEY,
    code         VARCHAR(20)  NOT NULL UNIQUE,
    name         VARCHAR(160) NOT NULL,
    credit       SMALLINT     NOT NULL CHECK (credit >= 0),
    ects         SMALLINT     NOT NULL CHECK (ects >= 0),
    class_year   SMALLINT     NOT NULL CHECK (class_year BETWEEN 1 AND 4),
    course_type  VARCHAR(20)  NOT NULL DEFAULT 'Zorunlu',
    practical    BOOLEAN      NOT NULL DEFAULT FALSE,
    quota        INTEGER      NOT NULL CHECK (quota >= 0),
    -- Dersi veren akademisyen (hoca silinmek istenirse önce dersleri devredilmeli)
    teacher_id   VARCHAR(40)  NOT NULL REFERENCES academics (user_id) ON DELETE RESTRICT,
    classroom_id VARCHAR(40)  REFERENCES classrooms (id) ON DELETE SET NULL,
    day          SMALLINT     NOT NULL CHECK (day BETWEEN 1 AND 7),   -- 1 = Pazartesi
    start_time   TIME         NOT NULL,
    end_time     TIME         NOT NULL,
    syllabus     JSONB,       -- ders izlencesi (amaç, içerik, haftalık konular...)
    CHECK (start_time < end_time)
);
CREATE INDEX courses_teacher_idx ON courses (teacher_id);

-- Akademik takvim (kayıt haftası, sınav dönemi, tatiller...).
CREATE TABLE calendar_events (
    id         VARCHAR(40)  PRIMARY KEY,
    term_id    VARCHAR(40)  REFERENCES terms (id) ON DELETE CASCADE,
    title      VARCHAR(200) NOT NULL,
    type       VARCHAR(10)  NOT NULL CHECK (type IN ('kayit', 'ders', 'sinav', 'tatil', 'diger')),
    start_date DATE         NOT NULL,
    end_date   DATE         NOT NULL,
    CHECK (end_date >= start_date)
);

-- =====================================================================
-- 3) DERS KAYDI VE DANIŞMANLIK
-- =====================================================================

-- Dönemlik kayıtlanma: öğrenci seçimini gönderir, danışman onaylar.
CREATE TABLE term_registrations (
    id         VARCHAR(80)        PRIMARY KEY,
    student_id VARCHAR(40)        NOT NULL REFERENCES students (user_id) ON DELETE CASCADE,
    term_id    VARCHAR(40)        NOT NULL REFERENCES terms (id) ON DELETE RESTRICT,
    stage      registration_stage NOT NULL DEFAULT 'hazirlaniyor',
    note       TEXT,
    updated_at TIMESTAMP,
    UNIQUE (student_id, term_id)
);

-- Ders kaydı: öğrenci <-> ders (N:M), her kayıt bir dönemde.
CREATE TABLE enrollments (
    id           VARCHAR(120)      PRIMARY KEY,
    student_id   VARCHAR(40)       NOT NULL REFERENCES students (user_id) ON DELETE CASCADE,
    course_id    VARCHAR(40)       NOT NULL REFERENCES courses (id) ON DELETE RESTRICT,
    term_id      VARCHAR(40)       NOT NULL REFERENCES terms (id) ON DELETE RESTRICT,
    status       enrollment_status NOT NULL DEFAULT 'kayitli',
    average      NUMERIC(5,2)      CHECK (average BETWEEN 0 AND 100),
    letter_grade VARCHAR(2),
    result_note  TEXT,
    status_note  TEXT,
    created_at   TIMESTAMP,
    UNIQUE (student_id, course_id, term_id),
    UNIQUE (id, course_id)       -- notların doğru derse bağlanması için (grades)
);
CREATE INDEX enrollments_student_idx ON enrollments (student_id);
CREATE INDEX enrollments_course_idx  ON enrollments (course_id);

CREATE TABLE advisor_notes (
    id         VARCHAR(80) PRIMARY KEY,
    student_id VARCHAR(40) NOT NULL REFERENCES students (user_id) ON DELETE CASCADE,
    advisor_id VARCHAR(40) NOT NULL REFERENCES academics (user_id) ON DELETE CASCADE,
    body       TEXT        NOT NULL,
    created_at TIMESTAMP   NOT NULL
);
CREATE INDEX advisor_notes_student_idx ON advisor_notes (student_id);

-- =====================================================================
-- 4) NOTLAR (değerlendirme planı, vize / final notları)
-- =====================================================================

-- Dersin değerlendirme planı (ders ile 1:1).
CREATE TABLE grading_schemes (
    course_id    VARCHAR(40)  PRIMARY KEY REFERENCES courses (id) ON DELETE CASCADE,
    final_min    NUMERIC(5,2) NOT NULL DEFAULT 50,   -- final barajı
    average_min  NUMERIC(5,2) NOT NULL DEFAULT 40,
    published    BOOLEAN      NOT NULL DEFAULT FALSE, -- ders sonuçlandırıldı mı
    published_at TIMESTAMP
);

-- Planın bileşenleri: Vize, Final, Ödev 1... (ağırlıklar toplamı %100 kuralı
-- uygulamanın iş kurallarında denetlenir). Bütünleme sınavı da ağırlığı 0
-- olan özel bir bileşendir (code = 'but', type = 'butunleme'): finalin
-- yerine geçer, notu ve ilan zamanı diğer sınavlar gibi tutulur.
CREATE TABLE grade_components (
    course_id    VARCHAR(40)  NOT NULL REFERENCES grading_schemes (course_id) ON DELETE CASCADE,
    code         VARCHAR(30)  NOT NULL,              -- ör. vize1, final, odev2, but
    type         VARCHAR(10)  NOT NULL
                 CHECK (type IN ('vize', 'final', 'odev', 'proje', 'quiz', 'butunleme')),
    name         VARCHAR(60)  NOT NULL,
    weight       NUMERIC(5,2) NOT NULL CHECK (weight BETWEEN 0 AND 100),
    position     SMALLINT     NOT NULL DEFAULT 0,
    published_at TIMESTAMP,                           -- bu bileşenin notları ilan edildi mi
    PRIMARY KEY (course_id, code)
);

-- Harf notu aralıkları (AA 90, BA 85, ...).
CREATE TABLE letter_scales (
    course_id VARCHAR(40)  NOT NULL REFERENCES grading_schemes (course_id) ON DELETE CASCADE,
    letter    VARCHAR(2)   NOT NULL,
    min_score NUMERIC(5,2) NOT NULL CHECK (min_score BETWEEN 0 AND 100),
    position  SMALLINT     NOT NULL DEFAULT 0,
    PRIMARY KEY (course_id, letter)
);

-- Öğrencinin bir bileşenden aldığı not. course_id iki yabancı anahtarda
-- ortaktır: not, kaydın dersine ait bir bileşene bağlanmak ZORUNDADIR.
CREATE TABLE grades (
    enrollment_id  VARCHAR(120) NOT NULL,
    course_id      VARCHAR(40)  NOT NULL,
    component_code VARCHAR(30)  NOT NULL,
    score          NUMERIC(5,2) CHECK (score BETWEEN 0 AND 100),
    absent         BOOLEAN      NOT NULL DEFAULT FALSE,  -- "G": sınava girmedi
    is_makeup      BOOLEAN      NOT NULL DEFAULT FALSE,  -- mazeret sınavı hakkı
    PRIMARY KEY (enrollment_id, component_code),
    FOREIGN KEY (enrollment_id, course_id) REFERENCES enrollments (id, course_id)
        ON DELETE CASCADE,
    FOREIGN KEY (course_id, component_code) REFERENCES grade_components (course_id, code)
        ON DELETE CASCADE,
    CHECK (NOT (absent AND score IS NOT NULL))
);

-- =====================================================================
-- 5) YOKLAMA
-- =====================================================================

-- Hocanın açtığı ders oturumu (tarih, saat, not, fotoğraf).
CREATE TABLE attendance_sessions (
    id           VARCHAR(120) PRIMARY KEY,
    course_id    VARCHAR(40)  NOT NULL REFERENCES courses (id) ON DELETE CASCADE,
    session_date DATE         NOT NULL,
    start_time   TIME,
    end_time     TIME,
    photo        TEXT,
    note         TEXT,
    created_at   TIMESTAMP
);
CREATE INDEX attendance_sessions_course_idx ON attendance_sessions (course_id, session_date);

-- Öğrencinin o günkü katılımı (ders + öğrenci + tarih tektir).
CREATE TABLE attendance_records (
    id              VARCHAR(160) PRIMARY KEY,
    course_id       VARCHAR(40)  NOT NULL REFERENCES courses (id) ON DELETE CASCADE,
    student_id      VARCHAR(40)  NOT NULL REFERENCES students (user_id) ON DELETE CASCADE,
    attendance_date DATE         NOT NULL,
    is_present      BOOLEAN      NOT NULL,
    UNIQUE (course_id, student_id, attendance_date)
);
CREATE INDEX attendance_records_student_idx ON attendance_records (student_id);

-- =====================================================================
-- 6) SINAV PROGRAMI VE ONLINE SINAV
-- =====================================================================

CREATE TABLE exam_schedule (
    id         VARCHAR(80) PRIMARY KEY,
    course_id  VARCHAR(40) NOT NULL REFERENCES courses (id) ON DELETE CASCADE,
    kind       VARCHAR(10) NOT NULL CHECK (kind IN ('vize', 'final', 'butunleme', 'mazeret')),
    exam_date  DATE        NOT NULL,
    start_time TIME        NOT NULL,
    end_time   TIME        NOT NULL,
    note       TEXT,
    CHECK (start_time < end_time)
);
CREATE INDEX exam_schedule_course_idx ON exam_schedule (course_id);

-- Bir sınav birden çok salonda yapılabilir (N:M).
CREATE TABLE exam_rooms (
    exam_id      VARCHAR(80) NOT NULL REFERENCES exam_schedule (id) ON DELETE CASCADE,
    classroom_id VARCHAR(40) NOT NULL REFERENCES classrooms (id) ON DELETE RESTRICT,
    position     SMALLINT    NOT NULL DEFAULT 0,
    PRIMARY KEY (exam_id, classroom_id)
);

CREATE TABLE online_exams (
    id               VARCHAR(80)  PRIMARY KEY,
    course_id        VARCHAR(40)  NOT NULL REFERENCES courses (id) ON DELETE CASCADE,
    title            VARCHAR(160) NOT NULL,
    description      TEXT,
    start_at         TIMESTAMP    NOT NULL,
    end_at           TIMESTAMP    NOT NULL,
    duration_minutes INTEGER      NOT NULL CHECK (duration_minutes > 0),
    component_code   VARCHAR(30),             -- puanın aktarılacağı not bileşeni
    show_results     BOOLEAN      NOT NULL DEFAULT FALSE,
    created_at       TIMESTAMP,
    CHECK (end_at > start_at)
);

CREATE TABLE exam_questions (
    exam_id       VARCHAR(80)  NOT NULL REFERENCES online_exams (id) ON DELETE CASCADE,
    position      SMALLINT     NOT NULL,
    question      TEXT         NOT NULL,
    options       TEXT[]       NOT NULL,
    correct_index SMALLINT     NOT NULL,
    points        NUMERIC(6,2) NOT NULL CHECK (points > 0),
    PRIMARY KEY (exam_id, position),
    CHECK (correct_index >= 0 AND correct_index < cardinality(options))
);

CREATE TABLE exam_submissions (
    id           VARCHAR(160) PRIMARY KEY,
    exam_id      VARCHAR(80)  NOT NULL REFERENCES online_exams (id) ON DELETE CASCADE,
    student_id   VARCHAR(40)  NOT NULL REFERENCES students (user_id) ON DELETE CASCADE,
    answers      SMALLINT[]   NOT NULL,
    score        NUMERIC(6,2) NOT NULL,
    max_score    NUMERIC(6,2) NOT NULL,
    started_at   TIMESTAMP,
    submitted_at TIMESTAMP
);
CREATE INDEX exam_submissions_exam_idx ON exam_submissions (exam_id);

-- =====================================================================
-- 7) İLETİŞİM
-- =====================================================================

CREATE TABLE messages (
    id          VARCHAR(80) PRIMARY KEY,
    sender_id   VARCHAR(40) NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    receiver_id VARCHAR(40) NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    body        TEXT        NOT NULL,
    sent_at     TIMESTAMP   NOT NULL,
    CHECK (sender_id <> receiver_id)
);
CREATE INDEX messages_receiver_idx ON messages (receiver_id);
CREATE INDEX messages_sender_idx   ON messages (sender_id);

-- Duyuru: yazarın adı/rolü o anki hâliyle saklanır (yazar silinse de duyuru kalır).
CREATE TABLE announcements (
    id          VARCHAR(80)  PRIMARY KEY,
    author_id   VARCHAR(40)  REFERENCES users (id) ON DELETE SET NULL,
    author_name VARCHAR(120) NOT NULL,
    author_role VARCHAR(20),
    course_id   VARCHAR(40)  REFERENCES courses (id) ON DELETE CASCADE,
    title       VARCHAR(200) NOT NULL,
    body        TEXT         NOT NULL,
    channels    TEXT[]       NOT NULL DEFAULT '{uygulama}',
    created_at  TIMESTAMP    NOT NULL
);

CREATE TABLE notifications (
    id         VARCHAR(80)  PRIMARY KEY,
    user_id    VARCHAR(40)  NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    title      VARCHAR(200) NOT NULL,
    body       TEXT         NOT NULL,
    type       VARCHAR(30),
    created_at TIMESTAMP    NOT NULL,
    is_read    BOOLEAN      NOT NULL DEFAULT FALSE
);
CREATE INDEX notifications_user_idx ON notifications (user_id);

-- Uygulama içi e-posta kutusu (gerçek e-posta gönderilmez).
CREATE TABLE emails (
    id         VARCHAR(80)  PRIMARY KEY,
    to_user_id VARCHAR(40)  REFERENCES users (id) ON DELETE SET NULL,
    to_address VARCHAR(160),
    from_name  VARCHAR(120),
    subject    VARCHAR(250) NOT NULL,
    body       TEXT         NOT NULL,
    category   VARCHAR(30),
    created_at TIMESTAMP    NOT NULL
);
CREATE INDEX emails_to_user_idx ON emails (to_user_id);

-- =====================================================================
-- 8) BAŞVURULAR, KAMPÜS HİZMETLERİ, ANKET
-- =====================================================================

-- Dilekçeler: kayıt dondurma, mazeret sınavı, not itirazı, not düzeltme.
CREATE TABLE petitions (
    id             VARCHAR(80)     PRIMARY KEY,
    type           petition_type   NOT NULL,
    status         petition_status NOT NULL,
    student_id     VARCHAR(40)     NOT NULL REFERENCES students (user_id) ON DELETE CASCADE,
    requester_id   VARCHAR(40)     NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    course_id      VARCHAR(40)     REFERENCES courses (id) ON DELETE CASCADE,
    component_code VARCHAR(30),
    reason         TEXT,
    category       VARCHAR(60),
    attachment     TEXT,
    semesters      SMALLINT,
    old_value      VARCHAR(20),
    new_value      VARCHAR(20),
    teacher_note   TEXT,
    decision_note  TEXT,
    decided_by     VARCHAR(120),   -- kararı işleyen birim / kişi adı
    created_at     TIMESTAMP       NOT NULL,
    decided_at     TIMESTAMP
);
CREATE INDEX petitions_student_idx ON petitions (student_id);
CREATE INDEX petitions_course_idx  ON petitions (course_id);

-- Öğrenci talepleri (staj, ÇAP / yandal, Erasmus başvurusu, belge talebi).
-- Yönetim Kurulu kararı gerekmez; Öğrenci İşleri sonuçlandırır.
CREATE TABLE student_requests (
    id            VARCHAR(80)    PRIMARY KEY,
    student_id    VARCHAR(40)    NOT NULL REFERENCES students (user_id) ON DELETE CASCADE,
    kind          VARCHAR(10)    NOT NULL CHECK (kind IN ('staj', 'cap', 'erasmus', 'belge')),
    subject       VARCHAR(120)   NOT NULL,
    details       TEXT,
    status        request_status NOT NULL DEFAULT 'beklemede',
    decision_note TEXT,
    decided_by    VARCHAR(120),
    document_code VARCHAR(40),     -- belge doğrulama kodu
    created_at    TIMESTAMP      NOT NULL,
    decided_at    TIMESTAMP
);
CREATE INDEX student_requests_student_idx ON student_requests (student_id);

-- Kampüs kartı hareketleri (yükleme / yemek ödemesi).
CREATE TABLE card_transactions (
    id          VARCHAR(80)   PRIMARY KEY,
    user_id     VARCHAR(40)   NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    amount      NUMERIC(10,2) NOT NULL,
    type        VARCHAR(10)   NOT NULL CHECK (type IN ('yukleme', 'yemek')),
    description TEXT,
    tx_date     DATE,          -- yemek ödemesinde ilgili gün
    created_at  TIMESTAMP     NOT NULL
);
CREATE INDEX card_transactions_user_idx ON card_transactions (user_id);

-- Yemekhane menüsü (gün başına bir menü).
CREATE TABLE meal_menus (
    menu_date DATE        PRIMARY KEY,
    soup      VARCHAR(80) NOT NULL,
    main_dish VARCHAR(80) NOT NULL,
    side_dish VARCHAR(80) NOT NULL,
    dessert   VARCHAR(80) NOT NULL,
    calories  INTEGER     NOT NULL CHECK (calories > 0)
);

-- Ders değerlendirme anketi.
CREATE TABLE survey_questions (
    id       VARCHAR(20)  PRIMARY KEY,
    position SMALLINT     NOT NULL,
    question VARCHAR(300) NOT NULL
);

-- Cevaplar ANONİMDİR: öğrenci bilgisi tutulmaz.
CREATE TABLE survey_responses (
    id         VARCHAR(80) PRIMARY KEY,
    course_id  VARCHAR(40) NOT NULL REFERENCES courses (id) ON DELETE CASCADE,
    term_id    VARCHAR(40) NOT NULL REFERENCES terms (id) ON DELETE CASCADE,
    answers    SMALLINT[]  NOT NULL,
    created_on DATE        NOT NULL
);

-- Yalnızca "bu öğrenci bu dersin anketini doldurdu" bilgisi (tekrar doldurmayı
-- engeller); hangi cevabı verdiği bilinmez.
CREATE TABLE survey_completions (
    student_id VARCHAR(40) NOT NULL REFERENCES students (user_id) ON DELETE CASCADE,
    course_id  VARCHAR(40) NOT NULL REFERENCES courses (id) ON DELETE CASCADE,
    term_id    VARCHAR(40) NOT NULL REFERENCES terms (id) ON DELETE CASCADE,
    PRIMARY KEY (student_id, course_id, term_id)
);

-- İşlem kaydı (kim, ne zaman, ne yaptı). Kullanıcı silinse de kayıt kalır.
CREATE TABLE audit_log (
    id        VARCHAR(80)  PRIMARY KEY,
    at        TIMESTAMP    NOT NULL,
    user_id   VARCHAR(40)  REFERENCES users (id) ON DELETE SET NULL,
    user_name VARCHAR(120),
    role      VARCHAR(20),
    action    VARCHAR(40)  NOT NULL,
    detail    TEXT
);
CREATE INDEX audit_log_at_idx ON audit_log (at DESC);
