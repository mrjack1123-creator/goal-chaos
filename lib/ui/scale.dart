/// Arayüz, 390 px genişlik için tasarlandı. Dar telefonda küçülür, geniş çerçevede büyür:
/// böylece yazılar ve düğmeler her ekranda aynı oranda kalır (taşma olmaz).
const uiDesignWidth = 390.0;

double uiScale(double width) => (width / uiDesignWidth).clamp(0.75, 1.4);
