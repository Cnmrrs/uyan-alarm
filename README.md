# Uyan! — iPhone + Apple Watch matematik görevli alarm

Alarm çalınca **kapatmak için soruları çözmen gerekir**. Her doğru cevapta ses ve titreşim azalır,
yanlış cevapta (isteğe bağlı) geri artar, 20 saniye hiçbir şeye dokunmazsan tekrar maksimuma çıkar.

## Özellikler
- **AlarmKit** (iOS 26) ile gerçek sistem alarmı: sessiz modu ve odak modunu deler, kilit ekranında tam ekran çıkar.
- Alarmdaki butonlar (Durdur dahil) uygulamayı açıp **görev ekranını** başlatır. Görev ekranında kapatma butonu yok.
- Uygulama içinde: döngüde çalan seçili ses (sistem ses seviyesi otomatik maksimuma çekilir) +
  **Core Haptics ile sürekli tam güç titreşim** + ek klasik titreşim.
- **Kaçış önleme:** görev başlayınca 2 dakikada bir çalacak yedek alarmlar kurulur. Uygulamayı kapatıp
  yatağa dönersen alarm tekrar çalar. Görev bitince hepsi iptal edilir.
- 6 güçlü alarm sesi (Siren, Korna, Dijital Bip, Yangın Zili, Nükleer Alarm, Kaos) — `Resources/Sounds`.
- 4 zorluk: Kolay (toplama, çıkarma) → Orta (çarpma, 3 sayı toplama, sayı dizileri) →
  Zor (2 basamaklı çarpma, kare, bölme, geometrik dizi) → Acımasız (karışık işlemler, kareler toplamı, Fibonacci).
- **Soru türleri** (her alarm için karışık seçilebilir): Matematik, **Yazı yazma** (cümleyi aynen yaz),
  **Hafıza** (birkaç saniye görünen sayıyı hatırla), **Harf karıştırma** (kelimeyi bul). 1–15 soru.
- **Kalkış görevi (isteğe bağlı):** sorulardan sonra belirlenen sayıda adım atmadan alarm kapanmaz.
- **Daha sert erteleme:** kilit ekranında ve görev ekranında "Ertele". Her ertelemede +2 soru, zorluk bir kademe
  artar, ses/titreşim daha az kısılır, boşta kalma süresi kısalır. Hak sınırlı; bitince 1 dk sonra tekrar çalar.
- **Takvim:** haftalık rutinde her güne ayrı saat; ayrıca belirli bir tarihe özel saat ya da "o gün alarm yok".
  Tek seferlik (tarih + saat) alarm da kurulabilir. Alarmlar AlarmKit'e 14 gün ileriye kadar kurulur ve uygulama
  her açıldığında pencere ileri kayar — uygulamayı en az haftada bir açman yeterli (7 günlük imza yenilemesi zaten bunu sağlar).
- **Apple Watch:** alarmlar iPhone'dan otomatik senkronlanır. Saat, "akıllı alarm" oturumuyla bilekte
  güçlü tekrarlayan titreşim çalar; sorular saatte de çözülebilir. Birinde çözünce ikisi de susar.

## Kurulum — Mac olmadan (Windows + ücretsiz Apple ID)

### 1. Bulutta derleme (GitHub Actions)
Kod bu repoya her gönderildiğinde GitHub'ın bulut Mac'i uygulamayı otomatik derler
(`.github/workflows/build.yml`). Derleme bitince repo sayfasında **Actions → son çalışma →
Artifacts → `UyanAlarm-unsigned-ipa`** dosyasını indir, zip'ten çıkar: `UyanAlarm-unsigned.ipa`.

### 2. Windows'ta Sideloadly ile telefona yükleme
1. **iTunes** ve **iCloud**'u Apple'ın sitesinden indirip kur (Microsoft Store sürümü değil, apple.com'daki "Windows için indir" sürümü).
2. **Sideloadly**'yi kur: sideloadly.io
3. iPhone'u USB ile bağla, telefonda "Bu bilgisayara güven"e bas.
4. Sideloadly'de IPA dosyasını sürükle, Apple ID'ni yaz, **Start**'a bas.
   (İstersen ana hesabın yerine ayrı, yeni bir Apple ID kullanabilirsin.)
5. iPhone'da: **Ayarlar → Gizlilik ve Güvenlik → Geliştirici Modu**'nu aç (telefon yeniden başlar).
6. **Ayarlar → Genel → VPN ve Aygıt Yönetimi** → Apple ID'ne dokun → **Güven**.
7. Uygulamayı aç, alarm iznini ver, "Görevi şimdi dene" ile test et.

### 7 günlük süre
Ücretsiz Apple ID ile imzalanan uygulamalar **7 gün** sonra açılmaz (alarmlar da çalmaz!).
Süre dolmadan Sideloadly'de aynı IPA'yı tekrar yükle — veriler silinmez.
Otomatik yenileme için Sideloadly'nin "Auto Refresh" özelliğini ya da AltStore + AltServer'ı
kullanabilirsin (bilgisayar açık ve aynı Wi-Fi'de olmalı). **Uygulama süresi dolmuşsa alarm çalmaz;**
ilk haftalarda yedek olarak normal Saat uygulamasında da bir alarm kurman iyi olur.

### Apple Watch
Saat uygulaması IPA'nın içinde gelir. Ücretsiz Apple ID ile imzalandığında saate yüklenmeyebilir
(ücretsiz hesaplarda haftada sınırlı uygulama kimliği var ve saat uygulaması ayrı bir kimlik kullanıyor).
Yüklenmezse iPhone tarafı yine tam çalışır; iOS'un AlarmKit alarmları eşleşmiş saatte de bildirim olarak görünebilir.

### Mac'in olursa
`brew install xcodegen && xcodegen generate`, ardından `UyanAlarm.xcodeproj`'u Xcode 26'da açıp Team seç ve çalıştır.

## Platform sınırları (dürüst notlar)
- **iOS 26+ ve watchOS 26+ gerekir** (AlarmKit iOS 26 ile geldi).
- Kilit ekranındaki sistem alarmının sesi, seçtiğin dosyayla çalar ama titreşimini iOS belirler.
  "Çok güçlü" sürekli titreşim, görev ekranı açıkken (uygulama öndeyken) çalışır — iOS arka planda
  uygulamaların titreşim motorunu kullanmasına izin vermiyor.
- Uygulama arka plana atılırsa ses çalmaya devam eder (arka plan ses modu), titreşim durur; yedek alarmlar devreye girer.
- Sistem ses seviyesini maksimuma çekme `MPVolumeView` yöntemiyle yapılır; kişisel kullanımda sorunsuz,
  App Store incelemesinde sorun çıkarabilir (ayardan kapatılabilir).
- **Apple Watch:** watchOS alarmı en fazla ~36 saat önceden kurabilir ve akıllı alarm oturumu en fazla 30 dk sürer.
  Alarmlar senkronlanınca saat uygulaması bir sonraki alarmı otomatik kurar; uzak tarihli alarmlar için
  o gün saat uygulamasını bir kez açman yeterli. Saat çalarken sistem ekranından durdurulursa görev ekranı açık kalır
  ama iPhone'daki alarm çözülene kadar susmaz.

## Dosya yapısı
```
project.yml               XcodeGen proje tanımı
Shared/                   iPhone + Watch ortak: model, sesler, soru üretici, şiddet eğrisi
iOS/                      AlarmKit zamanlayıcı, görev kontrolü, ses/titreşim motoru, saat senkronu
iOS/Views/                Alarm listesi, düzenleme, tam ekran görev + tuş takımı
Watch/                    Saat uygulaması, akıllı alarm oturumu, saat görev ekranı
Resources/Sounds/         Alarm sesleri (WAV, 28 sn, sentezlenmiş — telifsiz)
```
