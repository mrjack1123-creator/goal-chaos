# Apple inceleme taraması (2026-12-02)

Kapsam: bütün Dart kodu, iOS/Android/web yapılandırması, varlıklar (model, ses, yazı tipi, simge), lisanslar, git geçmişi.
Bu rapor yalnızca tarama sonucudur; mağaza gönderimi, sürüm açma ve inceleme gönderimi yapılmadı (kullanıcının "evet"i gerekir).

## Bulunan ve düzeltilen sorunlar

| # | Sorun | Neden reddedilir | Düzeltme |
|---|---|---|---|
| 1 | **Uygulama simgesi Flutter'ın hazır (placeholder) simgesiydi**; açılış görüntüsü de Flutter logosuydu | Hazır/placeholder simge: tamamlanmamış uygulama (Guideline 2.1 / 2.3) | Oyunun kendi top + şimşek simgesi kodla üretildi (`tools/make_icons_test.dart`), 15 iOS boyutu + açılış görüntüsü + web/Android simgeleri yenilendi |
| 2 | iOS simgelerinde alfa (saydamlık) kanalı riski | App Store Connect saydam 1024 simgeyi reddeder | `tools/strip_alpha.dart` ile 15 simgenin hepsi RGB (alfasız) yapıldı, doğrulandı |
| 3 | Menüde "TEST MENÜSÜ" yazısı, içinde "BOT OYNASIN" | "Test/beta" görünümü (Guideline 2.2); hata ayıklama aracı | Menü **LEVEL SELECT** oldu; bot düğmesi yalnızca geliştirme ve web sürümlerinde görünür, mağaza sürümünde yok |
| 4 | Kullanılmayan `url_launcher` bağımlılığı | Gereksiz eklenti = gereksiz inceleme yüzeyi | Kaldırıldı |
| 5 | Uygulama adı ve dili Türkçe/Inkick | Yeni ad ve ana dil İngilizce | Ad **Goal Chaos** (Info.plist, Android, web, pubspec, logo, yükleme ekranı); bütün oyun içi metinler İngilizce |
| 6 | Açılış ekranı zemini eski yeşil | Tutarlılık | Koyu lacivert (oyunun yükleme ekranıyla aynı) |

## Temiz çıkanlar (sorun yok)

- **Gizli değer:** Bütün git geçmişinde (43 commit) özel anahtar, `.p8`, `.p12`, `.pem`, `.env`, `google-services`, keystore, token kalıbı **yok**.
- **Ağ / izleme / reklam:** Kodda ağ isteği, analitik, reklam, izleme, giriş, ödeme, uygulama içi satın alma **yok**. (`lib/dev/` yalnızca web geliştirme turu içindir; iOS'ta boş stub derlenir.) Gizlilik bildirimi (`PrivacyInfo.xcprivacy`): izleme yok, toplanan veri yok, UserDefaults nedeni CA92.1; dosya Xcode hedefinde kayıtlı.
- **İzin metinleri:** Hiçbir hassas izin (kamera, mikrofon, konum, fotoğraf, izleme) istenmiyor, Info.plist'te gerek yok.
- **Şifreleme beyanı:** `ITSAppUsesNonExemptEncryption = false` ayarlı.
- **Cihaz:** Yalnızca iPhone (TARGETED_DEVICE_FAMILY = 1), dikey, iOS 15+.
- **Lisanslar:** Üç boyutlu modeller CC0 ve CC BY 4.0 (ticari kullanıma açık); yapımcı adları oyun içi CREDITS ekranında; hiçbiri NC (ticari olmayan) ya da ND değil. Barlow yazı tipi OFL, lisans metni `assets/fonts/` içinde. Sesler ve müzik kodla üretildi.
- **Fikri mülkiyet:** Formalarda arma, logo, sponsor, marka yok (yalnızca renk); gerçek takım, oyuncu, lig adı yok; kodda üçüncü taraf marka adı geçmiyor.
- **İçerik / yaş derecesi:** Şiddet, kan, kumar, korku, kullanıcı içeriği, sohbet yok; büyük olasılıkla 4+.
- **Veri silme:** "RESET PROGRESS" ile yerel ilerleme silinebilir; veriler yalnızca cihazda.
- **Ölü kod:** `lib/deneme/` hiçbir yerden içe aktarılmıyor, uygulamaya girmez.

## Açık riskler ve senin yapacakların (kodla çözülemez)

1. **Uygulama adı benzersizliği:** "Goal Chaos" adı App Store Connect'te alınmış olabilir; hızlı aramada birebir bulunmadı ama kesin sonuç yalnızca App Store Connect'te çıkar. Alınmışsa mağaza adı "Goal Chaos: Free Kick Game" gibi uzatılabilir (ekrandaki ad aynı kalır).
2. **Paket kimliği** `com.nextwavesoccer.goalchaos` olarak duruyor (kullanıcıya görünmez). App Store Connect'te bu kimlikle kayıt açıldıysa değiştirmek yeni kayıt demektir; bilerek dokunulmadı.
3. **Gizlilik politikası adresi (URL)** ve **destek adresi** zorunlu (veri toplamasa bile). Henüz yok.
4. **Mağaza ekran görüntüleri**, açıklama, anahtar sözcükler, yaş derecesi anketi ve "Uygulama Gizliliği" formu (veri toplanmıyor) doldurulacak.
5. **Xcode sürümü:** Mağazaya yükleme için güncel Xcode/iOS SDK şartı var. Depoda iOS derleme iş akışı henüz yok (yalnızca Linux CI); kurulduğunda güncel Xcode'lu macOS koşucusu seçilmeli.
6. **Gerçek cihaz testi yapılmadı:** Oyun Flutter GPU ve flutter_scene kullanıyor (iOS'ta Metal/Impeller gerekir). İncelemeciler gerçek iPhone'da açar; çökme, bellek ve kare hızı en az bir gerçek iPhone'da denenmeden gönderilmemeli. Bu, reddin en olası teknik nedenidir.
7. **audioplayers_darwin 6.5.0** kendi gizlilik bildirimini taşımıyor; bildiğim kadarıyla "gerekçe gerektiren API" kullanmıyor, gönderimde uyarı gelirse eklenir.
8. **Simge** kodla üretilmiş sade bir tasarım; istersen sonra bir tasarımcıyla değiştirilir (tek komutla yenilenir).
