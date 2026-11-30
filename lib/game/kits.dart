import 'dart:ui';

/// Bir takımın forma renkleri. Arma, logo ya da desen yok; yalnızca renkler.
class Kit {
  final Color shirt;
  final Color shorts;
  final Color socks;
  const Kit(this.shirt, this.shorts, this.socks);

  /// Yaka, kol ve çorap şeritlerinin rengi: açık formada koyu, koyu formada beyaz.
  Color get trim => shirt.computeLuminance() > 0.55 ? const Color(0xFF1E2A44) : const Color(0xFFFFFFFF);

  /// Deneme sahnesindeki rakip formaları (sezon modunda bayrak renklerinden gelecek).
  static const List<Kit> samples = [
    Kit(Color(0xFFE53935), Color(0xFFFFFFFF), Color(0xFFE53935)),
    Kit(Color(0xFF1E5BD8), Color(0xFFFFFFFF), Color(0xFF1E5BD8)),
    Kit(Color(0xFFFFD23F), Color(0xFF1E3A8A), Color(0xFFFFD23F)),
    Kit(Color(0xFFFFFFFF), Color(0xFF111827), Color(0xFFFFFFFF)),
    Kit(Color(0xFF16A34A), Color(0xFFFFFFFF), Color(0xFF16A34A)),
    Kit(Color(0xFFFF7A1A), Color(0xFF111827), Color(0xFFFF7A1A)),
  ];

  /// Bizim takımın forması (şutçu). Sezon modunda seçilen ülkenin renklerine döner.
  static const home = Kit(Color(0xFF14B8A6), Color(0xFF0F172A), Color(0xFF14B8A6));

  /// Kalecinin forması: sahada her takımdan ayrılan parlak renk.
  static const keeper = Kit(Color(0xFFC6F432), Color(0xFF1B1B1B), Color(0xFFC6F432));
}

Color shade(Color c, double amount) {
  // amount < 0 koyulaştırır, > 0 açar.
  final t = amount.abs();
  final target = amount < 0 ? const Color(0xFF000000) : const Color(0xFFFFFFFF);
  return Color.lerp(c, target, t)!;
}
