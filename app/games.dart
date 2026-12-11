import 'dart:math';

import 'hands.dart' show Hand;
import 'main.dart' show Mood, Reply;

// ---------------------------------------------------------------------------
// O'YINLAR: Eilik kabi Robo ham o'ynaydi.
// Matnli o'yinlar (ovoz yoki ⌨️ bilan) shu yerda: tosh-qaychi-qog'oz,
// topishmoq, son topish. Teginish o'yinlari (chaqqonlik, chap-o'ng) va
// to'tiqush main.dart dagi UI ichida, chunki ular ko'z va ekranga bog'liq.
// ---------------------------------------------------------------------------
enum Game { none, rps, riddle, guess, reaction, leftRight, parrot }

const gameMenu = [
  (Game.rps, "✊ Tosh-qaychi-qog'oz"),
  (Game.riddle, "❓ Topishmoq"),
  (Game.guess, "🔢 Son topish"),
  (Game.reaction, "⚡ Chaqqonlik"),
  (Game.leftRight, "👀 Chap-o'ng"),
  (Game.parrot, "🦜 To'tiqush"),
];

class Riddle {
  final String q;
  final String answer;
  final List<String> accept; // qabul qilinadigan javoblar (apostrofsiz)
  const Riddle(this.q, this.answer, this.accept);
}

const riddles = [
  Riddle("Bir qozonda ikki xil osh.", "tuxum", ["tuxum"]),
  Riddle("Kichkina qozon, ichi to'la marjon.", "anor", ["anor"]),
  Riddle("Yer ostida oltin qoziq.", "sabzi", ["sabzi"]),
  Riddle("Tishi bor, lekin tishlamaydi.", "taroq", ["taroq", "tarok"]),
  Riddle("Yozda kiyinadi, qishda yechinadi.", "daraxt",
      ["daraxt", "terak", "tol", "chinor"]),
  Riddle(
      "Bir tup daraxtning o'n ikki shoxi bor, har shoxida to'rtta uya, "
          "har uyada yettita tuxum.",
      "yil",
      ["yil"]),
  Riddle("Kichkina qora it uyni qo'riqlaydi: na huradi, na tishlaydi.", "qulf",
      ["qulf", "kulf", "zamok"]),
  Riddle("Ustidan ko'k, ichidan qizil, urug'i qop-qora.", "tarvuz",
      ["tarvuz", "tarbuz"]),
  Riddle("Kechasi chiqadi, kunduzi yashirinadi, osmonda son-sanoqsiz.",
      "yulduz", ["yulduz"]),
  Riddle("Qanoti bor, qush emas; osmonda uchadi, ichida odamlar.", "samolyot",
      ["samolyot", "samalyot", "samolot", "aeroplan"]),
  Riddle("Oyog'i yo'q, lekin sakraydi; hamma uni tepadi.", "koptok",
      ["koptok", "top", "myach"]),
  Riddle("Ekrani bor, televizor emas; tugmalari bor, pianino emas.",
      "kompyuter", ["kompyuter", "kompyuter", "noutbuk", "kompyutr", "pc"]),
  Riddle("Suvda tug'iladi, suvni ko'rsa yo'qoladi.", "tuz", ["tuz"]),
  Riddle("Og'zi yo'q, gapiradi; qulog'i yo'q, eshitadi.", "telefon",
      ["telefon", "smartfon"]),
];

class GameMaster {
  final _rng = Random();
  Game active = Game.none;

  // tosh-qaychi-qog'oz hisobi
  int rpsYou = 0, rpsMe = 0;
  // topishmoq
  List<int> _order = [];
  int _pos = -1;
  int _tries = 0;
  int riddleScore = 0;
  // son topish
  int _secret = 0, _guesses = 0;

  static const rpsNames = ["Tosh ✊", "Qaychi ✌️", "Qog'oz ✋"];

  static String norm(String s) => s
      .toLowerCase()
      .replaceAll(RegExp("[ʻʼ’‘`´]"), "'")
      .replaceAll(RegExp(r"[^\p{L}\p{N}' ]", unicode: true), " ")
      .replaceAll(RegExp(r"\s+"), " ")
      .trim();

  // Apostrofsiz shakl: ovoz tanish ko'pincha apostrofni tushirib qoldiradi.
  static String flat(String s) => norm(s).replaceAll("'", "");

  static bool _has(String t, List<String> keys) => keys.any(t.contains);

  /// Gapda aniq bir o'yin nomi bo'lsa, o'sha o'yin.
  static Game? wanted(String raw) {
    final f = flat(raw);
    if (_has(f, ["tosh qaychi", "tosh kaychi", "qaychi qogoz", "tosh qogoz"])) {
      return Game.rps;
    }
    if (f.contains("topishmoq")) return Game.riddle;
    if (_has(f, ["son top", "sonni top", "raqam top", "raqamni top", "son oyla"])) {
      return Game.guess;
    }
    if (_has(f, ["chaqqonlik", "tezlik oyin", "reaksiya"])) {
      return Game.reaction;
    }
    if (_has(f, ["chap ong", "ong chap", "chapmi ongmi"])) {
      return Game.leftRight;
    }
    if (_has(f, ["totiqush", "takrorla", "gapimni qaytar"])) return Game.parrot;
    return null;
  }

  /// "O'ynaymiz", "o'yin" kabi umumiy taklif: menyu ochiladi.
  static bool wantsPlay(String raw) => RegExp(
          r"\b(o'yna|o'?yin|o'?yinlar|o'?yinlarni|o'?yinga|o'?ynaymiz|o'?ynaylik|o'?ynaysanmi|o'?ynaysizmi|o'?ynasak)\b")
      .hasMatch(norm(raw));

  static bool wantsStop(String raw) => RegExp(
          r"\b(bas|to'?xta|to'?xtat|tugat|chiqish|yetadi|yetar|bo'ldi)\b")
      .hasMatch(norm(raw));

  /// Ekranning yuqori chap burchagidagi hisob.
  String get hud {
    switch (active) {
      case Game.rps:
        return "Siz $rpsYou : $rpsMe Robo";
      case Game.riddle:
        return "Topildi: $riddleScore";
      case Game.guess:
        return "Urinish: $_guesses";
      default:
        return "";
    }
  }

  Reply start(Game g) {
    active = g;
    switch (g) {
      case Game.rps:
        rpsYou = 0;
        rpsMe = 0;
        return const Reply(
            "Tosh, qaychi, qog'oz! Ayting yoki yuqoridagi tugmani bosing.",
            Mood.happy,
            hand: Hand.rpsShake);
      case Game.riddle:
        riddleScore = 0;
        _order = List.generate(riddles.length, (i) => i)..shuffle(_rng);
        _pos = -1;
        return Reply("Topishmoq! ${_nextRiddle()}", Mood.happy, hand: Hand.ask);
      case Game.guess:
        _secret = 1 + _rng.nextInt(100);
        _guesses = 0;
        return const Reply(
            "1 dan 100 gacha bir son o'yladim. Toping-chi!", Mood.happy,
            hand: Hand.ask);
      default:
        return const Reply("", Mood.neutral);
    }
  }

  /// O'yin tugaganda aytiladigan xulosa.
  String summary() {
    switch (active) {
      case Game.rps:
        if (rpsYou == rpsMe) return "Durang: $rpsYou : $rpsMe.";
        return rpsYou > rpsMe
            ? "Siz yutdingiz, $rpsYou : $rpsMe."
            : "Men yutdim, $rpsMe : $rpsYou!";
      case Game.riddle:
        return "$riddleScore ta topishmoqni topdingiz.";
      case Game.guess:
        return "Men $_secret ni o'ylagandim.";
      default:
        return "";
    }
  }

  /// Faol matnli o'yin gapni qabul qilsa, javob qaytaradi.
  Reply? handle(String raw) {
    switch (active) {
      case Game.rps:
        final m = rpsMove(raw);
        if (m == null) {
          return const Reply("Tosh, qaychi yoki qog'oz deng.", Mood.neutral,
              hand: Hand.shrug);
        }
        return rpsPlay(m);
      case Game.riddle:
        return _riddle(raw);
      case Game.guess:
        return _guess(raw);
      default:
        return null;
    }
  }

  // ---- tosh-qaychi-qog'oz: 0 tosh, 1 qaychi, 2 qog'oz
  static int? rpsMove(String raw) {
    final f = flat(raw);
    final hits = <int>{
      if (_has(f, ["tosh", "tash"])) 0,
      if (_has(f, ["qaychi", "kaychi", "qaichi", "qayci"])) 1,
      if (_has(f, ["qogoz", "kogoz", "qagoz", "qoguz"])) 2,
    };
    return hits.length == 1 ? hits.first : null;
  }

  // Robo tanlagan narsa qo'lida ko'rsatiladi.
  static const rpsHands = [Hand.rock, Hand.scissors, Hand.paper];

  Reply rpsPlay(int you) {
    final me = _rng.nextInt(3);
    final h = rpsHands[me];
    final mine = "Men: ${rpsNames[me]}.";
    if (me == you) {
      return Reply("$mine Durang! $rpsYou : $rpsMe", Mood.surprised, hand: h);
    }
    // tosh qaychini, qaychi qog'ozni, qog'oz toshni yengadi
    if ((you + 1) % 3 == me) {
      rpsYou++;
      return Reply("$mine Siz yutdingiz! $rpsYou : $rpsMe", Mood.sad, hand: h);
    }
    rpsMe++;
    return Reply("$mine Men yutdim! $rpsYou : $rpsMe", Mood.happy, hand: h);
  }

  // ---- topishmoq
  String _nextRiddle() {
    _pos++;
    if (_pos >= _order.length) {
      _order.shuffle(_rng);
      _pos = 0;
    }
    _tries = 0;
    return riddles[_order[_pos]].q;
  }

  Reply _riddle(String raw) {
    final r = riddles[_order[_pos]];
    final f = flat(raw);
    if (_has(f, ["bilmayman", "taslim", "javobi", "aytib ber", "ayting"])) {
      return Reply("Javobi: ${r.answer}! Keyingisi: ${_nextRiddle()}", Mood.happy,
          hand: Hand.idea);
    }
    if (_has(f, ["keyingi", "boshqa", "otkazib"])) {
      return Reply("Mayli, boshqasi: ${_nextRiddle()}", Mood.neutral,
          hand: Hand.ask);
    }
    final words = [for (final w in f.split(" ")) w.replaceAll(RegExp(r"mi$"), "")];
    final ok = r.accept.any((a) =>
        words.any((w) => w == a || (a.length > 3 && w.startsWith(a))));
    if (ok) {
      riddleScore++;
      return Reply(
          "To'g'ri, bu ${r.answer}! Keyingisi: ${_nextRiddle()}", Mood.love,
          hand: Hand.clap);
    }
    _tries++;
    if (_tries >= 3) {
      return Reply(
          "Javobi: ${r.answer}. Keyingisi: ${_nextRiddle()}", Mood.happy,
          hand: Hand.idea);
    }
    if (_tries == 2) {
      return Reply(
          "Yo'q. Yordam: birinchi harfi \"${r.answer[0].toUpperCase()}\".",
          Mood.neutral,
          hand: Hand.idea);
    }
    return const Reply("Yo'q, yana o'ylab ko'ring.", Mood.neutral,
        hand: Hand.wag);
  }

  // ---- son topish
  static const _numWords = {
    "bir": 1, "ikki": 2, "uch": 3, "tort": 4, "besh": 5, "olti": 6,
    "yetti": 7, "sakkiz": 8, "toqqiz": 9, "on": 10, "yigirma": 20,
    "ottiz": 30, "qirq": 40, "ellik": 50, "oltmish": 60, "yetmish": 70,
    "sakson": 80, "toqson": 90, "yuz": 100,
  };

  /// "37", "o'ttiz yetti", "ellikmi" kabi gaplardan son.
  static int? number(String raw) {
    final d = RegExp(r"\d+").firstMatch(raw);
    if (d != null) return int.tryParse(d.group(0)!);
    var sum = 0;
    var found = false;
    for (var w in flat(raw).split(" ")) {
      w = w.replaceAll(RegExp(r"(mi|ta)$"), "");
      final v = _numWords[w];
      if (v == null) continue;
      found = true;
      sum = v == 100 ? (sum == 0 ? 1 : sum) * 100 : sum + v;
    }
    return found ? sum : null;
  }

  Reply _guess(String raw) {
    final n = number(raw);
    if (n == null || n < 1 || n > 100) {
      return const Reply("1 dan 100 gacha son ayting.", Mood.neutral,
          hand: Hand.shrug);
    }
    _guesses++;
    if (n < _secret) {
      return Reply("$n dan kattaroq!", Mood.neutral, hand: Hand.up);
    }
    if (n > _secret) {
      return Reply("$n dan kichikroq!", Mood.neutral, hand: Hand.down);
    }
    final t = _guesses;
    _secret = 1 + _rng.nextInt(100);
    _guesses = 0;
    return Reply(
        "Topdingiz, $n! $t ta urinishda. Yangi son o'yladim, yana toping!",
        Mood.love,
        hand: Hand.clap);
  }
}
