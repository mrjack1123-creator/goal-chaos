/// Başarılar: koşulları oyun içinde (`InkickGame`) denetlenir, burada yalnızca adları ve açıklamaları durur.
class Achievement {
  final String id, title, desc;
  const Achievement(this.id, this.title, this.desc);
}

const achievementList = <Achievement>[
  Achievement('ilk_gol', 'İLK GOL', 'İlk golünü at.'),
  Achievement('doksan', 'DOKSAN', 'Üst köşeye (doksan) gol at.'),
  Achievement('direk', 'DİREĞİN DOSTU', 'Direkten dönüp içeri giren bir gol at.'),
  Achievement('seri3', 'COŞKU', 'Üst üste 3 gol at.'),
  Achievement('seri5', 'ALEV ALDI', 'Üst üste 5 gol at.'),
  Achievement('gol50', 'GOL MAKİNESİ', 'Toplam 50 gol at.'),
  Achievement('gol100', 'EFSANE', 'Toplam 100 gol at.'),
  Achievement('bolum5', 'ISINDIK', '5. bölüme ulaş.'),
  Achievement('bolum10', 'YOL ALIYORUZ', '10. bölüme ulaş.'),
  Achievement('bolum20', 'USTA', '20. bölüme ulaş.'),
  Achievement('bolum25', 'SON SINAV', '25. bölüme ulaş.'),
  Achievement('boss_zurafa', 'ZÜRAFA AVCISI', 'Zürafa boss\'unu yen.'),
  Achievement('boss_kertenkele', 'KERTENKELE AVCISI', 'Kertenkele adamlar boss\'unu yen.'),
  Achievement('boss_timsah', 'TİMSAH AVCISI', 'Timsah boss\'unu yen.'),
  Achievement('boss_ayi', 'AYI AVCISI', 'Ayı boss\'unu yen.'),
  Achievement('boss_trol', 'TROL AVCISI', 'Trol boss\'unu yen.'),
  Achievement('gunluk_ilk', 'GÜNÜN TROLÜ', 'Günün Trolü\'nü ilk kez oyna.'),
  Achievement('gunluk_tam', 'GÜN TAMAM', 'Günün Trolü\'nün bütün bölümlerini geç.'),
  Achievement('gunluk_seri3', 'ALIŞKANLIK', 'Üst üste 3 gün Günün Trolü\'nü oyna.'),
];

/// Boss katına (5, 10, 15, 20, 25) karşılık gelen başarı.
const bossAchievement = <int, String>{
  5: 'boss_zurafa',
  10: 'boss_kertenkele',
  15: 'boss_timsah',
  20: 'boss_ayi',
  25: 'boss_trol',
};
