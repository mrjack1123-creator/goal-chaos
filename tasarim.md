# Goal Chaos (eski ad: Inkick) — Tasarım Dokümanı (v0.2)

> Durum: **Onaylandı.** v0.2'de görsel stil, senin isteğinle elle çizilmiş defterden **renkli, canlı ve gerçekçi** görünüme çevrildi.
> Ana ekran adı: **Inkick** · Mağaza adı: **Inkick: Draw the Curve** (uygunluğu henüz kontrol edilmedi)
> Motor: **Flutter + Flame** · Depo: **herkese açık** · Platform: iPhone, yalnızca dikey (iPad'de uyumluluk modunda çalışır)
> Android: **1.0'dan sonra.** Aynı kodla çıkılacak; kod baştan Android'e uygun yazılır.

---

## 1. Tek cümlede oyun

Renkli, canlı bir stadyumda, parmağınla topun izleyeceği eğriyi çizersin. Top bu eğriyi gerçekçi bir fizikle (falso, yerçekimi, rüzgâr) takip eder. Barajın üstünden ya da yanından dolanıp kaleciyi geçen golü atmaya çalışırsın.

## 2. Ekran ve kamera

- Kamera **topun arkasında, hafif yukarıda** durur ve kaleye bakar (perspektifli 2.5B görünüm). Kale ekranın üst kısmında, top alt kısmındadır.
- Dünya aslında 3 boyutlu hesaplanır (x = sağ-sol, y = yükseklik, z = derinlik), ekrana perspektifle çizilir. Böylece topun barajın *üstünden* geçmesi ve *yanından* dolanması ayrı ayrı anlaşılır.
- Topun yerdeki gölgesi her zaman çizilir. Yüksekliği bu gölgeden okursun.

## 3. Ana mekanik: eğriyi çiz

1. Parmağını topun üstüne koyarsın, kaleye doğru bir eğri çizersin, parmağını kaldırırsın.
2. Çizgi şöyle yorumlanır:
   | Çizginin özelliği | Topa etkisi |
   |---|---|
   | İlk bölümünün yönü | Çıkış yönü |
   | Ekranda ne kadar yükseğe çıktığı | Topun havalanması (yükseklik) |
   | Bitiş noktası | Hedeflenen yer (kalede bir nokta) |
   | Kirişten (düz çizgiden) ne kadar ve hangi yöne saptığı | Falso miktarı ve yönü (Magnus etkisi) |
   | Çizim hızı (isteğe bağlı) | Gücün küçük bir kısmı (ustalık için) |
3. Kod, çizginin **bittiği yere**, çizginin **büküldüğü yönde ve miktarda** falsoyla giden gerçek vuruşu bulur ("nişan kaydırma": düz nişan → uçuş hesabı → sapma kadar ters düzeltme, birkaç tur). Sonra top gerçek fizikle uçar. Top her zaman çizginin ucuna gider ve çizilen yönde döner. Fizik dürüst kalır, oyuncu da "çizdiğim gibi gitti" hissini alır.
   - *Not (ilk denemeden öğrendiğimiz):* Çizginin ekrandaki şeklini birebir taklit etmeye çalışmak, perspektif yüzünden yanlış sonuç verdi. Ekranda yakın kısım büyük, uzak kısım küçük görünüyor. Bu yüzden yalnızca bitiş noktası ve bükülme kullanılıyor.
   - Falso gerçek değerin 1,6 katı (oyun hissi için). En yüksek falso, topu yolda yaklaşık 1,5–2 m yana açar.
4. Fiziksel olarak imkânsız bir çizgi (aşırı keskin dönüş) çizilirse en yakın mümkün eğri seçilir. Ekranda soluk bir düzeltme çizgisi gösterilir.
5. Atıştan önce çizgiyi silip yeniden çizebilirsin. Atış ancak "parmağı kaldır + kısa bekleme" ya da çift dokunuşla başlar (Ayarlar'dan seçilir).

### Fizik (sabit adım, 1/120 sn)
- Yerçekimi, hava direnci (hızın karesiyle orantılı), Magnus kuvveti (`k · ω × v`), dönüşün zamanla azalması.
- Rüzgâr: sabit ya da hafif dalgalı bir yatay kuvvet. Ekranda bir ok, sayı ve dalgalanan köşe bayrakları ile gösterilir.
- Çarpışmalar: baraj oyuncuları (sıçrayan kapsül şekiller), direk ve üst direk (sekme), file, kaleci elleri.
- Fizik kodu Flame'den ayrı, saf Dart olarak yazılır, böylece `flutter test` ile birim testleri yapılabilir.

### Tek dünya: görünen = çarpışan (v0.3)
- Kaleci, baraj oyuncuları ve zürafa **kemik kapsüllerinden** oluşur (gövde, göğüs, kollar, eldivenler, bacaklar, baş). Aynı kapsüller hem fizikte çarpışır hem de ekranda 3B model olarak çizilir. Top yalnızca bir kemiğe **gerçekten değerse** kurtarılmış ya da barajdan dönmüş sayılır; "şu bölgeye geldiyse kurtardı say" kuralı yoktur.
- Her şey 1/480 sn'lik küçük adımlarla ilerler (hızlı top ince bir kolun içinden geçmesin).
- **Kaleci:** Tepki süresinden sonra topun gideceği yeri düz çizgiyle tahmin eder (yerçekimini bilir, falsoyu bilmez), uçuşun ortasında bir kez düzeltir. Gövdesi hedefe doğru yatarak uçar, leğeni en çok 1,7 m yana gider; kolları topa uzanır. Son anda eller topun gerçek yerine gider, ama vücut yanlış yerdeyse yetişemez. Uçuş bitince yere düşer.
- **Baraj** vuruş anında zıplar (her oyuncu biraz farklı anda). Top barajdan sekip yine de gol olabilir.
- **Direkler** yuvarlak borudur: top açısına göre içeri ya da dışarı seker. **File** içeri giren topu yumuşakça tutar, dışarıdan yan fileye çarpan topu sektirir. **Zemin:** sekme, sürtünme, yuvarlanma.
- **Sonuç** çarpışmalardan çıkar: top çizgiyi tamamen geçerse gol; değilse ilk değdiği şeye göre kurtarış, baraj, direk ya da dışarı.
- Testler: "kurtarılan her top kalecinin vücuduna değmiştir", "uçan kalecinin üstünden aşan top gol olur", "zürafa boynu aşırtmayı keser" ve diğerleri.

### Kendi 3B çizicimiz (v0.3)
- Flutter içinde, Canvas'ın üçgen çizimiyle (`drawVertices`) çalışan küçük bir 3B çizici: kapsül ve küre ağları, güneş + gökyüzü/zemin ortam ışığı, parlama, kenar ışığı, arkaya bakan yüzleri atma, parça parça derinlik sıralaması. Tek çağrıda çizilir.
- Güneşin yere düşürdüğü gerçek gölgeler (her kemiğin gölgesi güneş yönünde yere izdüşer).
- Çim: kodla üretilen çim dokusu, perspektifle yere döşenir; biçme şeritleri ve uzakta hafif pus.
- Hız: köşe başına nesne oluşturulmaz (düz sayı dizileri), ekrandaki boyuta göre ayrıntı (küçük parçaya az üçgen), renk değişmeyen parçalarda ara halka yok, şekiller parça parça sıralanır, bütün gölgeler tek yolda tek bulanıklıkla çizilir. Sahne ~5.000 üçgen, kare başı ~2 ms (hata ayıklama modunda bile; 60 FPS için 16 ms yeterli). Önizleme her zaman `--release` ile açılır; hata ayıklama derlemesi web'de 5–10 kat yavaştır.
- **Modeller (v0.3.1):** Uzuvlar incelir (omuzdan bileğe, uyluktan bileğe), gövde belde ince göğüste geniş ve önden arkaya yassıdır; baş hafif yumurta biçimli, burun ve kulaklar var. Forma ayrıntıları: V yaka, kol ve çorap şeritleri, şort kenarı, yan paneller, renkli kramponlar. Saç modelleri: kısa, kıvırcık, uzun, kazınmış, kel. Barajdaki her oyuncunun boyu biraz farklı (1,79–1,91 m). Çarpışma da aynı incelen ve yassı şekilleri kullanır.

## 4. Derinlik (4.2 "asgari işlev" reddine karşı)

### 4.0 Chaos Mode (v0.9, onaylandı; Sezon modu ve Meydan Okumalar kaldırıldı)

Oyunun tek ana modu. Oyun bütünüyle "trollük" üzerine kurulu: her kat seni şakacı engellerle zorlar.

- **Kule:** Katlar tek tek çıkılır. Gol atarsan bir üst kata çıkarsın.
- **Deneme hakkı:** Her katta **3 deneme hakkın** var. Üçü de kaçarsa **kule biter**: ulaştığın kat skorundur, kule 1. kattan yeniden başlar. En yüksek kat rekoru cihazda saklanır.
- **Trol şakaları:**
  - Her kat 1–2 şaka getirir. Kat yükseldikçe şakalar birleşir.
  - 1. ve 2. kat şakasızdır (ısınma).
  - Şaka atıştan **önce** bir kartla gösterilir (ad ve kısa açıklama). Sürpriz yok, adil kalır.
- **Boss katları:** 5. zürafa, 10. kertenkeleler, 15. timsah, 20. ayı, 25. trol ile kertenkeleler (son sınav). Ayrıntılar 4.6'da.
- **Sonsuz kule:** 25. kattan sonra şakalar rastgele birleşir, boss'lar sırayla tekrar gelir. Amaç en yüksek kat rekoru.

**İlk altı şaka:**

| Şaka | Ne yapar |
|---|---|
| Ters falso | Çizdiğin eğrinin falsosu ters döner (top öbür yana kıvrılır) |
| Fırtına | Rüzgâr uçuş sırasında yön değiştirir |
| Buzlu saha | Yere değen top kayar, zıplamaz |
| Işınlanan baraj | Vuruş anında baraj topun öbür yanına ışınlanır |
| İkiz kaleci | Kalede iki kaleci var |
| Kayan kale | Kale her atıştan önce 1,6–3,2 m yana kayar (kamera da kayar), kaleci ve file onunla gelir |
| Daralan kale | Kale dar (yarım genişlik 2,8 m) |
| Görünmez kaleci | Kaleci gol ya da kurtarışa dek çizilmez |
| Lastik direk | Direkler pembe; top sertçe geri fırlar (sekme katsayısı 1,5) |
| Balonlar | Kalenin önünde 4 balon süzülür; topa değen patlar, top yavaşlar ve sapar |
| Dev top | Top 1,5 kat büyük (çarpışma da) |
| Mini top | Top 0,8 boyda |
| Saatli atış | Atış için 8 saniye var; süre dolunca atış hakkı yanar |
| Islak top (19) | Falso yüzde 25'e düşer, top yüzde 10 yavaş uçar |
| Yatık kamera (21) | Dünya görüntüsü 6° yatar (köşeler dolsun diye 1,22 kat büyür); dokunuş ters çevrilir |
| Ayna ekran (22) | Dünya görüntüsü sağdan sola çevrilir; dokunuş ters çevrilir (arayüz yazıları düz kalır) |
| Dev baraj (23) | Barajdakiler 1,35 kat uzun, 0,7 m aralıklı; üstten aşırtma neredeyse imkânsız |
| İki top (24) | Bölümü geçmek için iki gol gerekir; ilk gol hak harcamaz, sonra aynı pozisyonda ikinci top atılır |

**Şaka seçimi kuralları:** 1–10. bölümler tek, 11–35 iki, **36 ve sonrası (ikinci tur) üç şaka**. Bir bölümde en çok bir "zor" şaka (ikiz kaleci, daralan kale, dev top, görünmez kaleci, dev baraj) ve en çok bir görüntü şakası (ayna / yatık) bulunur; dev + mini top ve ıslak top + ters falso birleşmez.

**Sonra eklenebilecekler:** (yeni fikirler buraya)

**Diğer modlar:**
- **Günün Trolü:** Her gün tarihe göre aynı (internetsiz) bir kat.
- **Antrenman:** Her şakayı ya da boss'u serbestçe dener.

### 4.3 Kaleci zekâsı
- Tepki süresi, pozisyon alma (topun açısına göre kaleyi kapatma), topun nereye gideceğini *tahmin etme* ve bu tahmindeki hata payı.
- Stadyumlar ilerledikçe tepki hızlanır, tahmin isabeti artar. Falsolu toplar kalecinin tahminini şaşırtır. Bu yüzden falsolu vuruş ödüllendirilir.
- Kaleci hiçbir zaman "hile" yapmaz: bir doksan vuruşu her zaman kurtarılamaz olmalıdır.

### 4.3b Kaleci zekâsı (v0.5, uygulandı)
- **Açıyı kapatma:** Topla iki direğin oluşturduğu açının ortasına (açıortay) durur; baraj varsa uzak direğe doğru 0,35 m kayar.
- **Tahmin:** Topun yolunu hava direnciyle hesaplar, falsoyu yalnızca yeteneği kadar okur (varsayılan %30). Tepki süresinden sonra plan yapar, top yolun %40'ına ve %70'ine gelince yeniden tahmin eder.
- **Duruş:** Göğüs hizasındaki topa ayakta, yüksek topa zıplayarak, alçak topa çökerek, uzak topa yatarak uçarak gider.
- **Eller:** Topun kaleci düzlemine geleceği noktaya uzanır.
- **Tutma / çelme:** Top iki ele birden ulaşır ve 21 m/sn'den yavaşsa **tutar** (top ellerinde kalır, göğsüne çeker, ekranda "TUTTU!"); değilse **çeler**, topu dışarı doğru iter ("ÇELDİ!").
- Denge ölçümü (barajsız, kaleyi bulan 50 şut): falsosuz şutların ~%65'i kurtarılıyor, falsolu şutların ~%45'i gol oluyor.

### 4.3c Direk (v0.5)
- Yuvarlak direk ve üst direk; top açısına göre içeri ya da dışarı seker. Her çarpma kaydedilir: kıvılcım, ekran sarsıntısı, tribünde "Ooo!", direk sönümlenerek titrer. Yazı: "DİREK!" ya da "ÜST DİREK!"; içeri girerse "DİREKTEN GOL!" (+75).

### 4.3d Şutçu ve toplar (v0.5)
- **Şutçu:** Bizim takım formalı oyuncu topun sol arkasında bekler. Çizgi bitince koşar, sol ayağını basar, sağ ayağıyla vurur (top tam ayak değdiği anda çıkar), ayağını savurur, sonra görüşü kapatmamak için sola koşar; golde sevinir, kaçırınca elleri başında.
- **Toplar:** Klasik, Zebra (2 gol), Ateş (5), Yıldız (9), Gökkuşağı (14), Galaksi (20). Açılan top otomatik takılır, ekranda "YENİ TOP: …" yazar. (Kalıcı kayıt ve seçim ekranı menülerle gelecek.)

### 4.3e Yayın kamerası, ses, kişilik, menü (v0.7)
- **Kamera:** Top yola çıkınca görüntü kaleye doğru 1,6 kata kadar yakınlaşır ve kale ekranın üst-ortasına gelir; kaleci ve file büyür. Top kale ağzının 2 m önüne gelince ağır çekim (0,3×), sonuçtan yarım saniye sonra normale döner.
- **Ses:** `tools/synth/synth.dart` kodla üretir (lisans yok): vuruş, direk "tınn", file, eldiven, düdük, kalabalık uğultusu (döngü, coşkuya göre yükselir), gol tezahüratı, "Ooo!", yeni top "pling". Tarayıcıda ilk dokunuşta açılır.
- **Kişilik:** Barajdaki her oyuncunun kendi zıplama anı/gücü, el duruşu, baş hareketi var; tepkiler sırayla gelir (eller başta, belde, dizlerde; kollar havada, tek yumruk). Yüz ifadeleri: ağız (kapalı / açık / somurtkan), gözler (kısık / açık). Şutçu koşudan önce geriye yaslanıp hazırlanır.
- **Tribün:** Solda bizim taraftar (turkuaz/beyaz), ortada yumuşak tonlar, sağda rakip forma rengi; arka sıralar loş, üstte çatı gölgesi.
- **Arayüz:** Sonuç yazısı mürekkep kenarlı, eğik ve çimin üstünde (aksiyonu kapatmaz). Ana menü: Oyna, Toplar (seçim, kilitliler gol sayısıyla), Ses aç/kapa, en iyi skor, toplam gol. Oyunda üst ortada menü düğmesi.
- **Kayıt (cihazda):** toplam gol, en iyi skor, seçili top, ses tercihi. Toplar toplam golle açılır.
- **Henüz yok:** Chaos Mode şakalarının bir kısmı, Günün Trolü, dil dosyası, OFL yazı tipi (indirmek için onay gerekiyor). (Sezon modu ve Meydan Okumalar v0.9 ile kaldırıldı.)

### 4.4 Puan, seri ve tribün coşkusu
- Gol: 100 · Doksan: +150 · Direkten içeri: +75 · Falso bonusu (eğriliğe göre en çok +80) · Barajın üstünden ya da yanından dolanma: +50.
- **Seri:** Arka arkaya gollerde çarpan artar (×1, ×1.5, ×2 … en çok ×3). Kaçırınca sıfırlanır. Seri adları: ISINDI! → ÇİFTE! → HAT-TRICK! → DURDURULAMAZ! → EFSANE!
- **Coşku bandı:** Golden sonra ekranın altından eğik bir panel kayarak gelir. Panelde seri adı ve yıldızlar, puan dökümü (satır satır belirir), sayarak artan toplam ve dolan **Tribün Coşkusu** çubuğu var. Çubuk dolunca "TRİBÜNLER COŞTU!" yazar ve parlar. (Görünüm bizim; başka bir oyunun ekranı kopyalanmaz.)
- **Tribün coşkusu (0–100):** Güzel goller çubuğu daha çok doldurur, kaçırınca azalır. Sol üstte küçük bir çubuk olarak hep görünür.
- **Seyirci tepkisi:** Coşku arttıkça seyirciler daha hızlı ve yüksek zıplar, kollarını kaldırır, atkı sallar, tribünde flaşlar patlar. Top kaleye yaklaşırken tribün kıpırdanır, direkte "Ooo!" diye ayağa kalkar.
- **Oyuncu tepkisi:** Baraj beklerken nefes alıp ağırlığını değiştirir, top yaklaşınca irkilip başını çevirir, gol yiyince ellerini başına koyar, topu durdurunca kollar havada zıplar. Kaleci beklerken parmak ucunda yaylanır, kurtarınca sevinir.

### 4.5 Açılan şeyler (yıldızla, para ile değil)
- **Top desenleri:** Hepsi bizim tasarımımız (yıldızlı, çizgili, spiral, alev…). Hiçbiri gerçek bir markanın topuna benzemez.
- **İz renkleri:** Çizdiğin çizginin ve topun arkasındaki parlak izin rengi (altın, buz mavisi, ateş, gökkuşağı).
- **Stadyumlar:** Açılan stadyumlar Antrenman ve Günün Frikiği'nde de seçilebilir.
- **Kupa rafı:** Başarımlar (ör. "10 doksan", "rüzgâra karşı 5 gol"). Hepsi cihazda tutulur, Game Center yok.

### 4.6 Boss'lar (v0.8, onaylandı)

Her boss oyuncuya **yeni bir vuruş** öğretir: bir şeyi zorlaştırır ama **gözle görülen bir zayıf yanı** vardır. "İmkânsız" değil, "çözülecek bulmaca" hissi.

| Boss | Görevi | Zorlaştırdığı | Zayıf yanı | Öğrettiği |
|---|---|---|---|---|
| Zürafa | Tek başına baraj | Uzun boynu üstten aşırtmayı keser | Bacak arası ve iki yanı boş, geç zıplar | Barajın yanından falsoyla dolandırmak |
| Kertenkele adamlar | 4 kişilik baraj (~2,35 m) | Vuruşla birlikte ~1,6 m zıplarlar, üstten geçmek neredeyse imkânsız | Zıplayınca altları açılır | Yerden sert vuruş |
| Timsah | Kaleci, **yerde yatar** (senin isteğinle değişti) | Kale çizgisi boyunca kayar; gövdesi ve kuyruğu yerden giden topları keser, alçak topa başını kaldırıp ağzıyla uzanır (en çok ~1,3 m) | Yukarıya yetişemez | Doksanlara (üst köşelere) vurmak |
| Ayı | Kaleci | Arka ayakları üstünde ~2,5 m, kaleyi çok kapatır, uzun kollar | Geç tepki verir (0,46 sn), yavaş uçar, falsoyu az okur | Çok falsolu, son anda dönen top |
| Trol | Son boss, kaleci | ~2,8 m, üst direğe yetişir | Çok yavaş, en çok ~30° yatar, eli 1 m'nin altına inmez | Alt köşelere vurmak |

Trol, son karşılaşmada kertenkele barajıyla birlikte gelir ("son sınav").

- **Nerede çıkarlar:**
  - Şimdiki sonsuz oyunda her 5. frikik bir boss: 5. zürafa, 10. kertenkeleler, 15. timsah, 20. ayı, 25. trol; sonra rastgele. (Uygulanan: beşi de bu sırayla; 25. frikikte trol kertenkele barajıyla gelir. Sonrası "rastgele" değil, aynı sıra tekrar eder.)
  - Chaos Mode'nde (4.0) aynı katlarda: 5, 10, 15, 20, 25.
- **Adil ve eğlenceli:**
  - Boss ilk kez gelince kısa bir ipucu kartı çıkar (ör. "Zürafanın bacak arası boş!").
  - Boss büyük bir yazı ve kendi sesiyle girer: kükreme, tıslama, homurdanma. Sesler kodla üretilir.
  - Gol yiyince komik bir tepki verir: ayı yere oturur, timsah ağzını kapatır, zürafa başını sallar.
- **Dürüst çarpışma:** Her boss'un içinde fizik kemikleri vardır. Top yalnızca gerçekten değerse kurtarılmış sayılır (3. bölümdeki "tek dünya" kuralı).
- **Modeller:** Hazır, gerçekçi modeller (CC BY 4.0, Sketchfab; ayrıntılar `LISANSLAR.md`'de).
  - Silahlar (trolün sopası, kertenkele adamın kılıcı) kaldırılır.
  - Dokular küçültülür; beş modelin toplamı ~10 MB'ı geçmez.
  - CC BY lisansı yüzünden Ayarlar'da bir **Emeği geçenler** sayfası olur.
- **Yapım sırası:** ① Zürafa (eski Canvas zürafanın yerine) → ② Ayı → ③ Timsah → ④ Kertenkeleler → ⑤ Trol. Her biri yakın çekim görüntülerle onaya sunulur.

## 5. Ekranlar

1. **Açılış:** Doğrudan uygulamanın kendi gökyüzü renginde açılır (beyaz flaş yok), sonra ana menü gelir.
2. **Ana menü:** Chaos Mode · Günün Trolü · Antrenman · Koleksiyon · Nasıl Oynanır · Ayarlar.
3. **Kule ekranı:** Çıkılan katlar, sıradaki katın şakaları ve en yüksek kat rekoru.
4. **Oyun:** Görev metni, rüzgâr oku, atış sayısı, skor/kombo, duraklatma düğmesi.
5. **Sonuç:** Yıldızlar, puan dökümü, tekrar / sonraki bölüm.
6. **Nasıl Oynanır:** 4–5 sayfalık, animasyonlu anlatım. Her an menüden açılabilir. İlk açılışta bölüm 1 de kısa bir rehber içerir.
7. **Koleksiyon:** Toplar, iz renkleri, stadyumlar, kupa rafı.
8. **Ayarlar:** Müzik, efekt sesi, titreşim, dil (cihaz diline uyar; uygulama içinden de değiştirilebilir), atış tetikleme biçimi, ilerlemeyi sıfırla (onay ister).
   - **Hakkında:** Sürüm, gizlilik politikası linki, destek linki, lisanslar ekranı.

Uygulamada hiçbir yerde "beta / test / placeholder" yazısı olmaz. Her düğme çalışır.

## 6. Görsel stil: canlı çizgi roman (v0.4)

- **Mürekkep hatları:** Hat parça parça değil, her karakterin tek parça dış silüetine çekilir (karakter "parçalı oyuncak" gibi değil, tek vücut gibi okunur). Tribündeki seyirciler ve panolar da aynı hatla çizilir.
- **Kenar yumuşatma:** Tarayıcıda 3B modeller ekran çözünürlüğünün 2–3 katında çizilip küçültülür (tırtıklar kaybolur). Telefonda çizim motoru kenarları zaten yumuşatır.
- **Keskin renk sınırları:** Şort kenarı, kol ve çorap bandı gibi yerlerde çift halka; renkler bulanmadan keskin değişir. Zürafa postu gerçek resim dokusudur (lekeler piksel keskinliğinde).
- **Cel ışık:** Gölge, ara ton ve aydınlık arasında keskin geçişler; sıcak ana ışık, soğuk mor gölgeler, turkuaz kenar ışığı, keskin parlama. Yere düşen gölgeler mor tonlu; ekran kenarları hafif kararır.
- **Tek parça vücut (v0.8):** Vücut artık parça parça tüplerden değil, tek bir dikişsiz ağdan oluşur. Açılışta göğüs, bel, kalça, kürek, trapez, omuz kası, boyun ve uzuvlar işaretli uzaklık alanlarıyla (SDF) yumuşakça kaynaştırılır, "surface nets" ile ağ çıkarılır ve yumuşatılır. Her köşe en yakın iki kemiğe ağırlıkla bağlıdır (doğrusal karışımlı deri); kemikler hareket edince deri bükülür. Renkler bir palet dokusundan okunur (yaka, kol ağzı, şort kenarı, çorap bandı piksel keskinliğinde). Şutçu sık ağ, uzaktakiler seyrek ağ kullanır.
- **İnsansı vücut (v0.6):** Gövde, kollar ve bacaklar "kesitli tüp" (genelleştirilmiş silindir) ile kurulur: iskelet çizgisi boyunca anatomik elips kesitler. Gövde: kalça → ince bel → kaburga → geniş göğüs → omuz hattı → yaka (önden arkaya basık, hafif köşeli kesit). Kol: omuz kası, pazu, kol ağzı, dirsek, ön kol kası, ince bilek. Bacak: uyluk, şort kenarı, diz, çorap bandı, baldır kası, bilek; krampon topuk-taban-burun biçiminde. Renk sınırları aynı yerde iki kesitle keskin. Mürekkep hattı tüplerde kenarı izler (yuvarlak taşma yok). Çarpışma için kemik kapsülleri aynı iskelette kalır (görünen yüzeyle birkaç cm içinde).
- **Yüzler:** Gözler, göz bebekleri, kaşlar, taşan saç hacmi; çizgi film oranları.
- **Troll zürafa:** Dizli bacaklar ve toynaklar, göğüs ve sağrı, incelen boyun, yele, uzun burun, kocaman gözler, kalkık kaş, sarkan dil, kulaklar, topuzlu boynuzcuklar, püsküllü kuyruk; krem çizgilerle ayrılmış gerçek zürafa lekeleri; başı 1,4 kat büyük (ifadesi okunsun). Boss olarak her 5. frikikte gelir; ileride zorluk ayarına bağlanacak.
- Tarz yalnızca genel özelliklerden (kalın hat, cel ışık, doygun renk) ilham alır; hiçbir oyunun çizimi kopyalanmaz.

### Eski not (v0.2)
## 6. Görsel stil: renkli, canlı, gerçekçi

*(v0.1'deki elle çizilmiş defter stili, senin isteğinle bırakıldı.)*

- Saha, stadyum, kale, file ve efektler kodla (Flame + Canvas) çizilir: renk geçişleri (gradyan), ışık, gölge, parlama. Yapay zekâyla üretilmiş görsel kullanılmaz.
- **İstisna (senin isteğinle):** Oyuncuların vücudu, saçları ve sakalları hazır, ücretsiz bir insan modelinden gelir (Quaternius "Universal Base Characters", CC0, yani kamu malı; atıf gerekmez ama `LISANSLAR.md`'de yazar). Forma, şort, çorap ve krampon renkleri oyunda kodla boyanır. Modeller `flutter_scene` paketiyle (Flutter GPU) gerçek 3B çizilir; hareketler (koşu, vuruş, plonjon, baraj zıplaması) oyunun kendi fiziğinden gelir.
- **Saha:** Perspektifli, biçilmiş çim şeritleri (açık-koyu yeşil), beyaz saha çizgileri, kale arkasında reklamsız boş panolar.
- **Stadyum:** Gökyüzü renk geçişi, bulutlar, renkli tribünler ve kalabalık (küçük renkli noktalar), projektör direkleri. Hiçbir gerçek stadyuma benzemez.
- **Kale:** Gölgeli, yuvarlak beyaz direkler, gerçekçi beyaz file. Gol olunca file dalgalanır.
- **Oyuncular:** Baraj ve kaleci; vücut oranlı, gölgeli figürler. Baraj formaları rakip ülkenin bayrak renklerinde (arma yok), kalecinin parlak tek renk forması ve eldivenleri var.
- **Top:** Gölgeli, parlak, dönerken deseni görünen kendi tasarımımız. Arkasında parlak bir iz bırakır.
- **Çizgi:** Parlak, ışıldayan bir çizgi; üst köşe (doksan) hedefleri ışıldayan halkalarla gösterilir.
- **Efektler:** Gol olunca konfeti ve ekran sarsıntısı, direkten sekmede kıvılcım, kalabalık tezahüratı.
- **Font:** Kalın, sportif, OFL lisanslı bir font (aday: *Bebas Neue*, *Oswald* ya da *Teko*). Font dosyası uygulamanın içine konur. `google_fonts` paketi kullanılmaz, çünkü o paket fontu internetten indirir.
- Arapça için OFL lisanslı, Arapça destekli bir font (aday: *Noto Kufi Arabic*) kullanılır.

## 7. Ses

- Tüm efektler ve müzik **kodla üretilir:** depodaki bir betik (`tools/synth/`) WAV dosyalarını sentezler. Böylece lisans sorunu olmaz.
  - Efektler: vuruş "tok"u, kalem çizme hışırtısı, file sesi, direk "tınn"ı, kaleci yakalaması, kalabalık uğultusu ve gol tezahüratı (gürültüden sentezlenir), hakem düdüğü, yıldız "pling"i.
  - Müzik: Kısa, döngüsel, hafif bir menü ezgisi ve bir oyun ezgisi.
- Çalma için `flame_audio` (altında `audioplayers`) kullanılır. Titreşim için Flutter'ın kendi `HapticFeedback`'i yeterlidir, ek paket gerekmez.

## 8. Diller

- Önerilen 1.0 dilleri: **İngilizce, Türkçe, Almanca, İspanyolca, Fransızca, Portekizce (Brezilya), Arapça** (sağdan sola dahil).
- Tüm metinler tek bir dosyada tutulur (`lib/l10n/strings.json`). CI'da `tools/check_strings.dart` eksik ya da fazla anahtarı yakalar ve hata verir.
- Mağaza metinleri ve web sitesi en az EN ve TR olur, mümkünse yukarıdaki dillerin hepsinde.

## 9. Gizlilik ve teknik sınırlar

- Reklam yok, satın alma yok, hesap yok, internet gerekmez, veri toplanmaz, analitik ve çökme raporu SDK'sı yok.
- **Kullanılacak paketler (en az):**
  | Paket | Neden | Gizlilik |
  |---|---|---|
  | `flame` | Oyun motoru | Saf Dart, iOS'a yerel kod eklemez |
  | `flame_audio` / `audioplayers` | Ses | Kendi gizlilik bildirimi var; veri toplamaz |
  | `shared_preferences` | İlerlemeyi kaydetmek | UserDefaults, gerekçe kodu CA92.1 |
  | `url_launcher` | Ayarlar > Hakkında'daki gizlilik ve destek linklerini açmak | Flutter ekibinin paketi, gizlilik bildirimi var |
  | `flutter_localizations` | Dil desteği | Flutter SDK'nın parçası |
- `ios/Runner/PrivacyInfo.xcprivacy`: izleme yok, toplanan veri yok, UserDefaults CA92.1. Gerekirse SystemBootTime 35F9.1 eklenir. CI'da dosyanın derlenmiş pakette olduğu doğrulanır.
- `ITSAppUsesNonExemptEncryption = NO`, `TARGETED_DEVICE_FAMILY = 1`, yalnızca dikey yön, tam ekran, durum çubuğu gizli.
- Ekran görüntüsü ve demo sahneleri yalnızca debug derlemede bulunur (`const bool.fromEnvironment('SHOTS')` + `kDebugMode`). Release derlemede bu kod hiç yer almaz.

## 10. Telif ve marka

- Gerçek kulüp, milli takım, oyuncu, forma, logo, stadyum, turnuva veya lig adı ya da çağrışımı yok.
- Top tasarımları özgün. Klasik siyah beyaz altıgenli top da kullanılmaz, kendi desenlerimizi çizeriz.
- Kaynak kodda ve metinlerde başka bir oyunun adı geçmez. Gönderimden önce bunu tarayan bir CI kontrolü olur.
- `LISANSLAR.md`: Fontlar (OFL), Flutter/Flame ve paket lisansları. Oyuncu modeli ve saçlar: Quaternius, CC0. Sesler ve çizimler "bu projede kodla üretildi" diye belirtilir. Aynı liste uygulamadaki Lisanslar ekranında da görünür.

## 11. Yol haritası (onaydan sonra)

1. **İskelet:** Flutter projesi, Flame, `AGENTS.md`, `.gitignore`, `ci.yml` (analyze + test). Windows'ta `flutter run -d windows` ile açılıyor.
2. **Fizik ve çizim:** Saf Dart fizik çekirdeği + testleri. Çizgiden atışa dönüştürme. Tek bir test sahnesinde top, baraj ve kale.
3. **Oynanış:** Kaleci zekâsı, rüzgâr, doksan hedefleri, puan ve kombo, ilk 12 bölüm. → *Senin Windows'ta denemen ve geri bildirimin.*
4. **Görsel ve ses:** Renkli stadyum görünümü, efektler, ses sentezi.
5. **Menüler:** Tüm ekranlar, 48 bölüm, Günün Frikiği, Antrenman, Koleksiyon, diller.
6. **iOS altyapısı:** GitHub Actions iş akışları (testflight, device-check, appstore, review-video, submit, status), gizlilik bildirimi, ilk TestFlight.
7. **Mağaza:** Web sitesi, metadata, yaş anketi, review notu, ekran görüntüleri, demo videosu. Kontrol listesi senin onayına sunulur.

## 12. Senin karar vermen gereken açık noktalar

1. Bu tasarım genel olarak uygun mu?
2. (Kapandı) Bölüm yapısı: 48 bölüm yerine Chaos Mode (4.0).
3. Önerilen 7 dil uygun mu?
4. Kategori: **Oyunlar > Spor** (birincil), **Arcade** (ikincil). Uygun mu?
