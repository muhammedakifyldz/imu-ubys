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

/// Giriş ekranı arka planı: üstte kütüphane fotoğrafı; aşağı indikçe yavaş
/// yavaş saydamlaşıp maviye döner, en altta en koyu lacivert olur.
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
        // Kavisli katmanın tepe çizgisi fotoğrafın alt kısmındadır.
        final waveTop = photoH * 0.70;
        // Katmanın gradyanı tüm ekran yüksekliğine göre ölçülür.
        final waveFrom = ((waveTop - amp * 1.3) / h).clamp(0.0, 1.0);
        final waveTo = (photoH / h).clamp(waveFrom + 0.01, 1.0);
        return Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(color: base),
            // 1) Kütüphane fotoğrafı (yoksa çizim). Üst kısmı olduğu gibi
            //    görünür; ortadan itibaren yavaş yavaş saydamlaşır ve arkadaki
            //    laciverte karışır (ShaderMask, dstIn: maskenin saydam yeri
            //    resmi siler).
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: photoH,
              child: ShaderMask(
                blendMode: BlendMode.dstIn,
                shaderCallback: (rect) => _easedGradient(
                  Colors.white,
                  from: 0.35,
                  to: 1.0,
                  startAlpha: 1,
                  endAlpha: 0,
                ).createShader(rect),
                child: Image.asset(
                  LoginImages.library,
                  fit: BoxFit.cover,
                  alignment: const Alignment(-0.45, -0.7),
                  errorBuilder: (_, _, _) =>
                      const CustomPaint(painter: _LibraryPainter()),
                ),
              ),
            ),
            // 2) Mavi örtü: fotoğrafın üstünde hiç yok, aşağı indikçe yavaş
            //    yavaş artar ve fotoğrafın bittiği yerde tam lacivert olur.
            //    Siyah değil mavi kullanılır; fotoğraf maviye "döner".
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: photoH,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: _easedGradient(base, from: 0.12, to: 1.0),
                ),
              ),
            ),
            // 3) Kavisli geçiş: üst kenarı tamamen saydam olduğu için çizgi
            //    gibi görünmez; geçişe yalnızca hafif dalgalı bir biçim verir.
            ClipPath(
              clipper: _WaveClipper(top: waveTop, amplitude: amp),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: _easedGradient(
                    base,
                    from: waveFrom,
                    to: waveTo,
                    peakAlpha: 0.45,
                  ),
                ),
              ),
            ),
            // 4) En alt en koyu: lacivert aşağı doğru biraz daha koyulaşır.
            Positioned(
              top: photoH,
              left: 0,
              right: 0,
              bottom: 0,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      base,
                      Color.lerp(base, Colors.black, dark ? 0.15 : 0.28)!,
                    ],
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

/// Yukarıdan aşağıya yumuşak (S eğrili) saydamlık geçişi. [from]–[to]
/// aralığında renk [startAlpha]'dan [endAlpha]'ya çıkar; çok sayıda ara
/// durakla bant/çizgi oluşmaz. [peakAlpha] verilirse ortada en yüksek olur
/// (kavisli katman için: üstte ve fotoğraf bittikten sonra görünmez).
LinearGradient _easedGradient(
  Color color, {
  required double from,
  required double to,
  double startAlpha = 0,
  double endAlpha = 1,
  double? peakAlpha,
}) {
  const steps = 16;
  final colors = <Color>[];
  final stops = <double>[];
  if (from > 0) {
    colors.add(color.withValues(alpha: peakAlpha == null ? startAlpha : 0));
    stops.add(0);
  }
  for (var i = 0; i <= steps; i++) {
    final t = i / steps;
    final e = t * t * (3 - 2 * t); // smoothstep
    final a = peakAlpha == null
        ? startAlpha + (endAlpha - startAlpha) * e
        : peakAlpha * math.sin(math.pi * e);
    colors.add(color.withValues(alpha: a.clamp(0.0, 1.0)));
    stops.add(from + (to - from) * t);
  }
  return LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: colors,
    stops: stops,
  );
}

/// Üst kenarı yumuşak dalgalı alan.
class _WaveClipper extends CustomClipper<Path> {
  const _WaveClipper({
    required this.top,
    required this.amplitude,
  });

  final double top;
  final double amplitude;

  @override
  Path getClip(Size size) {
    final w = size.width;
    final a = amplitude;
    return Path()
      ..moveTo(0, top + a * 0.6)
      ..cubicTo(
        w * 0.28,
        top - a,
        w * 0.58,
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
      old.top != top || old.amplitude != amplitude;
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
