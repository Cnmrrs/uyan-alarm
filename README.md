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
- 1–15 soru, haftanın günleri, etiket.
- **Apple Watch:** alarmlar iPhone'dan otomatik senkronlanır. Saat, "akıllı alarm" oturumuyla bilekte
  güçlü tekrarlayan titreşim çalar; sorular saatte de çözülebilir. Birinde çözünce ikisi de susar.

## Kurulum (Mac gerekli)
1. Xcode 26 ve [XcodeGen](https://github.com/yonaskolb/XcodeGen): `brew install xcodegen`
2. Bu klasörde: `xcodegen generate` → `UyanAlarm.xcodeproj` oluşur.
3. Xcode'da aç, iki hedefte de (UyanAlarm, UyanAlarmWatch) **Signing & Capabilities → Team** seç.
   Gerekirse `project.yml` içindeki `com.example.uyanalarm` bundle ID'lerini kendine göre değiştir
   (saat uygulamasının ID'si iPhone ID'si + `.watchkitapp` olmalı).
4. iPhone'u bağla, `UyanAlarm` şemasını çalıştır. Saat uygulaması iPhone uygulamasıyla birlikte yüklenir
   (ya da `UyanAlarmWatch` şemasını saate doğrudan çalıştır).
5. İlk açılışta **Alarm iznini** ver. "Görevi şimdi dene" ile test et.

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
- Bu ortamda Xcode olmadığı için kod derlenip cihazda test edilmedi; ilk derlemede küçük düzeltmeler gerekebilir.

## Dosya yapısı
```
project.yml               XcodeGen proje tanımı
Shared/                   iPhone + Watch ortak: model, sesler, soru üretici, şiddet eğrisi
iOS/                      AlarmKit zamanlayıcı, görev kontrolü, ses/titreşim motoru, saat senkronu
iOS/Views/                Alarm listesi, düzenleme, tam ekran görev + tuş takımı
Watch/                    Saat uygulaması, akıllı alarm oturumu, saat görev ekranı
Resources/Sounds/         Alarm sesleri (WAV, 28 sn, sentezlenmiş — telifsiz)
```
