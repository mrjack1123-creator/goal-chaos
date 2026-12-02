# Inkick — Geliştirme Notları

Bu dosya, 3B oyunculara geçişte öğrendiklerimizi ve işleri yeniden yapabilmek için gereken her şeyi toplar.
Tasarım kararları `tasarim.md`'de, lisanslar `LISANSLAR.md`'de.

Son güncelleme: 1 Aralık 2026 (dal: `deneme/flutter-scene`, henüz commit yok).

---

## 1. Şu anki durum (özet)

- **Oyuncular hazır bir 3B modelden geliyor:** Quaternius "Universal Base Characters", erkek gövde, CC0. Model `flutter_scene` (Flutter GPU) ile çiziliyor.
- **Hareketler bizim:** Koşu, şut, kaleci plonjonu ve baraj duruşu oyunun kendi fizik kemiklerinden geliyor. Her karede bu kemiklerin yönleri hazır modelin iskeletine aktarılıyor (retarget).
- **Çarpışma değişmedi:** Top hâlâ bizim kapsül kemiklerimize çarpıyor. Görünen model, bu kemiklerin üstüne giydirilmiş bir "kılıf".
- **Forma ayrı bir kumaş katmanı:** Bol forma, şort, yaka şeridi ve krampon vücuttan ayrı geometriler.
- **Sırt numaraları:** Şutçuda 10, kalecide 1, barajda 4, 6, 8, 5…
- **Sahne:** Top ve direkler de aynı 3B sahnede. Zürafa, file, gölgeler ve top izi hâlâ eski Canvas çizicisinde.
- **Eski çizici:** Adrese `?eski=1` eklenince oyun tamamen eski çizicide açılır. Cihazda Flutter GPU yoksa oyun da kendiliğinden eski çiziciye döner.

## 2. Dosya haritası

| Dosya | Ne yapar |
|---|---|
| `lib/game/scene_people.dart` | 3B sahne: oyuncuları yükler, kemik yönlerini modele aktarır, top ve direkleri çizer, saç ve kaşları boyar, kameraya uyar |
| `lib/game/kit_texture.dart` | Dokular: vücut dokusu (ten, çorap, kaleci eldiveni), `shirtPanel` (forma rengi ve sırt numarası), `cloth` (yaka, şort ve krampon için şerit doku) |
| `lib/game/inkick_game.dart` | `ScenePeople`'ı yükler, `_preparePeople` ile görünüşleri ve numaraları hazırlar, `PitchView.render` içinde 3B sahneyi çizer |
| `tools/gltf2glb.dart` | `.gltf` ve resimlerini tek `.glb` dosyasına paketler (`--drop-images=Normal,Roughness` ile küçültür) |
| `tools/kitmask.dart` | Modelin UV haritasında her pikselin bölgesini çıkarır (ten, forma, şort, çorap, krampon…) → `assets/models/player_male_kitmask.bin` |
| `tools/kitcloth.dart` | Modele bol forma, şort, yaka ve krampon katmanlarını ekler, vücudun aşırı kaslarını yumuşatır → `assets/models/player_male.glb` |
| `tools/serve.dart` | Web derlemesini yerelde sunar. Önbelleği kapatır, eski servis çalışanını siler |
| `lib/deneme/forma_bakis.dart` | Formayı yakından inceleme sayfası (oyunun parçası değil) |
| `lib/deneme/scene_deneme.dart` | İlk flutter_scene denemesi (oyunun parçası değil) |
| `hook/build.dart` | flutter_scene derleme kancası: `assets/` altındaki `.glb` dosyalarını derlemede içe aktarır |
| `assets/models/` | `player_male.glb` (katmanlı model), `player_male_kitmask.bin`, `skin_male_dark.png`, `skin_male_light.png`, `hair/*.glb` |

Proje dışında tutulanlar (`C:\Users\gg\inkick-kaynaklar\`):
- `base-characters/`, `animation-library/`: indirilen Quaternius paketleri (kaynak dosyalar).
- `player_male_katmansiz.glb`: kumaş katmanı **eklenmemiş** model. `kitcloth.dart` girdi olarak **bunu** ister.

## 3. Modeli ve dokuları yeniden üretmek

Sıra önemlidir. Komutlar proje klasöründe çalıştırılır.

```powershell
$G = "C:\Users\gg\inkick-kaynaklar\base-characters\Universal Base Characters[Standard]\Base Characters\Godot - UE\Superhero_Male_FullBody.gltf"
```

1. **Bölge haritası.** Formanın, çorabın ve kramponun vücut dokusunda nerede olduğunu çıkarır:

   ```powershell
   C:\flutter\bin\dart.bat run tools/kitmask.dart $G "Sphere.005_Retopology.004" assets/models/player_male_kitmask.bin 1024
   ```

2. **Kumaş katmanı.** Girdi her zaman katmansız modeldir. Katmanlı bir dosya verilirse araç durur ve uyarı verir:

   ```powershell
   C:\flutter\bin\dart.bat run tools/kitcloth.dart C:\Users\gg\inkick-kaynaklar\player_male_katmansiz.glb assets/models/player_male.glb
   ```

   Sonra küçült (oyuncunun vücut dokusunu oyun kendisi üretir; modeldeki dokular küçük kalabilir):

   ```powershell
   C:\flutter\bin\dart.bat run tools/glbslim.dart assets/models/player_male.glb assets/models/player_male.glb --max=512 --strip-anims
   ```

   **Küçültme (bütün modeller):** flutter_scene her dokuyu sıkıştırılmamış piksel olarak paketler (2048² ≈ 16 MB).
   - `glbslim` dokuları küçültür: saydam olanlar PNG, diğerleri JPEG olur. Ayrıca animasyonları ve hiçbir malzemenin kullanmadığı resimleri atar.
   - Ayarlar: hayvanlar `--max=1024 --normal-max=512`, saçlar `--max=512`.
   - Sonuç: modeller ~63 MB → 16 MB; derlenmiş paket 69 MB → 30 MB.
   - Dikkat: `assets/` içinde bozuk bir model varken `dart run tools/...` derleme kancasını çalıştırıp çöker. Böyle bir durumda araçlar proje dışına kopyalanıp `dart.exe` ile çalıştırılmalı.

3. **Katmansız modeli kaybedersek** kaynaktan yeniden üretilir. Normal ve Roughness resimleri atılır, dosya küçülür:

   ```powershell
   C:\flutter\bin\dart.bat run tools/gltf2glb.dart $G C:\Users\gg\inkick-kaynaklar\player_male_katmansiz.glb --drop-images=Normal,Roughness
   ```

4. **Web derlemesi ve sunucu:**

   ```powershell
   C:\flutter\bin\flutter.bat build web --release -o build/web_oyun
   ```

   ```powershell
   C:\flutter\bin\dart.bat run tools/serve.dart build/web_oyun 8793
   ```

   Oyun http://localhost:8793 adresinde açılır.

5. **İnceleme sayfası:**

   ```powershell
   C:\flutter\bin\flutter.bat build web --release -t lib/deneme/forma_bakis.dart -o build/web_forma
   ```

   ```powershell
   C:\flutter\bin\dart.bat run tools/serve.dart build/web_forma 8794
   ```

   Adres parametreleri:
   - `?kol=1.2` kolları aşağı indirir; `?kol=-1.3` kolları havaya kaldırır.
   - `?bacak=-1.0` bir bacağı kaldırır.
   - `?x=-0.9&z=1.3&y=1.25` kamerayı bir oyuncunun sırtına yaklaştırır.

## 4. Zor yoldan öğrendiklerimiz (tuzaklar)

### Matematik ve model
- **İçe aktarıcı z eksenini aynalıyor.** flutter_scene glTF'yi içe aktarırken z'yi çeviriyor. Çalışma anında model −z'ye bakıyor ve `thigh_l` +x tarafında kalıyor. Bu yüzden modelin yönü varsayılmıyor, ölçülüyor: ayaktan ayak ucuna (foot → ball) giden vektörden bulunuyor.
- **`Quaternion.rotated` (vector_math) dönüşü ters uyguluyor.** Bunun yerine `q.asRotationMatrix().transformed(v)` kullanılıyor (`_rot` yardımcısı). Bu hata, barajın kollarının dışa açılmasına yol açmıştı.
- **Eksen takımları sağ elli olmalı:** `f = r × u`. Oyunun `up × side` kuralı aynalı bir takım verir ve dörtlüklerle (quaternion) gösterilemez. Bu hata, şutçunun kaleye değil kameraya dönmesine yol açmıştı.
- **Kemik yönleri modelin taban uzayında hesaplanıyor.** Leğen, göğüs ve baş tam eksen takımıyla dönüyor; omurga leğen ile göğüs arasında yumuşak geçişle (slerp) dönüyor; kol ve bacaklar en kısa salınımla (`fromTwoVectors`) dönüyor. Model, bacak boyu bizimkine eşit olacak şekilde ölçekleniyor ve kalça ortası çakıştırılıyor.
- **Kamera:** Oyunun kayık merkezli yatay kamerası `OffAxisProjection` ile karşılandı (`_GameCamera`).

### Forma (kumaş katmanı)
- **Boya yetmez.** Formayı yalnızca deriye boyamak tayt gibi görünüyordu. Ayrı ve dışa şişirilmiş bir kabuk gerekiyor.
- **Fazla şişirme de kötü.** 2–4 cm şişirmek "torba / hamile" görüntüsü verdi. Doğru ölçü gövdede 1.2–1.6 cm, kolda 1–2 cm. Göğüs hizasının altında kumaş, gövdenin en geniş çevresinden düz aşağı sarkıtılıyor.
- **Yaka y yüksekliğiyle kesilmez.** Yükseklikle kesince yaka omuzlardan düşmüş gibi görünüyordu. Doğrusu kemiğe göre kesmek: `neck_01` ve `Head` kemiklerine bağlı köşeler formaya girmiyor.
- **Yaka şeridi ayrı geometri olmalı.** Dokuyla çizilen şerit tırtıklı çıkıyordu; boyun çevresine ayrı ince bir bant konuldu.
- **Açık kenarlar düz kesilmeli.** Üçgen sınırları tırtıklı görünüyordu. Etek, paça ve krampon ağzı yatay bir düzleme, kol ağzı kola dik bir düzleme oturtuluyor (`snapEdges`).
- **Formanın eteği kalçaya bağlı olmalı.** Etek uyluk kemiklerine bağlıyken bacak kalkınca çekiliyordu; etekteki uyluk ağırlıkları `pelvis`'e aktarıldı.
- **Şortun belinin formadan dışarı taşmaması gerekir.** Şortun formanın altında kalan kısmı ince tutuluyor; şort aşağıdan bollaşıyor.
- **Kas yumuşatma yalnızca yatayda yapılmalı.** Dikeyde de yumuşatınca çorap şeritleri V biçiminde eğrildi.
- **Sırt numarası vücudun UV'sine göre yerleştirilmemeli.** Kaslı yüzeye göre yerleştirilen numara dalgalı ve kırık çıktı. Formanın kendi düz yüzeyinden çıkan bir doku koordinatı kullanılıyor: sırt 0.25–0.75, ön kalanı, ön ortada sarma dikişi.
- **Numaranın yönü:** İçe aktarmadaki aynalama yüzünden numara ters çiziliyor (`_mirrorNumber = true`).
- **Şerit dokuda uçlardan uzak durulmalı.** Doku sarması (repeat) yüzünden v=0 noktası son satırın rengini karıştırıyordu (etek pembe-beyaz çıktı). v değeri 0.03–0.97 aralığında tutuluyor.
- **Kaşlar beyaz görünüyordu.** Kaşların dokusu gri geliyor; saç gibi kişinin saç rengiyle boyanıyor.

### Web ve araçlar
- **Tarayıcı eski derlemeyi gösterebilir.** Flutter'ın servis çalışanı eski dosyaları saklıyor. `tools/serve.dart` önbelleği kapatıyor ve servis çalışanını kendiliğinden siliyor. Yine de eski görünürse **Ctrl + Shift + R** gerekir.
- **Uygulama içi tarayıcı paneli saniyede yalnızca ~2 kare çiziyor.** Bu yüzden hareket ve akıcılık orada ölçülemiyor. Hareketi denemek için inceleme sayfasındaki uç duruşlar kullanılıyor. Akıcılık gerçek tarayıcıda ya da telefonda ölçülmeli.
- **Web'de yazı tipi internetten iner.** Projede gömülü yazı tipi yok ve tarayıcı yazı tipini internetten indiriyor. Sırt numarası bu yüzden yazı tipi kullanmadan, 7 parçalı blok rakamlarla çiziliyor.
- **Çıktıyı `head` gibi bir komuta borulamak araçları çökertebilir** (Windows'ta "Boru kapatılıyor" hatası). Çıktıyı `> /dev/null` ile atmak gerekiyor.

### Hız ve tarayıcılar
- **Oyunu Chrome'da dene.** Kullanıcının Google Chrome'unda oyun 60 kare/sn'nin üstünde çalışıyor. Brave'de ~23 kare (ekran kartı kullanılıyor, donanım hızlandırma açık; büyük ihtimalle Brave Shields'ın canvas/WebGL koruması ya da eklenti bağlantısı yavaşlatıyor). Uygulama içi tarayıcı paneli ~1 kare/sn: oynamaya uygun değil, yalnızca görüntü almak için.
- **Dikey çerçeve:** `lib/main.dart` oyunu geniş pencerede ortada telefon oranlı (en çok 0,62 en/boy) bir alana kırpar. Bu, 1920×955 pencerede Brave'deki hızı ~10'dan ~23 kareye çıkardı ve oyunun tasarlandığı görünümü verir.
- **Telefon hızı henüz bilinmiyor.** Masaüstü Chrome'daki 60+ kare telefonda aynı olmayabilir; gerçek cihazda ölçülmeli.

### Çalışma biçimi
- **Uzaktan bakmak yetmez.** Oyunda oyuncular küçük göründüğü için formanın kötü olduğu fark edilmedi. Görsel bir iş "bitti" denmeden önce inceleme sayfasında **yakından, önden, yandan ve arkadan** bakılmalı ve bir de uç duruşlarda denenmeli.
- **Kanıt gösterilmeli.** Her görsel düzeltmeden sonra önce/sonra ekran görüntüleri gösteriliyor.

### Hazır hayvan/yaratık modelleri (Sketchfab)
- **İndirme:** Sketchfab indirmek için oturum ister. İndirme kullanıcının Brave'inden (Claude eklentisi) yapılıyor. Brave büyük `.glb` dosyalarını `.tmp` adıyla tutup onay istiyor. Modelleri **tek tek** indirmek ve birinin bitmesini beklemek gerekir; sayfa değiştirmek yarım kalan indirmeyi kesebiliyor.
- **Eski malzeme biçimi:** Bazı modeller `KHR_materials_pbrSpecularGlossiness` kullanıyor ve flutter_scene bunları içe aktaramıyor; o zaman derleme kancası bütün derlemeyi durduruyor. `tools/glbfix.dart` bu malzemeyi standart biçime çevirir.
  - **Dikkat:** Bozuk bir `.glb` dosyası `assets/` içindeyken `dart run tools/...` komutu da kancayı çalıştırıp çöker. Araç proje dışına kopyalanıp `dart.exe` ile çalıştırılmalı.
- **Boyut ölçme:** İskeletli modellerde düğüm kutusu yanıltabiliyor (ayı çok küçük çıktı, timsahın kutusu hiç yoktu). İnceleme sayfasında (`lib/deneme/hayvan_bakis.dart`) `?ayı=2.5&timsah=0.6&trol=1.6` gibi çarpanlarla elle düzeltiliyor.
- **Doğal duruş:** Hazır modellerin dinlenme duruşu doğal değil (zürafanın bacakları açıktı). `tools/glbpose.dart` animasyonun bir anını modelin duruşu olarak yazar ve animasyonları siler. Zürafa için "Take 01" 0 sn kullanıldı; ayıda arka ayaklar üstündeki animasyon kullanılacak.
- **Animasyon kullanılmamalı:** flutter_scene animasyonu kemikleri her karede kendisi ayarlıyor; bizim boyun döndürmemizi siler. Duruş kalıcı yazılır, hareketi fizik kemikleri verir.
- **Zürafa (boss 1, uygulandı):**
  - Model, fizik zürafanın toynak ortasına oturur ve gövde yönüne döner (`_Giraffe` sınıfı, `scene_people.dart`).
  - Ölçek ön bacak boyundan alınır; boyun kökü fizik boynun yönüne döndürülür.
  - Fizik bacakları (`buildGiraffe`) ve boyun boyu modelden ölçülerek değiştirildi; baş artık 3,25 m'de.
- **Ayı (boss 2, uygulandı):**
  - Fizik: insan kalecinin iskeleti, `BodyShape.bear` orantısıyla kurulur. Bu orantı uzun üst gövde, geniş omuz ve kalça, uzun kol, kalın vücut, iri baş ve çarpışan bir burun verir (`body.dart`).
  - Yetenek `FreeKickSetup.bearSkill` ile tanımlı: geç tepki, yavaş dalış, falsoyu az okuma.
  - Görünüş: `_Person` artık eklem adı eşlemesi alıyor (`names`); ayının arka ayakları bacak, ön ayakları kol olarak eşlenir. Ayının önü baştan çeneye doğru ölçülür, çünkü arka ayağı yana dönük.
  - Duruş: `glbpose` ile "StandHind_Idle_01" (arka ayaklar üstünde) modele yazıldı.
  - Malzeme: `glbfix --no-normals --roughness=0.9` kullanıldı. Normal haritası kenarlarda beyaz lekeler yapıyordu.
  - Kalan pürüzler: kol çok açılınca koltuk altında hafif gri bir doku izi görünüyor. Bekleme duruşunda pençeler fizik ellerinden ~15 cm dışarıda kalıyor; dalışta eller tam uzanıyor.
  - İnceleme sayfası: `lib/deneme/ayi_bakis.dart`. Adres parametreleri: `?poz=bekle|dalis|sevinc|yuksek`, `&fizik=1`, `&aci=`, `&uzak=`.
- **Timsah (boss 3, uygulandı, yerde yatar):**
  - Fizik `CrocKeeper` (`keeper.dart`), kemikler `buildCrocodile` ile kurulur.
  - Kale çizgisi boyunca kayar, alçak topa başını kaldırır ve ağzını açar. Ağzın içinde de çarpışan bir kemik var; ilk denemede top açık çenelerin arasından geçiyordu.
  - Tutma "ısırma" ile olur: iki çene ucu, kalecinin iki eli sayılır (kemik 5 ve 8).
  - Test: alçak köşe şutları kurtarılır, doksanlar gol olur.
  - Görünüş `_Croc` (`scene_people.dart`): ayakta duran modelin omurgası ileriye, kuyruğu geriye, bacakları yana-aşağıya yönlendirilerek yere yatırılır.
  - Dikkat: modelin iskelet uzayında "yukarı" ekseni z. Yönler sahne uzayında ölçülüp iskeletin uzayına çevrilir.
  - Modelin `b_jaw` kemiği aslında üst çene. Dinlenme duruşunda ağız açık; + açı kapatır.
- **Kertenkele adamlar (boss 4, uygulandı):**
  - Baraj 4 kişi; fizik insan iskeleti, `BodyShape.lizard` orantısıyla kurulur.
  - Vuruşla neredeyse aynı anda ~1,6 m zıplarlar: `lizardJump`, `free_kick.dart`.
  - Test: barajı aşan aşırtma kesilir; yerden sert top zıplayan kertenkelelerin altından geçer.
  - Model: kılıç `glbfix --drop-mesh=sword` ile kaldırıldı.
  - Modelde baş kemiği boyna bağlı değil, doğrudan köke bağlı. `_Person`'a `head_parent` eşlemesi eklendi; baş her karede boynu izler.
  - Kertenkele parmak ucunda duruyor. Bu yüzden ölçek bacak boyundan değil, kalça yüksekliğinden alınıyor (`scale_by: hip`).
  - Kuyruk ve omuz zırhı yalnızca görüntü, çarpışmaz.
- **Trol (boss 5, son sınav, uygulandı):**
  - Kaleci; kertenkele barajıyla birlikte gelir.
  - Fizik `BodyShape.troll` ile, boy 2,69 (toplam ~2,8 m).
  - Yetenek `trollSkill`. `KeeperSkill` iki yeni alan aldı: `maxRoll` (en çok yatış açısı) ve `minHandY` (el en alçak 1 m). Bu yüzden trol alt köşelere eğilemez.
  - Test: alt köşeler gol olur, üst direğe yakın toplar kurtarılır.
  - Model: sopa `glbfix --drop-mesh=mace` ile kaldırıldı. Duruş `glbpose troll idle 0` ile yazıldı. Ön kolun eklem adı garip: `_033`.
- **Trol Modu (v0.9):**
  - Kat = `spot + 1`. Her katta 3 deneme hakkı (`attemptsLeft`); üçü de kaçarsa `_towerOver`: rekor (`enYuksekKat`) saklanır, kule 1. kattan yeniden başlar.
  - Şakalar `Prank` (`free_kick.dart`). Ters falso oyun tarafında, vuruşun falsosu ters çevrilerek yapılır. Fırtına `windAt(t)`, buz `_ground`, ışınlanan baraj `wallShift` ile.
  - Kat başına şaka seçimi `pranksFor` (`inkick_game.dart`): 1–2 şakasız, boss katları şakasız, 3/4/6/7/8/9 tanıtım, 11'den sonra iki şaka.
  - Kısayol: `?kat=N` ile N. kattan başlanır.
  - İkiz kaleci: `sim.twin` ikinci kaleci, `sim.keepers` ikisini birden gezer (çarpışma, adım, üzgün/sevinç); çizimde `keeper2` aynı forma. Kayan kale: `FreeKickSetup.goalX` (kale ortası) + `withGoalX`; direkler, file çarpışması, gol/ölü top kontrolü, açıortay ve kamera hep `goalX` göreceli. Oyunda her denemede `_nextKick` yeni `goalX` seçer (öncekinin tersi yana) ve kamera ~1 sn eski bakıştan yeniye kayar (`Camera.lerp`; kayarken atış yok). Kat 8 ikiz, kat 9 kayan kale tanıtımı.
  - Yeni şakalar (kat 11 daralan kale, 12 görünmez kaleci, 13 lastik direk, 14 balonlar, 16 dev top, 17 mini top, 18 saatli atış): `FreeKickSetup.goalHW` (yarım genişlik), `ballScale`/`ballRadius` (topun çarpışma ve çizim boyu), lastik direk `_collideBodies` içinde sekme 1,5; balonlar `FlightSim.balloons` (`Balloon.at(t)` süzülür, değince `popped`, `balloonPops` ses/konfeti için), çizim `ScenePeople.balloons` havuzu. Görünmez kaleci yalnızca çizimde gizlenir (`hideKeeper`, fizik aynı). Saatli atış oyun tarafında: `aimTimer`, `timedShotSeconds` (8 sn), `_timeUp` atış hakkını yakar. Kat 19 sonrası rastgele ikili birleşir (dev+mini birlikte gelmez).
- **Geliştirme kısayolları:**
  - `?boss=1`: oyun doğrudan zürafayla açılır; `?boss=2`: ayı kaleciyle; `?boss=3`: timsah kaleciyle; `?boss=4`: kertenkele barajıyla; `?boss=5`: trol ve kertenkelelerle (son sınav). `&fizik=1` bütün boss'larda kemikleri gösterir.
  - İnceleme sayfası `ayi_bakis.dart`: `?hayvan=timsah&lift=0..1&agiz=0..1`.
  - `?fizik=1`: boss'un çarpışma kemikleri pembe olarak modelin üstüne çizilir. Görünen ile çarpışanın aynı yerde olduğunu böyle kontrol ediyoruz.
- **Boyut:** Beş model toplam ~49 MB. Oyuna girmeden önce dokular küçültülmeli ve kullanılmayan animasyonlar atılmalı.

## 5. Bilinen eksikler

- **Kumaş sabit bir şekil.** Rüzgârda ya da koşarken dalgalanmıyor.
- **Vücut hâlâ iri.** Baş gövdeye göre küçük, boyun kalın.
- **Şortun bacak arası kapalı.** Önden biraz etek gibi görünüyor.
- **Kumaşta doku ya da kıvrım gölgesi yok.**
- **Eller dümdüz açık.**
- **Yüz ifadeleri kayboldu.** Eski çizimdeki ağız açma ve sevinç yüzü yeni modelde yok.
- **Zürafa hâlâ Canvas'ta.** Bu yüzden top her zaman zürafanın önünde çiziliyor.
- **Açılış yavaş.** Açılış 15–20 sn, dosyalar ~14 MB. Saç `.glb` dosyalarının her biri aynı dokuyu tekrar içeriyor.
- **Denenmeyenler:** Telefonda gerçek akıcılık, iOS derlemesi, baraj zıplaması, gol sevinci ve zürafa bölümü yeni modellerle henüz denenmedi.

## 6. Lisanslar

Bütün hazır modeller CC0 (Quaternius). Ayrıntılar `LISANSLAR.md`'de. Yeni hazır bir model eklenince oraya kaynak bağlantısı ve lisans yazılmalı.

- **Ana menü ve test menüsü (v1.0):**
  - Dosyalar: `lib/ui/menu.dart` (ana sayfa + top seçimi), `ui_kit.dart` (ortak renk, düğme, sayfa çerçevesi), `info_pages.dart` (Nasıl oynanır, Trol rehberi, Emeği geçenler), `admin_menu.dart` (Test menüsü).
  - Ana sayfa: OYNA/DEVAM ET, TOPLAR, TROL REHBERİ, NASIL OYNANIR, SES; altta REKOR KAT, EN İYİ SKOR, TOPLAM GOL; alt bağlantılar EMEĞİ GEÇENLER ve TEST MENÜSÜ.
  - Trol rehberi: boss ve şakalar `bestFloor`'a göre açılır (kapalılar "???"). Şaka tanıtım katları `InkickGame.prankIntro`, boss'lar `InkickGame.bossNames`. Test: her şakanın tanıtım katı olmalı (`widget_test.dart`).
  - Emeği geçenler ekranı `CREDITS.md` dosyasının "## Ekrana girecek metin" bölümünü okur (pubspec'te asset). Dosyaya eser eklenince ekran kendiliğinden güncellenir; yeni model/ses eklerken dosyayı güncellemeyi unutma.
  - Test menüsü (mağaza incelemecisi ve geliştirici için): kata git (1–25, 30/40/50), boss'a git, şakaları elle seç, sınırsız deneme, test modundan çık, ilerlemeyi sıfırla (iki dokunuş). Test modunda (`testMode`; `?kat=` ve `?boss=` da açar) rekor kat, en iyi skor ve toplam gol (top açma) kaydedilmez. Mağaza incelemesi notuna "ana menü > TEST MENÜSÜ" yazılacak.
  - `bestFloor` artık kata çıkılınca hemen saklanır (eskiden yalnızca kule bitince).

- **Denge botu ve zorluk eğrisi (2026-12-02):**
  - `test/denge_botu_test.dart` her kata sanal atış yapar ve gol oranını çıkarır. Normal `flutter test` içinde atlanır. Çalıştırma: `$env:DENGE="1"; flutter test test/denge_botu_test.dart` (isteğe bağlı `DENGE_N` atış sayısı, `DENGE_MIN`/`DENGE_KAT` kat aralığı). 30 kat × 4 seviye × 150 atış ≈ 5 dk.
  - Bot "bilgili oyuncu"dur: şaka kartını okur (ters falsoyu telafi eder), kaleciyi görür (görünmez hariç), barajı aşan/dolanan atış seçer. Seviyeler nişan hatasıyla ayrılır: usta 0,15 m, iyi 0,4, orta 0,8, acemi 1,3. Hesaba katmadığı: saatli atış süresi, rüzgârı okumak. Gerçek oyuncu botdan farklıdır; sayılar karşılaştırma içindir, mutlak değer değil.
  - Kurallar artık `lib/physics/tower.dart` içinde (`Tower`): şaka takvimi, boss sırası, kat kurulumu. Oyun ve bot aynı kuralı kullanır.
  - Bulgu ve ayarlar: ilk sürümde zorluk düzdü (~%40) ve bazı şakalar haksızdı (dev top %9, daralan kale %17, ikiz kaleci %20). Yapılanlar: kaleci becerisi kata göre yükselir (`KeeperSkill.forFloor`: 1. katta yavaş ve falsoya kanar, 30. katta hızlı; boss katlarında 8 kat ilerisi); daralan kale yarım genişliği 2,2→2,8 m; dev top 2,6→1,5 kat; mini top 0,5→0,8 kat; ikiz kalecilerin her biri daha zayıf (`slower()`); ayı ve trol biraz güçlendi; zor şakalar (ikiz, daralan, dev, görünmez) aynı katta birleşmez.
  - Son durum (orta seviye, atış başına gol): 1. kat %53, 8. kat %25 (ikiz), 15 civarı %40–68, 30. kat %26. 3 hakta geçme: erken katlar %86–90, geç katlar %50–60.
  - Bilinen: **Timsah boss'u (15) çok kolay** (%68, 3 hakta %97): bot alçak şutları baraj yüzünden hiç deneyemiyor, yüksek şutlar zaten serbest. Tasarım gereği (doksanlar açık) böyle; daha zor yapmak için başın erişebileceği yüksekliği artırmak gerekir (modelle birlikte). Mini top (%56) ve kayan kale (%55) "dinlenme katı" gibi.

- **Görsel denetim araçları (2026-12-02):**
  - **Bot oynasın:** Test menüsünde "BOT OYNASIN (izle)" ya da adres sonuna `?bot=1` (ör. `?bot=1&kat=25`). Bot (`lib/physics/auto_player.dart`, denge botuyla aynı oyuncu) kendi atış yapar; gol kartı, kurtarış, boss girişi, şaka kartı, kule bitti gibi her durum elle oynamadan izlenir. Test modunu açar (rekor kaydedilmez).
  - Denetimde bulunup düzeltilenler: kertenkele barajı iç içe girip yığın görünüyordu (aralık 0,55→0,95 m, `FreeKickSetup.lizardSpacing`); ayı/trol/timsah koyuydu (`ScenePeople._brighten`); timsah barajın arkasında seçilmiyordu (üstüne kırmızı ok ve "TİMSAH" etiketi, `_drawCrocMarker`); gol kartında "TOPLAM" ile "TRİBÜN COŞKUSU" üst üste biniyordu; şaka kartının yazıları küçüktü; açılışta 5–25 sn düz mavi ekran vardı (`lib/ui/loading_screen.dart`).
  - **Bilinen, çözülmedi:** gol/atış sonrası kamera yakınlaşırken timsah bazen barajın önünde çiziliyor gibi görünüyor (derinlik sırası; yalnızca atıştan sonra); vuruştan sonra şutçu ekranın solunda yarım kesik kalıyor; geniş pencerede yanlar düz lacivert.

- **Arayüz dili (2026-12-02, "amatör" geri bildirimi sonrası):**
  - Araştırma: eFootball menüsü = tam ekran sahne/figür görseli + üstte sekme çubuğu + büyük, renkli, yuvarlak köşeli karolar (seçili olan parlak çerçeveli); FC Mobile = koyu zemin, ince cam paneller, dar/kalın büyük harfli yazı, altta gezinme çubuğu. Ortak ilke: tek baskın eylem (OYNA), geri kalanı karo, güçlü logo, tutarlı yazı tipi ve şekil dili. Amatör görünümün sebepleri: varsayılan yazı tipi, düz dikdörtgenler, simge yok, hareket yok, ekranlar arası tutarsızlık.
  - Bizim dilimiz ("yayın grafiği"): koyu zemin, altın vurgu, **Barlow Condensed** (dar, kalın, eğik; `assets/fonts/`, SIL OFL), **eğik köşeli (paralelkenar) şekiller**, 3 px koyu kenar + alt gölge, üst parlama, parıltı süpürmesi, basınca küçülme, sırayla kayarak gelen öğeler.
  - Parçalar: `lib/ui/ui_kit.dart` (`SkewButton`, `MenuTile`, `UiChip`, `UiHeader`, `UiPage`, `UiCard`, `uiText`), `glyphs.dart` (kodla çizilen simgeler: top, şimşek, soru, ses, kule, yıldız, kitap, geri), `menu_art.dart` (`MenuBackdrop` ışık bantları ve parıltılar, `InkickLogo` degrade dolgulu yazı + topun çizdiği ışıklı eğri, `ModeTag`). Oyun içi HUD plakaları da eğik (`Hud._pill`), yazı tipi Barlow.
  - Barlow dar olduğu için `uiText` boyutu 1,12 ile çarpar; oyun içi yazılar elle büyütüldü.
  - Yeni ekran eklerken: `UiPage` + `UiCard` + `SkewButton.color` kullan; ham `Container`/`Text` ile yeni stil icat etme.

- **Yazı taşması: sebep ve çözüm (2026-12-02):** Arayüz sabit piksel boyutlarıyla (≈390 px genişliğe göre) yazılmıştı. Dar ekranda (320–360 px) karolardaki ve düğmelerdeki yazılar sığmadı ("TOPLA/R", "REHBE"); dar yazı tipine geçince boyutlar elle büyütüldüğü için sorun arttı. Çözüm kökten: arayüz **390 px tasarım genişliğinde** düzenlenir ve ekrana oranlanır (`lib/ui/scale.dart` `uiScale`, 0,75–1,4 arası). Menü için `ScaledBox`, oyun içi HUD ve gol kartı için `canvas.scale(k)` (`Hud.render`, `HypeBanner.render`). Yeni arayüz parçası eklerken 390 px için tasarla, ham piksel/`MediaQuery` hesabı yapma. Kontrol edilen boyutlar: 320×568, 390×844, 592×955.
  - Ana menü artık "kahraman kadrajı"yla çizilir: `Camera.hero` (şutçunun arkasında, alçakta; `InkickGame.menuCam` / `viewCam`). Menü açıkken sahne bu kamerayla, oyunda normal kamerayla çizilir. Menü düğmelerinde hafif tık sesi, geniş pencerede yanlar degrade + kayan ışıkla dolu.

- **Adlandırma (kullanıcı kararı, 2026-12-02):** Oyunda "kule" ve "kat" sözcükleri kullanılmaz. Mod adı **Trol Modu**, seviye **Bölüm** ("BÖLÜM 7", "OYUN BİTTİ", "REKOR BÖLÜM"). Kod içi adlar (`Tower`, `floor`, `?kat=` geliştirme parametresi) değişmedi; yalnızca ekranda görünen metinler ve belgeler değişti.

- **Ekran turu (2026-12-02):** Her ekranı ve her bölümü kendi kendine gezip görüntü toplar; "gözle görünen sorun" bulmanın otomatik yolu.
  - Çalıştırma: `dart tools/serve.dart build/web_oyun 8793` (sunucu görüntüleri kaydeder), sonra tarayıcıda `http://localhost:8793/?tur=1&boy=390x844` (boy: `320x568`, `390x844`, `592x955`…). Oyun sabit telefon boyunda çizilir, `lib/dev/tur.dart` menü sayfalarını, bölümleri (kart, nişan, vuruş, uçuş, sonuç, gol kartı), rehberi ve "oyun bitti"yi gezer. Görüntüler `ekran_turu/<boy>/` içine (git'e girmez).
  - Görmek için: `http://localhost:8793/tur?boy=390x844&sutun=6&ara=_1_kart` (`ara`: ada göre süz, `onek`: ön ek, `sutun`: sütun sayısı). Tek ekranda onlarca görüntü görülür.
  - Oyun zamanı kare hızından bağımsız elle ilerletilir (`InkickGame.tourAdvance`), bu yüzden tur her makinede aynı görüntüyü verir. Tur sırasında kayıtlı ilerleme değişmez (`tourMode`). Arka plandaki tarayıcı sekmesi az kare ürettiği için turu Claude paneli ya da öndeki bir pencerede çalıştır.
  - Turun ilk çalıştırması şunları buldu: logo "INKIC/K" diye ikiye bölünüyordu (tek satır + `FittedBox`), "DEVAM ET" altyazısı tekrar ediyordu.
- **Müzik (2026-12-02):** `tools/synth/muzik.dart` iki döngü üretir: `assets/audio/muzik_menu.wav` (108 BPM, pedal + arpej) ve `muzik_oyun.wav` (124 BPM, sade, kalabalığın altında). La minör, Am–F–C–G. Çalma `Sound.setMusic` (menü açılınca menü müziği, oyunda oyun müziği, sessiz modda kapalı); tarayıcı ilk dokunuşta izin verir (`Sound.unlock`). Müzik kulakla doğrulanmadı.
- **İlk açılış rehberi:** `InkickGame.tutorialActive` (ilk açılışta, kayıt `ogreticiBitti`): topun üstünde nabız halkası, kaleye doğru çizilen ışıklı eğri ve parmak, "ÇİZ VE BIRAK" plakası; ilk atışta "İŞTE BU KADAR!". `?ogretici=1` ile zorlanır. Akıllı ipucu: üst üste iki kez baraj ya da kaleciden dönerse kısa öneri (`_hintAfterMiss`).
- **Günün Trolü, başarılar, profil:** `Tower.dailySetup(gün, bölüm)` her gün herkese aynı 6 bölüm (5 şakalı + boss; internetsiz). Menüde "GÜNÜN TROLÜ" karosu, seri `dailyStreak`. 19 başarı (`lib/game/achievements.dart`), açılınca bildirim; PROFİL sayfası istatistik ve başarıları gösterir. Test modunda, turda ve bot oynarken başarı/istatistik kaydedilmez.

## Yeni şakalar ve ikinci tur (aşama 6)

- **Eklenen 5 şaka:** ıslak top (19), yatık kamera (21), ayna ekran (22), dev baraj (23), iki top (24). Her biri tanıtım bölümünde tek başına gelir (`Tower.prankIntro`); 26. bölümden sonra karışır, 36+ üç şaka getirir (`Tower._pick`: en çok bir zor, en çok bir görüntü şakası, dev+mini ve ıslak+ters birleşmez).
- **Görüntü şakaları (ayna, yatık):** `InkickGame.applyZoom` dünya çizimine dönüşümü ekler (arayüz hariç). Dokunuş `unview()` ile ters çevrilir, kıvılcımlar `zoomed()` içinde `_viewed()` ile döner. Menü açıkken uygulanmaz.
- **Islak top:** `ShotFitter.aimAt` içinde falso 0,25, hız 0,9 ile çarpılır (bot da aynı yolu kullanır).
- **Dev baraj:** `FreeKickSetup.wallScale` / `wallSpacing`; kemikler `buildHuman(height * ölçek)` ve kalça yüksekliği ölçekle kurulur, çarpışma kemiklerden gelir.
- **İki top:** `FreeKickSetup.goalsNeeded`; oyunda `levelGoals`. İlk gol hak harcamaz. HUD etiketi "İKİ TOP · 1/2".
- **Denge botu (orta düzey, atış başına gol):** bölüm 19 %42, 21 %37, 22 %41, 23 %30, 24 %40; bot ayna/yatık dokunuşu ve iki golü modellemez, bu yüzden o satırlar iyimserdir. Elle denenmeli.
- Ekran turu: `?tur=1&boy=390x844&yeni=1` yalnızca yeni şakaları gezer (`p_<şaka>_*` görüntüleri).
- Şaka kartı yeni dile geçirildi (koyu panel, altın çizgiler, italik ad).

## Yeni ad, İngilizce ana dil ve Apple taraması (2026-12-02)

- **Ad: Goal Chaos.** Görünen ad her yerde değişti (Info.plist, Android, web, pubspec açıklaması, logo iki satır "GOAL / CHAOS", yükleme ekranı). Dart paket adı `inkick` ve paket kimliği `com.ojfamilia.inkick` bilerek değişmedi.
- **Ana dil İngilizce.** Oyun içi bütün metinler İngilizceye çevrildi. Sözlük: Trol Modu → Chaos Mode, Günün Trolü → Daily Chaos, Trol Rehberi → Chaos Guide, şaka → twist, bölüm → level, test menüsü → Level Select, emeği geçenler → Credits. Görünür metinde "tower/floor" geçmez.
- Kod içi tanımlayıcılar (`floor`, `Tower`, `Prank`, başarı kimlikleri) ve yorumlar Türkçe/eski adlarıyla kaldı; kullanıcıya görünmez.
- `EMEGI_GECENLER.md` → `CREDITS.md` (İngilizce; ekran "## Credits text" bölümünü okur).
- Simge ve açılış görüntüsü: `flutter test tools/make_icons_test.dart` sonra `dart tools/strip_alpha.dart`.
- Apple taraması: `APPLE_INCELEME_RAPORU.md`.
