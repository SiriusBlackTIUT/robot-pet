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

void webMotionStart(
    void Function(double strength) onShake, void Function(String error) onError) {
  onError('not-supported');
}

void webVibrate(List<int> ms) {}

bool get webStandalone => false;
bool get webIsIOS => false;
bool get webCanInstall => false;

void webInstall(void Function(String outcome) onDone) => onDone('none');

void webEyeStart(
  String facing,
  void Function(double x, double y, double size, int faces) onFace,
  void Function(String method) onReady,
  void Function(String error) onError,
) {
  onError('not-supported');
}

void webEyeStop() {}

String webEyeSnap({int maxSide = 384, double quality = 0.6}) => "";

bool get webEarSupported => false;

void webEarStart(
  void Function(double level) onLevel,
  void Function(String wavBase64) onEnd,
  void Function(String error) onError,
) {
  onError('not-supported');
}

void webEarStop() {}

void webEarCancel() {}

void webLiveStart(String key, String model, String voice, String system,
    void Function(String type, String text) onEvent) {
  onEvent('error', 'not-supported');
}

void webLiveStop() {}

void webLiveInterrupt() {}

void webHandsStart(void Function(String gesture, double score) onGesture) {
  onGesture('error:not-supported', 0);
}

void webHandsStop() {}

const bool webFiles = false;

void webSaveFile(String name, String text, void Function(String how) onDone,
    void Function(String error) onError) {
  onError('not-supported');
}

void webPickFile(
    void Function(String text) onText, void Function(String error) onError) {
  onError('not-supported');
}
