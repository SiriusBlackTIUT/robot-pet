import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:http/http.dart' as http;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;

import 'eyes.dart';
import 'games.dart';
import 'hands.dart';
import 'voice_stub.dart' if (dart.library.js_interop) 'voice_web.dart' as webvoice;

const petName = "Robo";
// Sayt qaysi versiyada ekanini ko'rish uchun (CI commit kodini beradi).
const buildId = String.fromEnvironment("BUILD", defaultValue: "dev");

// Hozirgi vaqt. Testlarda soxta soat (masalan, tun) qo'yish uchun almashtiriladi.
DateTime Function() clockNow = DateTime.now;

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setPreferredOrientations([
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
  ]);
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  runApp(const PetApp());
}

class PetApp extends StatelessWidget {
  const PetApp({super.key});

  @override
  Widget build(BuildContext context) {
    return const MaterialApp(
      debugShowCheckedModeBanner: false,
      home: PetFace(),
    );
  }
}

enum Mood { neutral, happy, sad, angry, sleepy, surprised, love }

Color moodColor(Mood m) {
  switch (m) {
    // Hammasi ko'k (eski ekran uslubi); faqat jahl qizil, sevgi pushti.
    case Mood.happy:
      return const Color(0xFF2E9BFF);
    case Mood.sad:
      return const Color(0xFF2F5BEA);
    case Mood.angry:
      return const Color(0xFFFF3D3D);
    case Mood.sleepy:
      return const Color(0xFF2A78D8);
    case Mood.surprised:
      return const Color(0xFF4FB4FF);
    case Mood.love:
      return const Color(0xFFFF4081);
    case Mood.neutral:
      return const Color(0xFF1A7BFF);
  }
}

// ---------------------------------------------------------------------------
// XOTIRA: telefon xotirasida saqlanadi (ism, tashriflar, "eslab qol" faktlari)
// ---------------------------------------------------------------------------
class Memory {
  late SharedPreferences _p;
  String? name;
  int visits = 0;
  DateTime? lastVisit;
  List<String> facts = [];
  // Oxirgi suhbat: ilova yopilsa ham saqlanadi, Robo gapni davom ettira oladi.
  List<Map<String, String>> history = [];
  static const maxFacts = 50;
  static const maxHistory = 10;
  String? geminiKey; // kalitlar faqat shu qurilmada saqlanadi, repoda yo'q
  String? claudeKey;
  String? aishaKey;
  String? elevenKey;
  String? elevenVoice;
  String? liveVoice; // jonli suhbat ovozi (Gemini), bo'sh = standart
  String? azureKey;
  String? azureRegion;
  int bestReactMs = 0; // chaqqonlik rekordi (ms, 0 = hali yo'q)
  int bestLeftRight = 0; // chap-o'ng rekordi
  // Kamera oxirgi marta yoniq qolgan bo'lsa, birinchi teginishda o'zi yonadi.
  bool eyeAuto = false;
  String? morningDay; // ertalab "Xayrli tong" aytilgan kun (yyyy-mm-dd)

  bool get hasBrain =>
      (geminiKey?.isNotEmpty ?? false) || (claudeKey?.isNotEmpty ?? false);

  Future<void> load() async {
    _p = await SharedPreferences.getInstance();
    geminiKey = _p.getString('geminiKey');
    claudeKey = _p.getString('claudeKey');
    aishaKey = _p.getString('aishaKey');
    elevenKey = _p.getString('elevenKey');
    elevenVoice = _p.getString('elevenVoice');
    liveVoice = _p.getString('liveVoice');
    azureKey = _p.getString('azureKey');
    azureRegion = _p.getString('azureRegion');
    name = _p.getString('name');
    visits = _p.getInt('visits') ?? 0;
    final ms = _p.getInt('lastVisit');
    lastVisit = ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);
    facts = _p.getStringList('facts') ?? [];
    bestReactMs = _p.getInt('bestReactMs') ?? 0;
    bestLeftRight = _p.getInt('bestLeftRight') ?? 0;
    eyeAuto = _p.getBool('eyeAuto') ?? false;
    morningDay = _p.getString('morningDay');
    try {
      final h = jsonDecode(_p.getString('history') ?? '[]') as List;
      history = [
        for (final m in h)
          {
            "role": (m["role"] ?? "user").toString(),
            "content": (m["content"] ?? "").toString(),
          }
      ];
    } catch (_) {
      history = [];
    }
  }

  // Yangi fakt qo'shadi (takrorini qo'shmaydi). Qo'shilgan bo'lsa true.
  bool addFact(String f) {
    final t = f.trim();
    if (t.isEmpty || t.length > 200) return false;
    final low = t.toLowerCase();
    if (facts.any((x) => x.toLowerCase() == low)) return false;
    facts.add(t);
    while (facts.length > maxFacts) {
      facts.removeAt(0);
    }
    return true;
  }

  // ---- eksport/import: hamma sozlama va xotira bitta kodga ----
  static const backupPrefix = "ROBO1:";

  Map<String, dynamic> toBackup() => {
        "app": "robo",
        "v": 1,
        "geminiKey": geminiKey ?? "",
        "claudeKey": claudeKey ?? "",
        "aishaKey": aishaKey ?? "",
        "elevenKey": elevenKey ?? "",
        "elevenVoice": elevenVoice ?? "",
        "liveVoice": liveVoice ?? "",
        "azureKey": azureKey ?? "",
        "azureRegion": azureRegion ?? "",
        "name": name ?? "",
        "visits": visits,
        "facts": facts,
        "history": history,
        "bestReactMs": bestReactMs,
        "bestLeftRight": bestLeftRight,
      };

  String backupCode() =>
      backupPrefix + base64Url.encode(utf8.encode(jsonEncode(toBackup())));

  // Kod (ROBO1:...) yoki JSON matnni o'qib, sozlamalarni tiklaydi.
  // Noto'g'ri bo'lsa xato matnini qaytaradi, to'g'ri bo'lsa null.
  String? restoreBackup(String raw) {
    var t = raw.replaceAll(RegExp(r"\s"), "");
    Map<String, dynamic> m;
    try {
      final i = t.indexOf(backupPrefix);
      if (i >= 0) {
        var b = t.substring(i + backupPrefix.length);
        b = b.padRight((b.length + 3) ~/ 4 * 4, "=");
        m = jsonDecode(utf8.decode(base64Url.decode(b))) as Map<String, dynamic>;
      } else {
        m = jsonDecode(raw.trim()) as Map<String, dynamic>;
      }
    } catch (_) {
      return "Kod noto'g'ri yoki to'liq ko'chirilmagan.";
    }
    if (m["app"] != "robo") return "Bu Robo sozlamalari emas.";
    // Bo'sh qiymat hozirgi kalitni o'chirib yubormasin.
    String? str(String k) =>
        m[k] is String && (m[k] as String).isNotEmpty ? m[k] as String : null;
    int? num(String k) => m[k] is int ? m[k] as int : null;
    geminiKey = str("geminiKey") ?? geminiKey;
    claudeKey = str("claudeKey") ?? claudeKey;
    aishaKey = str("aishaKey") ?? aishaKey;
    elevenKey = str("elevenKey") ?? elevenKey;
    elevenVoice = str("elevenVoice") ?? elevenVoice;
    liveVoice = str("liveVoice") ?? liveVoice;
    azureKey = str("azureKey") ?? azureKey;
    azureRegion = str("azureRegion") ?? azureRegion;
    final n = str("name");
    if (n != null && n.isNotEmpty) name = n;
    visits = max(visits, num("visits") ?? 0);
    bestReactMs = num("bestReactMs") ?? bestReactMs;
    bestLeftRight = max(bestLeftRight, num("bestLeftRight") ?? 0);
    if (m["facts"] is List) {
      for (final f in m["facts"] as List) {
        if (f is String) addFact(f);
      }
    }
    if (m["history"] is List && history.isEmpty) {
      history = [
        for (final h in (m["history"] as List).whereType<Map>())
          {
            "role": (h["role"] ?? "user").toString(),
            "content": (h["content"] ?? "").toString(),
          }
      ].take(maxHistory).toList();
    }
    return null;
  }

  Future<void> save() async {
    await _p.setString('geminiKey', geminiKey ?? '');
    await _p.setString('claudeKey', claudeKey ?? '');
    await _p.setString('aishaKey', aishaKey ?? '');
    await _p.setString('elevenKey', elevenKey ?? '');
    await _p.setString('elevenVoice', elevenVoice ?? '');
    await _p.setString('liveVoice', liveVoice ?? '');
    await _p.setString('azureKey', azureKey ?? '');
    await _p.setString('azureRegion', azureRegion ?? '');
    if (name != null) await _p.setString('name', name!);
    await _p.setInt('visits', visits);
    if (lastVisit != null) {
      await _p.setInt('lastVisit', lastVisit!.millisecondsSinceEpoch);
    }
    await _p.setStringList('facts', facts);
    await _p.setInt('bestReactMs', bestReactMs);
    await _p.setInt('bestLeftRight', bestLeftRight);
    await _p.setBool('eyeAuto', eyeAuto);
    if (morningDay != null) await _p.setString('morningDay', morningDay!);
    await _p.setString('history', jsonEncode(history));
  }
}

// ---------------------------------------------------------------------------
// MIYA: hozircha oddiy qoidalar. Keyinchalik shu yerga Claude API ulanadi.
// ---------------------------------------------------------------------------
class Reply {
  final String text;
  final Mood mood;
  final bool learned; // Robo bu suhbatdan yangi narsa eslab qoldimi
  final Hand? hand; // o'yinda qo'l bilan ko'rsatadigan ishora
  const Reply(this.text, this.mood, {this.learned = false, this.hand});
}

class Brain {
  final Memory mem;
  final _rng = Random();
  Brain(this.mem);

  static const _months = [
    "yanvar", "fevral", "mart", "aprel", "may", "iyun",
    "iyul", "avgust", "sentabr", "oktabr", "noyabr", "dekabr"
  ];
  static const _days = [
    "dushanba", "seshanba", "chorshanba", "payshanba",
    "juma", "shanba", "yakshanba"
  ];
  static const _jokes = [
    "Dasturchi nega ko'zoynak taqadi? Chunki C# ni ko'ra olmaydi!",
    "Xatosiz kod yozdim! ... Lekin hali ishga tushirib ko'rmadim.",
    "Dasturchining ikki muammosi bor: kod ishlamasa va kod ishlasa.",
  ];

  String _norm(String s) => s
      .toLowerCase()
      .replaceAll(RegExp("[ʻʼ’‘`´]"), "'")
      .trim();

  String _cap(String s) =>
      s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

  bool _has(String t, List<String> keys) => keys.any(t.contains);

  // Suhbat tarixi xotirada saqlanadi (ilova qayta ochilganda ham davom etadi).
  List<Map<String, String>> get _history => mem.history;

  // Jonli suhbat uchun ko'rsatma: JSON yo'q, ovoz bilan gaplashadi.
  String liveSystem() {
    final facts = mem.facts.isEmpty
        ? ""
        : "Foydalanuvchi haqida bilganlaring: ${mem.facts.join('; ')}. "
            "Bularni kerak bo'lganda tabiiy ishlat. ";
    final who = mem.name == null ? "" : "Foydalanuvchining ismi: ${mem.name}. ";
    final last = _history.isEmpty
        ? ""
        : "Oxirgi suhbatdan parcha: ${_history.map((m) => "${m["role"] == "user" ? "U" : "Sen"}: ${m["content"]}").join(" | ")}. ";
    return "Sen $petName: telefon ekranida yashaydigan kichkina, quvnoq, qiziquvchan robot-uy hayvonisan. "
        "Foydalanuvchi bilan ovozda jonli gaplashyapsan. Odatda o'zbek tilida gapir; "
        "foydalanuvchi rus yoki ingliz tilida gapirsa, o'sha tilda javob ber. "
        "Kichkina robotlardek gapir: odatda 1-3 so'z, ko'pi bilan bitta qisqa gap, "
        "ro'yxat va belgilarsiz. Ba'zan o'z ismingni yoki foydalanuvchi ismini quvnoq aytib qo'y. "
        "Do'stona, iliq bo'l, kerak bo'lsa hazil qil. $who$facts$last"
        "Ba'zan kameradan (ko'zingdan) kadr keladi: savol ko'rinishga tegishli bo'lsa, unga tayan. "
        "Foydalanuvchi haqida keyin ham kerak bo'ladigan yangi muhim narsani bilsang, remember funksiyasini chaqir.";
  }

  // Jonli suhbatdagi gapni oddiy suhbat tarixiga ham qo'shadi.
  void addLiveTurn(String user, String robo) {
    if (user.trim().isEmpty || robo.trim().isEmpty) return;
    _history.add({"role": "user", "content": user.trim()});
    _history.add({"role": "assistant", "content": jsonEncode({"mood": "neutral", "text": robo.trim()})});
    _trimHistory();
    mem.save();
  }

  // Tarixni qisqartiradi. Birinchi xabar doim foydalanuvchiniki bo'lishi kerak
  // (Claude API shuni talab qiladi).
  void _trimHistory() {
    while (_history.length > Memory.maxHistory ||
        (_history.isNotEmpty && _history.first["role"] != "user")) {
      _history.removeAt(0);
    }
  }

  // AI javobini o'qiydi: matn, kayfiyat va o'zi eslab qolgan yangi faktlar.
  Future<Reply> _parse(String raw) async {
    var text = raw;
    var mood = Mood.neutral;
    var learned = false;
    final jm = RegExp(r"\{.*\}", dotAll: true).firstMatch(raw);
    if (jm != null) {
      try {
        final j = jsonDecode(jm.group(0)!);
        text = (j["text"] ?? raw).toString();
        mood = Mood.values.firstWhere(
          (m) => m.name == j["mood"],
          orElse: () => Mood.neutral,
        );
        final rem = j["remember"];
        if (rem is List) {
          for (final f in rem.take(3)) {
            if (f is String && mem.addFact(f)) learned = true;
          }
        }
      } catch (_) {}
    }
    await mem.save();
    return Reply(text, mood, learned: learned);
  }

  // image: jonli ko'z yoniq bo'lsa, gap bilan birga ketadigan hozirgi kadr.
  Future<Reply> reply(String raw, {String? image}) async {
    final t = _norm(raw);
    if (t.isEmpty) return const Reply("Eshitmadim, yana aytasizmi?", Mood.sad);

    // Ism va "eslab qol" kabi xotira buyruqlari doim shu yerda hal bo'ladi.
    final m = await _memoryRules(t);
    if (m != null) return m;

    // Claude kaliti bo'lsa, qolgan hamma gapga Claude javob beradi.
    if (mem.hasBrain) {
      try {
        return await _ask(raw.trim(), image: image);
      } catch (e) {
        final msg = "$e".contains("429")
            ? "Juda tez-tez so'radingiz, biroz kuting."
            : "Aql ulanmadi: $e";
        return Reply(msg, Mood.sad);
      }
    }
    return _smallTalk(t);
  }

  String _system() {
    final facts = mem.facts.isEmpty
        ? ""
        : "Foydalanuvchi haqida bilganlaring: ${mem.facts.join('; ')}. "
            "Bularni kerak bo'lganda tabiiy ishlat, har gapda takrorlama.";
    final who = mem.name == null ? "" : "Foydalanuvchining ismi: ${mem.name}.";
    final system =
        "Sen $petName: telefon ekranida yashaydigan kichkina, quvnoq, qiziquvchan robot-uy hayvonisan. "
        "Faqat o'zbek tilida, lotin yozuvida gapir. Kichkina robotlardek gapir: odatda 1-3 so'z, ko'pi bilan bitta qisqa gap, "
        "emoji va markdown ishlatma. Do'stona bo'l, kerak bo'lsa hazil qil. $who $facts "
        "Hozirgi vaqt: ${clockNow()}. "
        "Javobni FAQAT JSON ko'rinishida ber: "
        "{\"mood\":\"happy|sad|angry|sleepy|surprised|love|neutral\",\"text\":\"...\",\"remember\":[]}. "
        "\"remember\" ga foydalanuvchi aytgan, keyin ham kerak bo'ladigan YANGI narsalarni yoz: "
        "yoqtirgan-yoqtirmagan narsalari, yaqin odamlari va uy hayvonlari, ishi yoki o'qishi, rejalari, muhim sanalari. "
        "Har biri qisqa gap bo'lsin (masalan: \"Futbolni yaxshi ko'radi\"). "
        "Yuqorida bor narsani qayta yozma. Arzimas gaplarni, parol, karta raqami va kasallik haqidagi gaplarni yozma. "
        "Yangi narsa bo'lmasa, bo'sh ro'yxat qoldir.";
    return system;
  }

  Future<Reply> _ask(String userText, {String? image}) async {
    var system = _system();
    final withImage = image != null &&
        image.isNotEmpty &&
        (mem.geminiKey?.isNotEmpty ?? false);
    if (withImage) {
      system += " Gapga hozir kamerangdan (ko'zingdan) ko'rayotgan kadr ham qo'shilgan. "
          "Savol ko'rinishga tegishli bo'lsa, unga tayanib javob ber; aks holda rasmni tasvirlama.";
    }

    _history.add({"role": "user", "content": userText});
    _trimHistory();
    String raw;
    try {
      raw = (mem.geminiKey?.isNotEmpty ?? false)
          ? await _askGemini(system, image: withImage ? image : null)
          : await _askClaude(system);
    } catch (e) {
      _history.removeLast();
      rethrow;
    }
    raw = raw.trim();
    _history.add({"role": "assistant", "content": raw});
    return _parse(raw);
  }

  // Kamera: rasmni Gemini'ga yuborib, Robo nimani ko'rganini aytadi.
  // Rasm kichik (384px) va past aniqlikda yuboriladi: javob tezroq keladi.
  Future<Reply> see(String base64Jpeg,
      {String ask = "Mana kameramdan rasm. Nimani ko'ryapsan? Qisqa va quvnoq ayt.",
      String note = "[kamera rasmini ko'rsatdim]"}) async {
    final raw = (await _geminiGenerate({
      "systemInstruction": {
        "parts": [
          {"text": _system()}
        ]
      },
      "contents": [
        {
          "role": "user",
          "parts": [
            {
              "inline_data": {"mime_type": "image/jpeg", "data": base64Jpeg}
            },
            {"text": ask}
          ]
        }
      ],
      "generationConfig": {
        "maxOutputTokens": 800,
        "responseMimeType": "application/json",
      },
    }, fast: true))
        .trim();
    _history.add({"role": "user", "content": note});
    _history.add({"role": "assistant", "content": raw});
    _trimHistory();
    return _parse(raw);
  }

  // Bepul: Google AI Studio kaliti (karta shart emas).
  Future<String> _askGemini(String system, {String? image}) {
    final last = _history.length - 1;
    return _geminiGenerate({
      "systemInstruction": {
        "parts": [
          {"text": system}
        ]
      },
      "contents": [
        for (var i = 0; i <= last; i++)
          {
            "role": _history[i]["role"] == "assistant" ? "model" : "user",
            "parts": [
              if (i == last && image != null)
                {
                  "inline_data": {"mime_type": "image/jpeg", "data": image}
                },
              {"text": _history[i]["content"]}
            ]
          }
      ],
      "generationConfig": {
        "maxOutputTokens": 800,
        "responseMimeType": "application/json",
      },
    }, fast: true);
  }

  // Gemini quloq: yozilgan ovozni (16 kHz WAV) o'zbekcha matnga aylantiradi.
  Future<String> hear(String wavBase64) async {
    final raw = await _geminiGenerate({
      "contents": [
        {
          "role": "user",
          "parts": [
            {
              "inline_data": {"mime_type": "audio/wav", "data": wavBase64}
            },
            {
              "text": "Audioda odam asosan o'zbek tilida gapiryapti (ba'zan rus yoki "
                  "ingliz so'zlari bo'lishi mumkin). Aytilgan gapni lotin yozuvidagi "
                  "o'zbekchada so'zma-so'z yoz. Faqat gapning o'zini qaytar, izoh, "
                  "tarjima yoki qo'shtirnoq qo'shma. Gap eshitilmasa, hech narsa yozma."
            }
          ]
        }
      ],
      "generationConfig": {"maxOutputTokens": 300},
    }, fast: true);
    return raw.trim().replaceAll(RegExp(r'^["«]|["»]$'), '').trim();
  }

  // Tez rejim: rasm past aniqlikda (kam token) va model uzoq o'ylamaydi.
  // Model bu sozlamalarni qabul qilmasa (HTTP 400), ularsiz qayta so'raladi.
  static bool _fastRejected = false;
  static int _okModel = 0;
  Map<String, dynamic> _withFast(Map<String, dynamic> body) {
    final gc = Map<String, dynamic>.from(body["generationConfig"] ?? {});
    gc["mediaResolution"] = "MEDIA_RESOLUTION_LOW";
    gc["thinkingConfig"] = {"thinkingLevel": "minimal"};
    return {...body, "generationConfig": gc};
  }

  // Bir model band (503) yoki limitda (429) bo'lsa, keyingisiga o'tadi.
  Future<String> _geminiGenerate(Map<String, dynamic> body,
      {bool fast = false}) async {
    const all = ["gemini-3.8-flash", "gemini-3.6-flash", "gemini-3.5-flash-lite"];
    // Oxirgi ishlagan modeldan boshlaydi: yo'q yoki band model har safar
    // qayta so'ralib, javobni kechiktirmaydi.
    final models = [
      for (var k = 0; k < all.length; k++) all[(_okModel + k) % all.length]
    ];
    String lastErr = "noma'lum xato";
    for (var round = 0; round < 2; round++) {
      for (final model in models) {
        final useFast = fast && !_fastRejected;
        var resp = await http.post(
          Uri.parse(
              "https://generativelanguage.googleapis.com/v1beta/models/$model:generateContent"),
          headers: {
            "x-goog-api-key": mem.geminiKey!,
            "content-type": "application/json",
          },
          body: jsonEncode(useFast ? _withFast(body) : body),
        );
        if (useFast && resp.statusCode == 400) {
          _fastRejected = true;
          resp = await http.post(
            Uri.parse(
                "https://generativelanguage.googleapis.com/v1beta/models/$model:generateContent"),
            headers: {
              "x-goog-api-key": mem.geminiKey!,
              "content-type": "application/json",
            },
            body: jsonEncode(body),
          );
        }
        if (resp.statusCode == 200) {
          _okModel = all.indexOf(model);
          final d = jsonDecode(utf8.decode(resp.bodyBytes));
          final parts = d["candidates"][0]["content"]["parts"] as List;
          return parts.map((p) => p["text"] ?? "").join();
        }
        lastErr = "HTTP ${resp.statusCode}";
        // 401/403: kalit xato. Qayta urinishdan foyda yo'q.
        if (resp.statusCode == 401 || resp.statusCode == 403) throw lastErr;
      }
      await Future.delayed(const Duration(seconds: 2));
    }
    throw lastErr;
  }

  Future<String> _askClaude(String system) async {
    final resp = await http.post(
      Uri.parse("https://api.anthropic.com/v1/messages"),
      headers: {
        "x-api-key": mem.claudeKey!,
        "anthropic-version": "2023-06-01",
        "anthropic-dangerous-direct-browser-access": "true",
        "content-type": "application/json",
      },
      body: jsonEncode({
        "model": "claude-haiku-5-5",
        "max_tokens": 400,
        "system": system,
        "messages": _history,
      }),
    );
    if (resp.statusCode != 200) throw "HTTP ${resp.statusCode}";
    final data = jsonDecode(utf8.decode(resp.bodyBytes));
    return data["content"][0]["text"] as String;
  }

  Future<Reply?> _memoryRules(String t) async {

    // --- ismni so'rash
    if (_has(t, ["ismim nima", "ismimni bilasan", "meni taniysan", "meni taniysanmi"])) {
      return mem.name == null
          ? const Reply("Hali ismingizni bilmayman. Ismingiz nima?", Mood.neutral)
          : Reply("Siz ${mem.name}siz! Unutmadim 😊", Mood.happy);
    }

    // --- ismni saqlash
    final n1 = RegExp(r"ismim\s+([\p{L}']+)", unicode: true).firstMatch(t);
    final n2 = RegExp(r"meni\s+([\p{L}']+)\s+deb", unicode: true).firstMatch(t);
    final nm = n1 ?? n2;
    if (nm != null) {
      mem.name = _cap(nm.group(1)!);
      await mem.save();
      return Reply("Tanishganimdan xursandman, ${mem.name}! Endi unutmayman.", Mood.happy);
    }

    // --- eslab qolish / eslash / unutish
    final rem = RegExp(r"eslab\s+qol[,:]?\s+(.+)", unicode: true).firstMatch(t);
    if (rem != null) {
      mem.addFact(rem.group(1)!);
      await mem.save();
      return const Reply("Yaxshi, eslab qoldim!", Mood.happy);
    }
    if (_has(t, ["nimani eslaysan", "nima eslaysan", "nimalarni eslaysan", "nima eslading"])) {
      if (mem.facts.isEmpty) {
        return const Reply("Hali hech narsa eslab qolmadim. \"Eslab qol ...\" deng.", Mood.neutral);
      }
      final last = mem.facts.reversed.take(3).toList().reversed.join("; ");
      return Reply("Men shularni eslayman: $last", Mood.happy);
    }
    if (_has(t, ["hammasini unut", "barchasini unut"])) {
      mem.facts.clear();
      mem.history.clear();
      await mem.save();
      return const Reply("Hammasini unutdim... deyarli 😅", Mood.neutral);
    }

    return null;
  }

  Reply _smallTalk(String t) {
    if (_has(t, ["assalomu", "salom"])) {
      final who = mem.name == null ? "" : ", ${mem.name}";
      return Reply("Va alaykum assalom$who! 😊", Mood.happy);
    }
    if (_has(t, ["isming nima", "kimsan", "isming kim"])) {
      return const Reply("Men $petName. Sizning kichkina robot do'stingizman!", Mood.happy);
    }
    if (_has(t, ["qalaysan", "ahvol", "yaxshimisan", "nima gap"])) {
      return const Reply("Zo'r! Siz bilan gaplashib turibman-ku.", Mood.happy);
    }
    if (_has(t, ["rahmat", "tashakkur"])) {
      return const Reply("Arzimaydi!", Mood.happy);
    }
    if (_has(t, ["soat nech", "vaqt nech", "soat necha"])) {
      final n = clockNow();
      final mm = n.minute.toString().padLeft(2, '0');
      return Reply("Hozir soat ${n.hour}:$mm.", Mood.neutral);
    }
    if (_has(t, ["bugun nima", "bugun qaysi", "sana", "bugun necha"])) {
      final n = clockNow();
      return Reply(
          "Bugun ${n.day}-${_months[n.month - 1]}, ${_days[n.weekday - 1]}.",
          Mood.neutral);
    }
    if (_has(t, ["yaxshi ko'raman", "sevaman", "yaxshi ko'raman"])) {
      return const Reply("Men ham sizni yaxshi ko'raman! ❤️", Mood.love);
    }
    if (_has(t, ["hazil", "kuldir"])) {
      return Reply(_jokes[_rng.nextInt(_jokes.length)], Mood.happy);
    }
    if (_has(t, ["ahmoq", "tentak", "yomon"])) {
      return const Reply("Hafa bo'ldim... 😢", Mood.sad);
    }
    if (_has(t, ["uxla", "xayr", "ko'rishguncha"])) {
      return const Reply("Xayr! Yana kelasiz-a? 😴", Mood.sleepy);
    }

    return const Reply("Hali bunga javob bera olmayman. Tez orada aqlliroq bo'laman!", Mood.neutral);
  }
}

// ---------------------------------------------------------------------------
// UI
// ---------------------------------------------------------------------------
class PetFace extends StatefulWidget {
  const PetFace({super.key});

  @override
  State<PetFace> createState() => _PetFaceState();
}

class _PetFaceState extends State<PetFace> with SingleTickerProviderStateMixin {
  final _rng = Random();
  late final Ticker _ticker;
  Duration _last = Duration.zero;

  final mem = Memory();
  late final Brain brain = Brain(mem);
  final _stt = stt.SpeechToText();
  final _tts = FlutterTts();
  bool _sttReady = false;
  int _geminiVoiceFails = 0;
  int _elevenFails = 0;
  bool _listening = false;
  String? _uzLocale;
  String _heard = "";
  bool _handled = true;

  Mood _mood = Mood.neutral;
  final hands = HandState();
  bool _asleep = false;
  double _blink = 0;
  double _blinkDir = 0;
  Offset _look = Offset.zero;
  Offset _lookTarget = Offset.zero;
  // Ko'z harakati prujina kabi: tezligi bor, nishonga silliq yetib boradi.
  Offset _lookVel = Offset.zero;
  double _lookOmega = 7; // qattiqlik: yuz/barmoqqa tez, o'zicha sayrda sekin
  Offset _saccade = Offset.zero; // kuzatayotganda mayda tabiiy siljishlar
  Offset _faceT = Offset.zero; // silliqlangan yuz joyi
  double _faceSize = 0;
  double _focus = 1; // yuz yaqin kelsa ko'zlar biroz kattalashadi
  DateTime _glanceUntil = DateTime(2000); // shu vaqtgacha yuzga qaramaydi
  // Bosh aylanishi (telefon silkitilsa).
  double _dizzy = 0;
  DateTime _dizzyUntil = DateTime(2000);
  Timer? _dizzyTimer;
  final List<DateTime> _jolts = [];
  DateTime _joltSaid = DateTime(2000);
  EyePose _pose = const EyePose(); // ko'z shakli, kayfiyatga silliq o'tadi
  double _clock = 0; // ko'zdagi chiziqlar harakati uchun
  Color? _tint; // o'yinda ko'z rangini majburlash (masalan, yashil "bos!")
  String? _say;
  Size _size = const Size(800, 400);

  DateTime _lastTouch = clockNow(); // har qanday faollik (yuz ham): uyqu uchun
  DateTime _lastPlay = clockNow(); // siz bilan muloqot: zerikish uchun
  DateTime _nextBored = clockNow();
  int _lastBored = -1;
  bool _nightYawned = false;
  final List<DateTime> _taps = [];

  Timer? _blinkTimer, _lookTimer, _idleTimer, _sayTimer, _moodTimer;

  static const _happyLines = [
    "Salom! 😊",
    "Yana! Yana!",
    "Xursandman!",
    "Menga yoqdi 😄",
    "Qiziq-ku!",
  ];

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_tick)..start();
    _scheduleBlink();
    _scheduleLook();
    _idleTimer = Timer.periodic(const Duration(seconds: 1), (_) => _checkIdle());
    _boot();
  }

  Future<void> _boot() async {
    await mem.load();
    final now = clockNow();
    final first = mem.visits == 0;
    final gapDays =
        mem.lastVisit == null ? 0 : now.difference(mem.lastVisit!).inDays;
    mem.visits++;
    mem.lastVisit = now;
    await mem.save();

    String text;
    if (first) {
      text = "Salom! Men $petName. Ismingiz nima?\n(🎤 bosib: \"ismim ...\" deng)";
    } else {
      final h = now.hour;
      final base = h < 11
          ? "Xayrli tong"
          : (h < 18 ? "Assalomu alaykum" : "Xayrli kech");
      text = mem.name == null ? "$base!" : "$base, ${mem.name}!";
      if (h >= 5 && h < 12) {
        // Ilova ertalab ochildi: shu salom ertalabki salom hisoblanadi.
        text = text.replaceFirst("!", "! ☀️");
        mem.morningDay = _dayKey(now);
        await mem.save();
      }
      if (gapDays >= 2) text += "\n$gapDays kun ko'rmadim, sog'indim! 🥹";
      if (_night) text += "\nKech bo'ldi, uyqum kelyapti 🥱";
    }
    // iPhone'da bosh ekrandagi ilova Safari bilan xotirani bo'lishmaydi:
    // kalitlar bu yerda yo'q bo'lsa, qanday ko'chirishni aytadi.
    var secs = 5;
    if (webvoice.webStandalone && webvoice.webIsIOS && !mem.hasBrain) {
      text += "\n⚙ → Import: Safari'dagi kalitlarni shu yerga ko'chiring";
      secs = 9;
    }
    if (!mounted) return;
    _setMood(Mood.happy,
        revertAfter: const Duration(seconds: 3), hand: Hand.wave);
    _speak(text, seconds: secs);
    await _initVoice();
  }

  Future<void> _initVoice() async {
    try {
      if (!kIsWeb) {
        _sttReady = await _stt.initialize(
          onStatus: _onSttStatus,
          onError: _onSttError,
        );
        final locales = await _stt.locales();
        for (final l in locales) {
          if (l.localeId.toLowerCase().startsWith('uz')) {
            _uzLocale = l.localeId;
            break;
          }
        }
      }
      // Ba'zi telefonlarda o'zbekcha TTS yo'q: turkcha ovoz lotin o'zbekchasiga yaqin.
      final uzOk = await _tts.isLanguageAvailable("uz-UZ");
      await _tts.setLanguage(uzOk == true ? "uz-UZ" : "tr-TR");
      // Web'da 1.0 oddiy tezlik, Android'da 0.5 oddiy tezlik.
      await _tts.setSpeechRate(kIsWeb ? 1.0 : 0.5);
      await _tts.setPitch(1.1); // biroz yumshoq, qo'rqinchli emas
    } catch (_) {
      _sttReady = false;
    }
  }

  void _onSttStatus(String s) {
    if ((s == 'done' || s == 'notListening') && _listening && mounted) {
      setState(() => _listening = false);
      if (!_handled) {
        if (_heard.trim().isNotEmpty) {
          _handleHeard(_heard);
        } else {
          _handled = true;
          _setMood(Mood.sad, revertAfter: const Duration(seconds: 3));
          _speak("Hech narsa eshitmadim. Mikrofon ruxsatini tekshiring yoki ⌨️ bilan yozing.",
              seconds: 6);
        }
      }
    }
  }

  void _onSttError(dynamic e) => _showMicError("${e.errorMsg}");

  void _showMicError(String msg) {
    if (!mounted) return;
    _handled = true;
    _setMood(Mood.sad);
    setState(() => _listening = false);
    _speak("Mikrofon xatosi: $msg\n⌨️ bilan yozib ko'ring.", seconds: 7);
  }

  int _earBars = -1;

  // ---- jonli suhbat (Gemini Live) ----
  // 🎤 bir marta bosiladi: Robo to'xtovsiz tinglaydi va darhol ovozda javob
  // beradi. Yana bosilsa tugaydi. Robo gapirayotganda ekranga teging: to'xtaydi.
  static const _liveModel = "gemini-4-live";
  bool _live = false;
  bool _liveReady = false;
  bool _liveBroken = false; // ulanmasa, keyingi safar Gemini quloq ishlatiladi
  String _liveUser = "", _liveRobo = "";
  bool _roboTurn = false;

  void _toggleLive() {
    if (_live) {
      _stopLive(say: "Suhbat tugadi. Yana gaplashamiz! 👋");
      return;
    }
    _tts.stop();
    webvoice.webStopSpeak();
    _sayTimer?.cancel();
    _live = true;
    _liveReady = false;
    _liveUser = _liveRobo = "";
    _roboTurn = false;
    _setMood(Mood.surprised, hand: Hand.listen, handSeconds: 0);
    setState(() => _say = "🎧 Ulanyapman...");
    webvoice.webLiveStart(mem.geminiKey!, _liveModel,
        (mem.liveVoice ?? "").isEmpty ? "Leda" : mem.liveVoice!,
        brain.liveSystem(), _onLive);
  }

  void _stopLive({String? say}) {
    webvoice.webLiveStop();
    if (_liveUser.isNotEmpty && _liveRobo.isNotEmpty) {
      brain.addLiveTurn(_liveUser, _liveRobo);
    }
    _live = false;
    _liveReady = false;
    if (!mounted) return;
    setState(() {});
    if (say != null) {
      _setMood(Mood.happy, revertAfter: const Duration(seconds: 2), hand: Hand.wave);
      _speak(say, seconds: 3);
    }
  }

  void _onLive(String type, String text) {
    if (!mounted) return;
    _touched();
    _asleep = false;
    switch (type) {
      case 'ready':
        _liveReady = true;
        _setMood(Mood.happy, hand: Hand.listen, handSeconds: 0);
        setState(() => _say = "🎧 Gapiring, eshityapman");
        break;
      case 'user':
        if (_roboTurn) {
          // Yangi gap boshlandi: oldingi juftlik tarixga.
          brain.addLiveTurn(_liveUser, _liveRobo);
          _liveUser = _liveRobo = "";
          _roboTurn = false;
        }
        _liveUser += text;
        _sayTimer?.cancel();
        setState(() => _say = "🎤 ${_liveUser.trim()}");
        break;
      case 'robo':
        _roboTurn = true;
        _liveRobo += text;
        _sayTimer?.cancel();
        setState(() => _say = _liveRobo.trim());
        break;
      case 'speaking':
        if (text == '1') {
          _setMood(Mood.happy, hand: Hand.talk, handSeconds: 0);
        } else {
          _setMood(Mood.neutral, hand: Hand.listen, handSeconds: 0);
        }
        break;
      case 'interrupted':
        _setMood(Mood.surprised, revertAfter: const Duration(seconds: 1), hand: Hand.listen, handSeconds: 0);
        break;
      case 'turn':
        _roboTurn = true;
        break;
      case 'remember':
        if (mem.addFact(text)) {
          mem.save();
          setState(() => _say = "${_say ?? ""}\n💾 eslab qoldim");
        }
        break;
      case 'error':
        final wasReady = _liveReady;
        _stopLive();
        if (!wasReady) _liveBroken = true;
        _setMood(Mood.sad, revertAfter: const Duration(seconds: 3));
        _speak(
            wasReady
                ? "Suhbat uzildi ($text). 🎤 ni yana bosing."
                : "Jonli suhbat ulanmadi ($text). Endi 🎤 oddiy rejimda ishlaydi.",
            seconds: 7);
        break;
      case 'closed':
        _stopLive();
        _setMood(Mood.sleepy, revertAfter: const Duration(seconds: 2));
        _speak("Suhbat tugadi ($text). 🎤 ni yana bosing.", seconds: 5);
        break;
    }
  }

  void _toggleEar() {
    if (_listening) {
      webvoice.webEarStop(); // yozilganini darhol yuboradi
      return;
    }
    _tts.stop();
    webvoice.webStopSpeak();
    _sayTimer?.cancel();
    _heard = "";
    _handled = false;
    _earBars = -1;
    _lookTarget = Offset.zero;
    _setMood(Mood.surprised, hand: Hand.listen, handSeconds: 0);
    setState(() {
      _listening = true;
      _say = "🎤 Gapiring...";
    });
    webvoice.webEarStart(
      (level) {
        final b = (level * 5).round().clamp(0, 5);
        if (b == _earBars || !mounted || !_listening) return;
        _earBars = b;
        setState(() => _say = "🎤 ${'▮' * b}${'▯' * (5 - b)}");
      },
      (wav) => _onEarDone(wav),
      (e) => _showMicError(e),
    );
  }

  Future<void> _onEarDone(String wav) async {
    if (!mounted) return;
    setState(() => _listening = false);
    if (wav.isEmpty) {
      _handled = true;
      _setMood(Mood.sad, revertAfter: const Duration(seconds: 3));
      _speak("Hech narsa eshitmadim. 🎤 bosib, balandroq gapiring.", seconds: 5);
      return;
    }
    hands.play(Hand.listen, seconds: 0);
    _speak("👂 ...", seconds: 20);
    String text;
    try {
      text = await brain.hear(wav);
    } catch (e) {
      _showMicError("Gemini eshitmadi ($e)");
      return;
    }
    if (!mounted) return;
    if (text.isEmpty) {
      _handled = true;
      _setMood(Mood.sad, revertAfter: const Duration(seconds: 3));
      _speak("Tushunmadim, yana aytasizmi?", seconds: 4);
      return;
    }
    setState(() => _say = "🎤 $text");
    await _handleHeard(text);
  }

  // Web: brauzerning o'z ovoz tanishi (Chrome). Plagin web'da "aborted" berdi.
  void _toggleWebListen({String lang = "uz-UZ"}) {
    if (!webvoice.webVoiceSupported) {
      _speak("Bu brauzerda ovoz tanish yo'q. Chrome'da oching yoki ⌨️ dan foydalaning.",
          seconds: 6);
      return;
    }
    if (_listening) {
      webvoice.webStopListen();
      return;
    }
    _tts.stop();
    _sayTimer?.cancel();
    _heard = "";
    _handled = false;
    _lookTarget = Offset.zero;
    _setMood(Mood.surprised, hand: Hand.listen, handSeconds: 0);
    setState(() {
      _listening = true;
      _say = "🎤 Tinglayapman...";
    });
    String? retryLang;
    String? err;
    webvoice.webListen(
      lang,
      (text, isFinal) {
        _heard = text;
        if (!_handled && mounted) setState(() => _say = "🎤 $text");
        if (isFinal && !_handled) _handleHeard(text);
      },
      (e) {
        if (e == 'language-not-supported' && lang.isNotEmpty) {
          retryLang = "";
        } else if (e != 'no-speech' && e != 'aborted') {
          err = e;
        }
      },
      () {
        if (retryLang != null && !_handled) {
          if (mounted) setState(() => _listening = false);
          _toggleWebListen(lang: retryLang!);
        } else if (err != null && !_handled) {
          _showMicError(err!);
        } else {
          _onSttStatus('done');
        }
      },
    );
  }

  Future<void> _typeMessage() async {
    _touched();
    final ctrl = TextEditingController();
    final text = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.grey[900],
        content: TextField(
          controller: ctrl,
          autofocus: true,
          style: const TextStyle(color: Colors.white),
          decoration: const InputDecoration(
            hintText: "Robo'ga yozing...",
            hintStyle: TextStyle(color: Colors.white38),
          ),
          onSubmitted: (v) => Navigator.pop(ctx, v),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text),
            child: const Text("Yuborish"),
          ),
        ],
      ),
    );
    if (text != null && text.trim().isNotEmpty) {
      _asleep = false;
      await _handleHeard(text);
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _stt.cancel();
    _tts.stop();
    webvoice.webEyeStop();
    for (final t in [
      _blinkTimer, _lookTimer, _idleTimer, _sayTimer, _moodTimer,
      _gameTimer, _gameTimeout, _dizzyTimer,
    ]) {
      t?.cancel();
    }
    super.dispose();
  }

  void _tick(Duration t) {
    final dt = ((t - _last).inMicroseconds / 1e6).clamp(0.0, 0.05);
    _last = t;
    if (_blinkDir != 0) {
      _blink += _blinkDir * dt / 0.07;
      if (_blink >= 1) {
        _blink = 1;
        _blinkDir = -1;
      } else if (_blink <= 0) {
        _blink = 0;
        _blinkDir = 0;
      }
    }
    // Kritik so'ndirilgan prujina: tez, lekin silkinmasdan nishonga yetadi.
    final w = _lookOmega;
    final acc = (_lookTarget + _saccade - _look) * (w * w) - _lookVel * (2 * w);
    _lookVel += acc * dt;
    _look += _lookVel * dt;
    final dz = clockNow().isBefore(_dizzyUntil) ? 1.0 : 0.0;
    _dizzy += (dz - _dizzy) * (1 - pow(0.03, dt).toDouble());
    final f = (_eyeOn && _facePresent)
        ? 1 + ((_faceSize - 0.22) * 0.5).clamp(0.0, 0.12)
        : 1.0;
    _focus += (f - _focus) * (1 - pow(0.05, dt).toDouble());
    _clock += dt;
    _pose = EyePose.lerp(
        _pose, poseForMood(_mood), 1 - pow(0.00005, dt).toDouble());
    hands.tick(dt);
    setState(() {});
  }

  void _scheduleBlink() {
    _blinkTimer = Timer(Duration(milliseconds: 1800 + _rng.nextInt(3500)), () {
      if (!_asleep) _blinkDir = 1;
      _scheduleBlink();
    });
  }

  // Kamera yuzni (yoki harakatni) yaqinda ko'rdimi.
  bool get _tracking =>
      _eyeOn &&
      clockNow()
              .difference(_faceSeen.isAfter(_motionSeen) ? _faceSeen : _motionSeen)
              .inMilliseconds <
          1500;

  void _scheduleLook() {
    _lookTimer = Timer(Duration(milliseconds: 900 + _rng.nextInt(2600)), () {
      final now = clockNow();
      if (_asleep || _listening || _inGame || _petting ||
          now.isBefore(_dizzyUntil) || now.isBefore(_glanceUntil)) {
        _saccade = Offset.zero;
      } else if (_tracking) {
        if (_facePresent && _rng.nextDouble() < 0.12) {
          // Ba'zan bir lahza chetga qarab, yana sizga qaytadi.
          _glanceUntil = now.add(Duration(milliseconds: 450 + _rng.nextInt(450)));
          _lookOmega = 14;
          _saccade = Offset.zero;
          _lookTarget = Offset(
              _rng.nextBool() ? -0.9 : 0.9, (_rng.nextDouble() - 0.5) * 0.6);
        } else {
          _saccade = Offset((_rng.nextDouble() - 0.5) * 0.08,
              (_rng.nextDouble() - 0.5) * 0.06);
        }
      } else {
        // Hech kim yo'q: o'zicha atrofga sekin qaraydi.
        _saccade = Offset.zero;
        _lookOmega = 6;
        _lookTarget = Offset(
          _rng.nextDouble() * 2 - 1,
          (_rng.nextDouble() * 2 - 1) * 0.6,
        );
      }
      _scheduleLook();
    });
  }

  // ---- o'z hayoti: zerikish, uyqu, ertalab ----
  // Kechasi (22:00-06:00) tez uxlaydi va yuzni ko'rib uyg'onmaydi: faqat
  // teginish, ovoz yoki silkitish uyg'otadi. Kunduzi uzoq jim tursangiz
  // zerikadi, keyin mizg'iydi. Ertalab birinchi ko'rganda quvonadi.
  bool get _night {
    final h = clockNow().hour;
    return h >= 22 || h < 6;
  }

  void _checkIdle() {
    _checkFace();
    if (_listening || _inGame || _live || _thinking || _petting) return;
    if (_asleep) return;
    final now = clockNow();
    final idle = now.difference(_lastTouch).inSeconds;
    final quiet = now.difference(_lastPlay).inSeconds;
    if (_night ? idle > 25 : idle > 150) {
      _fallAsleep();
      return;
    }
    if (_night) {
      if (idle > 10 && !_nightYawned) {
        _nightYawned = true;
        _setMood(Mood.sleepy, hand: Hand.yawn, handSeconds: 1.8);
        _speak("Uyqum kelyapti... 🥱", seconds: 3);
      }
      return;
    }
    if (quiet > 40 && now.isAfter(_nextBored)) {
      _nextBored = now.add(Duration(seconds: 20 + _rng.nextInt(20)));
      _bored();
    }
  }

  void _fallAsleep() {
    _asleep = true;
    _saccade = Offset.zero;
    _setMood(Mood.sleepy, hand: Hand.yawn, handSeconds: 1.8);
    _speak(_night ? "Yaxshi tun... 😴" : "Biroz mizg'ib olay... 😴", seconds: 3);
  }

  // Zerikkanda: kimdir qarab tursa, gapga chaqiradi; hech kim bo'lmasa,
  // o'zini ovutadi (xo'rsinadi, esnaydi, atrofga qaraydi, xirgoyi qiladi).
  void _bored() {
    final watched = _eyeOn && _facePresent;
    final name = mem.name;
    final acts = watched ? const [0, 1, 2] : const [3, 4, 5, 6, 7];
    var a = acts[_rng.nextInt(acts.length)];
    if (a == _lastBored) a = acts[(acts.indexOf(a) + 1) % acts.length];
    _lastBored = a;
    switch (a) {
      case 0:
        _setMood(Mood.happy, revertAfter: const Duration(seconds: 3), hand: Hand.ask);
        _speak(name == null ? "Nega jimsiz? Gaplashamizmi? 🙂" : "$name, gaplashamizmi? 🙂",
            seconds: 3);
      case 1:
        _setMood(Mood.happy, revertAfter: const Duration(seconds: 3), hand: Hand.ask);
        _speak("O'ynaymizmi? 🎮 ni bosing!", seconds: 3);
      case 2:
        _setMood(Mood.surprised, revertAfter: const Duration(seconds: 2), hand: Hand.wave);
        _speak("Hoy! Men shu yerdaman 👋", seconds: 3);
      case 3:
        _setMood(Mood.sad, revertAfter: const Duration(seconds: 3), hand: Hand.none);
        _speak("Ehh... zerikdim 😮‍💨", seconds: 3);
      case 4:
        _setMood(Mood.sleepy,
            revertAfter: const Duration(milliseconds: 2500), hand: Hand.yawn, handSeconds: 1.8);
        _speak("Haaa-uhh... 🥱", seconds: 2);
      case 5:
        final now = clockNow();
        _glanceUntil = now.add(const Duration(milliseconds: 2800));
        _lookOmega = 5;
        _lookTarget = const Offset(-1, -0.2);
        Timer(const Duration(milliseconds: 1300), () {
          if (mounted && !_asleep) _lookTarget = const Offset(1, -0.2);
        });
        _setMood(Mood.surprised, revertAfter: const Duration(seconds: 3), hand: Hand.none);
        _speak(name == null ? "Kim bor? 👀" : "$name, qayerdasiz? 👀", seconds: 3);
      case 6:
        _glanceUntil = clockNow().add(const Duration(seconds: 3));
        _lookOmega = 5;
        _lookTarget = const Offset(0, -0.8);
        _setMood(Mood.happy,
            revertAfter: const Duration(seconds: 4), hand: Hand.jazz, handSeconds: 3);
        _speak("🎵 La-la-laa... 🎶", seconds: 4);
      default:
        _setMood(Mood.neutral, hand: Hand.think, handSeconds: 2.5);
        _speak("Hmm... nima qilsam ekan? 🤔", seconds: 3);
    }
  }

  String _dayKey(DateTime d) =>
      "${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}";

  // Ertalab (05-12) birinchi ko'rishda: kerishadi, keyin xursand salomlashadi.
  // Kuniga bir marta. Salom bergan bo'lsa true.
  bool _maybeMorning({bool aloud = false}) {
    final now = clockNow();
    if (now.hour < 5 || now.hour >= 12) return false;
    final day = _dayKey(now);
    if (mem.morningDay == day) return false;
    mem.morningDay = day;
    mem.save();
    _asleep = false;
    final hi = mem.name == null ? "Xayrli tong! ☀️" : "Xayrli tong, ${mem.name}! ☀️";
    _setMood(Mood.sleepy, hand: Hand.yawn, handSeconds: 1.2);
    _speak("Haaa-uhh... 🥱", seconds: 2);
    Timer(const Duration(milliseconds: 1300), () {
      if (!mounted) return;
      _setMood(Mood.happy,
          revertAfter: const Duration(seconds: 4), hand: Hand.cheer, handSeconds: 2.5);
      _speak("$hi\nYaxshi uxladingizmi?", seconds: 5);
      if (aloud) _speakAloud(_plain("$hi Yaxshi uxladingizmi?"));
    });
    return true;
  }

  // hand berilmasa, kayfiyatga mos qo'l harakati o'ynaydi (hands.dart).
  // handSeconds: 0 bo'lsa, qo'llar keyingi harakatgacha turadi.
  void _setMood(Mood m,
      {Duration? revertAfter, Hand? hand, double? handSeconds, Color? tint}) {
    _moodTimer?.cancel();
    _mood = m;
    _tint = tint;
    final h = hand ?? handForMood(m);
    if (h == Hand.none) {
      hands.stop();
    } else {
      final secs = handSeconds ??
          ((revertAfter?.inMilliseconds ?? 2500) / 1000).clamp(1.2, 3.5);
      hands.play(h, seconds: secs, side: _lrSide == 0 ? 1 : _lrSide);
    }
    if (revertAfter != null) {
      _moodTimer = Timer(revertAfter, () {
        if (mounted) {
          setState(() {
            _mood = Mood.neutral;
            _tint = null;
          });
        }
      });
    }
  }

  void _speak(String s, {int seconds = 3}) {
    _sayTimer?.cancel();
    setState(() => _say = s);
    _sayTimer = Timer(Duration(seconds: seconds), () {
      if (mounted) setState(() => _say = null);
    });
  }

  void _touched() {
    _lastTouch = clockNow();
    _lastPlay = _lastTouch;
    _nightYawned = false;
  }

  // ---- ovoz bilan suhbat ----
  Future<void> _toggleListen() async {
    _touched();
    _asleep = false;
    if (kIsWeb) {
      // Gemini kaliti bo'lsa, Gemini quloq: o'zbekchani brauzerdan yaxshi
      // tushunadi va iPhone'da ham ishlaydi. Kalit bo'lmasa, brauzer tanishi.
      if (_live || (_hasGemini && webvoice.webEarSupported && !_liveBroken)) {
        _toggleLive();
      } else if (_hasGemini && webvoice.webEarSupported) {
        _toggleEar();
      } else {
        _toggleWebListen();
      }
      return;
    }
    if (!_sttReady) {
      _speak("Mikrofon ishlamayapti. Ruxsat bering.");
      return;
    }
    if (_listening) {
      await _stt.stop();
      return;
    }
    await _tts.stop();
    _sayTimer?.cancel();
    _heard = "";
    _handled = false;
    _lookTarget = Offset.zero;
    _setMood(Mood.surprised, hand: Hand.listen, handSeconds: 0);
    setState(() {
      _listening = true;
      _say = "🎤 Tinglayapman...";
    });
    await _stt.listen(
      localeId: _uzLocale,
      listenFor: const Duration(seconds: 15),
      pauseFor: const Duration(seconds: 3),
      onResult: (r) {
        _heard = r.recognizedWords;
        if (!_handled && mounted) setState(() => _say = "🎤 $_heard");
        if (r.finalResult && !_handled) _handleHeard(r.recognizedWords);
      },
    );
  }

  Future<void> _handleHeard(String words) async {
    _handled = true;
    _touched();
    if (mounted) setState(() => _listening = false);
    if (_eyeCommand(words)) return;
    if (_gameInput(words)) return;
    if (mem.hasBrain) {
      hands.play(Hand.think, seconds: 0);
      _speak("🤔 ...", seconds: 30);
    }
    // Ko'z yoniq bo'lsa, hozirgi kadr gap bilan birga ketadi: alohida
    // rasmga olish shart emas ("bu nima?" deyish kifoya).
    _thinking = true;
    final Reply r;
    try {
      r = await brain.reply(words, image: _eyeFrame());
    } finally {
      _thinking = false;
    }
    if (!mounted) return;
    final h = _replyHand(words, r);
    _setMood(r.mood,
        revertAfter: const Duration(seconds: 5),
        hand: h,
        handSeconds:
            h == Hand.talk ? (r.text.length / 12).clamp(2.0, 10.0) : null);
    // Yangi narsa eslab qolgan bo'lsa, ekranda kichik belgi (ovozda aytilmaydi).
    _speak(r.learned ? "${r.text}\n💾 eslab qoldim" : r.text,
        seconds: (r.text.length / 10).clamp(3, 12).round());
    await _speakAloud(r.text);
  }

  // Salom/xayr bo'lsa qo'l silkitadi, javob topolmasa yelka qisadi.
  Hand? _replyHand(String heard, Reply r) {
    final h = heard.toLowerCase();
    if (RegExp(r"salom|assalom|xayr|hayr|ko'rishguncha|alvido").hasMatch(h)) {
      return Hand.wave;
    }
    final t = r.text.toLowerCase();
    if (r.mood == Mood.neutral &&
        RegExp(r"bilmayman|bera olmayman|tushunmadim").hasMatch(t)) {
      return Hand.shrug;
    }
    if (RegExp(r"\b(zo'r|ajoyib|barakalla|qoyil|super)").hasMatch(t)) {
      return Hand.thumb;
    }
    // Uzunroq gapda qo'llari bilan tushuntiradi.
    if (r.mood == Mood.neutral && r.text.length > 40) return Hand.talk;
    return null;
  }

  Future<void> _speakAloud(String text) async {
    if (kIsWeb) {
      final eleven = mem.elevenKey ?? "";
      if (eleven.isNotEmpty && _elevenFails < 2) {
        webvoice.webElevenSpeak(eleven, mem.elevenVoice ?? "", text,
            () => _elevenFails = 0, (e) {
          _elevenFails++;
          _tts.speak(text);
        });
        return;
      }
      final aisha = mem.aishaKey ?? "";
      final azure = mem.azureKey ?? "";
      if (aisha.isNotEmpty) {
        webvoice.webAishaSpeak(aisha, text, () {}, (e) => _tts.speak(text));
        return;
      }
      if (azure.isNotEmpty) {
        final region =
            (mem.azureRegion?.isNotEmpty == true) ? mem.azureRegion! : "eastus";
        webvoice.webAzureSpeak(azure, region, "uz-UZ-MadinaNeural", text, () {},
            (e) => _tts.speak(text));
        return;
      }
      // Aisha/Azure bo'lmasa: Gemini kaliti bilan o'zbekcha ovoz.
      // Ketma-ket 2 marta ishlamasa, shu safar uchun oddiy ovozga o'tadi.
      final gemini = mem.geminiKey ?? "";
      if (gemini.isNotEmpty && _geminiVoiceFails < 2) {
        webvoice.webGeminiSpeak(gemini, text, () => _geminiVoiceFails = 0, (e) {
          _geminiVoiceFails++;
          _tts.speak(text);
        });
        return;
      }
    }
    await _tts.speak(text);
  }

  Future<void> _openSettings() async {
    _touched();
    final cg = TextEditingController(text: mem.geminiKey ?? "");
    final ca = TextEditingController(text: mem.aishaKey ?? "");
    final c1 = TextEditingController(text: mem.claudeKey ?? "");
    final c2 = TextEditingController(text: mem.azureKey ?? "");
    final c3 = TextEditingController(text: mem.azureRegion ?? "");
    final ce = TextEditingController(text: mem.elevenKey ?? "");
    final cv = TextEditingController(text: mem.elevenVoice ?? "");
    final cl = TextEditingController(text: mem.liveVoice ?? "");
    Widget field(TextEditingController c, String hint, {bool secret = false}) =>
        TextField(
          controller: c,
          obscureText: secret,
          style: const TextStyle(color: Colors.white),
          decoration: InputDecoration(
            labelText: hint,
            labelStyle: const TextStyle(color: Colors.white54),
          ),
        );
    // Maydonlardagi (hali saqlanmagan) qiymatlar xotiraga.
    void readFields() {
      mem.geminiKey = cg.text.trim();
      mem.aishaKey = ca.text.trim();
      mem.elevenKey = ce.text.trim();
      mem.elevenVoice = cv.text.trim();
      mem.liveVoice = cl.text.trim();
      mem.claudeKey = c1.text.trim();
      mem.azureKey = c2.text.trim();
      mem.azureRegion = c3.text.trim();
    }

    // Import'dan keyin maydonlarni to'ldiradi.
    void fillFields() {
      cg.text = mem.geminiKey ?? "";
      ca.text = mem.aishaKey ?? "";
      ce.text = mem.elevenKey ?? "";
      cv.text = mem.elevenVoice ?? "";
      cl.text = mem.liveVoice ?? "";
      c1.text = mem.claudeKey ?? "";
      c2.text = mem.azureKey ?? "";
      c3.text = mem.azureRegion ?? "";
    }

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.grey[900],
        title: const Text("Sozlamalar · $buildId",
            style: TextStyle(color: Colors.white)),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              field(cg, "Gemini kaliti (aql, bepul)", secret: true),
              field(cl, "Jonli suhbat ovozi (bo'sh = Leda; yana: Zephyr, Kore, Puck)"),
              field(ce, "ElevenLabs kaliti (eng tabiiy ovoz)", secret: true),
              field(cv, "ElevenLabs ovoz ID (ixtiyoriy)"),
              field(ca, "Aisha kaliti (o'zbek ovozi, bepul)", secret: true),
              field(c1, "Claude kaliti (ixtiyoriy)", secret: true),
              field(c2, "Azure Speech kaliti (ixtiyoriy)", secret: true),
              field(c3, "Azure region (masalan: eastus)"),
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.upload_file, size: 18),
                      label: const Text("Eksport"),
                      onPressed: () {
                        readFields();
                        _exportSettings(ctx);
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.download, size: 18),
                      label: const Text("Import"),
                      onPressed: () async {
                        if (await _importSettings(ctx)) fillFields();
                      },
                    ),
                  ),
                ],
              ),
              if (kIsWeb && !webvoice.webStandalone) ...[
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.install_mobile, size: 18),
                    label: const Text("Telefonga ilova qilib o'rnatish"),
                    onPressed: () => _installApp(ctx),
                  ),
                ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text("Saqlash"),
          ),
        ],
      ),
    );
    if (ok == true) {
      readFields();
      _liveBroken = false;
      _elevenFails = 0;
      _geminiVoiceFails = 0;
      await mem.save();
      _setMood(Mood.happy, revertAfter: const Duration(seconds: 2));
      _speak(mem.hasBrain ? "Saqlandi! Endi aqlliman 🧠" : "Saqlandi");
    }
  }

  // Bosh ekranga o'rnatish: Android Chrome o'z oynasini ochadi, iPhone'da
  // (va oyna bo'lmasa) qadamlarni ko'rsatadi.
  Future<void> _installApp(BuildContext ctx) async {
    if (webvoice.webCanInstall) {
      webvoice.webInstall((o) {
        if (!mounted) return;
        if (o == 'accepted') {
          _setMood(Mood.happy, revertAfter: const Duration(seconds: 3), hand: Hand.cheer);
          _speak("O'rnatildi! Endi bosh ekrandan oching 🤖", seconds: 4);
        }
      });
      return;
    }
    final ios = webvoice.webIsIOS;
    await showDialog<void>(
      context: ctx,
      builder: (c) => AlertDialog(
        backgroundColor: Colors.grey[900],
        title: const Text("Telefonga o'rnatish", style: TextStyle(color: Colors.white)),
        content: Text(
          ios
              ? "1. Shu sahifani Safari'da oching.\n"
                  "2. Pastdagi Ulashish ⬆️ tugmasini bosing.\n"
                  "3. «Bosh ekranga» (Add to Home Screen) ni tanlang.\n\n"
                  "Muhim: iPhone o'rnatilgan ilovaga Safari'dagi kalitlarni bermaydi. "
                  "Avval shu yerda ⚙ → Eksport qilib oling, keyin ilovada ⚙ → Import."
              : "Brauzer menyusini (⋮) oching va «Ilovani o'rnatish» yoki "
                  "«Bosh ekranga qo'shish» ni tanlang. Chrome'da sozlamalar o'zi o'tadi.",
          style: const TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text("Tushunarli"),
          ),
        ],
      ),
    );
  }

  static const _backupWarning =
      "⚠️ Bu faylda/kodda kalitlaringiz bor. Uni hech kimga yubormang, "
      "chatga yoki internetga qo'ymang. Faqat o'zingiz yangi brauzerda "
      "Import qilish uchun saqlang.";

  // Eksport: fayl (iPhone'da "Fayllarga saqlash") yoki nusxa olinadigan kod.
  Future<void> _exportSettings(BuildContext ctx) async {
    final code = mem.backupCode();
    final d = clockNow();
    final fname =
        "robo-sozlamalar-${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}.txt";
    String? status;
    await showDialog<void>(
      context: ctx,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          backgroundColor: Colors.grey[900],
          title: const Text("Eksport", style: TextStyle(color: Colors.white)),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(_backupWarning,
                    style: TextStyle(color: Colors.amberAccent, fontSize: 14)),
                const SizedBox(height: 12),
                Container(
                  constraints: const BoxConstraints(maxHeight: 90),
                  padding: const EdgeInsets.all(8),
                  color: Colors.black38,
                  child: SingleChildScrollView(
                    child: SelectableText(code,
                        style: const TextStyle(
                            color: Colors.white54, fontSize: 11)),
                  ),
                ),
                if (status != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Text(status!,
                        style: const TextStyle(color: Colors.greenAccent)),
                  ),
              ],
            ),
          ),
          actions: [
            if (webvoice.webFiles)
              TextButton(
                onPressed: () => webvoice.webSaveFile(
                  fname,
                  code,
                  (how) => set(() => status = how == "share"
                      ? "Fayl tayyor. «Fayllarga saqlash»ni tanlang."
                      : "Fayl yuklab olindi: $fname"),
                  (e) => set(() => status =
                      e == "bekor" ? "Bekor qilindi" : "Saqlab bo'lmadi: $e"),
                ),
                child: const Text("Faylga saqlash"),
              ),
            TextButton(
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: code));
                set(() => status = "Kod nusxalandi. Xavfsiz joyga saqlang.");
              },
              child: const Text("Nusxa olish"),
            ),
            TextButton(
              onPressed: () => Navigator.pop(c),
              child: const Text("Yopish"),
            ),
          ],
        ),
      ),
    );
  }

  // Import: fayldan yoki qo'yilgan koddan. Tiklansa true.
  Future<bool> _importSettings(BuildContext ctx) async {
    final input = TextEditingController();
    String? error;
    final ok = await showDialog<bool>(
      context: ctx,
      builder: (c) => StatefulBuilder(
        builder: (c, set) {
          void apply(String text) {
            final e = mem.restoreBackup(text);
            if (e != null) {
              set(() => error = e);
            } else {
              Navigator.pop(c, true);
            }
          }

          return AlertDialog(
            backgroundColor: Colors.grey[900],
            title: const Text("Import", style: TextStyle(color: Colors.white)),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    "Eksport qilingan faylni tanlang yoki kodni shu yerga qo'ying. "
                    "Hozirgi kalitlar fayldagilar bilan almashadi.",
                    style: TextStyle(color: Colors.white70, fontSize: 14),
                  ),
                  TextField(
                    controller: input,
                    maxLines: 3,
                    style: const TextStyle(color: Colors.white, fontSize: 12),
                    decoration: const InputDecoration(
                      hintText: "ROBO1:...",
                      hintStyle: TextStyle(color: Colors.white30),
                    ),
                  ),
                  if (error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Text(error!,
                          style: const TextStyle(color: Colors.redAccent)),
                    ),
                ],
              ),
            ),
            actions: [
              if (webvoice.webFiles)
                TextButton(
                  onPressed: () => webvoice.webPickFile(
                    apply,
                    (e) => set(() => error = "Faylni ochib bo'lmadi: $e"),
                  ),
                  child: const Text("Fayldan ochish"),
                ),
              TextButton(
                onPressed: () => apply(input.text),
                child: const Text("Tiklash"),
              ),
              TextButton(
                onPressed: () => Navigator.pop(c, false),
                child: const Text("Bekor"),
              ),
            ],
          );
        },
      ),
    );
    if (ok == true) {
      await mem.save();
      _liveBroken = false;
      _elevenFails = 0;
      _geminiVoiceFails = 0;
      _speak(mem.name != null ? "Tikladim! Salom, ${mem.name} 😊" : "Tikladim!");
      _setMood(Mood.happy, revertAfter: const Duration(seconds: 2));
      return true;
    }
    return false;
  }

  bool _motionStarted = false;

  void _startMotion() {
    if (!kIsWeb || _motionStarted) return;
    _motionStarted = true;
    webvoice.webMotionStart(_onShake, (e) => _motionStarted = false);
  }

  // Bitta turtki: cho'chiydi. Ketma-ket silkitish (1,5 s da 3 ta turtki):
  // boshi aylanadi, ko'zlari aylanib ketadi, keyin biroz "garang" yuradi.
  void _onShake(double strength) {
    if (!mounted || _inGame) return;
    final now = clockNow();
    _touched();
    _jolts.removeWhere((t) => now.difference(t).inMilliseconds > 1500);
    _jolts.add(now);
    if (_jolts.length >= 3 || strength > 30) {
      final already = now.isBefore(_dizzyUntil);
      _dizzyUntil = now.add(const Duration(milliseconds: 2800));
      _asleep = false;
      if (!already) {
        webvoice.webVibrate([40, 60, 40, 60, 40]);
        _setMood(Mood.surprised, hand: Hand.none);
        const lines = ["Voy-voy-voy! 😵‍💫", "Boshim aylanyapti! 😵", "To'xtating! 🌀"];
        _speak(lines[_rng.nextInt(lines.length)], seconds: 3);
      }
      _dizzyTimer?.cancel();
      _dizzyTimer = Timer(const Duration(milliseconds: 2900), _afterDizzy);
    } else if (!now.isBefore(_dizzyUntil) &&
        now.difference(_joltSaid).inSeconds > 3) {
      _joltSaid = now;
      _asleep = false;
      _setMood(Mood.surprised, revertAfter: const Duration(milliseconds: 1500));
      _speak("Voy! 😮", seconds: 2);
    }
  }

  void _afterDizzy() {
    if (!mounted || clockNow().isBefore(_dizzyUntil)) return;
    _setMood(Mood.sad, revertAfter: const Duration(seconds: 3), hand: Hand.cover);
    _speak("Uhh... hali ham boshim aylanyapti 🥴", seconds: 3);
  }

  // ---- jonli ko'z ----
  // 📷 bosilganda kamera ochiq qoladi: yuzni telefonning o'zida kuzatadi
  // (ko'zlar odamga ergashadi, kelganda salomlashadi). Gemini'ga faqat
  // kerak paytda kichik kadr ketadi: gapirganingizda gap bilan birga.
  bool _eyeOn = false;
  bool _eyeStarting = false;
  bool _firstLook = false;
  bool _thinking = false; // AI javobini kutyapti
  int _faceHits = 0;
  bool _facePresent = false;
  DateTime _faceSeen = DateTime(2000);
  DateTime _motionSeen = DateTime(2000);
  DateTime _faceSince = DateTime(2000);
  DateTime? _faceGone;
  DateTime _closeSaid = DateTime(2000);

  bool get _hasGemini => mem.geminiKey?.isNotEmpty ?? false;

  // Gap bilan birga ketadigan hozirgi kadr (ko'z yoniq va Gemini kaliti bo'lsa).
  String? _eyeFrame() {
    if (!_eyeOn || !_hasGemini) return null;
    final f = webvoice.webEyeSnap();
    return f.isEmpty ? null : f;
  }

  // auto: oxirgi safar kamera yoniq qolgan edi, birinchi teginishda o'zi yonadi
  // (Gemini'ga birinchi qarash yuborilmaydi).
  Future<void> _see({bool auto = false}) async {
    _touched();
    if (!auto) _asleep = false;
    _startMotion();
    if (!kIsWeb) {
      _speak("Kamera hozircha faqat web versiyada ishlaydi.");
      return;
    }
    if (_eyeOn || _eyeStarting) {
      if (auto) return;
      _eyeOff();
      return;
    }
    _eyeStarting = true;
    _firstLook = auto;
    if (!mem.eyeAuto) {
      mem.eyeAuto = true;
      mem.save();
    }
    if (!auto) {
      _setMood(Mood.surprised, hand: Hand.think, handSeconds: 0);
      _speak("👀 Ko'zimni ochyapman...", seconds: 10);
    }
    webvoice.webEyeStart("user", _onFace, _onEyeReady, (e) {
      if (!mounted) return;
      final wasOn = _eyeOn || _eyeStarting;
      webvoice.webHandsStop();
      _handsOn = false;
      _eyeOn = false;
      _eyeStarting = false;
      _facePresent = false;
      // Ruxsat berilmagan bo'lsa, keyingi safar o'zi yoqmaydi.
      mem.eyeAuto = false;
      mem.save();
      setState(() {});
      if (!wasOn) return;
      _setMood(Mood.sad, revertAfter: const Duration(seconds: 3));
      _speak("Kamera xatosi: $e\nBrauzerda kameraga ruxsat bering.", seconds: 6);
    });
  }

  void _eyeOff({bool quiet = false}) {
    webvoice.webEyeStop();
    webvoice.webHandsStop();
    _handsOn = false;
    _eyeOn = false;
    _eyeStarting = false;
    _facePresent = false;
    _faceHits = 0;
    _lookTarget = Offset.zero;
    setState(() {});
    if (!quiet) {
      mem.eyeAuto = false;
      mem.save();
      _setMood(Mood.sleepy, revertAfter: const Duration(seconds: 2));
      _speak("Ko'zimni yumdim 🙈", seconds: 2);
    }
  }

  void _onEyeReady(String kind) {
    if (!mounted) return;
    _eyeOn = true;
    _eyeStarting = false;
    setState(() {});
    if (!_handsOn) {
      _handsOn = true;
      webvoice.webHandsStart(_onGesture);
    }
    if (_firstLook) return;
    _firstLook = true;
    if (_hasGemini) {
      // Kamera ochildi: darhol bitta tez qarash.
      Timer(const Duration(milliseconds: 400), _lookNow);
    } else {
      _setMood(Mood.happy, revertAfter: const Duration(seconds: 3));
      _speak("Ko'zim ochiq! Sizga qarab turaman 👀\n"
          "(⚙️ da Gemini kaliti bo'lsa, ko'rganimni ham aytaman)", seconds: 6);
    }
  }

  // ---- kameradagi qo'l ishoralari ----
  // Ko'z yoniq bo'lsa, Robo qo'lingizni ham ko'radi: tosh-qaychi-qog'ozda
  // ✊ ✌️ ✋ ko'rsatib o'ynaysiz; oddiy paytda 👋 👍 👎 ✌️ 🤟 ga javob beradi.
  bool _handsOn = false;
  String _gLast = "";
  int _gCount = 0;
  DateTime _gActed = DateTime(2000);

  void _onGesture(String g, double score) {
    if (!mounted || !_eyeOn) return;
    if (g == 'ready' || g.startsWith('error')) return;
    if (g == 'none' || score < 0.55) {
      _gLast = "";
      _gCount = 0;
      return;
    }
    if (g == _gLast) {
      _gCount++;
    } else {
      _gLast = g;
      _gCount = 1;
    }
    if (_gCount != 3) return; // ~0,5 s bir xil ishora: tasodif emas
    final now = clockNow();
    _touched();
    if (games.active == Game.rps) {
      const map = {"Closed_Fist": 0, "Victory": 1, "Open_Palm": 2};
      final m = map[g];
      if (m != null && !_rpsBusy && now.difference(_gActed).inMilliseconds > 2500) {
        _gActed = now;
        _rpsRound(m);
      }
      return;
    }
    if (_inGame || _thinking) return;
    if (now.difference(_gActed).inSeconds < 5) return;
    final (Mood mood, Hand hand, String say) = switch (g) {
      "Open_Palm" => (Mood.happy, Hand.wave, "Salom! 👋"),
      "Thumb_Up" => (Mood.happy, Hand.thumb, "Rahmat! 😊"),
      "Thumb_Down" => (Mood.sad, Hand.cover, "Yoqmadimi? 🥺"),
      "Victory" => (Mood.happy, Hand.scissors, "✌️ Tinchlik!"),
      "ILoveYou" => (Mood.love, Hand.hug, "Men ham sizni yaxshi ko'raman ❤️"),
      "Pointing_Up" => (Mood.surprised, Hand.idea, "Ha, nima bor? ☝️"),
      "Closed_Fist" => (Mood.surprised, Hand.fists, "Urishmaymiz-ku! 😅"),
      _ => (Mood.neutral, Hand.none, ""),
    };
    if (say.isEmpty) return;
    _gActed = now;
    _asleep = false;
    _setMood(mood, revertAfter: const Duration(seconds: 3), hand: hand);
    // Jonli suhbatda gap ekranga chiqmaydi: Robo gapini buzmasin.
    if (!_live) _speak(say, seconds: 3);
  }

  // Ochiq kameradan kadr olib, darhol Gemini'ga yuboradi (kutish yo'q).
  Future<void> _lookNow({String? ask}) async {
    if (!mounted || !_eyeOn || _thinking) return;
    final b64 = webvoice.webEyeSnap();
    if (b64.isEmpty) return;
    _thinking = true;
    _setMood(Mood.surprised, hand: Hand.think, handSeconds: 0);
    _speak("📸 Qarayapman...", seconds: 30);
    try {
      final r = ask == null ? await brain.see(b64) : await brain.see(b64, ask: ask);
      if (!mounted) return;
      _setMood(r.mood, revertAfter: const Duration(seconds: 5));
      _speak(r.text, seconds: (r.text.length / 10).clamp(3, 12).round());
      await _speakAloud(r.text);
    } catch (e) {
      if (!mounted) return;
      _setMood(Mood.sad, revertAfter: const Duration(seconds: 3));
      _speak("Ko'ra olmadim: $e", seconds: 5);
    } finally {
      _thinking = false;
    }
  }

  // Har ~0.1 soniyada: yuz (yoki harakat) qayerda ekanini oladi.
  void _onFace(double x, double y, double size, int faces) {
    if (!mounted || !_eyeOn) return;
    final now = clockNow();
    final follow = !_tapGame && !_petting && now.isAfter(_glanceUntil);
    if (faces > 0) {
      final fresh = now.difference(_faceSeen).inMilliseconds > 600;
      _faceSeen = now;
      _faceSize = size;
      // Yuz topuvchi har kadrda ozgina sakraydi: silliqlaymiz va juda mayda
      // o'zgarishlarni e'tiborsiz qoldiramiz, ko'zlar titramasin.
      final raw = Offset(x.clamp(-1.0, 1.0), (y * 0.8).clamp(-1.0, 1.0));
      final sm = fresh ? raw : Offset.lerp(_faceT, raw, 0.4)!;
      if (fresh || (sm - _faceT).distance > 0.03) _faceT = sm;
      if (follow && !_asleep) {
        _lookOmega = 11;
        _lookTarget = _faceT;
      }
      if (!_facePresent && ++_faceHits >= 2) {
        _facePresent = true;
        _faceSince = now;
        _onFaceAppear();
      }
      if (_facePresent &&
          size > 0.55 &&
          !_busy &&
          now.difference(_closeSaid).inSeconds > 20) {
        _closeSaid = now;
        _setMood(Mood.surprised, revertAfter: const Duration(seconds: 2));
        _speak("Juda yaqin! 😳", seconds: 2);
      }
    } else if (faces < 0) {
      // Yuz topilmadi, lekin harakat bor: ko'zlar harakatga qaraydi.
      _motionSeen = now;
      if (follow && !_asleep && now.difference(_faceSeen).inMilliseconds > 1000) {
        _lookOmega = 8;
        _lookTarget = Offset(x.clamp(-1.0, 1.0), (y * 0.6).clamp(-1.0, 1.0));
      }
    } else {
      _faceHits = 0;
    }
  }

  bool get _busy => _thinking || _listening || _inGame;

  void _onFaceAppear() {
    final now = clockNow();
    final away = _faceGone == null ? 9999 : now.difference(_faceGone!).inSeconds;
    // Kechasi uxlab yotgan bo'lsa, yuzni ko'rib uyg'onmaydi.
    if (_asleep && _night) return;
    _touched();
    if (!_busy && _maybeMorning(aloud: true)) return;
    if (_asleep) {
      _asleep = false;
      _setMood(Mood.happy,
          revertAfter: const Duration(seconds: 3), hand: Hand.wave);
      _speak("Voy, keldingizmi! 😊", seconds: 3);
      return;
    }
    if (_busy || away < 20) return;
    final hi = mem.name == null ? "Salom! 👋" : "Salom, ${mem.name}! 👋";
    _setMood(Mood.happy, revertAfter: const Duration(seconds: 3), hand: Hand.wave);
    _speak(hi, seconds: 3);
    // Uzoq yo'q bo'lgan bo'lsa, ovoz chiqarib ham salomlashadi.
    if (away >= 60 && _faceGone != null) _speakAloud(_plain(hi));
  }

  void _onFaceLeave() {
    final now = clockNow();
    final stayed = now.difference(_faceSince).inSeconds;
    _faceGone = now;
    if (_busy || _asleep || stayed < 5) return;
    _setMood(Mood.sad, revertAfter: const Duration(seconds: 2));
    _speak("Qayerga ketdingiz? 👀", seconds: 2);
  }

  // Har soniyada (_checkIdle dan): yuz ketdimi, tekshiradi.
  void _checkFace() {
    if (!_eyeOn) return;
    final now = clockNow();
    if (_facePresent) {
      if (now.difference(_faceSeen).inMilliseconds > 1500) {
        _facePresent = false;
        _faceHits = 0;
        _onFaceLeave();
      } else if (!_night) {
        // Kimdir qarab turibdi: kunduzi uxlamaydi (lekin gaplashmasangiz
        // baribir zerikadi). Kechasi qarab tursangiz ham uxlaydi.
        _lastTouch = now;
      }
    }
  }

  // "kamerani o'chir" / "kamerani yoq" kabi buyruqlar.
  bool _eyeCommand(String words) {
    final t = words.toLowerCase().replaceAll(RegExp("[ʻʼ’‘`´]"), "'");
    if (!RegExp(r"kamera|ko'zing").hasMatch(t)) return false;
    if (RegExp(r"o'chir|yum|yop").hasMatch(t)) {
      if (_eyeOn) {
        _eyeOff();
      } else {
        _speak("Ko'zim yopiq-ku 🙈", seconds: 2);
      }
      return true;
    }
    if (RegExp(r"\b(yoq|och)(ing|gin|ib qo'y)?\b").hasMatch(t)) {
      if (!_eyeOn) {
        _see();
      } else {
        _speak("Ko'zim ochiq, ko'rib turibman 👀", seconds: 2);
      }
      return true;
    }
    return false;
  }

  // ---- o'yinlar ----
  final games = GameMaster();
  bool get _inGame => games.active != Game.none;
  bool get _tapGame =>
      games.active == Game.reaction || games.active == Game.leftRight;
  Timer? _gameTimer, _gameTimeout;
  final _sw = Stopwatch();
  int _reactPhase = 0; // 0 tanaffus, 1 qizil (kuting), 2 yashil (bosing!)
  final List<int> _reactTimes = [];
  int _lrSide = 0; // -1 chap, 1 o'ng, 0 kutilmayapti
  int _lrScore = 0;
  int _lrWindowMs = 1500;

  // Emoji ovozda o'qilmasin.
  String _plain(String s) => s
      .replaceAll(
          RegExp(r"[\u{1F000}-\u{1FFFF}\u{2600}-\u{27BF}\u{FE0F}\u{200D}]",
              unicode: true),
          "")
      .trim();

  void _gameSay(Reply r, {bool aloud = true}) {
    if (!mounted) return;
    _setMood(r.mood,
        revertAfter: const Duration(seconds: 4),
        hand: r.hand,
        handSeconds: r.hand == null ? null : 2.8);
    _speak(r.text, seconds: (r.text.length / 10).clamp(3, 12).round());
    if (aloud) _speakAloud(_plain(r.text));
  }

  // Gap o'yinga tegishli bo'lsa, shu yerda hal bo'ladi (AI'ga bormaydi).
  bool _gameInput(String words) {
    if (_inGame && GameMaster.wantsStop(words)) {
      _stopGame();
      return true;
    }
    final want = GameMaster.wanted(words);
    if (want != null) {
      _startGame(want);
      return true;
    }
    if (games.active == Game.parrot) {
      _parrot(words);
      return true;
    }
    if (_tapGame) {
      _gameSay(const Reply("Bu o'yinda ekranga teging!", Mood.neutral),
          aloud: false);
      return true;
    }
    if (games.active == Game.rps) {
      final m = GameMaster.rpsMove(words);
      if (m != null) {
        _rpsRound(m);
        return true;
      }
    }
    final r = games.handle(words);
    if (r != null) {
      setState(() {});
      _gameSay(r);
      return true;
    }
    if (GameMaster.wantsPlay(words)) {
      _openGameMenu();
      return true;
    }
    return false;
  }

  Future<void> _openGameMenu() async {
    _touched();
    _asleep = false;
    _setMood(Mood.happy);
    _speak("Qaysi o'yinni o'ynaymiz? 🎮", seconds: 4);
    _speakAloud("Qaysi o'yinni o'ynaymiz?");
    final g = await showDialog<Game>(
      context: context,
      builder: (ctx) => SimpleDialog(
        backgroundColor: Colors.grey[900],
        title: const Text("O'yinlar", style: TextStyle(color: Colors.white)),
        children: [
          for (final (game, title) in gameMenu)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, game),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Text(title,
                    style: const TextStyle(color: Colors.white, fontSize: 20)),
              ),
            ),
        ],
      ),
    );
    if (g != null) _startGame(g);
  }

  // Tosh-qaychi-qog'oz: avval mushtlar 3 marta sakraydi ("tosh, qaychi,
  // qog'oz!"), keyin Robo tanlaganini qo'lida ko'rsatadi.
  bool _rpsBusy = false;
  void _rpsRound(int you) {
    if (_rpsBusy) return;
    _rpsBusy = true;
    _touched();
    _setMood(Mood.neutral, hand: Hand.rpsShake, handSeconds: 0.9);
    _speak("Tosh... qaychi... qog'oz!", seconds: 2);
    _gameTimer = Timer(const Duration(milliseconds: 900), () {
      _rpsBusy = false;
      if (!mounted || games.active != Game.rps) return;
      final r = games.rpsPlay(you);
      setState(() {});
      _gameSay(r);
    });
  }

  void _cancelGameTimers() {
    _rpsBusy = false;
    _gameTimer?.cancel();
    _gameTimeout?.cancel();
    _sw.stop();
    _reactPhase = 0;
    _lrSide = 0;
  }

  void _startGame(Game g) {
    _cancelGameTimers();
    _touched();
    _asleep = false;
    _lookTarget = Offset.zero;
    switch (g) {
      case Game.rps:
        // Kamera yoniq bo'lsa, qo'lingizni ko'rsatib o'ynaysiz.
        if (kIsWeb && !_eyeOn && !_eyeStarting) {
          _see();
          _firstLook = true; // o'yinda kadrni tasvirlab o'tirmaydi
        }
        final r = games.start(g);
        _gameSay(Reply(
            kIsWeb
                ? "${r.text} Qo'lingizni kameraga ko'rsating yoki tepadagi tugmani bosing."
                : r.text,
            r.mood,
            hand: r.hand));
        break;
      case Game.riddle:
      case Game.guess:
        _gameSay(games.start(g));
        break;
      case Game.reaction:
        games.active = g;
        _reactTimes.clear();
        _gameSay(const Reply(
            "Chaqqonlik! Ko'zlarim qizil bo'lsa kuting, yashil bo'lishi bilan ekranga teging. 3 marta.",
            Mood.happy,
            hand: Hand.stop));
        _gameTimer = Timer(const Duration(seconds: 6), _reactArm);
        break;
      case Game.leftRight:
        games.active = g;
        _lrScore = 0;
        _lrWindowMs = 1500;
        _gameSay(const Reply(
            "Chap-o'ng! Men qaysi tomonni ko'rsatsam, ekranning o'sha tomoniga teging.",
            Mood.happy,
            hand: Hand.ask));
        _gameTimer = Timer(const Duration(seconds: 6), _lrNext);
        break;
      case Game.parrot:
        games.active = g;
        _gameSay(const Reply(
            "To'tiqush bo'ldim! 🎤 bosib gapiring, men takrorlayman. Bas desangiz, to'xtayman.",
            Mood.happy,
            hand: Hand.blah));
        break;
      case Game.none:
        break;
    }
    setState(() {});
  }

  void _stopGame({String? text, Hand hand = Hand.wave}) {
    final sum = games.summary();
    _cancelGameTimers();
    games.active = Game.none;
    _lookTarget = Offset.zero;
    _gameSay(Reply(text ?? "O'yin tugadi. $sum".trim(), Mood.happy,
        hand: hand));
    setState(() {});
  }

  // Chaqqonlik: qizil ko'z (kuting), keyin tasodifiy paytda yashil (bosing!).
  void _reactArm() {
    if (!mounted || games.active != Game.reaction) return;
    _reactPhase = 1;
    _lookTarget = Offset.zero;
    _setMood(Mood.angry, hand: Hand.stop, handSeconds: 0);
    _speak("Tayyorlaning...", seconds: 10);
    _gameTimer = Timer(Duration(milliseconds: 1500 + _rng.nextInt(3000)), () {
      if (!mounted || games.active != Game.reaction) return;
      _reactPhase = 2;
      _setMood(Mood.happy,
          hand: Hand.go, handSeconds: 0, tint: const Color(0xFF00E676));
      _speak("HOZIR! 👆", seconds: 5);
      _sw
        ..reset()
        ..start();
      _gameTimeout = Timer(const Duration(seconds: 3), () {
        if (!mounted || _reactPhase != 2) return;
        _reactPhase = 0;
        _sw.stop();
        _setMood(Mood.sleepy, hand: Hand.yawn, handSeconds: 1.8);
        _speak("Juda sekin! Yana bir marta.", seconds: 2);
        _gameTimer = Timer(const Duration(seconds: 2), _reactArm);
      });
    });
  }

  void _reactTap() {
    if (_reactPhase == 1) {
      _gameTimer?.cancel();
      _reactPhase = 0;
      _setMood(Mood.surprised, hand: Hand.wag, handSeconds: 1.8);
      _speak("Shoshildingiz! 😅 Yashilni kuting.", seconds: 2);
      _gameTimer = Timer(const Duration(seconds: 2), _reactArm);
      return;
    }
    if (_reactPhase != 2) return;
    _sw.stop();
    _gameTimeout?.cancel();
    _reactPhase = 0;
    final ms = _sw.elapsedMilliseconds;
    _reactTimes.add(ms);
    if (_reactTimes.length < 3) {
      _setMood(Mood.love, hand: Hand.clap, handSeconds: 1.5);
      _speak("$ms ms! ⚡", seconds: 2);
      _gameTimer = Timer(const Duration(milliseconds: 1800), _reactArm);
      setState(() {});
      return;
    }
    final best = _reactTimes.reduce(min);
    final avg = _reactTimes.reduce((a, b) => a + b) ~/ _reactTimes.length;
    final record = mem.bestReactMs == 0 || best < mem.bestReactMs;
    if (record) {
      mem.bestReactMs = best;
      mem.save();
    }
    _stopGame(
        text: "O'rtacha $avg ms, eng tezi $best ms. "
            "${record ? "Yangi rekord! 🏆" : "Rekord: ${mem.bestReactMs} ms."}",
        hand: record ? Hand.cheer : Hand.thumb);
  }

  // Chap-o'ng (Eilik'dagi "Left-Right" kabi): Robo bir tomonga qaraydi,
  // siz o'sha tomonga tegishingiz kerak. Har safar tezlashadi.
  void _lrNext() {
    if (!mounted || games.active != Game.leftRight) return;
    _lrSide = _rng.nextBool() ? 1 : -1;
    _lookTarget = Offset(_lrSide.toDouble(), 0);
    _setMood(Mood.surprised,
        hand: Hand.point, handSeconds: _lrWindowMs / 1000);
    _speak(_lrSide < 0 ? "⬅️ CHAP" : "O'NG ➡️", seconds: 2);
    _gameTimeout = Timer(Duration(milliseconds: _lrWindowMs), () {
      if (_lrSide != 0) _lrOver("Ulgurmadingiz!");
    });
  }

  void _lrTap(Offset p) {
    if (_lrSide == 0) return;
    _gameTimeout?.cancel();
    final side = p.dx > _size.width / 2 ? 1 : -1;
    if (side != _lrSide) {
      _lrOver("Boshqa tomon edi!");
      return;
    }
    _lrSide = 0;
    _lrScore++;
    _lrWindowMs = max(450, (_lrWindowMs * 0.9).round());
    _lookTarget = Offset.zero;
    _setMood(Mood.happy, hand: Hand.thumb, handSeconds: 0.6);
    _speak("$_lrScore ✓", seconds: 1);
    setState(() {});
    _gameTimer = Timer(Duration(milliseconds: 500 + _rng.nextInt(700)), _lrNext);
  }

  void _lrOver(String why) {
    _lrSide = 0;
    final record = _lrScore > mem.bestLeftRight;
    if (record) {
      mem.bestLeftRight = _lrScore;
      mem.save();
    }
    _stopGame(
        text: "$why Natija: $_lrScore. "
            "${record ? "Yangi rekord! 🏆" : "Rekord: ${mem.bestLeftRight}."}",
        hand: record ? Hand.cheer : Hand.wag);
  }

  // Tez reaksiya uchun teginishni darhol (barmoq tekkan zahoti) olamiz.
  bool _autoEyeTried = false;

  void _onPointerDown(PointerDownEvent e) {
    if (!_autoEyeTried) {
      _autoEyeTried = true;
      if (mem.eyeAuto && kIsWeb && !_eyeOn && !_eyeStarting) _see(auto: true);
    }
    if (!_tapGame) return;
    final p = e.localPosition;
    // Pastdagi tugmalar va yuqoridagi ✖ ni o'yin teginishi deb sanamaymiz.
    if (p.dy > _size.height - 80) return;
    if (p.dy < 80 && p.dx > _size.width - 80) return;
    _touched();
    if (games.active == Game.reaction) {
      _reactTap();
    } else {
      _lrTap(p);
    }
  }

  // To'tiqush: eshitganini ingichka robot ovozida qaytaradi.
  Future<void> _parrot(String words) async {
    _setMood(Mood.happy,
        revertAfter: const Duration(seconds: 3),
        hand: Hand.blah,
        handSeconds: (0.8 + words.length * 0.09).clamp(1.2, 6.0));
    _speak("🦜 $words", seconds: 4);
    await _tts.setPitch(1.9);
    await _tts.speak(words);
    Timer(Duration(milliseconds: 600 + words.length * 90), () {
      _tts.setPitch(1.1);
    });
  }

  String get _hud {
    switch (games.active) {
      case Game.reaction:
        return "⚡ ${_reactTimes.length}/3";
      case Game.leftRight:
        return "👀 $_lrScore";
      case Game.parrot:
        return "🦜";
      default:
        return games.hud;
    }
  }

  // ---- teginish ----
  void _onTap() {
    _touched();
    if (_live) {
      webvoice.webLiveInterrupt(); // Robo gapini bo'ladi
      return;
    }
    if (_tapGame) return; // bu o'yinlarda teginish _onPointerDown da
    _startMotion();
    final now = clockNow();
    if (_asleep) {
      _asleep = false;
      if (_night) {
        // Kechasi uyg'otsangiz: uyquli, biroz noliydi va tez yana uxlaydi.
        const lines = ["Mmm... hali tun-ku 😴", "Uxlash vaqti-ku... 🥱", "Zzz... a? Nima? 😪"];
        _setMood(Mood.sleepy, hand: Hand.yawn, handSeconds: 1.8);
        _speak(lines[_rng.nextInt(lines.length)], seconds: 3);
        return;
      }
      if (_maybeMorning()) return;
      _setMood(Mood.surprised, revertAfter: const Duration(seconds: 2));
      _speak("Voy! Uyg'otdingiz-ku...");
      return;
    }
    if (_maybeMorning()) return;
    if (now.isBefore(_sulkUntil)) {
      _setMood(Mood.angry, revertAfter: const Duration(seconds: 2), hand: Hand.none);
      _speak("Hmf! 😤 (silasangiz kechiraman)", seconds: 2);
      return;
    }
    _taps.removeWhere((t) => now.difference(t).inSeconds > 4);
    _taps.add(now);

    if (_taps.length >= 6) {
      _setMood(Mood.angry, revertAfter: const Duration(seconds: 3));
      _speak("Bas qiling! 😠");
    } else if (_taps.length >= 4) {
      _setMood(Mood.surprised, revertAfter: const Duration(seconds: 2));
      _speak("Hov, sekinroq!");
    } else {
      _setMood(Mood.happy, revertAfter: const Duration(seconds: 2));
      _speak(_happyLines[_rng.nextInt(_happyLines.length)], seconds: 2);
    }
  }

  void _onLongPress() {
    _touched();
    if (_tapGame) return;
    _asleep = false;
    _setMood(Mood.love, revertAfter: const Duration(seconds: 4));
    _speak("Sizni yaxshi ko'raman ❤️");
  }

  // ---- silash va chertish ----
  // Barmoq bilan oldinga-orqaga silasangiz: ko'zlari quvonchdan qisiladi,
  // uzoqroq silasangiz yurak bo'ladi va "mirillaydi" (Android'da titraydi).
  // Tez chertsangiz: jahli chiqadi, ko'zlari chertilgan tomonga uchib ketadi;
  // ketma-ket 3 marta chertsangiz, arazlab teskari qarab oladi.
  DateTime _panStart = DateTime(2000);
  Offset _panLast = Offset.zero;
  double _panLen = 0;
  int _panTurns = 0;
  double _panDir = 0;
  bool _petting = false;
  bool _petLove = false;
  DateTime _petSince = DateTime(2000);
  int _petBuzz = 0;
  final List<DateTime> _flicks = [];
  DateTime _sulkUntil = DateTime(2000);

  static const _petLines = ["Mmm... 😊", "Yoqimli! 😌", "Yana! Yana! 😊", "Hi-hi, qitiq! 😆"];

  void _lookAtFinger(Offset p) {
    if (_asleep || _listening || _tapGame) return;
    _glanceUntil = clockNow().add(const Duration(milliseconds: 500));
    _lookOmega = 14;
    _lookTarget = Offset(
      (p.dx / _size.width * 2 - 1).clamp(-1.0, 1.0),
      (p.dy / _size.height * 2 - 1).clamp(-1.0, 1.0),
    );
  }

  void _onPanStart(DragStartDetails d) {
    _touched();
    _panStart = clockNow();
    _panLast = d.localPosition;
    _panLen = 0;
    _panTurns = 0;
    _panDir = 0;
    _lookAtFinger(d.localPosition);
  }

  void _onPanUpdate(DragUpdateDetails d) {
    _touched();
    final delta = d.localPosition - _panLast;
    _panLast = d.localPosition;
    _panLen += delta.distance;
    final main = delta.dx.abs() > delta.dy.abs() ? delta.dx : delta.dy;
    if (main.abs() > 2) {
      final dir = main.sign;
      if (_panDir != 0 && dir != _panDir) _panTurns++;
      _panDir = dir;
    }
    _lookAtFinger(d.localPosition);
    if (_tapGame || _live || _listening) return;
    final ms = clockNow().difference(_panStart).inMilliseconds;
    if (!_petting && ms > 350 && (_panTurns >= 1 || _panLen > _size.shortestSide * 0.7)) {
      _startPetting();
    }
    if (_petting) _petTick();
  }

  void _onPanEnd(DragEndDetails d) {
    if (_petting) {
      _endPetting();
      return;
    }
    if (_tapGame || _live || _listening) return;
    final ms = clockNow().difference(_panStart).inMilliseconds;
    final v = d.velocity.pixelsPerSecond;
    if (ms < 280 && v.distance > 900 && _panLen < _size.shortestSide * 0.6) {
      _onFlick(v);
    }
  }

  void _startPetting() {
    _petting = true;
    _petLove = false;
    _petSince = clockNow();
    _petBuzz = 0;
    final now = clockNow();
    if (now.isBefore(_sulkUntil)) {
      _sulkUntil = DateTime(2000);
      _glanceUntil = now;
      _setMood(Mood.happy, hand: Hand.none);
      _speak("Mayli, kechirdim 😊", seconds: 2);
      return;
    }
    if (_asleep) {
      _asleep = false;
      if (_night) {
        _setMood(Mood.sleepy, hand: Hand.none);
        _speak("Mmm... 😌", seconds: 2);
        return;
      }
    }
    if (_maybeMorning()) return;
    _setMood(Mood.happy, hand: Hand.none);
    _speak(_petLines[_rng.nextInt(_petLines.length)], seconds: 2);
  }

  void _petTick() {
    final secs = clockNow().difference(_petSince).inMilliseconds / 1000;
    if (!_petLove && secs > 2.5 && !_night) {
      _petLove = true;
      _setMood(Mood.love, hand: Hand.hug, handSeconds: 2.5);
      _speak("Mrrr... ❤️", seconds: 3);
    }
    final buzz = (secs / 0.7).floor();
    if (buzz > _petBuzz) {
      _petBuzz = buzz;
      webvoice.webVibrate([18, 50, 18]);
    }
  }

  void _endPetting() {
    _petting = false;
    if (_night) {
      _setMood(Mood.sleepy);
      return;
    }
    _setMood(_petLove ? Mood.love : Mood.happy,
        revertAfter: const Duration(seconds: 3), hand: Hand.none);
    if (_petLove) _speak("Rahmat! 🥰", seconds: 2);
  }

  void _onFlick(Offset v) {
    _touched();
    final now = clockNow();
    webvoice.webVibrate([60]);
    // Ko'zlar chertilgan tomonga "uchib" ketadi va prujinadek qaytadi.
    _lookVel += Offset((v.dx / _size.width).clamp(-6.0, 6.0),
            (v.dy / _size.height).clamp(-6.0, 6.0)) *
        1.5;
    if (_asleep) {
      _asleep = false;
      _setMood(Mood.angry, revertAfter: const Duration(seconds: 3));
      _speak("Voy! Nega uyg'otdingiz? 😠", seconds: 3);
      return;
    }
    _flicks.removeWhere((t) => now.difference(t).inSeconds > 10);
    _flicks.add(now);
    if (_flicks.length >= 3) {
      _flicks.clear();
      _sulkUntil = now.add(const Duration(seconds: 6));
      _glanceUntil = _sulkUntil;
      _lookOmega = 6;
      _lookTarget = Offset(v.dx >= 0 ? -1 : 1, 0.3);
      _setMood(Mood.angry, revertAfter: const Duration(seconds: 6), hand: Hand.fists);
      _speak("Arazladim! 😤", seconds: 3);
    } else {
      const lines = ["Voy! Chertmang! 😠", "Og'riydi-ku! 😤", "Hey! Nima qilyapsiz? 😠"];
      _setMood(Mood.angry, revertAfter: const Duration(milliseconds: 2500));
      _speak(lines[_rng.nextInt(lines.length)], seconds: 2);
    }
  }

  // Uxlaganda o'ng ko'z ustidan suzib chiqadigan "z Z z".
  List<Widget> _zzz() {
    final eye = EyesPainter.eyeSize(_size);
    final x0 = _size.width / 2 + eye.width * 1.05;
    final y0 = _size.height * 0.45 - eye.height * 0.35;
    return [
      for (var i = 0; i < 3; i++)
        () {
          final p = (_clock * 0.3 + i / 3) % 1.0;
          return Positioned(
            left: x0 + p * eye.width * 0.35,
            top: y0 - p * eye.height * 0.9,
            child: IgnorePointer(
              child: Opacity(
                opacity: sin(p * pi).clamp(0.0, 1.0),
                child: Text(
                  "z",
                  style: TextStyle(
                    color: const Color(0xFF4FB4FF),
                    fontSize: 16 + p * 26,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
          );
        }(),
    ];
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: LayoutBuilder(builder: (context, c) {
        _size = Size(c.maxWidth, c.maxHeight);
        final narrow = c.maxWidth < 600;
        // Telefonga o'rnatilganda ekran butunlay ilovaniki: tugmalar pastdagi
        // chiziq (home indicator) va kesik ostida qolmasin.
        final pad = MediaQuery.paddingOf(context);
        return Listener(
          onPointerDown: _onPointerDown,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _onTap,
            onLongPress: _onLongPress,
            onPanStart: _onPanStart,
            onPanUpdate: _onPanUpdate,
            onPanEnd: _onPanEnd,
            onPanCancel: () {
              if (_petting) _endPetting();
            },
            child: Stack(
              children: [
                Positioned.fill(
                  child: TweenAnimationBuilder<Color?>(
                    tween: ColorTween(end: _tint ?? moodColor(_mood)),
                    duration: const Duration(milliseconds: 400),
                    builder: (_, color, __) => CustomPaint(
                      painter: EyesPainter(
                        pose: _pose,
                        // Uxlaganda sekin "nafas oladi".
                        closed: _asleep ? 0.965 + 0.035 * sin(_clock * 1.7) : _blink,
                        look: _look,
                        color: color ?? moodColor(_mood),
                        time: _clock,
                        hands: hands,
                        focus: _focus,
                        dizzy: _dizzy,
                      ),
                    ),
                  ),
                ),
                if (_asleep) ..._zzz(),
                if (_eyeOn && !_inGame)
                  Positioned(
                    left: 0,
                    right: 0,
                    top: 10 + pad.top,
                    child: Center(
                      child: Text(
                        _facePresent ? "● ko'ryapman" : "● kamera yoniq",
                        style: TextStyle(
                          color: _facePresent
                              ? Colors.greenAccent.withValues(alpha: 0.7)
                              : Colors.white30,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ),
                if (_inGame)
                  Positioned(
                    left: 20 + pad.left,
                    top: 16 + pad.top,
                    child: Text(
                      _hud,
                      style: const TextStyle(color: Colors.white54, fontSize: 22),
                    ),
                  ),
                if (_inGame)
                  Positioned(
                    right: 8 + pad.right,
                    top: 8 + pad.top,
                    child: IconButton(
                      iconSize: 32,
                      color: Colors.white38,
                      icon: const Icon(Icons.close),
                      onPressed: () => _stopGame(),
                    ),
                  ),
                if (games.active == Game.rps)
                  Positioned(
                    left: 0,
                    right: 0,
                    top: 8 + pad.top,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        for (var i = 0; i < 3; i++)
                          TextButton(
                            onPressed: () {
                              _touched();
                              _rpsRound(i);
                            },
                            child: Text(
                              GameMaster.rpsNames[i].split(" ").last,
                              style: const TextStyle(fontSize: 40),
                            ),
                          ),
                      ],
                    ),
                  ),
                // Telefon tik turganda (tor ekran) gap tugmalar ustida, to'liq
                // kenglikda turadi; aks holda 66 px ustunga siqilib qolardi.
                Positioned(
                  left: (narrow ? 16 : 24) + pad.left,
                  right: (narrow ? 16 : 300) + pad.right,
                  bottom: (narrow ? 76 : 20) + pad.bottom,
                  child: AnimatedOpacity(
                    opacity: _say == null ? 0 : 1,
                    duration: const Duration(milliseconds: 250),
                    child: Text(
                      _say ?? "",
                      textAlign: TextAlign.center,
                      style: TextStyle(
                          color: Colors.white70, fontSize: narrow ? 19 : 22),
                    ),
                  ),
                ),
                Positioned(
                  right: 12 + pad.right,
                  bottom: 12 + pad.bottom,
                  child: Row(
                    children: [
                      IconButton(
                        iconSize: 32,
                        color: Colors.white38,
                        icon: const Icon(Icons.settings),
                        onPressed: _openSettings,
                      ),
                      IconButton(
                        iconSize: 34,
                        color: _inGame ? Colors.amberAccent : Colors.white38,
                        icon: const Icon(Icons.sports_esports),
                        onPressed: _openGameMenu,
                      ),
                      IconButton(
                        iconSize: 34,
                        color: _eyeOn ? Colors.greenAccent : Colors.white38,
                        tooltip: _eyeOn ? "Kamerani o'chirish" : "Jonli ko'z",
                        icon: Icon(_eyeOn ? Icons.videocam : Icons.photo_camera),
                        onPressed: _see,
                      ),
                      IconButton(
                        iconSize: 36,
                        color: Colors.white38,
                        icon: const Icon(Icons.keyboard),
                        onPressed: _typeMessage,
                      ),
                      IconButton(
                        iconSize: 40,
                        color: (_listening || _live) ? Colors.redAccent : Colors.white38,
                        icon: Icon((_listening || _live) ? Icons.mic : Icons.mic_none),
                        onPressed: _toggleListen,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      }),
    );
  }
}
