// Robo'ning ko'zlari: qora ekranda ikkita katta ko'k oval, ichida
// to'lqinsimon gorizontal chiziqlar (eski ekrandagi kabi miltillaydi).
// Hammasi kod bilan chiziladi, rasm ishlatilmaydi.
//
// Mimika "EyePose" orqali: har kayfiyatning o'z shakli bor va ko'z bir
// shakldan ikkinchisiga silliq o'tadi (qovoq tushadi, pastdan yarim oy
// bo'lib kesiladi va h.k.).
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' show ImageFilter;

import 'package:flutter/rendering.dart';

import 'hands.dart';
import 'main.dart' show Mood;

/// Bitta ko'z holati. Hamma qiymatlar silliq aralashadi (lerp).
class EyePose {
  final double sx, sy; // kenglik / balandlik ko'paytmasi
  final double top; // yuqori qovoq: 0 = ochiq, 1 = to'liq yopiq
  final double topTilt; // +: ichki burchak pastroq (jahl), -: tashqi (xafa)
  final double bottom; // pastdan kesish: xursand "^^" yarim oy
  final double tilt; // ko'zning ichkariga qiyaligi (radian)
  final double dy; // pastga siljish (ko'z balandligiga nisbatan)
  final double heart; // 0 = oval, 1 = yurak
  final double glow; // atrofdagi nur kuchi (1 = oddiy)

  const EyePose({
    this.sx = 1,
    this.sy = 1,
    this.top = 0,
    this.topTilt = 0,
    this.bottom = 0,
    this.tilt = 0.14,
    this.dy = 0,
    this.heart = 0,
    this.glow = 1,
  });

  static EyePose lerp(EyePose a, EyePose b, double t) {
    double l(double x, double y) => x + (y - x) * t;
    return EyePose(
      sx: l(a.sx, b.sx),
      sy: l(a.sy, b.sy),
      top: l(a.top, b.top),
      topTilt: l(a.topTilt, b.topTilt),
      bottom: l(a.bottom, b.bottom),
      tilt: l(a.tilt, b.tilt),
      dy: l(a.dy, b.dy),
      heart: l(a.heart, b.heart),
      glow: l(a.glow, b.glow),
    );
  }
}

EyePose poseForMood(Mood m) {
  switch (m) {
    case Mood.neutral:
      return const EyePose();
    case Mood.happy: // pastdan yoy bilan kesilgan: tepaga qaragan yarim oy
      return const EyePose(sy: 1.04, bottom: 0.42, dy: -0.04, glow: 1.45);
    case Mood.sad: // qovoq tushgan, tashqi burchaklar pastda
      return const EyePose(sy: 0.94, top: 0.36, topTilt: -0.75, tilt: 0.02, dy: 0.12);
    case Mood.angry: // qovoq ichkariga qiya tushgan
      return const EyePose(sy: 0.95, top: 0.42, topTilt: 1, tilt: 0.2, glow: 1.6);
    case Mood.sleepy: // yarim yumuq, qovoq botiq
      return const EyePose(sy: 0.95, top: 0.52, tilt: 0.1, dy: 0.1, glow: 0.7);
    case Mood.surprised: // katta, yumaloq
      return const EyePose(sx: 1.1, sy: 1.22, tilt: 0.04, dy: -0.05, glow: 1.25);
    case Mood.love:
      return const EyePose(heart: 1, glow: 1.4);
  }
}

class EyesPainter extends CustomPainter {
  final EyePose pose;
  final double closed; // pirpirash: 0 ochiq, 1 yumuq
  final Offset look; // -1..1
  final Color color;
  final double time; // soniyalar: chiziqlar harakati uchun
  final HandState? hands;
  // Yuz yaqin kelganda ko'zlar biroz kattalashadi ("diqqat"), 1 = oddiy.
  final double focus;
  // Boshi aylanganda (telefon silkitilsa) ko'zlar qarama-qarshi aylanadi, 0..1.
  final double dizzy;

  EyesPainter({
    required this.pose,
    required this.closed,
    required this.look,
    required this.color,
    required this.time,
    this.hands,
    this.focus = 1,
    this.dizzy = 0,
  });

  /// Eyening asosiy o'lchami (kenglik, balandlik) ekranga qarab.
  static Size eyeSize(Size size) {
    final w = min(min(size.width * 0.3, size.height * 0.46 / 0.78), 340.0);
    return Size(w, w * 0.78);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final base = eyeSize(size);
    final hsv = HSVColor.fromColor(color);
    final dark = hsv
        .withHue((hsv.hue + 12) % 360)
        .withSaturation(min(1.0, hsv.saturation + 0.12))
        .withValue(hsv.value * 0.9)
        .toColor();
    final light = hsv
        .withHue((hsv.hue + 350) % 360)
        .withSaturation(hsv.saturation * 0.82)
        .withValue(1)
        .toColor();
    final mid = Color.lerp(dark, light, 0.5)!;
    // Chiziq qadami: ko'z balandligiga ~9 ta chiziq.
    final period = max(6.0, base.height / 9.5);
    final midPaint = Paint()..color = mid;
    final lightPaint = Paint()..color = light;
    // Nur: ko'zning hozirgi shakli atrofida ikki qatlam (keng yumshoq +
    // yaqin, chetdagi xiralikka ulanadigan), ekran yorug'lik chiqarayotgandek. Kayfiyatga qarab kuchayadi.
    final g = pose.glow.clamp(0.0, 2.0);
    final glowWide = Paint()
      ..color = mid.withValues(alpha: (0.55 * g).clamp(0.0, 0.95))
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, base.width * (0.07 + 0.025 * g));
    final glowNear = Paint()
      ..color = mid.withValues(alpha: (0.32 * g).clamp(0.0, 0.7))
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, base.width * 0.045);
    final fill = Paint()..color = dark;

    // Bir oz miltillash (eski ekran kabi).
    final flicker = 0.96 + 0.04 * sin(time * 23) * sin(time * 7.3);

    for (final side in [-1, 1]) {
      // Qayerga qarayotgan bo'lsa, o'sha tomondagi ko'z biroz kattaroq.
      final persp = 1 + 0.06 * look.dx * side;
      final w = base.width * pose.sx * persp * focus;
      final h = base.height * pose.sy * persp * focus;
      // Bosh aylanishi: har ko'z o'z doirasida, ikkalasi qarama-qarshi aylanadi.
      final spin = time * 9 * side + (side > 0 ? pi : 0);
      final dz = Offset(cos(spin), sin(spin)) * (base.width * 0.13 * dizzy);
      final center = Offset(
        size.width / 2 + side * base.width * 0.68 + look.dx * base.width * 0.3,
        size.height * 0.45 + look.dy * base.height * 0.25 + pose.dy * base.height,
      ) + dz;
      // Chap ko'z soat yo'nalishida, o'ng ko'z teskari: ichki uchlari pastroq.
      final angle = -side * pose.tilt + dizzy * 0.35 * sin(time * 7 + side);
      final squash = max(0.05, 1 - closed * 0.92);

      Path local;
      if (pose.heart > 0.5) {
        final pulse = 1 + 0.06 * sin(time * 7);
        local = _heart(w * 0.62 * (pose.heart * 2 - 1) * pulse);
      } else {
        local = _eyeShape(w * (1 - pose.heart * 2), h * (1 - pose.heart * 2), side);
      }
      final m = Float64List.fromList([
        cos(angle), sin(angle), 0, 0, //
        -sin(angle) * squash, cos(angle) * squash, 0, 0, //
        0, 0, 1, 0, //
        center.dx, center.dy, 0, 1,
      ]);
      final eye = local.transform(m);
      final b = eye.getBounds();
      if (b.isEmpty) continue;

      canvas.drawPath(eye, glowWide);
      canvas.drawPath(eye, glowNear);
      // Ko'z alohida qatlamda chiziladi, kesish (clip) yo'q: chiziqlar shakldan
      // kengroq chiziladi, keyin shaklning xiralashtirilgan nusxasi niqob
      // (dstIn) sifatida qo'yiladi. Niqob avval `soft*0.9` ga ichkariga
      // qisqartiriladi, so'ng xiralanadi: markaz to'liq, chegarada deyarli 0,
      // ya'ni ko'zda umuman aniq chiziq qolmaydi. Xiralik ko'zning hozirgi
      // shaklini kuzatadi (yarim oy, yurak, pirpirash chizig'i).
      final soft = min(base.width * 0.09, b.shortestSide * 0.16);
      final area = b.inflate(soft * 3 + 4);
      canvas.saveLayer(area, Paint());
      canvas.save();
      canvas.clipRect(b.inflate(soft + 2));
      canvas.drawRect(area, fill);
      // To'lqinsimon gorizontal chiziqlar: har bir chiziq o'rtasi och,
      // chetlari o'rtacha rang. Chiziqlar asta pastga oqadi va to'lqinlanadi.
      canvas.translate(center.dx, center.dy);
      canvas.rotate(angle * 0.6);
      final r = max(b.width, b.height) * 0.6 + period + soft * 2;
      final drift = (time * period * 0.55) % period;
      final step = max(1.5, period * 0.22);
      double wave(double x, double y) =>
          period * 0.07 * sin(x / (period * 1.05) * 2 * pi + time * 4 + y * 0.9) +
          period * 0.04 * sin(x / (period * 3.1) * 2 * pi - time * 1.6);
      for (double y0 = -r - period + drift; y0 < r; y0 += period) {
        canvas.drawPath(_band(y0, period * 0.62, -r, r, step, wave), midPaint);
        canvas.drawPath(
            _band(y0 + period * 0.14, period * 0.34, -r, r, step, wave), lightPaint);
      }
      canvas.restore();
      if (flicker < 1) {
        canvas.drawRect(
            area, Paint()..color = const Color(0xFF000000).withValues(alpha: 1 - flicker));
      }
      // Niqob: shakl, ichkariga qisqartirilgan, keyin xiralangan.
      final sigma = max(0.6, soft * 0.55);
      canvas.saveLayer(
          area,
          Paint()
            ..blendMode = BlendMode.dstIn
            ..imageFilter = ImageFilter.blur(sigmaX: sigma, sigmaY: sigma));
      canvas.drawPath(eye, Paint()..color = const Color(0xFFFFFFFF));
      if (soft > 0.5) {
        canvas.drawPath(
            eye,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = soft * 1.8
              ..blendMode = BlendMode.clear);
      }
      canvas.restore();
      canvas.restore();
    }
    // Qo'llar ko'zlardan keyin: "ko'zini yopish" ishlashi uchun.
    if (hands != null) paintHands(canvas, size, hands!, color);
  }

  // y0 dan qalinligi th bo'lgan to'lqinli chiziq.
  Path _band(double y0, double th, double x0, double x1, double step,
      double Function(double, double) wave) {
    final p = Path()..moveTo(x0, y0 + wave(x0, y0));
    for (double x = x0 + step; x <= x1 + step; x += step) {
      p.lineTo(x, y0 + wave(x, y0));
    }
    for (double x = x1 + step; x >= x0; x -= step) {
      p.lineTo(x, y0 + th + wave(x, y0));
    }
    return p..close();
  }

  // Markazi (0,0) bo'lgan oval, qovoqlar bilan kesilgan.
  Path _eyeShape(double w, double h, int side) {
    final rect = Rect.fromCenter(center: Offset.zero, width: w, height: h);
    Path eye = Path()..addOval(rect);
    if (pose.top > 0.01) {
      // Yuqori qovoq: katta oval, pastki cheti ko'zga botib kiradi.
      final lw = w * 2.2, lh = h * 1.5;
      final bottomY = -h / 2 + pose.top * h;
      // topTilt > 0: ichki tomoni pastda. Chap ko'z uchun ichki tomon o'ngda.
      final a = pose.topTilt * 0.38 * -side;
      final lid = Path()
        ..addOval(Rect.fromCenter(
            center: Offset(0, -lh / 2), width: lw, height: lh));
      final rot = Float64List.fromList([
        cos(a), sin(a), 0, 0, //
        -sin(a), cos(a), 0, 0, //
        0, 0, 1, 0, //
        0, bottomY, 0, 1,
      ]);
      eye = Path.combine(PathOperation.difference, eye, lid.transform(rot));
    }
    if (pose.bottom > 0.01) {
      // Pastdan katta oval: ko'z tepaga qaragan yarim oyga aylanadi.
      final cw = w * 1.3, ch = h * 1.1;
      final topY = h / 2 - pose.bottom * h;
      eye = Path.combine(
          PathOperation.difference,
          eye,
          Path()
            ..addOval(Rect.fromCenter(
                center: Offset(0, topY + ch / 2), width: cw, height: ch)));
    }
    return eye;
  }

  Path _heart(double s) {
    if (s <= 0) return Path();
    return Path()
      ..moveTo(0, s * 0.55)
      ..cubicTo(-s * 1.25, -s * 0.15, -s * 0.7, -s * 1.0, 0, -s * 0.4)
      ..cubicTo(s * 0.7, -s * 1.0, s * 1.25, -s * 0.15, 0, s * 0.55)
      ..close();
  }

  @override
  bool shouldRepaint(covariant EyesPainter old) => true;
}
