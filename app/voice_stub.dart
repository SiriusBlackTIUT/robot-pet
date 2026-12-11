// Android/iOS uchun bo'sh qism (u yerda speech_to_text plagini ishlatiladi).
bool get webVoiceSupported => false;

void webListen(
  String lang,
  void Function(String text, bool isFinal) onResult,
  void Function(String error) onError,
  void Function() onEnd,
) {}

void webStopListen() {}

void webAzureSpeak(
  String key,
  String region,
  String voice,
  String text,
  void Function() onDone,
  void Function(String error) onError,
) {
  onError('not-supported');
}

void webStopSpeak() {}

void webAishaSpeak(
  String key,
  String text,
  void Function() onDone,
  void Function(String error) onError,
) {
  onError('not-supported');
}

void webElevenSpeak(
  String key,
  String voiceId,
  String text,
  void Function() onDone,
  void Function(String error) onError,
) {
  onError('not-supported');
}

void webGeminiSpeak(
  String key,
  String text,
  void Function() onDone,
  void Function(String error) onError,
) {
  onError('not-supported');
}

void webCapture(
  String facing,
  void Function(String base64Jpeg) onImage,
  void Function(String error) onError,
) {
  onError('not-supported');
}

void webMotionStart(void Function() onShake, void Function(String error) onError) {
  onError('not-supported');
}
