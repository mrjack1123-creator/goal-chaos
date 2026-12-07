# Apple'a cevap taslağı (Guideline 5.6 reddi)

Gönderilmedi. Onaydan sonra App Store Connect → App Review → Reply to App Review alanına yapıştırılacak.

---

Hello App Review team,

Thank you for the feedback on Goal Chaos (version 1.0).

The "LEVEL SELECT" link on the main menu was a development tool that we accidentally left visible in build 1 (1.0.0). It was never meant to be a hidden or deceptive feature, and the review notes we sent did not mention it. We apologize for the confusion.

We have fixed this in the new build 2 (1.0.0):
- The "LEVEL SELECT" menu and the bot/autoplay control are no longer reachable in the iOS release build. They only exist in development and web builds.
- The App Store screenshots were retaken so they match the app exactly.
- The app has no login, no network use, no in-app purchases, no ads and no tracking. There are no other hidden or undocumented features.

Please review the new build. Thank you for your time.

---

## Doğrulama listesi (gönderimden önce)

- [x] Kodda LEVEL SELECT bağlantısı yalnızca `kDebugMode || kIsWeb` (iPhone release'te görünmez)
- [x] Bot düğmesi yalnızca `kDebugMode || kIsWeb`
- [x] Gizli hareket (uzun basma, çift dokunma, tıklama sayacı) yok
- [x] İnceleme notlarında gizli özelliklerden söz edilmiyor
- [x] Video yalnızca oyun görüntüsü; menü bağlantısı yok
- [x] Mağaza ekran görüntüsü s1 yeniden çekildi (LEVEL SELECT yok)
- [x] pubspec sürüm 1.0.0+2
- [ ] Codemagic build 2 çalıştı ve App Store Connect'te göründü
- [ ] Build 2 TestFlight'ta açılıp menüde LEVEL SELECT olmadığı gözle doğrulandı
- [ ] Yeni s1 ekran görüntüsü App Store Connect'e yüklendi
- [ ] Apple'a cevap yazıldı, yeniden gönderildi (kullanıcı onayıyla)
