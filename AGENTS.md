# AGENTS.md

**Bu klasör korunacak kaynak koddur. Silinmez, taşınmaz, temizlenmez.**
(This folder is protected source code. Do not delete, move or "clean up" it.)

Disk temizliği yapan ya da başka bir iş yapan ajanlar bu klasöre ve içindeki dosyalara dokunmamalıdır.

- Proje: Inkick (Flutter + Flame frikik oyunu)
- Tasarım: `tasarim.md`

| Yol | Ne var |
|---|---|
| `lib/` | Oyun kodu (Dart). `lib/game/`: Flame sahnesi ve çizim yardımcıları |
| `test/` | Birim testleri |
| `ios/`, `android/`, `web/` | Platform dosyaları. `ios/Runner/PrivacyInfo.xcprivacy` gizlilik bildirimi |
| `.github/workflows/` | CI iş akışları |
- Gizli değerler (.p8, API anahtarları) bu klasöre asla yazılmaz. Yalnızca GitHub Secrets'ta tutulur.
