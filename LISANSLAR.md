# Lisanslar

Inkick'te kullanılan, bu projede yazılmamış her şey ve lisansı.

## 3B modeller

| Ne | Kaynak | Lisans |
|---|---|---|
| Oyuncu vücudu (erkek temel karakter), ten dokuları | Quaternius, "Universal Base Characters" (Standard) | CC0 1.0 (kamu malı) |
| Saç ve sakal modelleri, saç dokuları | Quaternius, "Universal Base Characters" (Standard), Hairstyles | CC0 1.0 (kamu malı) |
| Zürafa (`assets/models/animals/giraffe.glb`) | "Giraffe", BlueMesh, Sketchfab: https://sketchfab.com/3d-models/giraffe-522c042aad9f4348a74c2985ec3f99f9 | CC BY 4.0 (**atıf zorunlu**) |
| Ayı (`assets/models/animals/bear.glb`) | "Realistic Animated Bear 3D Model", WildMesh 3D, Sketchfab: https://sketchfab.com/3d-models/realistic-animated-bear-3d-model-bffc3c87d2d148ff8533e1cc8a11c9f1 | CC BY 4.0 (**atıf zorunlu**) |
| Trol (`assets/models/animals/troll.glb`) | "Troll", SJunior3d, Sketchfab: https://sketchfab.com/3d-models/troll-bceb1cb47186457c8571a23e6aff1b8e | CC BY 4.0 (**atıf zorunlu**) |
| Timsah (`assets/models/animals/alligator.glb`) | "Alligator walking upright", Jungle Jim, Sketchfab: https://sketchfab.com/3d-models/alligator-walking-upright-c23101cf5b3349668ef320e94e041b4d | CC BY 4.0 (**atıf zorunlu**) |
| Kertenkele adam (`assets/models/animals/lizardman.glb`) | "Lizardman gameready free", pashtetuser, Sketchfab: https://sketchfab.com/3d-models/lizardman-gameready-free-f88c7d0371d34cd9bbacecb52605279a | CC BY 4.0 (**atıf zorunlu**) |

Ayı ve kertenkele adamın malzemeleri `tools/glbfix.dart` ile flutter_scene'in okuyabildiği
biçime çevrildi (görünüş değişmedi). Trolün sopası ve kertenkele adamın kılıcı modelden kaldırıldı; ayı, zürafa ve trolün duruşu kendi animasyonlarından alındı (`tools/glbpose.dart`). Özgün dosyalar `C:\Users\gg\inkick-kaynaklar\hayvanlar\sketchfab\` içinde.

CC0 atıf istemez; yine de teşekkür olarak burada yazıyoruz. **CC BY** modellerde yapımcının adı
oyunda da (ör. "Emeği geçenler" ekranı) ve mağaza açıklamasında görünmelidir. Forma, şort, çorap ve
krampon boyaması (`assets/models/player_male_kitmask.bin`) bu projede
`tools/kitmask.dart` ile üretildi.

## Bu projede kodla üretilenler

- Sesler: `tools/synth/` ile sentezlendi.
- Saha, stadyum, seyirci, kale, file, toplar, zürafa ve efektler: kodla çizilir.

## Yazılım paketleri

| Paket | Lisans |
|---|---|
| Flutter | BSD-3-Clause |
| Flame, flame_audio | MIT |
| flutter_scene | MIT |
| vector_math | BSD-3-Clause |
| shared_preferences | BSD-3-Clause |

## Yazı tipi

| Ne | Kaynak | Lisans |
|---|---|---|
| Barlow Condensed (Medium, SemiBold, ExtraBold Italic), `assets/fonts/` | The Barlow Project Authors, https://github.com/jpt/barlow (Google Fonts üzerinden: https://github.com/google/fonts/tree/main/ofl/barlowcondensed) | SIL Open Font License 1.1 (`assets/fonts/OFL-BarlowCondensed.txt`) |
