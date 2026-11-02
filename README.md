# touchscreen-mac

> **Based on LidTap by Yemcube** (Instagram [@yem.cube](https://www.instagram.com/yem.cube)) ·
> Orijinal proje: [harsha20599/lidtap](https://github.com/harsha20599/lidtap) · Orijinal İngilizce anlatım: [README.LidTap.md](README.LidTap.md)

MacBook ekranının köşelerine hafifçe vurarak komut vermek: masaüstü değiştirmek, müziği durdurmak,
uygulama açmak, toplantıda tek vuruşla mikrofonu ve kamerayı kapatmak. Ek donanım yok, internet yok.

Bu gerçek bir dokunmatik ekran değil. Parmağın nerede olduğunu izlemiyor; ekranı 4 (en fazla 9) bölgeye
ayırıyor ve **hangi bölgeye vurduğunu** tahmin ediyor. Bu depo LidTap'in kodunu, bizim M5 MacBook Pro'da
çalıştırırken yaptığımız bir derleme düzeltmesini, kalibrasyonu inceleyen iki küçük aracı ve
öğrendiklerimizi içeriyor.

## Nasıl çalışıyor

### 1. Sensörler

Apple Silicon MacBook'ların ana kartında Apple'ın belgelemediği bir **hareket sensörü** (Bosch IMU:
ivmeölçer + jiroskop) ve bir **kapak açısı sensörü** var. Normalde ekranı çevirme ya da düşme algılama gibi
iç işler için kullanılıyorlar; uygulamalara açık bir arayüzleri yok.

- macOS bunları `AppleSPUHIDDevice` adlı HID aygıtları olarak gösteriyor:
  - usage page `0xFF00`, usage `3` → ivmeölçer (g)
  - usage page `0xFF00`, usage `9` → jiroskop (°/s)
  - usage page `0x20`, usage `0x8A` → kapak açısı (derece)
- Sensörler kendiliğinden veri göndermiyor. Önce `AppleSPUHIDDriver` servislerine
  `SensorPropertyReportingState=1`, `SensorPropertyPowerState=1`, `ReportInterval=1000` yazılarak
  uyandırılıyorlar.
- Sonra her ölçüm 22 baytlık bir rapor olarak geliyor: 6, 10 ve 14. baytlarda x/y/z, her biri
  Q16.16 sabit noktalı sayı (65536'ya bölününce gerçek değer).
- Yönetici izni gerekmiyor; IOKit HID ile normal kullanıcı olarak okunuyor.

Kod: [`IMUReader.swift`](LidTapApp/Sources/LidTap/Core/IMUReader.swift), basit deneme betiği:
[`tools/imu_probe.py`](tools/imu_probe.py).

### 2. Vuruşu yakalamak

Kapağa vurunca laptop menteşe etrafında çok hafif dönüyor. Jiroskop bu dönmeyi saniyede ~800 kez ölçüyor.

- Jiroskop sinyali 5 Hz yüksek geçiren filtreden geçiriliyor (yavaş eğilmeler atılıyor, ani sarsıntı kalıyor).
- Dönme şiddeti, laptop boştayken ölçülen titreşimin 6 katını aşınca "vuruş olabilir" deniyor. Eşik
  ortama göre kendini sürekli ayarlıyor.
- Vuruş anının etrafındaki **200 ms**'lik pencere kesiliyor.

Kod: [`TapDetector.swift`](LidTapApp/Sources/LidTap/Core/TapDetector.swift).

### 3. Vuruş olmayanları elemek

Yazmak, trackpad'e tıklamak, kaydırmak, kapağı oynatmak ve masaya çarpmak da laptopu sallıyor. Bunlar
atılıyor:

- **Klavye/fare zamanlaması:** Sarsıntıdan hemen önce ya da sonra tuşa basıldıysa veya imleç oynadıysa
  vuruş sayılmıyor. Giriş İzleme izni verilirse bu kesinleşiyor. İzin yalnızca *ne zaman* yazıldığını
  ve olayın türünü tutuyor, *hangi tuşa* basıldığını değil; 5 saniye sonra da siliyor.
- **Hâlâ sallanıyor:** Bir önceki sarsıntı sönmeden gelen vuruş sayılmıyor (vuruşlar arasında ~1 sn bekle).
- **Çarpma sınıfı:** Kalibrasyonun son 20 saniyesinde kaydedilen günlük sarsıntılar "vuruş değil" diye
  öğretiliyor. Masaya çarpmak laptopu çoğunlukla yana kaydırıyor, kapağa vurmak ise döndürüyor; model bu
  farkı buradan öğreniyor.

Kod: [`InputMonitor.swift`](LidTapApp/Sources/LidTap/Core/InputMonitor.swift).

### 4. Hangi köşe?

Her vuruştan **70 özellik** çıkarılıyor: sinyalin şekli, zamanlaması, eksenler arası oranlar ve yeniden
örneklenmiş bir şablon. Sol/sağ vuruş menteşeyi farklı yöne büküyor, üst/alt vuruş farklı kaldıraç
kolundan etki ediyor; özellikler bu farkları yakalıyor.

Üç model deneniyor (k-en yakın komşu, lojistik regresyon, en yakın merkez) ve **senin verinde** çapraz
doğrulamada en iyi çıkan seçiliyor. Model emin değilse ya da vuruş daha önce gördüklerine hiç benzemiyorsa
tahmin etmek yerine vuruşu yok sayıyor.

Kod: [`Features.swift`](LidTapApp/Sources/LidTap/Core/Features.swift),
[`Classifiers.swift`](LidTapApp/Sources/LidTap/Core/Classifiers.swift),
[`ZoneModel.swift`](LidTapApp/Sources/LidTap/Core/ZoneModel.swift).

### 5. Kalibrasyon

Model herkese göre ayrı eğitiliyor: her bölgeye 15 vuruş (~2 dakika) + 20 saniye günlük kullanım
(yazma, tıklama, laptopu oynatma). Tüm veriler Mac'te kalıyor
(`~/Library/Application Support/LidTap`).

## Bizim Mac'te ölçtüklerimiz

M5 MacBook Pro (Mac17,2), macOS 27.0.1, 2 Kasım 2026.

| Ölçüm | Sonuç |
|---|---|
| İvmeölçer hızı | 806 ölçüm/sn, 4 sn'de 0 kayıp |
| Jiroskop hızı | 806 ölçüm/sn, 4 sn'de 0 kayıp |
| İvmeölçer gürültüsü (masada dururken) | ~0,0002 g |
| Jiroskop çözünürlüğü | 0,061 °/s adım |
| Kapak açısı | okunuyor (98–113° arası gördük) |
| Vuruş gücü (kalibrasyonda) | 5–15 °/s, ortanca ~10 °/s |
| 1. kalibrasyon | %84 (çarpma örnekleriyle), sol üst vuruşlar canlıda sol alt okundu |
| 2. kalibrasyon | %92 (çarpma örnekleriyle), %98 (yalnız bölgeler) |

## Öğrendiklerimiz

- **Kalibrasyonda tam noktaya vur, sonra da hep aynı yere vur.** İlk kalibrasyonda noktalar yerine
  kutuların içine vurduk. Kalibrasyon verisi kendi içinde kusursuz ayrılıyordu ama canlı vuruşlar
  farklı olunca sol üst vuruşlar sol alt (Oynat/Duraklat) sanıldı.
- **Günlük kullanırken de aynı güçle vur.** Kalibrasyonda ~11 °/s ile vurup sonra 4–7 °/s ile
  vurunca model şaşırdı. `tools/analysis/gentle-taps` aracıyla kalibrasyon vuruşlarını yapay olarak
  hafiflettik: yarı güçte sol üst vuruşların yalnızca yarısı doğru okunuyor, kalanı sağ köşelere kayıyor.
- **20 saniyelik kayıtta ekrana dokunma.** O sırada vurulan her şey "vuruş değil" diye öğreniliyor ve
  sonra gerçek vuruşlar "çarpma gibi görünüyor" diye reddediliyor.
- **Hafif vuruyorsan tetiği düşür.** Varsayılan tetik, boştaki titreşimin 6 katı. Laptop biraz hareketliyken
  bu 7,9 °/s'ye çıktı; bizim vuruşlarımızın ortancası ise ~7 °/s idi, yani vuruşların yarısı hiç
  algılanmadı. Settings → Detection → Sensitivity → **Trigger** değerini 4× yapınca tetik 4,2 °/s'ye indi
  ve vuruşların çoğu tanınmaya başladı. Yanlış tetiklenmeleri model ve "çarpma" sınıfı eliyor.
- **Ama tetiği tabana kadar düşürme.** 3× denedik: laptop tamamen dururken tetik 1 °/s'ye indi ve
  "hâlâ sallanıyor" kuralı (vuruştan önceki 300 ms'deki hareket, tetiğin %60'ını geçmesin) parmağın
  kapağa yaklaşırken yarattığı minik kıpırtıyı bile yakaladı. Çözüm: Trigger 4× ve **Minimum 3 °/s**
  (en hafif kalibrasyon vuruşumuz 4,3 °/s idi). Sınır artık ne 3'ün altına iniyor ne de sakin masada
  gereksiz yükseliyor.
- **Yazdıktan ya da trackpad'e dokunduktan sonra 2–3 saniye bekle.** Tetik, laptopun son ~2 saniyedeki
  titreşimine göre ayarlanıyor; yazarken 12–14 °/s'ye çıkıp ancak birkaç saniyede iniyor. Ayrıca son
  1,5 saniyede tuşa basıldıysa vuruş zaten yok sayılıyor.
- **Sert vurma.** Kalibrasyondakinin 2–3 katı güçte (16–28 °/s) vuruşları model "çarpma" sandı.
- **Sonuçta tetiği varsayılana (6×) döndürdük, tabanı 3 °/s'de tuttuk.** 4× ile yazarken oluşan
  sarsıntıların çoğu tetiği aşıyordu. 6× yazarken tetiği hızla yükseltiyor, laptop sakinken ise taban
  sayesinde 3'ün altına inmiyor.
- **"Çarpma" grubunu silme.** Denedik: reddedilen vuruşlar azaldı ama laptopu yere bırakmak gibi sert
  darbeler sol alt köşe (Oynat/Duraklat) sanılıp müziği başlattı. Geri aldık.
- **Vuruşlar arasında ~1 saniye bekle.** Yarım saniye arayla yaptığımız 14 vuruşun 10'u atıldı:
  6'sı "hâlâ sallanıyor", 4'ü "çarpma gibi görünüyor" diye.
- **Kalibrasyonu en çok kullandığın kapak açısında yap.** Model başka açılara uyum sağlamıyor
  (orijinal depodaki 4 numaralı bildirim).
- **Masaüstü değiştirme için en az iki masaüstü gerekiyor.** Tek masaüstü + bir tam ekran uygulamayla
  bir yön her zaman boşa düşüyor.
- **Menü çubuğu uygulaması.** Dock'ta simgesi yok; çentikli ekranda menü çubuğu simgesi çentiğin
  arkasında kalabilir. Ayar penceresini açmak için:
  `open ~/Applications/LidTap.app --args --settings`

## Derleme ve kurulum

Xcode (ya da Xcode komut satırı araçları) gerekiyor. Hazır indirilen sürüm Apple onayından geçmediği için
koddan derlemek daha güvenli.

```bash
LidTapApp/scripts/build.sh          # derler, ~/Applications'a kurar
LidTapApp/scripts/test.sh           # yan etkisi olmayan testler
```

Sonra Sistem Ayarları → Gizlilik ve Güvenlik → **Erişilebilirlik**'te LidTap'i aç (masaüstü değiştirme
ve müzik tuşları için). **Giriş İzleme** isteğe bağlı. Ardından menü çubuğundaki el simgesinden
**Calibrate**.

**Bizim düzeltmemiz:** Orijinal derleme betiği `xcrun --show-sdk-path` kullanıyordu. Bizim Mac'te bu,
Xcode seçili olsa bile Komut Satırı Araçları'nın SDK'sını döndürdü ve macOS 27'de SwiftUI'nin `@State`
makrosu bulunamadığı için derleme başarısız oldu. Betikler artık macOS SDK'sını adıyla istiyor
(`xcrun --sdk macosx --show-sdk-path`).

**İkinci değişikliğimiz:** Reddedilen vuruşlarda ekranda artık uyarı çıkmıyor. Yazarken, laptopu
oynatırken ya da yere bırakırken çok sayıda sarsıntı reddediliyor ve her biri için ekranda bir şey
yanıp sönünce uygulama kendi kendine çalışıyormuş gibi görünüyordu. Reddedilenler Settings → Detection →
Recent taps listesinde görünmeye devam ediyor.

**Üçüncü değişikliğimiz: kapak açısı göstergesi.** Model vuruşları yalnızca kalibre edildiği kapak
açısında iyi tanıyor, ama kapak sürekli oynuyor ve uygulama bunu kullanıcıya söylemiyordu. Artık:

- Menü çubuğunda el simgesinin yanında anlık kapak açısı yazıyor (örneğin `109°`).
- Açı, kalibrasyonun yapıldığı açıların 3°'den fazla dışına çıkınca simge ⚠︎ olarak değişiyor.
- Menüde "Lid 118° · calibrated 108–109°" yazıyor; aralık dışındayken turuncu oluyor ve kapağı geri
  eğmeni ya da o açıda Calibrate Again yapmanı söylüyor.
- Kalibrasyon ekranında da o anki açı görünüyor, böylece farklı açılarda bilerek kalibre edebiliyorsun.

3°'lik tolerans bizim gözlemimiz: 109°'de kalibre edilmiş modelde 110° iyiydi, 113° ve üstünde vuruşlar
reddedilmeye başladı. Kesin bir ölçüm değil.

Yeniden derleyip kurduktan sonra macOS uygulamayı yeni bir uygulama sayıyor ve Erişilebilirlik izni
düşüyor: Sistem Ayarları → Gizlilik ve Güvenlik → Erişilebilirlik'te LidTap'i kapatıp tekrar aç
(her yeni derlemede: `-` ile silip `+` ile yeniden ekle; Giriş İzleme için de aynısı).

Testlerde 69 testin 68'i ilk seferde geçti; "model choice and reject factor apply live" testi bir kez
düştü, tek başına tekrar çalıştırınca geçti (zamanlamaya duyarlı görünüyor).

## Kalibrasyonu incelemek

```bash
tools/analysis/run.sh
```

Kendi kalibrasyon verini (önce geçici bir klasöre kopyalayarak, asıl veriye dokunmadan) iki şekilde
inceler:

- **confusion:** Her bölgeye yaptığın vuruşların model tarafından hangi bölge olarak okunduğu
  (çapraz doğrulamayla). Köşegen dışındaki her sayı karışan bir vuruş.
- **gentle-taps:** Kalibrasyon vuruşlarını 0,7×, 0,5× ve 0,35× güce indirip modelin ne okuduğu.
  Hangi köşenin hafif vuruşta ilk bozulacağını gösterir.

## Desteklenen Mac'ler

Hareket sensörü olan Apple Silicon MacBook'lar: M2 ve sonrası MacBook Air/Pro, ya da M1 Pro/M1 Max'li
14"/16" MacBook Pro. M1 MacBook Air, 13" M1 MacBook Pro, masaüstü Mac'ler ve Intel Mac'ler desteklenmiyor.
macOS 14 ve sonrası. Sensör belgelenmediği için bir macOS güncellemesi bunu bozabilir.

## Lisans

[LidTap Lisansı](LICENSE): MIT + iki kural. (1) Herkese açık paylaşılan her şeyde
**"Based on LidTap by Yemcube"** yazmalı ve Instagram [@yem.cube](https://www.instagram.com/yem.cube)
bağlantısı verilmeli. (2) Ticari kullanım için önce izin alınmalı. Apple ile bağlantısı yoktur.

Orijinal sensör çalışmaları için: [yamete](https://github.com/chipcolate/yamete),
[apple-silicon-accelerometer](https://github.com/olvvier/apple-silicon-accelerometer),
[LidAngleSensor](https://github.com/samhenrigold/LidAngleSensor).
