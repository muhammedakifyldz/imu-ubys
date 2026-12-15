import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Giriş ekranındaki görsellerin yerleri. Dosyaları bu adlarla
/// `assets/images/` klasörüne koymak yeterlidir (bkz. assets/images/BENI_OKU.txt).
/// Dosya yoksa ekran çizimle hazırlanmış yedek görünümü kullanır.
class LoginImages {
  static const logo = 'assets/images/okul_logo.png';
  static const library = 'assets/images/kutuphane.jpg';
}

/// Kurumsal lacivert (mevcut ÜBYS rengi).
const _navy = Color(0xFF003B5C);
const _teal = Color(0xFF007799);

/// Giriş ekranı arka planı: üstte kütüphane fotoğrafı, alttan yukarı doğru
/// saydamlaşarak fotoğrafa karışan, üst kenarı dalgalı mavi alan.
class LoginBackground extends StatelessWidget {
  const LoginBackground({super.key, required this.dark});

  final bool dark;

  /// Fotoğrafın yüksekliği (ekran yüksekliğine göre).
  static double photoHeight(double screenHeight) =>
      (screenHeight * 0.52).clamp(300.0, 520.0);

  @override
  Widget build(BuildContext context) {
    final base = dark ? const Color(0xFF001E30) : _navy;
    return LayoutBuilder(
      builder: (context, c) {
        final h = c.maxHeight;
        // Dalga yüksekliği ekran genişliğiyle büyür (geniş ekranda düz görünmesin).
        final amp = (c.maxWidth * 0.045).clamp(18.0, 46.0);
        final photoH = photoHeight(h);
        // Dalganın tepe çizgisi fotoğrafın alt kısmına biner.
        final waveTop = photoH * 0.90;
        // Gradyan duraklarını, fotoğrafın bittiği yerde mavinin tamamen
        // örtücü olacağı şekilde hesapla.
        final span = (h - waveTop).clamp(1.0, double.infinity);
        final photoEnd = ((photoH - waveTop) / span).clamp(0.05, 0.95);
        return Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(color: base),
            // 1) Kütüphane fotoğrafı (yoksa çizim). Üst kısmı olduğu gibi
            //    görünür; aşağı indikçe saydamlaşır ve arkadaki koyu laciverte
            //    karışır (ShaderMask, dstIn: maskenin saydam yeri resmi siler).
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: photoH,
              child: ShaderMask(
                blendMode: BlendMode.dstIn,
                shaderCallback: (rect) => const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Colors.white, Colors.white, Colors.transparent],
                  stops: [0, 0.6, 1],
                ).createShader(rect),
                child: Image.asset(
                  LoginImages.library,
                  fit: BoxFit.cover,
                  alignment: const Alignment(0.05, 0.4),
                  errorBuilder: (_, _, _) =>
                      const CustomPaint(painter: _LibraryPainter()),
                ),
              ),
            ),
            // Fotoğrafın alt yarısı koyulaşarak maviye bağlanır
            // (üst yarıya dokunulmaz).
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: photoH,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.transparent,
                      Colors.transparent,
                      const Color(0xFF00101C).withValues(alpha: 0.35),
                      base.withValues(alpha: 0.85),
                    ],
                    stops: const [0, 0.55, 0.8, 1],
                  ),
                ),
              ),
            ),
            // 2) Arka dalga: açık mavi, biraz daha yukarıda (derinlik için).
            ClipPath(
              clipper: _WaveClipper(
                top: waveTop - amp,
                amplitude: amp * 0.85,
                shift: 0.18,
              ),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.bottomCenter,
                    end: Alignment.topCenter,
                    colors: [
                      _teal.withValues(alpha: 0.9),
                      _teal.withValues(alpha: 0.25),
                      _teal.withValues(alpha: 0.0),
                    ],
                    stops: [0, 1 - photoEnd, 1],
                  ),
                ),
              ),
            ),
            // 3) Ana mavi alan: alttan tam renk, yukarı doğru saydamlaşır.
            ClipPath(
              clipper: _WaveClipper(top: waveTop, amplitude: amp),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.bottomCenter,
                    end: Alignment.topCenter,
                    colors: [
                      base,
                      base,
                      base.withValues(alpha: 0.88),
                      base.withValues(alpha: 0.25),
                    ],
                    stops: [0, 1 - photoEnd, 1 - photoEnd * 0.35, 1],
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Üst kenarı yumuşak dalgalı alan.
class _WaveClipper extends CustomClipper<Path> {
  const _WaveClipper({
    required this.top,
    required this.amplitude,
    this.shift = 0,
  });

  final double top;
  final double amplitude;
  final double shift;

  @override
  Path getClip(Size size) {
    final w = size.width;
    final a = amplitude;
    final s = shift * w;
    return Path()
      ..moveTo(0, top + a * 0.6)
      ..cubicTo(
        w * 0.28 + s,
        top - a,
        w * 0.58 - s,
        top + a * 1.3,
        w,
        top - a * 0.2,
      )
      ..lineTo(w, size.height)
      ..lineTo(0, size.height)
      ..close();
  }

  @override
  bool shouldReclip(_WaveClipper old) =>
      old.top != top || old.amplitude != amplitude || old.shift != shift;
}

/// Fotoğraf eklenmemişse kullanılan yedek görsel: kitap rafları silueti.
class _LibraryPainter extends CustomPainter {
  const _LibraryPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF0B2A3C), Color(0xFF1F4D63), Color(0xFF6E8A8F)],
        ).createShader(rect),
    );
    // Pencere ışığı.
    canvas.drawCircle(
      Offset(size.width * 0.72, size.height * 0.18),
      size.height * 0.35,
      Paint()
        ..shader =
            RadialGradient(
              colors: [
                const Color(0xFFFFE6B0).withValues(alpha: 0.35),
                const Color(0xFFFFE6B0).withValues(alpha: 0),
              ],
            ).createShader(
              Rect.fromCircle(
                center: Offset(size.width * 0.72, size.height * 0.18),
                radius: size.height * 0.35,
              ),
            ),
    );
    // Raflar ve kitap sırtları (sabit tohumlu rastgele: her çizimde aynı).
    final rnd = math.Random(7);
    const spines = [
      Color(0xFF8C5A3C),
      Color(0xFF3E6B8A),
      Color(0xFFB08D57),
      Color(0xFF5E7D5A),
      Color(0xFF7A3E48),
      Color(0xFFD9C7A3),
      Color(0xFF2F4858),
    ];
    final shelfH = size.height / 4.2;
    for (var row = 0; row < 4; row++) {
      final baseY = shelfH * (row + 1) + 6;
      var x = 0.0;
      while (x < size.width) {
        final bw = 7 + rnd.nextDouble() * 11;
        final bh = shelfH * (0.55 + rnd.nextDouble() * 0.35);
        final c = spines[rnd.nextInt(spines.length)];
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(x, baseY - bh, bw - 1.5, bh),
            const Radius.circular(1.5),
          ),
          Paint()..color = c.withValues(alpha: 0.55),
        );
        x += bw + (rnd.nextInt(9) == 0 ? 14 : 0);
      }
      canvas.drawRect(
        Rect.fromLTWH(0, baseY, size.width, 5),
        Paint()..color = const Color(0xFF3B2A20).withValues(alpha: 0.7),
      );
    }
  }

  @override
  bool shouldRepaint(_LibraryPainter old) => false;
}

/// Okul logosu: dosya yoksa uygulamanın kendi simgesi.
class SchoolLogo extends StatelessWidget {
  const SchoolLogo({super.key, this.size = 84, required this.fallback});

  final double size;
  final Widget fallback;

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      LoginImages.logo,
      height: size * 0.76,
      fit: BoxFit.contain,
      semanticLabel: 'Okul logosu',
      // Logo her fotoğrafın üstünde okunsun diye beyaz bir kartın içinde.
      frameBuilder: (context, child, frame, _) => Container(
        padding: EdgeInsets.all(size * 0.12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(size * 0.26),
          boxShadow: const [
            BoxShadow(
              color: Colors.black38,
              blurRadius: 16,
              offset: Offset(0, 6),
            ),
          ],
        ),
        child: child,
      ),
      errorBuilder: (_, _, _) => fallback,
    );
  }
}
