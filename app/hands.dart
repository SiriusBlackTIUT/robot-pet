// Robo'ning ekrandagi qo'llari (Eilik ekranidagi kabi).
// Qo'llar pastdan chiqib keladi, ishora qiladi va yana pastga tushib ketadi.
import 'dart:math';
import 'dart:ui';

import 'main.dart' show Mood;

enum Hand {
  none, // qo'llar ko'rinmaydi
  wave, // salomlashish / xayrlashish: o'ng qo'l silkinadi
  cheer, // xursand: ikki qo'l tepada sakraydi
  clap, // qarsak: siz yutganingizda
  cover, // xafa / uyalgan: ko'zlarini yopadi
  fists, // jahli chiqqan: mushtlarini silkitadi
  jazz, // hayron: ikki qo'l yuz yonida titraydi
  hug, // sevgi: qo'llar o'rtada yurakdek birlashadi
  yawn, // uyqusi kelgan: og'zini yopib esnaydi
  think, // o'ylayapti: qo'l iyagida
  listen, // tinglayapti: qo'l qulog'ida
  shrug, // bilmayman: yelka qisish
  point, // bir tomonga barmog'i bilan ko'rsatadi (chap-o'ng o'yini)
  talk, // gapirayotganda qo'llarini qimirlatib tushuntiradi
  // ---- o'yin ishoralari ----
  rpsShake, // "tosh, qaychi, qog'oz!": mushtlar 3 marta sakraydi
  rock, // tosh: musht
  paper, // qog'oz: ochiq kaft
  scissors, // qaychi: ikki barmoq qirqadi
  stop, // "kuting!": ikki kaft oldinga
  go, // "hozir bosing!": ikki barmoq pastga ekranni ko'rsatadi
  wag, // "yo'q-yo'q": barmog'ini silkitadi
  thumb, // "zo'r!": bosh barmoq tepaga
  ask, // "qani, topingchi!": kaftlar ochiq
  idea, // "aha!": barmoq tepaga
  up, // "kattaroq": barmoq tepaga ko'rsatadi
  down, // "kichikroq": barmoq pastga ko'rsatadi
  blah, // to'tiqush: qo'l og'izdek ochilib-yopiladi
}

enum Shape { palm, fist, point, vee, thumb }

// Bitta qo'l (o'ng) bilan bajariladigan ishoralar.
const _rightOnly = {
  Hand.wave, Hand.yawn, Hand.think, Hand.listen, Hand.rock, Hand.paper,
  Hand.scissors, Hand.wag, Hand.thumb, Hand.idea, Hand.up, Hand.down,
  Hand.blah,
};

/// Kayfiyatga mos odatiy qo'l harakati.
Hand handForMood(Mood m) {
  switch (m) {
    case Mood.happy:
      return Hand.cheer;
    case Mood.sad:
      return Hand.cover;
    case Mood.angry:
      return Hand.fists;
    case Mood.surprised:
      return Hand.jazz;
    case Mood.love:
      return Hand.hug;
    case Mood.sleepy:
      return Hand.yawn;
    case Mood.neutral:
      return Hand.none;
  }
}

/// Qo'llarning hozirgi holati. Har kadrda tick() chaqiriladi.
class HandState {
  Hand pose = Hand.none;
  double t = 0; // harakat boshlanganidan beri soniyalar
  double hold = 0; // qancha vaqt ko'rinib turadi (0 = to'xtatilguncha)
  int side = 1; // point uchun: -1 chap, 1 o'ng
  double showL = 0, showR = 0; // 0 = pastda yashiringan, 1 = joyida
  // Chizilayotgan holat: bir harakatdan boshqasiga sakramasdan silliq o'tadi.
  _Pose? _curL, _curR;

  void play(Hand h, {double seconds = 2.5, int side = 1}) {
    if (h == pose && h != Hand.none) {
      hold = seconds == 0 ? 0 : t + seconds;
      this.side = side;
      return;
    }
    pose = h;
    t = 0;
    hold = seconds;
    this.side = side;
  }

  void stop() => hold = t <= 0 ? 0.001 : t;

  bool get active => pose != Hand.none && (hold == 0 || t < hold);

  void tick(double dt) {
    t += dt;
    final wantL = active && _usesLeft(pose) ? 1.0 : 0.0;
    final wantR = active && _usesRight(pose) ? 1.0 : 0.0;
    final k = 1 - pow(0.0005, dt).toDouble(); // ~0.25 s da yetib keladi
    showL += (wantL - showL) * k;
    showR += (wantR - showR) * k;
    if (pose != Hand.none) {
      final f = 1 - pow(0.00001, dt).toDouble(); // ~0.1 s
      _curL = _blend(showL < 0.05 ? null : _curL, _poseFor(pose, -1, t, side), f);
      _curR = _blend(showR < 0.05 ? null : _curR, _poseFor(pose, 1, t, side), f);
    }
    if (!active && showL < 0.01 && showR < 0.01) {
      pose = Hand.none;
      showL = showR = 0;
    }
  }

  bool get visible => showL > 0.01 || showR > 0.01;

  bool _usesLeft(Hand h) {
    if (h == Hand.point) return side < 0;
    return h != Hand.none && !_rightOnly.contains(h);
  }

  bool _usesRight(Hand h) {
    if (h == Hand.point) return side > 0;
    return h != Hand.none;
  }
}

_Pose _blend(_Pose? a, _Pose b, double f) {
  if (a == null) return b;
  return _Pose(
    Offset.lerp(a.at, b.at, f)!,
    a.angle + (b.angle - a.angle) * f,
    scale: a.scale + (b.scale - a.scale) * f,
    shape: b.shape,
  );
}

class _Pose {
  final Offset at; // ekran ulushlarida (0..1)
  final double angle; // radian, barmoqlar tepaga qaragan holatdan
  final double scale;
  final Shape shape;
  const _Pose(this.at, this.angle, {this.scale = 1, this.shape = Shape.palm});
}

// side: -1 chap qo'l, 1 o'ng qo'l. x markazdan masofa sifatida beriladi.
_Pose _poseFor(Hand h, int side, double t, int pointSide) {
  Offset p(double dx, double y) => Offset(0.5 + side * dx, y);
  switch (h) {
    case Hand.wave:
      return _Pose(p(0.40, 0.52), side * (sin(t * 11) * 0.45 + 0.15));
    case Hand.cheer:
      final b = sin(t * 9 + (side > 0 ? 0 : pi / 2)).abs() * 0.05;
      return _Pose(p(0.41, 0.22 - b), side * 0.35);
    case Hand.clap:
      final g = sin(t * 10).abs();
      return _Pose(p(0.05 + g * 0.07, 0.80), -side * 1.25, scale: 0.9);
    case Hand.cover:
      final tremble = sin(t * 25) * 0.004;
      return _Pose(p(0.22, 0.47 + tremble), -side * 0.15, scale: 1.7);
    case Hand.fists:
      final shake = sin(t * 18 + (side > 0 ? 0 : pi)) * 0.03;
      return _Pose(p(0.37, 0.80 + shake), side * 0.1, shape: Shape.fist);
    case Hand.jazz:
      return _Pose(p(0.43, 0.45), side * 0.45 + sin(t * 30) * 0.08);
    case Hand.hug:
      final sway = sin(t * 3) * 0.08;
      return _Pose(p(0.065, 0.84), -side * 0.75 + sway, scale: 0.95);
    case Hand.yawn:
      return _Pose(Offset(0.5, 0.80 + sin(t * 12) * 0.012), -0.15, scale: 0.9);
    case Hand.think:
      final tap = sin(t * 7) * 0.01;
      return _Pose(Offset(0.57, 0.83 + tap), -0.35, shape: Shape.fist, scale: 0.85);
    case Hand.listen:
      final pulse = sin(t * 5) * 0.015;
      return _Pose(p(0.44 + pulse, 0.42), -0.25);
    case Hand.shrug:
      final up = sin(min(t, 0.6) / 0.6 * pi) * 0.06;
      return _Pose(p(0.42, 0.58 - up), side * 1.1);
    case Hand.point:
      final jab = sin(t * 8).abs() * 0.025;
      // Barmoq tashqariga (chap yoki o'ngga) qaraydi.
      return _Pose(p(0.33 + jab, 0.50), pointSide * pi / 2,
          shape: Shape.point, scale: 1.15);
    case Hand.talk:
      final a = sin(t * 6 + (side > 0 ? 0 : pi));
      return _Pose(p(0.40, 0.72 - a * 0.05), side * (0.5 + a * 0.25));
    case Hand.rpsShake:
      final bob = sin(t * pi / 0.3).abs() * 0.09;
      return _Pose(p(0.36, 0.70 - bob), side * 0.15,
          shape: Shape.fist, scale: 1.2);
    case Hand.rock:
      return _Pose(Offset(0.5, 0.74 - _pop(t)), 0,
          shape: Shape.fist, scale: 1.4);
    case Hand.paper:
      return _Pose(Offset(0.5, 0.74 - _pop(t)), 0, scale: 1.4);
    case Hand.scissors:
      return _Pose(Offset(0.5, 0.74 - _pop(t)), -0.25 + sin(t * 9) * 0.12,
          shape: Shape.vee, scale: 1.4);
    case Hand.stop:
      return _Pose(p(0.40, 0.55), side * 0.12, scale: 1.15);
    case Hand.go:
      final jab = sin(t * 12).abs() * 0.04;
      return _Pose(p(0.34, 0.68 + jab), pi + side * 0.2, shape: Shape.point);
    case Hand.wag:
      return _Pose(const Offset(0.87, 0.70), sin(t * 13) * 0.4,
          shape: Shape.point, scale: 1.1);
    case Hand.thumb:
      final bob = sin(t * 7).abs() * 0.03;
      return _Pose(Offset(0.86, 0.64 - bob), 0, shape: Shape.thumb, scale: 1.1);
    case Hand.ask:
      final bob = sin(t * 5) * 0.02;
      return _Pose(p(0.42, 0.68 + bob), side * 1.15);
    case Hand.idea:
      final jab = sin(min(t, 0.5) / 0.5 * pi) * 0.05;
      return _Pose(Offset(0.87, 0.40 - jab), 0.1, shape: Shape.point);
    case Hand.up:
      final jab = sin(t * 7).abs() * 0.06;
      return _Pose(Offset(0.87, 0.42 - jab), 0, shape: Shape.point, scale: 1.1);
    case Hand.down:
      final jab = sin(t * 7).abs() * 0.06;
      return _Pose(Offset(0.87, 0.70 + jab), pi,
          shape: Shape.point, scale: 1.1);
    case Hand.blah:
      final open = (t / 0.18).floor().isEven;
      return _Pose(const Offset(0.5, 0.80), -pi / 2,
          shape: open ? Shape.palm : Shape.fist);
    case Hand.none:
      return _Pose(p(0.40, 0.80), 0);
  }
}

// "Mana!" deb chiqib kelish: avval tepaga sakrab, keyin joyiga tushadi.
double _pop(double t) => t < 0.35 ? sin(t / 0.35 * pi) * 0.06 : 0;

/// Qo'llarni chizadi. Ko'zlardan keyin chaqiriladi, shuning uchun
/// "cover" holatida ko'zlarni yopib turadi.
void paintHands(Canvas canvas, Size size, HandState hs, Color color) {
  if (!hs.visible) return;
  // Telefon tik turganda qo'llar kichkina ko'rinmasin.
  final s = min(size.width * (size.width < 600 ? 0.16 : 0.11), size.height * 0.26);
  final fill = Paint()
    ..color = color
    ..isAntiAlias = true;
  final line = Paint()
    ..color = const Color(0xFF000000)
    ..style = PaintingStyle.stroke
    ..strokeWidth = max(2, s * 0.06)
    ..strokeCap = StrokeCap.round;
  // Qora chet: qo'l ko'z ustida bo'lsa ham ajralib ko'rinsin.
  final edge = Paint()
    ..color = const Color(0xFF000000)
    ..style = PaintingStyle.stroke
    ..strokeWidth = max(3, s * 0.09)
    ..isAntiAlias = true;

  for (final side in [-1, 1]) {
    final show = side < 0 ? hs.showL : hs.showR;
    if (show < 0.01) continue;
    final pose = (side < 0 ? hs._curL : hs._curR) ??
        _poseFor(hs.pose, side, hs.t, hs.side);
    final target = Offset(pose.at.dx * size.width, pose.at.dy * size.height);
    final hidden = Offset(target.dx, size.height + s * 1.6);
    // Yumshoq chiqish (ease-out).
    final e = 1 - pow(1 - show.clamp(0.0, 1.0), 3).toDouble();
    final c = Offset.lerp(hidden, target, e)!;

    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.rotate(pose.angle);
    canvas.scale(pose.scale);
    switch (pose.shape) {
      case Shape.palm:
        _palm(canvas, s, side, fill, line, edge);
        break;
      case Shape.fist:
        _fist(canvas, s, side, fill, line, edge);
        break;
      case Shape.point:
        _finger(canvas, s, 0, 0, fill, edge);
        _fist(canvas, s, side, fill, line, edge, knuckles: false);
        break;
      case Shape.vee:
        _finger(canvas, s, -0.16, -0.28, fill, edge);
        _finger(canvas, s, 0.16, 0.28, fill, edge);
        _fist(canvas, s, side, fill, line, edge, knuckles: false);
        break;
      case Shape.thumb:
        _fist(canvas, s, side, fill, line, edge);
        _thumbUp(canvas, s, side, fill, edge);
        break;
    }
    canvas.restore();
  }
}

// Ochiq kaft: yumaloq qo'lqop, ichki tomonda bosh barmoq, 2 ta barmoq chizig'i.
void _palm(Canvas canvas, double s, int side, Paint fill, Paint line,
    Paint edge) {
  final w = s * 0.82, h = s;
  canvas.save();
  canvas.translate(-side * w * 0.48, h * 0.08);
  canvas.rotate(-side * 0.55);
  final thumb =
      Rect.fromCenter(center: Offset.zero, width: s * 0.3, height: s * 0.52);
  canvas.drawOval(thumb, edge);
  canvas.drawOval(thumb, fill);
  canvas.restore();
  final palm = RRect.fromRectAndRadius(
    Rect.fromCenter(center: Offset.zero, width: w, height: h),
    Radius.circular(w * 0.42),
  );
  canvas.drawRRect(palm, edge);
  canvas.drawRRect(palm, fill);
  for (final fx in [-0.17, 0.17]) {
    canvas.drawLine(
      Offset(fx * w, -h * 0.5),
      Offset(fx * w, -h * 0.12),
      line,
    );
  }
}

// Musht: yumaloq to'rtburchak, 3 ta bo'g'in chizig'i.
void _fist(Canvas canvas, double s, int side, Paint fill, Paint line,
    Paint edge, {bool knuckles = true}) {
  final w = s * 0.85, h = s * 0.72;
  final fist = RRect.fromRectAndRadius(
    Rect.fromCenter(center: Offset.zero, width: w, height: h),
    Radius.circular(h * 0.45),
  );
  canvas.drawRRect(fist, edge);
  canvas.drawRRect(fist, fill);
  if (!knuckles) return;
  for (final fx in [-0.2, 0.0, 0.2]) {
    canvas.drawLine(
      Offset(fx * w, -h * 0.5),
      Offset(fx * w, -h * 0.18),
      line,
    );
  }
}

// Musht tepasidan chiqqan bitta barmoq. fx: musht kengligiga nisbatan joyi,
// tilt: barmoqning og'ishi (radian).
void _finger(Canvas canvas, double s, double fx, double tilt, Paint fill,
    Paint edge) {
  final w = s * 0.28, len = s * 0.72;
  canvas.save();
  canvas.translate(fx * s, -s * 0.2);
  canvas.rotate(tilt);
  final f = RRect.fromRectAndRadius(
    Rect.fromLTWH(-w / 2, -len, w, len),
    Radius.circular(w / 2),
  );
  canvas.drawRRect(f, edge);
  canvas.drawRRect(f, fill);
  canvas.restore();
}

// Mushtning ichki tomonidan tepaga chiqqan bosh barmoq.
void _thumbUp(Canvas canvas, double s, int side, Paint fill, Paint edge) {
  final w = s * 0.3, len = s * 0.5;
  final x = -side * s * 0.25;
  final f = RRect.fromRectAndRadius(
    Rect.fromLTWH(x - w / 2, -s * 0.2 - len, w, len + s * 0.1),
    Radius.circular(w / 2),
  );
  canvas.drawRRect(f, edge);
  canvas.drawRRect(f, fill);
}
