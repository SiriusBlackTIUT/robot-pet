// Android/iOS uchun bo'sh qism (u yerda speech_to_text plagini ishlatiladi).
bool get webVoiceSupported => false;

void webListen(
  String lang,
  void Function(String text, bool isFinal) onResult,
  void Function(String error) onError,
  void Function() onEnd,
) {}

void webStopListen() {}
