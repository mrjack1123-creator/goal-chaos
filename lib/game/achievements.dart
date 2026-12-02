/// Achievements: the conditions are checked in the game (`InkickGame`); only names and descriptions live here.
class Achievement {
  final String id, title, desc;
  const Achievement(this.id, this.title, this.desc);
}

const achievementList = <Achievement>[
  Achievement('ilk_gol', 'FIRST GOAL', 'Score your first goal.'),
  Achievement('doksan', 'TOP BINS', 'Score into the top corner.'),
  Achievement('direk', 'POST PAL', 'Score a goal that bounces in off the post.'),
  Achievement('seri3', 'ON A ROLL', 'Score 3 goals in a row.'),
  Achievement('seri5', 'ON FIRE', 'Score 5 goals in a row.'),
  Achievement('gol50', 'GOAL MACHINE', 'Score 50 goals in total.'),
  Achievement('gol100', 'LEGEND', 'Score 100 goals in total.'),
  Achievement('bolum5', 'WARMED UP', 'Reach level 5.'),
  Achievement('bolum10', 'MAKING PROGRESS', 'Reach level 10.'),
  Achievement('bolum20', 'MASTER', 'Reach level 20.'),
  Achievement('bolum25', 'FINAL TEST', 'Reach level 25.'),
  Achievement('boss_zurafa', 'GIRAFFE HUNTER', 'Beat the giraffe boss.'),
  Achievement('boss_kertenkele', 'LIZARD HUNTER', 'Beat the lizard men boss.'),
  Achievement('boss_timsah', 'CROCODILE HUNTER', 'Beat the crocodile boss.'),
  Achievement('boss_ayi', 'BEAR HUNTER', 'Beat the bear boss.'),
  Achievement('boss_trol', 'TROLL HUNTER', 'Beat the troll boss.'),
  Achievement('gunluk_ilk', 'DAILY CHAOS', 'Play Daily Chaos for the first time.'),
  Achievement('gunluk_tam', 'DAY COMPLETE', 'Clear every level of Daily Chaos.'),
  Achievement('gunluk_seri3', 'HABIT', 'Play Daily Chaos 3 days in a row.'),
];

/// Achievement for each boss level (5, 10, 15, 20, 25).
const bossAchievement = <int, String>{
  5: 'boss_zurafa',
  10: 'boss_kertenkele',
  15: 'boss_timsah',
  20: 'boss_ayi',
  25: 'boss_trol',
};
