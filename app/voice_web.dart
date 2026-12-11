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

@JS('robotCapture')
external void _capture(JSString facing, JSFunction onImage, JSFunction onError);

@JS('robotMotionStart')
external void _motionStart(JSFunction onShake, JSFunction onError);

void webCapture(
  String facing,
  void Function(String base64Jpeg) onImage,
  void Function(String error) onError,
) {
  _capture(
    facing.toJS,
    ((JSString b) => onImage(b.toDart)).toJS,
    ((JSString e) => onError(e.toDart)).toJS,
  );
}

void webMotionStart(void Function() onShake, void Function(String error) onError) {
  _motionStart(
    (() => onShake()).toJS,
    ((JSString e) => onError(e.toDart)).toJS,
  );
}
