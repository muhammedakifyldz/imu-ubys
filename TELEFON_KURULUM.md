# Uygulamayı Emülatörde ve Telefonda Çalıştırma

Bu rehber üç şeyi adım adım anlatır:

1. Android emülatöründe (bilgisayardaki sanal telefon) çalıştırma
2. Telefona kurulacak APK dosyasını üretme ve kurma
3. Telefonun, bilgisayardaki sunucuya aynı Wi-Fi üzerinden bağlanması

Hepsinde mimari aynıdır: **Uygulama → ÜBYS sunucusu (bilgisayarda, port 8642) →
PostgreSQL**. Telefon veritabanına değil, sunucuya bağlanır.

---

## 1. Android emülatörü

### 1.1 Bir kez yapılacak kurulum (bu bilgisayarda yapıldı)

Bu bilgisayarda hepsi hazır; başka bir bilgisayarda kurmak isterseniz:

1. **Android Studio**'yu kurun: <https://developer.android.com/studio>. Kurulum
   sihirbazında **Standard** seçin; Android SDK iner (internet gerekir, 10-20 dk).
   * Windows kullanıcı adınızda Türkçe harf (İ, ş, ğ...) varsa SDK yeri olarak
     `C:\Android\Sdk` seçin; yoksa varsayılan yer de olur.
2. Android Studio'da **More Actions → Virtual Device Manager → Create Virtual Device**:
   * Telefon: **Pixel 7** (ya da herhangi biri) → **Next**
   * Sistem görüntüsü: **API 35** (Android 15), **x86_64** → indirme simgesine basın →
     **Next → Finish**
3. VS Code'da **Terminal → New Terminal** açıp lisansları kabul edin:
   ```
   flutter doctor --android-licenses
   ```
   Her soruya `y` yazıp Enter'a basın. Sonra `flutter doctor` yazın:
   **Android toolchain** satırında yeşil tik (✓) görmelisiniz.

> Bu bilgisayardaki ayarlar: SDK `C:\Android\Sdk`, sanal telefon `ubys_test`
> (Android 15), sanal telefon klasörü `C:\Android\avd`.

### 1.2 Her seferinde: tek tıkla çalıştırma

Proje klasöründe **`UBYS_Emulator.bat`** dosyasına çift tıklayın. Sırasıyla:

1. Sunucuyu ayrı bir pencerede açar (PostgreSQL'i de başlatır),
2. Emülatörü açar (ilk açılış 1-2 dakika),
3. Uygulamayı (APK) kurar ve başlatır.

Emülatörde giriş ekranının altında **"Veri: Sunucu (10.0.2.2:8642)"** yazmalı.
**Öğrenci** düğmesine dokunursanız Ali Çelik'in ana sayfası gelir.

**Neden 10.0.2.2?** Emülatörün içinde `127.0.0.1` emülatörün *kendisidir*.
Android emülatörü, bilgisayarın kendisine `10.0.2.2` adresini ayırır. Uygulama
Android'de varsayılan olarak buraya bağlanır, ek ayar gerekmez.

### 1.3 Bağlantının gerçekten veritabanına gittiğini göstermek

1. Emülatörde **Öğrenci** ile girin → sağ üstteki yuvarlağa dokunun → **Profilim**.
2. Cep telefonunu değiştirip **Kaydet**'e basın.
3. Sunucu penceresinde `updateContactInfo` satırı belirir.
4. Veritabanında da görünür (bkz. `database/VERITABANI_ANLATIMI.md`, bölüm 7):
   ```sql
   SELECT phone FROM ubys.users WHERE id = 'o1';
   ```

### 1.4 Kod değiştirirken (geliştirme)

APK yerine kodu doğrudan çalıştırmak için emülatör açıkken:
```
flutter run
```
Bu komutu **`C:\Android\derleme\imu_ubys`** klasöründe çalıştırın (önce
`UBYS_Android_APK.bat` proje dosyalarını oraya kopyalar). Android derleyicisi
proje yolundaki "İ" harfini okuyamadığı için Türkçe karaktersiz bir klasör
gerekiyor.

---

## 2. Telefona kurulacak APK

### 2.1 APK'yı üretmek

**`UBYS_Android_APK.bat`** dosyasına çift tıklayın (3-10 dakika). Bitince klasör açılır:

```
build\app\outputs\flutter-apk\IMU_UBYS.apk     (~60 MB, sürüm 1.2.0)
```

Bu bir **release** (yayın) derlemesidir: hata ayıklama kodu yoktur, hızlı çalışır.
Android 7.0 ve üzeri telefonlarda çalışır.

### 2.2 Telefona kurmak

1. APK'yı telefona gönderin: USB kablo, Google Drive ya da WhatsApp'ta kendinize
   **Belge** olarak (fotoğraf olarak değil).
2. Telefonda dosyaya dokunun. "Bilinmeyen kaynaklardan yüklemeye izin ver" uyarısı
   gelirse **Ayarlar**'a girip o uygulama (Dosyalar / Drive / WhatsApp) için izin verin.
3. **Yükle** deyin. Play Protect "taranmamış uygulama" derse **Yine de yükle**.
   (Uygulama Play Store'dan gelmediği için bu uyarı normaldir.)

> **İmza hakkında:** APK, Flutter'ın varsayılan hata ayıklama anahtarıyla
> imzalanıyor. Telefona kurmak için yeterlidir. Play Store'a yüklemek gerekirse
> kendi anahtarınızı (keystore) oluşturmanız gerekir; ders projesi için gerekmez.

---

## 3. Telefonun bilgisayardaki sunucuya bağlanması (aynı Wi-Fi)

Telefon da bilgisayar da **aynı Wi-Fi ağına** bağlı olmalı. Telefon, bilgisayarın
o ağdaki adresine (IP) bağlanır.

### 3.1 Bilgisayarın adresini bulmak

**`UBYS_Sunucu.bat`** dosyasına çift tıklayın. Açılan pencerede şöyle bir satır var:

```
  Telefondan       : uygulamada "Sunucu adresi" kısmına yazın:
                     http://192.168.1.20:8642
```

Adresi oradan alın. Elle bulmak isterseniz: Terminal'e `ipconfig` yazın;
**Kablosuz LAN bağdaştırıcısı Wi-Fi** başlığı altındaki **IPv4 Adresi** satırı
(ör. `192.168.1.20`).

### 3.2 Windows Güvenlik Duvarı

Sunucu ilk kez açıldığında Windows "**dart.exe** için erişime izin verilsin mi?"
diye sorar. **Özel ağlar** kutusunu işaretleyip **İzin ver** deyin. Bu adım
atlanırsa telefon bağlanamaz.

* Wi-Fi ağınız Windows'ta **Ortak (Public)** olarak işaretliyse: **Ayarlar → Ağ ve
  İnternet → Wi-Fi → (ağın adı) → Ağ profili türü: Özel**.

### 3.3 Uygulamada adresi girmek

1. Telefonda uygulamayı açın. Giriş ekranının en altındaki
   **"Veri: Sunucu (...)"** düğmesine dokunun.
2. Adresi yazın: `192.168.1.20:8642` (kendi adresiniz).
3. **Bağlan**'a basın. Bağlanırsa demo düğmeleri görünür. Adres telefonda saklanır;
   bir dahaki açılışta tekrar yazmanız gerekmez.

### 3.4 Bağlanmıyorsa

| Belirti | Çözüm |
|---|---|
| "Sunucuya ulaşılamadı" | Telefonun tarayıcısında `http://192.168.1.20:8642/api/durum` adresini açın. `{"ok":true,...}` görmüyorsanız sorun ağdadır (aşağıdaki satırlar). |
| Tarayıcı da açmıyor | Güvenlik duvarı izni (3.2) ve ağ profilinin **Özel** olması. |
| Okul / yurt / kafe Wi-Fi'si | Bu ağlar çoğu zaman cihazların birbirini görmesini engeller (istemci yalıtımı). **Çözüm:** telefonun **mobil erişim noktasını** (hotspot) açın, bilgisayarı ona bağlayın, sunucuyu yeniden başlatın ve penceredeki yeni adresi kullanın. |
| Adres değişti | Ev modemi bilgisayara her gün başka adres verebilir. Sunucu penceresindeki güncel adresi girin. |
| Telefon mobil veride | Wi-Fi'ye geçin; mobil veriden bilgisayara ulaşılamaz. |

> **Güvenlik notu:** Bağlantı düz HTTP'dir (şifrelenmemiş). Yalnızca ev ağında ders
> sunumu için uygundur. Gerçek bir üründe sunucu HTTPS ile internette yayınlanır.
> Bu yüzden `AndroidManifest.xml` içinde `usesCleartextTraffic="true"` var.

---

## 4. Görseller (logo, kütüphane fotoğrafı, ekran görselleri)

* Giriş ekranı: `assets/images/okul_logo.png` ve `assets/images/kutuphane.jpg`
* Ekran görselleri: `assets/images/gorseller/` (adlar `BENI_OKU.txt` içinde)

Bu dosyalar APK'nın içine girer; ekledikten sonra APK'yı yeniden üretin. Yeniden
derlemeden değiştirmek için görselleri `server\gorseller\` klasörüne koyun: telefon
sunucudan indirir ve önbelleğe alır.
