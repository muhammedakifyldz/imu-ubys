# İMÜ ÜBYS / OBS — Sunum Rehberi

Bu rehber projenin nasıl çalıştığını, hangi dosyanın ne iş yaptığını, derste gördüğümüz
kavramların nerede kullanıldığını, hangi gerçek ÜBYS iş akışlarını örnek aldığımızı ve
sunumda gelebilecek soruları anlatır.

> Uygulama bir **ders projesidir**, resmî ÜBYS değildir. Arayüz, İMÜ ÜBYS portalının menü
> yapısı ve renklerinden esinlenmiştir; tüm kişi, numara ve notlar kurgusaldır.

---

## 1. Proje Özeti

| Rol | Yapabildikleri |
|---|---|
| **Sekreter (Öğrenci İşleri)** | Akademisyenleri ve öğrencileri koordine eder. **Öğrenci ve akademisyen ekleme / düzenleme** (unvan, e-posta, bölüm, ofis saati), **re'sen ders kaydı** (kontenjan + saat çakışması denetimi) ve **toplu danışman atama**, **akademik takvim düzenleme**, **öğrenci talepleri** gelen kutusu (staj, ÇAP / yandal, Erasmus, belge; dilekçeler ve danışman onayındaki kayıtlar tek ekranda), öğrenci içe aktarma, geçici şifre gönderme, hesap kilidi açma, kayıt durumu (aktif, kayıt dondurdu, mezun, kaydı silindi); derslik, kontenjan, ders–hoca–derslik planlama; **kayıt dönemi** (kapalı / ders seçimi / ekle-bırak) ve **not giriş dönemi** (kapalı / yıl içi / final / bütünleme); danışman onaylı kayıtlar için kontenjan yerleştirmesi; **başvuru kararları** (Yönetim Kurulu: mazeret, itiraz, not düzeltme, kayıt dondurma); **sınav programı** (çakışma ve kapasite kontrolü); **mezuniyet kontrolü**; **işlem kayıtları (log)**; duyuru, e-posta kayıtları |
| **Akademisyen** | Not girişi: değerlendirme planı (final %40-%60), **Kaydet ≠ İlan et**, her sınavı ayrı ilan, sonuçlandırma, bütünleme sütunu, mazeret notu, **not düzeltme talebi**, CSV kopyalama; **not itirazı incelemesi**; yoklama (fotoğraflı); **danışmanlık** (ders kaydı onayı / geri gönderme, ekle-bırak, danışman notları, transkript, mesaj); **ders izlencesi ve ofis saatleri**; sınav programı; online sınav; istatistik; duyuru; mesaj |
| **Öğrenci** | Ders seçimi ve **danışman onayına gönderme** (kayıtlanma aşaması renkli), derslerim (yalnızca ilan edilmiş notlar, itiraz son günü, izlence, ofis saati), **dilekçeler** (mazeret, itiraz, kayıt dondurma), sınav programı, haftalık program, devamsızlık (%70 / %80), transkript (son not geçerli), diploma kontrol, online sınav, kart ve yemekhane, diğer ÜBYS hizmetleri |

Mimari, `10.hafta.pdf` föyündeki IDataService yapısının **istemci–sunucu–veritabanı** biçimine
genişletilmiş halidir: Flutter uygulaması → Dart backend API → PostgreSQL.

---

## 2. Çalıştırma

* **Veritabanı (bir kez):** `UBYS_Veritabani_Kur.bat` → PostgreSQL'i `C:\pgsql`'e kurar,
  `ubys` veritabanını oluşturur, `database/schema.sql` + `database/seed.sql` yükler.
* **Uygulama olarak (önerilen):** proje klasöründeki `UBYS_Baslat.bat` (PostgreSQL'i ve
  sunucuyu da başlatır) → Edge'de adres
  çubuksuz uygulama penceresi açılır. `UBYS_Masaustu_Kisayolu.bat` masaüstüne simgeli
  kısayol ekler. Android için `UBYS_Android_APK.bat` (önce Android SDK kurulmalı, README'ye bakın).
* Geliştirme sırasında:

```bash
flutter pub get
UBYS_Sunucu.bat         # PostgreSQL + backend API (port 8642)
UBYS_Emulator.bat       # Sunucu + Android emülatörü + APK kurulumu (bkz. TELEFON_KURULUM.md)
flutter run             # Android emülatör: http://10.0.2.2:8642 adresine bağlanır
```

* Test edilen sürüm **Flutter 3.50.2 / Dart 3.14.2**. `flutter analyze` → *No issues found*,
  `flutter test` → **128/128**, `flutter build web --no-web-resources-cdn` → başarılı.
* Demo şifresi **`Demo1234`** (şifre politikasına uygun): `sekreter`, `hoca` (danışman),
  `hoca2`, `hoca3`, `ogrenci`. `250101004` (Kerem Tunç) kullanıcısının şifresi yoktur;
  sekreter gönderince girer ve ilk girişte şifresini değiştirmek zorundadır.

---

## 2.1 Tasarım ve "uygulama" hali (sürüm 1.1)

| Önce | Şimdi |
|---|---|
| Telefonda üst çubukta 5 simge, başlık kesiliyordu; tüm sayfalar yalnızca çekmece menüde | **Alt gezinme çubuğu** (rol başına 4 ana sekme + "Menü"), üstte sadece bildirim ve **profil menüsü** (e-posta, şifre, tema, başka rolle giriş, çıkış) |
| Ana sayfada Profil / Kişisel / Hızlı Linkler kartları önemli bilgiyi aşağı itiyordu | **Karşılama kartı** (ad, dönem, aşama, tarih) → **Yapılacaklar** (role özel: itiraz, onay bekleyen kayıt, karar bekleyen başvuru...) → **renkli hızlı erişim** → **son bildirimler** → bağlantılar |
| Gri kare ikon kutuları, düz kartlar | Renkli yuvarlak ikonlar, yuvarlatılmış kartlar ve giriş alanları, tek bir tema (`buildTheme`) |
| "ALI ÇELIK" (Türkçe büyük harf hatası), bazı simgeler (→, ✓) kutucuk görünüyordu | `Helpers.upperTr` ("ALİ ÇELİK"); yazı tipinde olmayan simgeler kaldırıldı |
| Uygulama adı `imu_obs`, Flutter'ın varsayılan simgesi, beyaz açılış | Ad **İMÜ ÜBYS**, kendi **simgesi** (`tools/simge_uret.py` ile üretildi), lacivert **açılış ekranı** (Android 12+ dahil, web'de yükleme ekranı) |
| İç sayfalarda dağınıklık: pembe katalog başlığı, dar sabit genişlikli online sınav kutuları, telefonda kesilen dönem seçicileri, iki sütuna sıkışan derslik kartları | Tek tip bilgi bantları (`NoticeBanner`), tam genişlik sınav kartları ("Sınava başla" düğmesi), dar ekranda alt satıra geçen seçiciler (`ChoiceSegments`), ekrana göre sütun sayısı (`StatGrid`) |
| Web sürümü yazı tipi ve CanvasKit'i internetten indiriyordu | Roboto `assets/fonts` içinde, CanvasKit `--no-web-resources-cdn` ile uygulamada: **internetsiz** çalışır |

Ekranlar Material 3 düzen kılavuzuna göre: < 1000 px telefon/tablet düzeni (alt çubuk),
≥ 1000 px masaüstü düzeni (sol menü). Testler iki düzeni de açık ve koyu temada dener.

---

## 3. Neyi araştırdık, ne değişti?

Önceki sürüm "çalışıyor" ama gerçek bir ÜBYS gibi davranmıyordu: hoca notu kaydettiği an
öğrenci görüyordu, ilan edilen not istenince değiştirilebiliyordu, yetki kontrolleri yalnızca
ekrandaydı. Başka üniversitelerin ÜBYS kullanım kılavuzlarını ve İMÜ yönetmeliğini inceleyip
şu akışları uyguladık:

| Gerçek sistemde gördüğümüz | Kaynak | Projede |
|---|---|---|
| Not girişinde **Kaydet** (öğrenci görmez) ve **İlan Et** (kilitlenir) ayrı; ilandan sonra değişiklik yalnızca Öğrenci İşleri üzerinden | Fırat Proliz akademik kılavuzu | `GradebookPage`: sütun başlığında "İlan et", ilan edilen hücre kilitli; "Not düzeltme talebi" |
| Her sınav ayrı ilan edilir; final girişi yıl içi notlar ilan edilince ve Öğrenci İşleri'nin açtığı not giriş tarihlerinde açılır | Antalya Bilim UBS akademisyen kılavuzu | `GradeEntryPhase` (kapalı / yıl içi / final / bütünleme), `_entryBlock` |
| Danışman ders kaydını onaylar ya da öğrenciye geri gönderir; kırmızı = danışman onayında, yeşil = onaylandı | Fırat Proliz, İBÜ ÜBYS | `RegistrationStage`, `AdvisingPage`, `_StageCard` |
| "Danışmanı olduğum öğrenciler" tablosu: aşama, sınıf, GANO, AKTS, öğrenci hakkında notlar | İBÜ ÜBYS öğretim elemanı kılavuzu | `AdvisingPage` öğrenci kartları ve danışman notları |
| Girişte toplama sorusu (captcha), şifre değiştirme (eski + yeni iki kez) | Fırat Proliz | Login captcha, `PasswordChangeForm` |
| Ofis saatleri, Bologna ders tanımı (izlence) | Fırat Proliz, İYTE ÜBYS | `SyllabusPage`, öğrenci ders detayı |
| Kayıt dondurma: dilekçe → birim → yönetim kurulu kararı | Uludağ Üniv. iş akış şeması | `PetitionsPage` + `decidePetition` |
| Sınav notuna itiraz: öğretim elemanı inceler, yönetim kurulu karar verir | SDÜ itiraz iş akış şeması | `ObjectionReviewDialog` → `decidePetition` |
| Maddi hata düzeltmesi yönetim kurulu kararıyla | Mevzuat (sınav yönetmeliği) | "Not düzeltme talebi" |
| Öğrenci İşleri öğrenciyi derse doğrudan kaydedebilir (geç kayıt, kurul kararı); kontenjan ve saat çakışması denetlenir | Proliz / ÜBYS "Öğrenci Ders Kayıt İşlemleri (Öğrenci İşleri)" | `StudentAssignmentPage` → `assignCourse` / `unassignCourse` |
| Danışman ataması bölüm sekreterliğince toplu yapılır; öğrenci ve danışmana bildirim gider | İBÜ ÜBYS kılavuzu, Proliz "Danışman Atama" | `StudentAssignmentPage` → `assignAdvisor` |
| Belge talebi: öğrenci belgesi e-Devlet'teki gibi anında doğrulama kodlu; onaylı transkript vb. Öğrenci İşleri hazırlar | ÜBYS öğrenci kılavuzları | `DocumentRequestPage`, `StudentRequestsPage` |
| Staj, ÇAP / yandal, Erasmus başvuruları Öğrenci İşleri'ne düşer; GANO şartı başvuruda denetlenir | İMÜ ÇAP-yandal ve Erasmus koşulları | `submitStudentRequest`, `requestMinGano` |
| Akademik takvimi Öğrenci İşleri girer, herkes görür | Tüm ÜBYS'ler | `AcademicCalendarPage(canEdit: true)` |

### İMÜ yönetmeliğinden uygulanan kurallar (RG 13.08.2025, sayı 32985)

* **Harf notları:** AA 90, BA 85, BB 80, CB 70, CC 60, DC 55, DD 50, FF 0-49;
  **GR** = finale girmedi, **DZ** = devamsız (katsayı 0).
* **Final** başarı notunun **%40-%60**'ı olmalı (sekreter kuralı kapatabilir); her derste
  en az bir yıl içi değerlendirme ve bir final; final < 50 ise FF.
* **Koşullu geçme:** DC/DD ancak AGNO 1,80'in üzerindeyse geçer sayılır.
* **Tekrar edilen derste son not** geçerlidir (eskiden "en iyi not" alınıyordu — düzeltildi).
* **Devam:** teorik derslerde %70 (14 haftada en çok 4 hafta), uygulamalı derslerde %80
  (en çok 2 hafta). DZ öğrenci final ve bütünlemeye giremez.
* **Bütünleme:** finale girme hakkı olan herkes; bütünleme notu final notunun yerine geçer.
* **Mazeret sınavı** yalnızca yıl içi sınavlar için; sınav haftasını izleyen bir hafta içinde,
  belge (rapor) ile başvurulur.
* **Not itirazı** yalnızca maddi hata için, ilanı izleyen **3 iş günü** içinde; hoca
  maddi hatayı ilandan itibaren **10 gün** içinde bildirir.
* **Ders yükü:** yarıyılda en çok **45 AKTS**, asgari 4 kredili ders; **üstten ders**
  AGNO ≥ 2,50 ve başarısız ders yoksa en çok 10 AKTS (AGNO ≥ 3,00 ise 15 AKTS / 3 ders),
  1. ve 2. yarıyılda üstten ders alınamaz; 1. sınıf tüm program derslerini alır.
* **Dersten çekilme:** 1. sınıf derslerinden çekilinemez.
* **Kayıt dondurma:** bir başvuruda en çok 2, toplam en çok 4 yarıyıl; yarıyılın ilk iki
  haftası içinde (gerekçe sonradan doğduysa sonra da) başvurulur.
* **Mezuniyet:** tüm dersler başarılı, en az **240 AKTS**, AGNO ≥ **2,00**;
  3,00-3,49 onur, 3,50 ve üzeri yüksek onur.

---

## 4. Güvenlik (bulunan açıklar ve çözümleri)

| Açık (önceki sürüm) | Çözüm |
|---|---|
| Yetki kontrolü yalnızca ekrandaydı; servis her çağrıyı kabul ediyordu | Oturum servis içinde tutulur (`authenticate`, `sessionUser`). Her işlem başında `_me()`, `_secretary()`, `_ownCourse()`, `_advisorOf()` kontrolü; yetkisiz çağrı `AccessDenied` fırlatır |
| Öğrenci `getEnrollments()` ile herkesin notlarını, ilan edilmemiş notlar dahil okuyabiliyordu | Rol bazlı görünürlük: öğrenci yalnızca kendini, hoca kendi dersi + danışmanlarını görür; ilan edilmemiş notlar ve sonuçlandırılmamış harf maskelenir. Kontenjan doluluğu için kişisel veri içermeyen `getCourseLoad()` |
| `getUsers()` şifre özetlerini ve kart bakiyelerini herkese veriyordu | Şifre özeti servisten hiç çıkmaz (maske); bakiye ve giriş bilgileri yalnızca sahibine ve Öğrenci İşleri'ne |
| Şifre: tek tur SHA-256, tuzsuz | **PBKDF2-HMAC-SHA256**, kullanıcıya özel rastgele tuz, 3000 tur, sabit zamanlı karşılaştırma |
| Zayıf şifre kabul ediliyordu | Politika: en az 8 karakter, harf + rakam, kullanıcı adını içermez, yaygın şifre değil |
| Sınırsız deneme (kaba kuvvet) | 5 hatalı denemede 10 dk hesap kilidi; 2 hatadan sonra captcha; kilidi Öğrenci İşleri açar |
| Hata mesajı kullanıcı adının var olup olmadığını ele veriyordu | Tek tip "Kullanıcı adı veya şifre hatalı." |
| Geçici şifre kalıcı kullanılabiliyordu | İlk girişte zorunlu şifre değişimi (`ForcePasswordChangeScreen`) |
| Açık bırakılan oturum | 15 dakika işlem yapılmazsa otomatik çıkış |
| E-posta kayıtlarında şifreler açık görünüyordu | Alıcı dışındaki herkese `Geçici şifre: •••••••• (gizlendi)` |
| Online sınavın cevap anahtarı öğrenciye gidiyordu | Sınav bitip sonuçlar açılana kadar `correctIndex` gizli; puan sunucu tarafında (servis) depodaki sınavdan hesaplanır, süre ve kayıt kontrolü yapılır |
| İstatistik e-postası ilan edilmemiş notları gönderiyordu | Yalnızca ilan edilmiş notlar |
| İçe aktarma var olan hesabın (ör. sekreter) üzerine yazabiliyordu | Var olan id / kullanıcı adı / numara atlanır, rol zorla "öğrenci" |
| Not geçmişi olan ders / öğrenci silinebiliyordu | Silme engellenir; öğrenci için "Kaydı silindi" durumu (transkript korunur) |
| Kim neyi değiştirdi bilinmiyordu | **İşlem kaydı (audit log)**: giriş, hatalı deneme, kilit, not kaydı/ilan/düzeltme, ayar, karar; şifre asla yazılmaz |
| Yemek ücreti geçmiş/gelecek gün için ödenebiliyordu | Yalnızca bugün ve hafta içi |

> **Sunucu tarafı güvenlik:** İş kuralları ve yetki denetimi **sunucuda** çalışır; uygulama
> veritabanına doğrudan bağlanmaz, yalnızca `POST /api` ile izin listesindeki işlemleri
> çağırır. Her girişte 32 baytlık rastgele **oturum anahtarı** verilir (30 dk işlem yoksa
> silinir); oturumsuz istek veri okuyamaz. Şifre özeti hiçbir yanıtta sunucudan çıkmaz
> (kodlayıcıda ikinci bir maskeleme ağı var). PostgreSQL yalnızca `localhost`'u dinler,
> uygulama kullanıcısı `ubys_app` rastgele şifrelidir. **Sınırlama:** yerel ders sunucusu düz
> HTTP kullanır; gerçek bir üründe HTTPS gerekir.

---

## 5. Mimari

```
┌──────────────────────── UI (screens/, widgets/) ─────────────────────────┐
│ LoginScreen → AuthGate → (ForcePasswordChange) → Secretary/Teacher/      │
│ StudentHome — RoleShell (ÜBYS iskeleti) — sayfalar: FutureBuilder+setState│
└───────────────┬────────────────────────────────────────┬─────────────────┘
                │ context.watch / context.read            │
┌───────────────▼──────────────── providers/ ────────────▼─────────────────┐
│ ThemeProvider   AuthProvider (oturum, captcha, zaman aşımı)              │
│ Provider<IDataService>                                                   │
└──────────────────────────────────────┬───────────────────────────────────┘
                        ┌──────────────▼──────────────┐
                        │ IDataService (sözleşme)     │ ← Repository Pattern
                        └──────────────┬──────────────┘
                        ┌──────────────▼──────────────┐
                        │ ApiDataService              │  telefonda / tarayıcıda
                        │ (oturum anahtarı, JSON)     │
                        └──────────────┬──────────────┘
                     HTTP POST /api    │  Android emülatör: 10.0.2.2:8642
═══════════════════════════════════════╪═══════════ SUNUCU (server/) ════════
                        ┌──────────────▼──────────────┐
                        │ ApiServerCore               │ ← oturumlar, izin listesi,
                        │ (her kullanıcıya bir servis)│   istek sırası
                        └──────────────┬──────────────┘
                        ┌──────────────▼──────────────┐
                        │ DataServiceBase             │ ← TÜM iş kuralları,
                        │ oturum + yetki + log        │   yetki ve işlem kaydı
                        └──────────────┬──────────────┘   (Template Method)
                        ┌──────────────▼──────────────┐
                        │ PostgresRowStore            │ ← uygulama satırı ⇄
                        │ (RowStore: 5 işlem)         │   normal tablolar
                        └──────────────┬──────────────┘
                        ┌──────────────▼──────────────┐
                        │ PostgreSQL "ubys" (36 tablo)│  yalnızca localhost:5432
                        └─────────────────────────────┘
```

`RowStore` 5 işlemden oluşur (`open`, `rows`, `put`, `putAll`, `remove`). Testlerde aynı
iş kuralları `MemoryRowStore` (bellekte) ile, gerçek kullanımda `PostgresRowStore` ile çalışır.

**Akış örneği (not girişi ve ilan):** Hoca hücreye puan yazar → `GradeCalculator.evaluate`
harfi canlı gösterir → **Kaydet** → `saveScores()` önce yetki (`_ownCourse`) ve not giriş
dönemini (`_entryBlock`) kontrol eder, harfi yeniden hesaplar, log yazar → öğrenci hâlâ
göremez → **İlan et** → `publishComponent()` boş hücre bırakmaz ("G" yazılmalı), öğrencilere
bildirim gönderir, 3 iş günlük itiraz süresi başlar → hücre kilitlenir.

---

## 6. Dosyalar ve Görevleri

### `lib/models/`
| Dosya | Görevi |
|---|---|
| `user.dart` | Rol, e-posta, sınıf, danışman, kart bakiyesi; güvenlik alanları (zorunlu şifre değişimi, hatalı deneme, kilit, son giriş); öğrenci durumu; ofis saatleri |
| `course.dart` | Ders: kod, kredi, AKTS, sınıf, tür, hoca, derslik, gün/saat, kontenjan, **uygulamalı mı**, **izlence (JSON)** |
| `enrollment.dart` | Öğrenci–ders–dönem kaydı; puanlar (JSON), ortalama, harf, **mazeret hakları** |
| `grading.dart` | Değerlendirme planı, İMÜ harf ölçeği, **sınav bazında ilan tarihleri**, `validate()` (toplam 100, tek final, final %40-%60) |
| `workflow.dart` | **Kayıtlanma aşaması**, **dilekçe** (tür, durum, gerekçe, belge, eski/yeni not, karar), **işlem kaydı**, **danışman notu**, **sınav oturumu**, **izlence** |
| `campus.dart` | Kayıt dönemi, **not giriş dönemi**, dönem başlangıcı, final ağırlık kuralı, kart hareketi |
| diğerleri | Derslik, yoklama, duyuru, bildirim/e-posta, online sınav, mesaj |

### `lib/services/`
| Dosya | Görevi |
|---|---|
| `data_service.dart` | **`IDataService`** sözleşmesi, `LoginResult`, `AccessDenied` |
| `data_service_base.dart` | Oturum, yetki, işlem kaydı ve tüm iş kuralları |
| `row_store.dart` | `RowStore` (5 depolama işlemi), `MemoryRowStore` (testler), `StoreDataService` |
| `api_data_service.dart` | Uygulamanın sunucu istemcisi (HTTP, oturum anahtarı, oturum düşünce girişe dönüş) |
| `api_server_core.dart` | Sunucu çekirdeği: oturumlar, izin verilen işlemler listesi, istek sırası |
| `api_codec.dart` | Modellerin JSON'a çevrilmesi; şifre özetinin maskelenmesi |
| `data_service_factory.dart` | Sunucu adresi (web: aynı adres, Android emülatör: `10.0.2.2`), adres değiştirme |

### `server/` ve `database/`
| Dosya | Görevi |
|---|---|
| `database/schema.sql` | PostgreSQL şeması: 36 tablo, ENUM, birincil / yabancı anahtar, CHECK, indeks |
| `database/seed.sql` | Kurgusal demo verisi (ilan edilmiş / edilmemiş sınavlar, bekleyen mazeret ve itiraz, takvim, yemek menüsü, anket soruları, demo hesapları) |
| `database/demo_data.dart` | `seed.sql`'in kaynağı ve testlerin verisi (uygulamaya girmez) |
| `server/bin/sunucu.dart` | HTTP sunucusu: `POST /api`, `GET /api/durum`, web dosyaları |
| `server/bin/src/postgres_row_store.dart` | Uygulama satırlarını normal tablolara çevirir (JOIN ile okur, transaction ile yazar) |
| `server/bin/seed_uret.dart` | `seed.sql`'i üretir; her tabloyu geri okuyup doğrular |
| `tools/veritabani_kur.ps1` | PostgreSQL kurulum / başlatma betiği (`UBYS_Veritabani_Kur.bat`) |

### `lib/utils/`
| Dosya | Görevi |
|---|---|
| `grade_calculator.dart` | Ağırlıklı ortalama, GR/DZ/FF kuralları, bütünleme, GANO (son not), koşullu geçme |
| `graduation.dart` | Mezuniyet kontrolü (240 AKTS, AGNO 2,00, başarısız ders, onur) |
| `registration_rules.dart` | Ders kategorisi, 45 AKTS, üstten ders sınırları, saat çakışması |
| `security.dart` | PBKDF2 şifre özeti, doğrulama, şifre politikası |
| `helpers.dart` | Tarih/saat, iş günü hesabı, devamsızlık sınırları (4 / 2) |

### Uygulama paketleme ve tasarım dosyaları
| Dosya | Görevi |
|---|---|
| `lib/main.dart` → `buildTheme` | Tüm uygulamanın teması: renkler, yazı tipi, kart / buton / giriş alanı biçimleri |
| `lib/widgets/role_shell.dart` | İskelet: alt gezinme çubuğu, profil menüsü, kullanıcı başlıklı sol menü |
| `lib/screens/common/portal_home.dart` | Ana sayfa: `HomeSection`, `AlertsCard`, `QuickTile`/`QuickGrid` |
| `assets/fonts/` | Uygulamayla gelen Roboto yazı tipi (Apache 2.0 lisansı yanında) |
| `web/index.html`, `web/manifest.json`, `web/icons/` | Web adı, tema rengi, yükleme ekranı, PWA simgeleri |
| `android/app/src/main/res/` | Uygulama adı, uyarlanabilir simge, açılış ekranı |
| `UBYS_Baslat.bat`, `UBYS_Masaustu_Kisayolu.bat`, `UBYS_Android_APK.bat`, `tools/` | Tek tıkla çalıştırma, kısayol, APK, yeniden derleme, simge üretimi |

### `lib/screens/` (yeni / değişen)
| Dosya | Görevi |
|---|---|
| `common/password_change.dart` | Şifre değiştirme formu (kural listesi), ilk girişte zorunlu ekran |
| `common/petitions_page.dart` | Dilekçeler: öğrenci başvurur, hoca itirazı inceler, sekreter karar işler |
| `common/exam_schedule_page.dart` | Sınav programı (sekreter düzenler; hoca ve öğrenci kendi sınavlarını görür) |
| `secretary/registration_page.dart` | Kayıt dönemi + not giriş dönemi + final kuralı + dönem başlangıcı + yerleştirme |
| `secretary/credentials_page.dart` | Öğrenci ekleme / düzenleme, giriş bilgileri, kilit açma, kayıt durumu |
| `secretary/staff_page.dart` | Akademisyen ekleme / düzenleme / silme, ders ve danışman yükü |
| `secretary/student_assignment_page.dart` | Re'sen ders kaydı ve toplu danışman atama |
| `secretary/student_requests_page.dart` | Öğrenci talepleri gelen kutusu (talepler, dilekçeler, ders kaydı) |
| `../login_screen.dart` + `../widgets/login_background.dart` | Giriş ekranı: logo, kütüphane fotoğrafı, alttan saydamlaşan dalgalı mavi alan, demo düğmeleri |
| `../utils/app_images.dart` + `../widgets/slot_image.dart` | Ekran görselleri: uygulama içi / bulut / sunucu; bellek + disk önbelleği (ETag) |
| `common/profile_page.dart` | Profilim: iletişim bilgileri formu, kamera / galeriden profil fotoğrafı |
| `../widgets/profile_avatar.dart` | Profil fotoğrafı (yoksa baş harfler); bir kez indirir, bellekte tutar |
| `common/academic_calendar_page.dart` | Akademik takvim (sekreter ekler / düzenler / siler) |
| `secretary/graduation_page.dart` | Mezuniyet kontrolü |
| `secretary/audit_log_page.dart` | İşlem kayıtları |
| `teacher/gradebook_page.dart` | ÜBYS not girişi (ilan, kilit, bütünleme, mazeret, sonuçlandırma) |
| `teacher/grade_requests.dart` | Not düzeltme talebi ve itiraz inceleme pencereleri |
| `teacher/advising_page.dart` | Danışmanlık: kayıt onayı, ekle-bırak, notlar, transkript |
| `teacher/syllabus_page.dart` | Ders izlencesi ve ofis saatleri |
| `student/course_selection_page.dart` | Ders seçimi + kayıtlanma aşaması + danışmana gönder |
| `student/my_courses_page.dart` | İlan edilmiş notlar, itiraz son günü, izlence, ofis saati |

---

## 7. Kullanılan Ders Kavramları

| Kavram | Projede nerede? |
|---|---|
| **Repository Pattern / Soyutlama** | `IDataService`; ekranlar yalnızca bu tipi tanır |
| **Kalıtım / Template Method** | `DataServiceBase` kuralları yazar, alt sınıflar 5 depolama metodunu `@override` eder |
| **Kapsülleme** | Ham okumalar (`_rawUsers`, `_rawEnrollments`) gizli; dışarıya yalnızca maskelenmiş veri |
| **İstisnalar (Exception)** | `AccessDenied`, `StateError`; ekranda `describeError` / `runGuarded` ile sade mesaj |
| **Bağımlılık enjeksiyonu** | `Provider<IDataService>.value(...)`, `context.read<IDataService>()` |
| **Provider (ChangeNotifier)** | `AuthProvider`: oturum, captcha, `Timer` ile zaman aşımı, `dispose`'ta temizleme |
| **setState** | Not tablosu, yoklama, filtreler, dilekçe formu |
| **InheritedWidget** | `ShellScope` |
| **FutureBuilder** | Future `initState`'te; yenilemede `setState(() => _future = _load())` |
| **PostgreSQL** | 36 tablo, birleşik (composite) yabancı anahtarlar, `ON DELETE CASCADE / RESTRICT / SET NULL`, ENUM, CHECK, parametreli sorgular (`$1`), transaction |
| **HTTP / JSON** | `package:http` istemci, `dart:io` `HttpServer`, `Authorization: Bearer` oturum anahtarı |
| **Dart 3** | Record (`(String, String, double?)`), pattern, `switch` ifadesi, enum + extension |
| **Responsive tasarım** | ≥1000 px sabit sol menü; dar ekranda `NavigationBar` (alt çubuk) + Drawer; `LayoutBuilder` ile ızgara sütun sayısı; tablolar yatay kayar |
| **Tema** | `ThemeData` + `ColorScheme.fromSeed`, bileşen temaları (`cardTheme`, `inputDecorationTheme`, `navigationBarTheme`...), açık/koyu |
| **Asset** | `pubspec.yaml` → `fonts:` ile gömülü yazı tipi |
| **Test** | Birim + servis + widget testleri; aynı test takımı bir de sunucu protokolü üzerinden çalışır (128) |

---

## 8. Sunum Senaryosu (≈ 10 dk)

1. **Giriş ekranı:** "ders projesi" notu, KVKK aydınlatma. Yanlış şifreyi iki kez dene →
   **güvenlik sorusu** çıkar. Mesajın "kullanıcı adı veya şifre hatalı" olduğunu göster.
2. **Sekreter** → *Öğrenci Giriş Bilgileri*: Kerem Tunç'a şifre gönder. *E-posta
   Kayıtları*: şifre maskeli. *Kayıt Dönemi*: **not giriş dönemi** (Yıl içi → Final →
   Bütünleme) ve "final %40-%60" anahtarı. *Başvurular*: Ece Polat'ın mazeretini karar
   numarasıyla kabul et. *Sınav Programı*: BIL303 finalini BIL301 ile aynı saate koymayı dene
   → "Öğrenci çakışması". *Öğrenci Talepleri*: Zehra Koç'un onaylı transkriptini
   **Belgeyi hazırla** (doğrulama kodu üretilir), Elif Arslan'ın staj başvurusunu onayla.
   *Ders & Danışman Atama*: Mert Kılıç'ı bir derse kaydet (aynı saatteki ikinci derste
   "Ders saati çakışıyor"), 1. sınıfları seçip danışman ata. *Akademik Takvim*: etkinlik
   ekle. *Akademisyenler*: ofis saatini düzenle. *Mezuniyet Kontrolü*, *İşlem Kayıtları*
   (az önceki işlemler).
3. Çıkış yap, `250101004` + gönderilen şifre ile gir → **zorunlu şifre değişimi**.
4. **Hoca** → *Not Girişi* BIL301: plan kilitli (ilan yapıldı), "Vize • ilan ✓"; Ödev 3
   kaydedilmiş ama ilan edilmemiş → başlıktaki **İlan et**. Final sütunu kilitli (yıl içi
   dönemi). Banttaki **itirazı incele** → "Maddi hata var". MAT101'de Ece'nin vize hücresi
   sarı (**M**, mazeret notu). *Danışmanlık*: öğrenci kartları, not ekle, ekle-bırak onayı.
   *Ders İzlencesi ve Ofis Saatleri*.
5. **Sekreter** → *Başvurular*: hocanın incelediği itirazı kabul et → not otomatik düzelir.
   Not giriş dönemini **Final** yap.
6. **Hoca** → MAT101 final notlarını gir (birine G yaz), ilan et, **Sonuçlandır** → G → GR,
   final < 50 → FF. Sekreter **Bütünleme** dönemine geçer; hoca bütünleme sütununa not girer.
7. **Öğrenci** → *Derslerim*: ilan edilmemiş not "İlan edilmedi", itiraz son günü, izlence;
   *Dilekçe / Başvurularım*: itiraz / mazeret / kayıt dondurma; *Sınav Programı*;
   *Devamsızlık* (%70 / %80); *Transkript*. *Profilim*: telefonu `+90 533 111 22 33`
   yazıp kaydet → `0533 111 22 33` biçimine döner; kamera simgesiyle fotoğraf yükle →
   sağ üstteki yuvarlak da fotoğraf olur. Hoca olarak girip danışmanın bu bilgileri
   gördüğünü, başka bir hocanın göremediğini anlatın.
8. Profil menüsünden koyu temayı açın; pencereyi daraltınca alt çubuğun belirdiğini
   gösterin. Masaüstü kısayolundan açılan uygulama penceresini ve simgeyi gösterin.
   Kodda `IDataService` → `DataServiceBase` → iki alt sınıf.

---

## 9. Hocanın Sorabileceği Sorular

> Veritabanıyla ilgili sorular (normalizasyon, anahtarlar, CASCADE, indeks...) ve ER
> diyagramı: **[database/VERITABANI_ANLATIMI.md](database/VERITABANI_ANLATIMI.md)**.

**Görseller buluttan geliyorsa her açılışta yeniden mi iniyor?** Hayır. Önce bellekte,
sonra telefonun diskinde (küçük bir SQLite dosyası) aranır. Diskte varsa hemen gösterilir,
arka planda sunucuya ETag ile "değişti mi?" diye sorulur; değişmediyse sunucu 304 döner
ve veri inmez. Web'de bu işi tarayıcının önbelleği yapar (`Cache-Control`, `ETag`).

**Profil fotoğrafı veritabanında nasıl duruyor?** `user_photos` tablosunda `BYTEA`
(ikili veri) olarak; en fazla 512 KB (CHECK kısıtı). Uygulama fotoğrafı 512×512'ye
küçültüp gönderir; sunucu dosyanın gerçekten JPEG/PNG olduğunu ilk baytlarından
kontrol eder. Fotoğraf `users` tablosuna değil ayrı tabloya konuldu ki kullanıcı listesi
çekilirken fotoğraflar boşuna taşınmasın. Telefon ve adres gibi kişisel bilgileri yalnızca
öğrencinin kendisi, danışmanı ve Öğrenci İşleri görür; işlem kaydına değerler değil
yalnızca "telefon değişti" gibi alan adları yazılır (KVKK).

**S1. Repository Pattern'i neden kullandınız?**
Ekranlar verinin nereden geldiğini bilmesin diye. Yarın REST API eklemek için
`ApiDataService` yazmak yeter; hiçbir ekran değişmez.

**S2. Yetki kontrolünü neden ekranda değil serviste yaptınız?**
Ekrandaki buton gizlense bile kod başka yoldan aynı metodu çağırabilir. Önceki sürümde bir
öğrenci `saveScores` çağırırsa not değişiyordu. Şimdi her metot oturumdaki kullanıcının
rolüne ve dersin sahibine bakar; yetkisizse `AccessDenied` fırlatır. Testlerde öğrencinin not
girememesi, hocanın başka hocanın dersine not girememesi doğrulanıyor.

**S3. "Kaydet" ile "İlan et" farkı nedir?**
Kaydet: not veritabanına yazılır, öğrenci görmez (servis maskeler). İlan et: o sınavın notları
öğrenciye açılır, bildirim gider, 3 iş günlük itiraz süresi başlar, hücre kilitlenir.
İlandan sonra değişiklik yalnızca Yönetim Kurulu kararıyla (not düzeltme talebi / itiraz).

**S4. Not giriş dönemi neden var?**
Gerçek sistemlerde (Antalya UBS) final notu ancak Öğrenci İşleri'nin açtığı tarihte ve yıl
içi notları ilan edildikten sonra girilebiliyor. Sekreter dönemi değiştirince tüm hocalara
bildirim gider.

**S5. Şifreler nasıl saklanıyor?**
PBKDF2-HMAC-SHA256: kullanıcıya özel rastgele tuz + 3000 tur. Aynı şifre iki kullanıcıda
farklı özet üretir; tek tur SHA-256'ya göre kaba kuvvet çok daha yavaştır. Karşılaştırma sabit
zamanlıdır. Özet servis dışına hiç verilmez.

**S6. Hesap kilidi kullanıcı adını ele vermiyor mu?**
Normal hatalı girişte mesaj tek tiptir. Kilit mesajı ise kullanıcıyı bilgilendirmek için
gereklidir; bu, gerçek sistemlerde de kabul edilen bir dengedir.

**S7. Not hesabındaki kurallar?**
DZ (devamsızlık) → eksik not varsa harf yok → final G ise GR → final < 50 ise FF →
bütünleme varsa final yerine geçer → İMÜ harf aralıkları. DC/DD koşullu (AGNO > 1,80).

**S8. Tekrar edilen derste hangi not geçerli?**
Yönetmelik gereği **son** alınan not. Önceki sürümde en iyi not alınıyordu; düzelttik ve
test yazdık.

**S9. Danışman onayı nasıl çalışıyor?**
Öğrenci seçimini "Danışman onayına gönder" der → liste kilitlenir (kırmızı). Danışman onaylar
(yeşil) ya da açıklamayla geri gönderir (turuncu). Sekreterin yerleştirmesi yalnızca onaylı
kayıtları işler; bekleyen sayısı raporda görünür.

**S10. Mazeret ve itiraz nasıl sonuçlanıyor?**
Öğrenci başvurur → itirazda önce hoca inceler → Öğrenci İşleri Yönetim Kurulu kararını
karar numarasıyla işler. Kabul edilen mazerette hocanın tablosunda o hücre (M) açılır;
kabul edilen itirazda not otomatik düzelir ve harf yeniden hesaplanır. Hepsi log'a yazılır.

**S11. SQL injection'a karşı?**
Sunucudaki tüm sorgular parametrelidir (`WHERE id = $1`, değerler ayrı gönderilir). Sütun
adları kullanıcıdan gelmez; uygulama veritabanına hiç bağlanmaz, yalnızca izin listesindeki
API işlemlerini çağırabilir.

**S12. E-posta ve Classroom gerçekten gönderiliyor mu?**
Hayır; e-postalar veritabanındaki `emails` tablosuna yazılır ve uygulama içindeki kutuda görünür.
Gerçek gönderim SMTP, Classroom ise Google OAuth gerektirir.

**S13. `if (!mounted) return;` neden?**
`await` sırasında ekran kapanmış olabilir; ölü `context` ile SnackBar hata verir.

**S14. Nasıl test ettiniz?**
`flutter test` → 128 test (servis ve widget testleri bir kez doğrudan, bir kez sunucu
protokolü üzerinden çalışır). Ayrıca `seed_uret.dart` PostgreSQL'e yazılan her satırı geri
okuyup karşılaştırır; uçtan uca HTTP ile giriş, not girişi, anket ve kart yüklemesi denendi:
* **Not kuralları:** İMÜ harf aralıkları, final barajı, GR, bütünleme, DZ (4 / 2 hafta),
  son not GANO'su, koşullu geçme, plan doğrulaması.
* **Güvenlik:** PBKDF2, şifre politikası, oturumsuz erişim, tek tip hata + 5 denemede kilit,
  şifre özetinin maskelenmesi, rol yetkileri, öğrencinin yalnızca ilan edilmiş notu görmesi,
  e-postada şifre maskesi.
* **Akışlar:** yıl içinde final girilememesi, ilan sonrası kilit, final → sonuçlandırma →
  bütünleme, itiraz → inceleme → karar, itiraz süresi, mazeret notu, yeni öğrencinin şifre →
  zorunlu değişim → seçim → danışman onayı → yerleştirme, sınav çakışması, kart.
* **Widget:** her rol, geniş ekran + açık tema ve telefon + karanlık tema, menüdeki **tüm**
  sayfaları açar ve hata ekranı çıkmadığını doğrular; captcha, zorunlu şifre değişimi,
  telefonda alt gezinme çubuğu ve "Menü".

**S15. Bunu nasıl "uygulama" yaptınız?**
Aynı Flutter kodu üç biçimde paketlenir: Android'de APK (simge, ad, açılış ekranı
`android/app/src/main/res`), bilgisayarda web sürümü + Edge "uygulama penceresi"
(`UBYS_Baslat.bat`), istenirse Windows masaüstü (`windows/`, Visual Studio gerekir).
APK `UBYS_Android_APK.bat` ile üretilir: `build\app\outputs\flutter-apk\IMU_UBYS.apk`
(~57 MB, arm64 / arm / x86_64 telefonların hepsinde çalışır, Android 7.0 ve üzeri).
Web sürümü yazı tipini ve CanvasKit'i içinde taşıdığı için internetsiz açılır.

---

## 10. Bilinen Sınırlamalar

* Yerel sunucu düz HTTP kullanır (Android'de `usesCleartextTraffic`); gerçek üründe HTTPS gerekir.
* Sunucu ve PostgreSQL bu bilgisayarda çalışır; telefon aynı Wi-Fi ağında olmalıdır.
* Demo için geçici şifre sekreterin ekranında bir kez gösterilir; gerçek sistemde yalnızca
  öğrencinin e-postasına gider.
* E-posta ve Classroom **simüle** edilir; bakiye yükleme demo ödemedir.
* "Yönetim Kurulu" kararı sekreterin girdiği karar açıklamasıyla temsil edilir.
* Tarihe bağlı kurallar (itiraz 3 iş günü, mazeret süresi) gerçek saatle çalışır; demo
  verisinde BIL301 vizesi "dün" ilan edilmiş sayılır ki itiraz denenebilsin.
* Örnek veride 240 AKTS'yi tamamlamış öğrenci olmadığı için mezuniyet sayfası eksikleri gösterir.
* Veriler PostgreSQL'de kalıcıdır; `UBYS_Sunucu.bat sifirla` örnek verilere döndürür.
* Android SDK `C:\Android\Sdk` klasörüne kuruldu. Flutter'ın Android derleyicisi proje
  yolundaki "İ" harfini okuyamadığı için `UBYS_Android_APK.bat` projeyi
  `C:\Android\derleme\imu_ubys` klasörüne kopyalayıp orada derler.
* Windows `.exe` için ayrıca Visual Studio (C++ masaüstü) gerekir.
* Masaüstü penceresi ÜBYS sunucusunun verdiği web sürümüdür; pencere kapatılınca
  küçültülmüş sunucu penceresi de kapatılmalıdır. PostgreSQL arka planda çalışmaya devam
  eder (`C:\pgsql\bin\pg_ctl -D C:\pgsql\data stop` ile durdurulur).

---

## 11. Kaynaklar

* [İMÜ Lisans Eğitim-Öğretim ve Sınav Yönetmeliği (2025)](https://muhendislikdogabilimleri.medeniyet.edu.tr/documents/muhendislikdogabilimleri/doc/2025/stanbul-medenyet-unverstes-lsans-egtm-ogretm-ve-sinav-yonetmelg.pdf)
* [Fırat Üniversitesi — Proliz Akademik Kullanım Kılavuzu](https://ogrencidb.firat.edu.tr/subdomain_files/ogrencidb.firat.edu.tr/files/1889/%C3%96%C4%9Frenci%20i%C5%9Fleri/Proliz_Kullanim_Kilavuzu-Akademik.pdf)
* [Bolu Abant İzzet Baysal Üniv. — ÜBYS Öğretim Elemanı Kılavuzu](https://ubyskoor.ibu.edu.tr/Files/ckFiles/ubyskoor-ibu-edu-tr/%C3%BCbys%20i%C5%9Flemleri/%C3%96%C4%9ERET%C4%B0MLEMANI.b%C3%B6l%C3%BCm2.pdf)
* [Antalya Bilim Üniversitesi — UBS Akademisyen Kılavuzu](https://admin.antalya.edu.tr/files/418/UBS_Akademisyen_KullaniciKilavuzu_v1.pdf)
* [Bursa Uludağ Üniversitesi — Kayıt Dondurma İş Akış Süreci](https://uludag.edu.tr/dosyalar/tby/%C3%96%C4%9Frenci-%C4%B0%C5%9Fleri_%C4%B0%C5%9F_Aki%C5%9Flari/kayit_dondurma_is_akis_sureci.pdf)
* [Süleyman Demirel Üniversitesi — Sınavlara İtiraz İş Akış Şeması](https://muhendislik.sdu.edu.tr/assets/uploads/sites/151/files/ias-017-sinavlara-itiraz-islemi-is-akis-semasi-08052025.pdf)
* [İYTE — ÜBYS Öğrenci Bilgi Sistemi modülü](https://ubysdestek.iyte.edu.tr/moduller/ogrenci-bilgi-sistemi/)
* [Kastamonu Üniversitesi — ÖİDB kılavuzlar](https://oidb.kastamonu.edu.tr/index.php?id=55&option=com_sppagebuilder&view=page)
* [Mevzuat — sınav notlarında maddi hata düzeltmesi](https://mevzuat.gov.tr/anasayfa/MevzuatFihristDetayIframe?MevzuatNo=33866&MevzuatTertip=5&MevzuatTur=8)
