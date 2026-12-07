# Goal Chaos — App Review notları ve red riski kontrolü

Bu dosya App Store Connect'te "App Review Information → Notes" alanına yapıştırılabilecek metni ve gönderimden önce kontrol edilecek maddeleri içerir. Gönderim yapılmadı.

## App Review Notes (İngilizce, yapıştırılabilir)

Goal Chaos is a single-player free-kick game. The player draws a curve on the screen with a finger; the ball follows the drawn line. Each level adds a new twist (for example wind, a sliding goal, or a giant ball), and every fifth level has a boss keeper.

- **No login, no account, no sign-up.** No demo account is needed.
- **No network use.** The game works fully offline. It does not collect or transmit any personal data.
- **No in-app purchases, no subscriptions, no ads, no third-party analytics or tracking SDKs.**
- **Third-party assets** (3D models, font, sounds) are licensed for commercial use and credited in the in-game Credits screen (CC BY 4.0 / CC0 / SIL OFL). All sounds and music were generated in code.
- **How to test:** Tap PLAY, then draw a curve from the ball toward the goal and release. A short tutorial appears on the first launch. The DAILY CHAOS mode offers six levels that are the same for everyone each day.
- **Demo video:** A short walkthrough video of the gameplay is attached in the review attachments.
- There are no hidden or undocumented features. (Developer-only tools are not accessible in the iOS release build.)

## Red riski kontrolü (gönderimden önce)

| Risk (Apple kuralı) | Durum | Not |
|---|---|---|
| 2.1 Eksiksizlik: çökme, yer tutucu içerik | Kontrol gerekli | Gerçek iPhone'da TestFlight ile tam akış denenmeli. Web sürümü iPhone'u temsil etmez. |
| 2.1 "Bilgi gerekli" (tam akış videosu, cihazda kayıt) | Hazır | Tanıtım videosu hazır; incelemeci isterse gerçek cihazda kayıt gerekebilir. |
| 2.5.19 Gizli / belgelenmemiş özellikler | Düzeltildi | Level Select ve bot artık yalnızca geliştirme/web sürümünde görünür. |
| 4.2 Minimum işlevsellik | Uygun | Tam bir oyun; 25+ bölüm, bosslar, günlük mod, başarılar. |
| 4.3 Benzerlik / spam | Uygun | Özgün oyun; başka bir oyunun kodu, adı, markası veya görseli kullanılmıyor. |
| 5.1.1 Gizlilik | Eksik | Gizlilik politikası URL'si gerekli (veri toplanmasa bile). Henüz yok. |
| 5.1.1 Hesap silme | Uygun | Hesap yok. |
| 5.1.2 Veri paylaşımı / AI | Uygun | Yapay zekâ veya dış veri gönderimi yok. |
| 5.6 İndirim ekranı, puanlama istemi | Uygun | Puanlama isteği ve ödeme ekranı yok. |
| 2.3 Metadata: ekran görüntüleri oyunu gösterir | Yapılacak | Mağaza ekran görüntüleri gerçek iPhone'dan alınmalı. |
| Dışa aktarım uyumluluğu (şifreleme) | Uygun | `ITSAppUsesNonExemptEncryption = false` ayarlı. |
| Yaş derecesi anketi | Yapılacak | Konum paylaşımı, flört vb. sorulara "hayır". |
| Cihaz desteği | Uygun | Yalnızca iPhone, dikey, iOS 15+. |

## Dikkat: çalışma notu

X'te yapılan araştırmada 2026 için bizimle doğrudan ilgili bir "oyun" red örneği bulunamadı. Bulunan bilgiler çoğunlukla üçüncü taraf blog ve kişisel gönderilerdi; Apple'ın resmi kuralları ve inceleme mesajı her zaman asıl kaynaktır.

## Gönderimden önce yapılacaklar

1. Gizlilik politikası sayfası (basit, "veri toplamıyoruz" metniyle) ve bir URL.
2. Gerçek iPhone'da TestFlight derlemesinde tam akışı kayıt altına almak.
3. Mağaza ekran görüntüleri ve açıklama.
4. Yaş derecesi anketi.
5. Sonra senin "evet"in ile inceleme gönderimi (ben bunu senin onayın olmadan yapmam).
