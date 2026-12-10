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
