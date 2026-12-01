# Inkick — Öneri Paketi (2026-12-02)

> **DONDURULDU (kullanıcı kararı, 2026-12-02):** App Store, iPhone, TestFlight, mağaza paketi ve ikon işleri (Paket A'nın iOS/mağaza maddeleri, Paket F), oyun bitene kadar yapılmaz. Önce oyunda gözle görülen sorunlar kapanacak.

Bu belge, oyunu mağazaya çıkaracak hâle getirmek için **bütün işi tek yerde** toplar. Amaç: küçük küçük
sohbet etmeden, paket paket ilerlemek. Her paketin sonunda tek rapor yazarım; sana yalnızca
**senin kararın** gereken yerlerde sorarım (bölüm 4).

---

## 1. Şu an neredeyiz (dürüst durum)

**Var:** Trol Kulesi (25 kat, 13 şaka, 5 boss), 3B oyuncular/hayvanlar, sesler, ana menü (Toplar, Trol Rehberi,
Nasıl Oynanır, Emeği Geçenler, Test Menüsü), denge botu, 51 test.

**Yok ya da eksik (ölçtüm/baktım):**

| # | Sorun | Kanıt |
|---|---|---|
| R1 | **Oyun iPhone'da hiç çalıştırılmadı.** Yalnızca web'de (Chrome) denendi. `flutter_scene` 3B motoru yeni ve iOS'ta Impeller ister; derlenip derlenmediğini bile bilmiyoruz. | CI yalnızca Linux'ta analiz+test yapıyor (`.github/workflows/ci.yml`); macOS iş akışı yok |
| R2 | **Uygulama ikonu Flutter'ın mavi logosu.** Mağazaya bu ikonla çıkılamaz. | `ios/.../Icon-App-1024x1024@1x.png` |
| R3 | **Yalnızca Türkçe.** Mağaza dünya geneli; İngilizce yoksa indirme çok düşük kalır. | Metinler koda gömülü |
| R4 | **Depo bu klasöre bağlı değil** (`git remote` boş), çalışma kolu `deneme/flutter-scene`. | `git remote -v` boş |
| R5 | **Açılış yavaş ve boş.** Web'de ilk açılış 15–20 sn düz mavi ekran. Yükleme ekranı yok. Web derlemesi 81 MB, modeller 17 MB (trol tek başına ~8,5 MB). | Ekran görüntüleri, `du` |
| R6 | **Oyun hissi telefonda hiç ölçülmedi** (sen telefonda denemeyi istemedin; bu yüzden denge botu ve ekran turuyla destekliyoruz). TestFlight'a yine de çıkmamız gerekecek. | — |
| R7 | İlk dakikada öğretici yok; yeni oyuncu "çiz" demeyi menüdeki sayfadan öğrenmek zorunda. | Menü incelemesi |
| R8 | Geri getiren bir şey yok (günlük görev, başarı, liderlik). | — |

---

## 2. Paketler

Emek: **S** = tek tur, **M** = birkaç tur, **L** = büyük (model/pipeline gerekir).

### Paket A — Mağazaya çıkabilir hâle gel (engelleyiciler)

| | İş | Emek | Senden ne lazım |
|---|---|---|---|
| A1 | **iOS derleme hattı.** Önce "derleniyor mu?" kontrolü (macOS, imzasız). Sonra TestFlight'a yükleme hattı. En büyük teknik risk (R1) bu, o yüzden **ilk iş**. | M | `.p8` ve anahtar kimliklerini **sen** GitHub Secrets'a girersin. Depo public ise macOS dakikaları ücretsiz; private ise **ücretli (10 kat sayılır)**, önceden söylerim. |
| A2 | **Gerçek ikon.** Oyunun stilinde (top + eğri çizgi, altın/mor). Kodla çizip tüm boyutları üretirim; 3 seçenek sunarım. | S | Seçim |
| A3 | **Depoyu bağla** + **tüm git geçmişini gizli değer için tara** (kural: bunu yapmadan public yapılmaz). | S | Depo adresi, public/private kararı |
| A4 | **Yükleme ekranı** (logo + "Stadyum hazırlanıyor") ve model/doku boyutunu küçültme. | S–M | — |
| A5 | **Yerelleştirme TR + EN**: tüm metinler tek sözlükte, cihaz diline göre. | M | — |
| A6 | **Mağaza paketi:** ad, alt başlık, açıklama (TR/EN), anahtar kelimeler, ekran görüntüleri (6.7" ve 6.5"), 15 sn önizleme videosu, **gizlilik politikası sayfası** (GitHub Pages), destek sayfası, yaş sınıfı cevapları, **inceleme notu** (Test Menüsü yolu), CC BY atıfları açıklamada. | M | Destek e-postası, adın Apple'da boş olup olmadığı (hesap işi) |

### Paket B — İlk 5 dakika

| | İş | Emek |
|---|---|---|
| B1 | **Canlı ilk açılış rehberi:** ilk atışta topun üstünde parlayan el, "çiz ve bırak". Sonra "falso ver", "yukarı çiz" ipuçları. | M |
| B2 | **Ayarlar sayfası:** ses, titreşim, grafik (düşük/yüksek), dil. | S |
| B3 | **Titreşim (haptics):** vuruş, gol, direk, boss girişi. İnce ama oyun hissini en çok yükselten şey. | S |
| B4 | **Akıllı ipucu:** üst üste 2 kez barajdan dönerse "Barajı aşmak için yukarı çiz"; 2 kez kaleciye giderse "Köşelere falso ver". | S |
| B5 | **Müzik:** kodla sentezlenmiş menü ve oyun döngüsü (lisans derdi yok). | M |

### Paket C — Geri getiren şeyler

| | İş | Emek |
|---|---|---|
| C1 | **Günün Trolü:** tarihe göre herkese aynı (internetsiz) kat ve şakalar; günlük seri; yerel rekor. | M |
| C2 | **Başarılar** (~20): "İlk doksan", "5 seri", "Tüm şakaları gördün", "Timsah'ı yendin"… | M |
| C3 | **İstatistik sayfası:** toplam gol, en iyi seri, en çok çıkılan kat, şaka başına gol oranın. | S |
| C4 | **Game Center liderlik tablosu** (en yüksek kat, Günün Trolü). Apple'ın kendi servisi, ek hesap gerekmez. | M — App Store Connect'te kurulum **sende** |

### Paket D — İçerik derinliği

| | İş | Emek |
|---|---|---|
| D1 | **Kule 26–50 "ikinci tur":** bosslar güçlenmiş ve karışık gelir. | S |
| D2 | **5 yeni şaka:** *Ayna ekran* (çizim sağ-sol döner), *Islak top* (yerde fazla kayar), *Yatık kamera*, *Dev baraj* (herkes 2,3 m), *İki top* (ikincisi yarım saniye sonra gelir). | M |
| D3 | **Kozmetik:** forma/saç seçimi, stadyum seçimi (gece, yağmur, kar). | M |
| D4 | **Yeni boss'lar** (goril, robot, yeti…): ücretsiz model bulma, lisans, boyutlandırma, animasyon, fizik, ses. | L (her biri) |

### Paket E — Kalite ve ölçüm (sürekli tasarım hatası sorununa çare)

| | İş | Emek |
|---|---|---|
| E1 | **Ekran turu aracı:** her ekranı ve her katı telefon boyutunda otomatik gezip görüntü toplar; ben de sen de tek bakışta görürüz. | M |
| E2 | **Bot v2:** gerçek çizgi girişi (`ShotFitter.fit`) ile ölçüm; hedef zorluk tablosu ve CI'da "zorluk bozulmadı" kontrolü. | M |
| E3 | **Erişilebilirlik:** yazı büyüklüğü, renk körü modu, sarsıntıyı kapatma, solak düzeni. | S–M |
| E4 | **Kod sağlığı:** `inkick_game.dart` 1500+ satır; HUD, sahne, durum, test menüsü ayrı dosyalara bölünür. | M |

### Paket F — Yayın

1. TestFlight iç testi (sen + 2–3 kişi) → geri bildirim.
2. **İncelemeye gönderme: yalnızca senin açık "evet"inle** (standing rule).
3. Yayın ve ilk güncelleme (1.0.1): geri bildirimden çıkan düzeltmeler.
4. Tanıtım: ekran kaydından kısa dikey videolar (TikTok/Shorts), mağaza ekran görüntüleri.

---

## 3. Önerilen sıra

| Aşama | İçerik | Neden bu sırada |
|---|---|---|
| **1** | A1 (iOS derleme kontrolü), A3, A2, A4 | En büyük belirsizlik iOS'ta çalışıp çalışmadığı. Bunu önce bilmeliyiz; her şey ona bağlı. |
| **2** | B1–B4, A5 | Yeni oyuncu deneyimi ve iki dil. Mağaza açıklamasından önce metinler hazır olmalı. |
| **3** | C1–C3, E1 | Geri getiren özellikler; ekran turu aracı bu aşamadan itibaren her paketin sonunda otomatik denetim yapar. |
| **4** | A6, F (TestFlight) | Mağaza paketi ve ilk gerçek cihaz testi (arkadaşlar). |
| **5** | B5, D2, D3, C4, E2–E4, sonra D1/D4 | v1.0 sonrası ya da paralel; hepsi "olsa iyi olur". |

**v1.0 kapsamı önerim:** A + B (B5 hariç) + C1–C3 + F. Gerisi 1.1, 1.2.

---

## 4. Senin kararların (varsayılanımla)

| # | Karar | Varsayılanım |
|---|---|---|
| 1 | **Para modeli** | v1.0 tamamen ücretsiz, reklamsız, satın alma yok. İstersen sonra tek "Destek / reklamsız" satın alması. (Ödeme ve faturalandırma sende; ben o ayarı yapmam.) |
| 2 | Diller | Türkçe + İngilizce |
| 3 | Depo | Adresini ver; public/private kararı senin. Public ise macOS derlemeleri ücretsiz. |
| 4 | Game Center | Evet (C4, v1.1) |
| 5 | Mağaza adı | "Inkick: Draw the Curve"; Apple'da boş mu bakmak senin hesap işin |
| 6 | İkon | 3 seçenek üretirim, sen seç |
| 7 | Müzik | Kodla sentezlenmiş (lisans sorunu yok) |
| 8 | v1.0 kapsamı | Bölüm 3'teki öneri |

Hiçbirine cevap vermezsen varsayılanlarla ilerlerim; **kırmızı çizgi** maddeleri hariç (aşağıda).

---

## 5. Nasıl çalışacağım (daha az sohbet)

- Her paketi baştan sona bitiririm: kod, test, derleme, ekran görüntüleri, denge botu, commit.
- Paket sonunda **tek rapor**: ne yapıldı, ne doğrulandı, ne doğrulanamadı, ekran görüntüleri.
- Sana sadece bölüm 4'teki kararlar ve aşağıdaki kırmızı çizgiler için sorarım.
- "Bitti" demeden önce ekran görüntülerine ve test/CI sonuçlarına gerçekten bakarım.

### Kırmızı çizgiler (bunlarda her zaman önce sorarım)

- İncelemeye gönderme, yeni sürüm açma, yayındaki sayfayı değiştirme
- Bir şey silme
- Depoyu public/private yapma
- Şifre, `.p8`, anahtar, token girme (bunları sen girersin); ödeme/faturalandırma
- Parayla ilgili sınır (GitHub Actions dakikaları gibi): önceden söylerim
