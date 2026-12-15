# İMÜ ÜBYS / OBS — Flutter Ders Projesi

İstanbul Medeniyet Üniversitesi ÜBYS portalının görünümünden ve diğer üniversitelerin
ÜBYS / Proliz / UBS kılavuzlarındaki iş akışlarından esinlenen, rol tabanlı
(Sekreter / Akademisyen / Öğrenci) öğrenci bilgi sistemi. **Resmî ÜBYS değildir**; tüm kişi
ve not bilgileri kurgusal demo verisidir.

* Mimari: **Uygulama → Backend API (Dart sunucu) → PostgreSQL**. Uygulama veritabanına
  doğrudan bağlanmaz; iş kuralları ve yetki denetimi sunucuda çalışır
  (`IDataService` → `ApiDataService` ⇄ `server/` → `DataServiceBase` → `PostgresRowStore`)
* Durum yönetimi: yalnızca **Provider + setState**
* Arayüz: Material 3, ÜBYS renkleri (`#003B5C` / `#007799`), açık/koyu tema.
  Telefonda **alt gezinme çubuğu** + "Menü"; geniş ekranda kullanıcı başlıklı sol menü.
  Ana sayfada karşılama kartı, yapılacaklar, renkli hızlı erişim kutuları, son bildirimler
* Uygulama kimliği: kendi simgesi, "İMÜ ÜBYS" adı, lacivert açılış ekranı (Android, web, Windows)
* Kurallar: İMÜ Lisans Eğitim-Öğretim ve Sınav Yönetmeliği (RG 13.08.2025)
* Güvenlik: servis katmanında rol yetkisi, PBKDF2 şifre özeti, hesap kilidi, captcha,
  oturum zaman aşımı, ilk girişte zorunlu şifre değişimi, işlem kaydı (log)
* Uygulamada sabit/sahte veri yoktur: kullanıcılar, dersler, notlar, takvim, yemek menüsü,
  anket soruları ve giriş ekranındaki demo düğmeleri PostgreSQL'den gelir
* Öğrenci **profili**: iletişim bilgilerini (telefon, kişisel e-posta, adres, acil durum
  kişisi) düzenler, telefonun kamerasından ya da galeriden **profil fotoğrafı** yükler;
  hepsi PostgreSQL'e yazılır (`users` sütunları + `user_photos` tablosu, BYTEA)
* Giriş ekranı: üstte okul logosu ve kütüphane fotoğrafı, alttan yukarı saydamlaşan dalgalı
  mavi alan (dosyalar `assets/images/`; yoksa çizimle hazırlanmış yedek görünüm)
* Ekran görselleri: adlandırılmış yerlere (`ImageSlot`) konur; uygulamanın içinden,
  bulut adresinden (`assets/images/gorseller.json`) ya da sunucunun `server/gorseller/`
  klasöründen gelir; telefonda diske önbelleğe alınır (ETag ile yenilenir)
* Veritabanının sade anlatımı, ER diyagramı ve olası sorular:
  **[database/VERITABANI_ANLATIMI.md](database/VERITABANI_ANLATIMI.md)**
* Her şey yerelde çalışır: bulut hesabı gerekmez, internet yalnızca ilk PostgreSQL
  indirmesi için gerekir

Test edilen sürüm: **Flutter 3.50.2 / Dart 3.14.2**, **PostgreSQL 18.7**. `flutter analyze`:
No issues found, `flutter test`: 128/128 geçti, `flutter build web --no-web-resources-cdn`: başarılı.

## Mimari

```
 Telefon / Emülatör / Edge penceresi          Bu bilgisayar
 ┌──────────────────────────┐   HTTP + JSON   ┌────────────────────────┐   SQL    ┌──────────────┐
 │ Flutter uygulaması       │ ──────────────▶ │ ÜBYS sunucusu (Dart)   │ ───────▶ │ PostgreSQL   │
 │ ApiDataService           │  POST /api      │ server/bin/sunucu.dart │  5432    │ "ubys" DB    │
 │ (oturum anahtarı)        │  port 8642      │ iş kuralları + yetki   │ (yalnız  │ (C:\pgsql)   │
 └──────────────────────────┘                 └────────────────────────┘ localhost)└──────────────┘
```

* **database/schema.sql** — 36 tablo, birincil/yabancı anahtarlar, ENUM'lar, CHECK kısıtları.
* **database/seed.sql** — örnek (demo) veriler (16 kullanıcı, 15 ders, 107 ders kaydı...).
* **server/bin/src/postgres_row_store.dart** — iş kurallarının satırlarını tablolara
  çevirir (ör. bir ders kaydı → `enrollments` + `grades`). Her yazma tek bir işlemdir
  (transaction).
* **server/bin/sunucu.dart** — `POST /api` (oturum anahtarlı), `GET /api/durum`, ve
  masaüstü penceresi için `build/web` dosyaları.
* Veritabanı yalnızca `localhost`'u dinler; telefonlar yalnızca sunucuya (8642) bağlanır.

## Kurulum

### 1. Veritabanı (bir kez) — `UBYS_Veritabani_Kur.bat`
Proje klasöründe **`UBYS_Veritabani_Kur.bat`** dosyasına çift tıklayın. Yönetici izni
gerekmez. Betik (`tools\veritabani_kur.ps1`) sırasıyla:
1. PostgreSQL 18'in taşınabilir sürümünü indirir (~370 MB), SHA-256 özetini ve EnterpriseDB
   imzasını doğrular, **`C:\pgsql`** klasörüne açar (zaten varsa atlar).
2. Veri klasörünü `C:\pgsql\data` oluşturur: UTF-8, Türkçe sıralama (ICU tr-TR),
   yalnızca bu bilgisayardan bağlantı, scram-sha-256 şifre.
   Yönetici (`postgres`) şifresi rastgele üretilir ve `C:\pgsql\postgres_sifresi.txt`
   dosyasına yazılır.
3. PostgreSQL'i başlatır (port **5432**).
4. **`ubys`** veritabanını ve **`ubys_app`** kullanıcısını oluşturur. Bağlantı bilgisi
   `server\veri\veritabani.json` dosyasına yazılır (git'e girmez).
5. `database\schema.sql` ve `database\seed.sql` dosyalarını yükler.

Verileri baştan yüklemek için: `UBYS_Veritabani_Kur.bat sifirla`
(ya da `UBYS_Sunucu.bat sifirla`). **Dikkat:** tüm değişiklikler silinir.

<details><summary>Elle kurulum (psql ile)</summary>

```bat
C:\pgsql\bin\initdb -D C:\pgsql\data -U postgres -W -E UTF8 --locale=C --locale-provider=icu --icu-locale=tr-TR --auth=scram-sha-256
C:\pgsql\bin\pg_ctl -D C:\pgsql\data -l C:\pgsql\postgres.log start
C:\pgsql\bin\psql -U postgres -c "CREATE ROLE ubys_app LOGIN PASSWORD 'bir-sifre'"
C:\pgsql\bin\psql -U postgres -c "CREATE DATABASE ubys OWNER ubys_app ENCODING 'UTF8'"
C:\pgsql\bin\psql -U ubys_app -d ubys -f database\schema.sql
C:\pgsql\bin\psql -U ubys_app -d ubys -f database\seed.sql
```
Sonra `server\veri\veritabani.json` dosyasını yazın:
`{"host": "127.0.0.1", "port": 5432, "database": "ubys", "username": "ubys_app", "password": "bir-sifre"}`
ya da `UBYS_DB_HOST`, `UBYS_DB_PORT`, `UBYS_DB_NAME`, `UBYS_DB_USER`, `UBYS_DB_PASSWORD`
ortam değişkenlerini tanımlayın.
</details>

### 2. Bilgisayarda (Windows) — `UBYS_Baslat.bat`
1. **`UBYS_Baslat.bat`** dosyasına çift tıklayın.
   * PostgreSQL çalışmıyorsa başlatılır, ardından ÜBYS sunucusu açılır.
   * İlk seferde uygulama derlenir (1-3 dakika). Sonra her açılış birkaç saniyedir.
   * Uygulama, adres çubuğu olmayan ayrı bir **Edge uygulama penceresinde** açılır.
   * Arkada küçültülmüş "ÜBYS sunucusu" penceresi çalışır; işiniz bitince onu da kapatın.
2. İsterseniz **`UBYS_Masaustu_Kisayolu.bat`** ile masaüstüne **"İMÜ ÜBYS"** kısayolu ekleyin.
3. Kodu değiştirdiyseniz `tools\web_derle.bat` ile yeniden derleyin (ya da `UBYS_Baslat.bat derle`).

> Emülatör, APK ve telefon bağlantısının adım adım anlatımı: **[TELEFON_KURULUM.md](TELEFON_KURULUM.md)**

### 3. Android emülatörü — `UBYS_Emulator.bat`
Çift tıklayınca sunucuyu ayrı pencerede açar, emülatörü (`ubys_test`, Android 15) başlatır,
APK'yı kurup uygulamayı açar. Emülatörün içinden bakınca bilgisayarın kendisi
**`10.0.2.2`** adresidir; uygulama Android'de varsayılan olarak `http://10.0.2.2:8642`
adresine bağlanır, ek ayar gerekmez. Emülatör görüntü kartıyla (`-gpu host`) açılır:
yazılımla çizim bu bilgisayarda uygulama açılırken emülatörü çökertiyordu.

Android 9+ düz HTTP'yi varsayılan olarak engellediği için `AndroidManifest.xml`'de
`INTERNET` izni ve `android:usesCleartextTraffic="true"` vardır (yalnızca yerel ders sunucusu
için; gerçek bir üründe HTTPS kullanılmalıdır).

### 4. Gerçek telefon (aynı Wi-Fi)
1. **`UBYS_Sunucu.bat`** — penceredeki `Telefondan: http://192.168.x.x:8642` satırını not edin.
   Windows Güvenlik Duvarı sorarsa **Özel ağlar** için izin verin.
2. Telefonda giriş ekranının altındaki **"Veri: Sunucu (...)"** düğmesine dokunup bu adresi
   yazın, **Bağlan** deyin. Adres telefonda saklanır.

### Android APK (release, sürüm 1.2.0)
Android SDK `C:\Android\Sdk` klasöründe. **`UBYS_Android_APK.bat`** APK'yı üretir:
`build\app\outputs\flutter-apk\IMU_UBYS.apk` (betik projeyi önce
`C:\Android\derleme\imu_ubys` klasörüne kopyalar: Android derleyicisi yoldaki "İ" harfini
okuyamıyor).

### Geliştirme komutları

```bash
flutter pub get
flutter analyze            # Statik analiz
flutter test               # Testler (veritabanı gerekmez; bellekteki depo + sunucu protokolü)
cd server && dart analyze  # Sunucu
cd server && dart run bin/sunucu.dart [--port 8642] [--yerel] [--sifirla] [--demo-kapali]
cd server && dart run bin/seed_uret.dart   # database/seed.sql'i demo_data.dart'tan yeniden üretir
```

* `--demo-kapali`: giriş ekranındaki demo düğmelerini kapatır.
* `database/demo_data.dart` yalnızca `seed.sql` üretmek ve testler içindir; uygulamaya
  girmez. `seed_uret.dart` her tabloyu yazdıktan sonra geri okuyup karşılaştırır.

Android Gradle'ın proje yolundaki `İ` harfine takılmaması için
`android/gradle.properties` içinde `android.overridePathCheck=true` var.

## Demo hesaplar (şifre: `Demo1234`)

| Rol | Kullanıcı adı | Not |
|---|---|---|
| Sekreter | `sekreter` | Öğrenci İşleri (Ayşe Yılmaz): öğrenci / akademisyen ekleme-düzenleme, ders–hoca atama, re'sen ders kaydı, danışman atama, sınav programı, akademik takvim, duyuru, **öğrenci talepleri** (staj, Erasmus, belge; 2 bekleyen), dilekçe kararları, kayıt / not giriş dönemi, mezuniyet, işlem kayıtları |
| Akademisyen | `hoca` | Dr. Öğr. Üyesi Mehmet Demir — BIL301 hocası ve danışman (bekleyen ekle-bırak talepleri ve bir not itirazı var) |
| Akademisyen | `hoca2`, `hoca3` | Doç. Dr. Zeynep Kaya, Prof. Dr. Ahmet Şahin |
| Öğrenci | `ogrenci` | Ali Çelik, 3. sınıf — MAT101 alttan; BIL301 vizesi dün ilan edildi (itiraz edilebilir) |
| Öğrenci | `220101002` … `220101006`, `250101001` … `250101003`, `240101001`, `210101001` | Diğer öğrenciler |
| Öğrenci | `250101004` | Kerem Tunç — **şifresi yok**; sekreter "Öğrenci Giriş Bilgileri" sayfasından gönderince girer ve ilk girişte şifresini değiştirir |

Giriş ekranındaki **Sekreter / Akademisyen / Öğrenci** kutuları tek tıkla giriş yapar. Bu
kutular veritabanındaki `demo_accounts` tablosundan gelir (şifre içermez); hesabın adı,
rolü ve sırası oradan okunur.
Rol değiştirmek için sağ üstteki profil simgesi → **Başka rolle giriş (demo)**.

Ayrıntılı anlatım, kaynaklar ve sunum soruları için: [SUNUM_REHBERI.md](SUNUM_REHBERI.md)
