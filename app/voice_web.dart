// Brauzerning o'z ovoz tanish (Web Speech) funksiyasi, web_voice.js orqali.
import 'dart:js_interop';

@JS('robotSupported')
external JSBoolean _supported();

@JS('robotListen')
external void _listen(
    JSString lang, JSFunction onResult, JSFunction onError, JSFunction onEnd);

@JS('robotStop')
external void _stop();

bool get webVoiceSupported {
  try {
    return _supported().toDart;
  } catch (_) {
    return false;
  }
}

void webListen(
  String lang,
  void Function(String text, bool isFinal) onResult,
  void Function(String error) onError,
  void Function() onEnd,
) {
  _listen(
    lang.toJS,
    ((JSString t, JSBoolean f) => onResult(t.toDart, f.toDart)).toJS,
    ((JSString e) => onError(e.toDart)).toJS,
    (() => onEnd()).toJS,
  );
}

void webStopListen() {
  try {
    _stop();
  } catch (_) {}
}

@JS('robotAzureSpeak')
external void _azure(JSString key, JSString region, JSString voice,
    JSString text, JSFunction onDone, JSFunction onError);

@JS('robotStopSpeak')
external void _stopSpeak();

void webAzureSpeak(
  String key,
  String region,
  String voice,
  String text,
  void Function() onDone,
  void Function(String error) onError,
) {
  _azure(
    key.toJS,
    region.toJS,
    voice.toJS,
    text.toJS,
    (() => onDone()).toJS,
    ((JSString e) => onError(e.toDart)).toJS,
  );
}

void webStopSpeak() {
  try {
    _stopSpeak();
  } catch (_) {}
}

@JS('robotAishaSpeak')
external void _aisha(
    JSString key, JSString text, JSFunction onDone, JSFunction onError);

void webAishaSpeak(
  String key,
  String text,
  void Function() onDone,
  void Function(String error) onError,
) {
  _aisha(
    key.toJS,
    text.toJS,
    (() => onDone()).toJS,
    ((JSString e) => onError(e.toDart)).toJS,
  );
}

@JS('robotElevenSpeak')
external void _eleven(JSString key, JSString voice, JSString text,
    JSFunction onDone, JSFunction onError);

void webElevenSpeak(
  String key,
  String voiceId,
  String text,
  void Function() onDone,
  void Function(String error) onError,
) {
  _eleven(
    key.toJS,
    voiceId.toJS,
    text.toJS,
    (() => onDone()).toJS,
    ((JSString e) => onError(e.toDart)).toJS,
  );
}

@JS('robotGeminiSpeak')
external void _gemini(
    JSString key, JSString text, JSFunction onDone, JSFunction onError);

void webGeminiSpeak(
  String key,
  String text,
  void Function() onDone,
  void Function(String error) onError,
) {
  _gemini(
    key.toJS,
    text.toJS,
    (() => onDone()).toJS,
    ((JSString e) => onError(e.toDart)).toJS,
  );
}

@JS('robotMotionStart')
external void _motionStart(JSFunction onShake, JSFunction onError);

// Har bir kuchli turtkida onShake(kuch, m/s²).
void webMotionStart(
    void Function(double strength) onShake, void Function(String error) onError) {
  _motionStart(
    ((JSNumber s) => onShake(s.toDartDouble)).toJS,
    ((JSString e) => onError(e.toDart)).toJS,
  );
}

@JS('robotVibrate')
external void _vibrate(JSArray<JSNumber> ms);

void webVibrate(List<int> ms) {
  try {
    _vibrate([for (final m in ms) m.toJS].toJS);
  } catch (_) {}
}

// ---- ilova kabi o'rnatish (PWA) ----
@JS('robotStandalone')
external JSBoolean _standalone();
@JS('robotIsIOS')
external JSBoolean _isIOS();
@JS('robotCanInstall')
external JSBoolean _canInstall();
@JS('robotInstall')
external void _install(JSFunction onDone);

bool _flag(JSBoolean Function() f) {
  try {
    return f().toDart;
  } catch (_) {
    return false;
  }
}

bool get webStandalone => _flag(() => _standalone());
bool get webIsIOS => _flag(() => _isIOS());
bool get webCanInstall => _flag(() => _canInstall());

void webInstall(void Function(String outcome) onDone) {
  try {
    _install(((JSString o) => onDone(o.toDart)).toJS);
  } catch (_) {
    onDone('error');
  }
}

// ---- jonli ko'z (kamera ochiq turadi) ----
@JS('robotEyeStart')
external void _eyeStart(
    JSString facing, JSFunction onFace, JSFunction onReady, JSFunction onError);

@JS('robotEyeStop')
external void _eyeStop();

@JS('robotEyeSnap')
external JSString _eyeSnap(JSNumber maxSide, JSNumber quality);

/// onFace: x, y (-1..1, ekranga nisbatan), yuz kengligi (0..1),
/// yuzlar soni (0 yo'q, -1 faqat harakat).
void webEyeStart(
  String facing,
  void Function(double x, double y, double size, int faces) onFace,
  void Function(String method) onReady,
  void Function(String error) onError,
) {
  _eyeStart(
    facing.toJS,
    ((JSNumber x, JSNumber y, JSNumber s, JSNumber n) => onFace(
        x.toDartDouble, y.toDartDouble, s.toDartDouble, n.toDartInt)).toJS,
    ((JSString m) => onReady(m.toDart)).toJS,
    ((JSString e) => onError(e.toDart)).toJS,
  );
}

void webEyeStop() {
  try {
    _eyeStop();
  } catch (_) {}
}

/// Ochiq kameradan darhol kichik JPEG (base64). Kamera yo'q bo'lsa "".
String webEyeSnap({int maxSide = 384, double quality = 0.6}) {
  try {
    return _eyeSnap(maxSide.toJS, quality.toJS).toDart;
  } catch (_) {
    return "";
  }
}

// ---- Gemini quloq: mikrofondan WAV yozib oladi ----
@JS('robotEarSupported')
external JSBoolean _earSupported();

@JS('robotEarStart')
external void _earStart(JSFunction onLevel, JSFunction onEnd, JSFunction onError);

@JS('robotEarStop')
external void _earStop();

@JS('robotEarCancel')
external void _earCancel();

bool get webEarSupported {
  try {
    return _earSupported().toDart;
  } catch (_) {
    return false;
  }
}

/// onEnd: 16 kHz WAV (base64), gap eshitilmagan bo'lsa "".
void webEarStart(
  void Function(double level) onLevel,
  void Function(String wavBase64) onEnd,
  void Function(String error) onError,
) {
  _earStart(
    ((JSNumber l) => onLevel(l.toDartDouble)).toJS,
    ((JSString w) => onEnd(w.toDart)).toJS,
    ((JSString e) => onError(e.toDart)).toJS,
  );
}

void webEarStop() {
  try {
    _earStop();
  } catch (_) {}
}

void webEarCancel() {
  try {
    _earCancel();
  } catch (_) {}
}

// ---- jonli suhbat (Gemini Live) ----
@JS('robotLiveStart')
external void _liveStart(JSString key, JSString model, JSString voice,
    JSString system, JSFunction onEvent);

@JS('robotLiveStop')
external void _liveStop();

@JS('robotLiveInterrupt')
external void _liveInterrupt();

/// onEvent(turi, matn): ready, user, robo, speaking ("1"/"0"), turn,
/// interrupted, remember, error, closed.
void webLiveStart(String key, String model, String voice, String system,
    void Function(String type, String text) onEvent) {
  _liveStart(key.toJS, model.toJS, voice.toJS, system.toJS,
      ((JSString t, JSString x) => onEvent(t.toDart, x.toDart)).toJS);
}

void webLiveStop() {
  try {
    _liveStop();
  } catch (_) {}
}

void webLiveInterrupt() {
  try {
    _liveInterrupt();
  } catch (_) {}
}

// ---- kameradagi qo'l ishoralari ----
@JS('robotHandsStart')
external void _handsStart(JSFunction onGesture);

@JS('robotHandsStop')
external void _handsStop();

void webHandsStart(void Function(String gesture, double score) onGesture) {
  _handsStart(
      ((JSString g, JSNumber sc) => onGesture(g.toDart, sc.toDartDouble)).toJS);
}

void webHandsStop() {
  try {
    _handsStop();
  } catch (_) {}
}

// ---- sozlamalarni faylga saqlash / fayldan ochish ----
@JS('robotSaveFile')
external void _saveFile(
    JSString name, JSString text, JSFunction onDone, JSFunction onError);

@JS('robotPickFile')
external void _pickFile(JSFunction onText, JSFunction onError);

const bool webFiles = true;

void webSaveFile(String name, String text, void Function(String how) onDone,
    void Function(String error) onError) {
  try {
    _saveFile(name.toJS, text.toJS, ((JSString h) => onDone(h.toDart)).toJS,
        ((JSString e) => onError(e.toDart)).toJS);
  } catch (e) {
    onError('$e');
  }
}

void webPickFile(
    void Function(String text) onText, void Function(String error) onError) {
  try {
    _pickFile(((JSString t) => onText(t.toDart)).toJS,
        ((JSString e) => onError(e.toDart)).toJS);
  } catch (e) {
    onError('$e');
  }
}
