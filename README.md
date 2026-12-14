# İMÜ ÜBYS / OBS — Flutter Ders Projesi

İstanbul Medeniyet Üniversitesi ÜBYS portalının görünümünden ve diğer üniversitelerin
ÜBYS / Proliz / UBS kılavuzlarındaki iş akışlarından esinlenen, rol tabanlı
(Sekreter / Akademisyen / Öğrenci) öğrenci bilgi sistemi. **Resmî ÜBYS değildir**; tüm kişi
ve not bilgileri kurgusal demo verisidir.

* Mimari: Repository Pattern (`IDataService` → `DataServiceBase` → InMemory / SQLite)
* Durum yönetimi: yalnızca **Provider + setState**
* Arayüz: Material 3, ÜBYS renkleri (`#003B5C` / `#007799`), açık/koyu tema.
  Telefonda **alt gezinme çubuğu** + "Menü"; geniş ekranda kullanıcı başlıklı sol menü.
  Ana sayfada karşılama kartı, yapılacaklar, renkli hızlı erişim kutuları, son bildirimler
* Uygulama kimliği: kendi simgesi, "İMÜ ÜBYS" adı, lacivert açılış ekranı (Android, web, Windows)
* Kurallar: İMÜ Lisans Eğitim-Öğretim ve Sınav Yönetmeliği (RG 13.08.2025)
* Güvenlik: servis katmanında rol yetkisi, PBKDF2 şifre özeti, hesap kilidi, captcha,
  oturum zaman aşımı, ilk girişte zorunlu şifre değişimi, işlem kaydı (log)
* Sunucu / Firebase / internet gerekmez (yazı tipi ve CanvasKit uygulamanın içinde)

Test edilen sürüm: **Flutter 3.50.2 / Dart 3.14.2**. `flutter analyze`: No issues found,
`flutter test`: 40/40 geçti, `flutter build web --no-web-resources-cdn`: başarılı.

## Uygulama olarak kullanma

### Bilgisayarda (Windows) — tek tıkla
1. Proje klasöründe **`UBYS_Baslat.bat`** dosyasına çift tıklayın.
   * İlk seferde uygulama derlenir (1-3 dakika). Sonra her açılış birkaç saniyedir.
   * Uygulama, adres çubuğu olmayan ayrı bir **Edge uygulama penceresinde** açılır.
   * Arkada küçültülmüş "ÜBYS sunucusu" penceresi çalışır; işiniz bitince onu da kapatın.
2. İsterseniz **`UBYS_Masaustu_Kisayolu.bat`** dosyasına bir kez çift tıklayın: masaüstüne
   uygulama simgeli **"İMÜ ÜBYS"** kısayolu eklenir.
3. Kodu değiştirdiyseniz `tools\web_derle.bat` ile yeniden derleyin
   (ya da `UBYS_Baslat.bat derle`).

Gerekenler: Flutter (`C:\src\flutter`), Python (yerel sunucu için) ve Microsoft Edge —
üçü de bu bilgisayarda kurulu.

### Android telefona kurulum (APK)
Android SDK `C:\Android\Sdk` klasörüne kuruldu (platform 36, build-tools, NDK; Gradle
önbelleği `C:\Android\gradle`). Klasör adlarında Türkçe karakter olmaması bilinçli bir
seçimdir: Windows'taki Android araçları "İ" gibi harflerde hata verebiliyor.

1. **`UBYS_Android_APK.bat`** dosyasına çift tıklayın. Bitince klasör açılır:
   `build\app\outputs\flutter-apk\IMU_UBYS.apk`
   (Betik projeyi önce `C:\Android\derleme\imu_ubys` klasörüne kopyalar: Flutter'ın Android
   derleyicisi yoldaki "İ" harfini okuyamıyor.)
2. APK'yı telefona atın (USB kablo, Drive ya da WhatsApp "belge" olarak), dosyaya dokunun,
   "bu kaynaktan yüklemeye izin ver" deyip kurun. Telefonda **İMÜ ÜBYS** simgesiyle açılır;
   veriler SQLite ile telefonda saklanır.
3. Telefonu USB ile bağlayıp "USB hata ayıklama"yı açtıysanız `flutter install` komutu da
   APK'yı doğrudan telefona kurar.

### Geliştirme komutları

```bash
flutter pub get
flutter run -d chrome      # Web (InMemoryDataService)
flutter run                # Android emülatör / cihaz (SqliteDataService)
flutter analyze            # Statik analiz
flutter test               # Birim + servis + widget testleri
```

Android Gradle'ın proje yolundaki `İ` harfine takılmaması için
`android/gradle.properties` içinde `android.overridePathCheck=true` var.

## Demo hesaplar (şifre: `Demo1234`)

| Rol | Kullanıcı adı | Not |
|---|---|---|
| Sekreter | `sekreter` | Öğrenci İşleri: kayıt dönemi, not giriş dönemi, başvuru kararları, sınav programı, mezuniyet, işlem kayıtları |
| Akademisyen | `hoca` | Dr. Öğr. Üyesi Mehmet Demir — BIL301 hocası ve danışman (bekleyen ekle-bırak talepleri ve bir not itirazı var) |
| Akademisyen | `hoca2`, `hoca3` | Doç. Dr. Zeynep Kaya, Prof. Dr. Ahmet Şahin |
| Öğrenci | `ogrenci` | Ali Çelik, 3. sınıf — MAT101 alttan; BIL301 vizesi dün ilan edildi (itiraz edilebilir) |
| Öğrenci | `220101002` … `220101006`, `250101001` … `250101003`, `240101001`, `210101001` | Diğer öğrenciler |
| Öğrenci | `250101004` | Kerem Tunç — **şifresi yok**; sekreter "Öğrenci Giriş Bilgileri" sayfasından gönderince girer ve ilk girişte şifresini değiştirir |

Giriş ekranındaki **Sekreter / Akademisyen / Öğrenci** kutuları tek tıkla giriş yapar.
Rol değiştirmek için sağ üstteki profil simgesi → **Başka rolle giriş (demo)**.

Ayrıntılı anlatım, kaynaklar ve sunum soruları için: [SUNUM_REHBERI.md](SUNUM_REHBERI.md)
