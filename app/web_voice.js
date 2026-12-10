(function () {
  var rec = null;
  window.robotSupported = function () {
    return !!(window.SpeechRecognition || window.webkitSpeechRecognition);
  };
  window.robotListen = function (lang, onResult, onError, onEnd) {
    var SR = window.SpeechRecognition || window.webkitSpeechRecognition;
    if (!SR) { onError('not-supported'); onEnd(); return; }
    try { if (rec) rec.abort(); } catch (e) {}
    rec = new SR();
    if (lang) rec.lang = lang;
    rec.interimResults = true;
    rec.continuous = false;
    rec.maxAlternatives = 1;
    rec.onresult = function (e) {
      var t = '', fin = false;
      for (var i = 0; i < e.results.length; i++) {
        t += e.results[i][0].transcript;
        if (e.results[i].isFinal) fin = true;
      }
      onResult(t, fin);
    };
    rec.onerror = function (e) { onError(e.error || 'unknown'); };
    rec.onend = function () { onEnd(); };
    try { rec.start(); } catch (e) { onError(String(e)); onEnd(); }
  };
  window.robotStop = function () { try { if (rec) rec.stop(); } catch (e) {} };
})();

(function () {
  var audio = null;
  function esc(t) {
    return String(t).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');
  }
  window.robotStopSpeak = function () {
    try { if (audio) { audio.pause(); audio = null; } } catch (e) {}
  };
  window.robotAzureSpeak = function (key, region, voice, text, onDone, onError) {
    var ssml = "<speak version='1.0' xml:lang='uz-UZ'><voice xml:lang='uz-UZ' name='" + voice + "'>" + esc(text) + "</voice></speak>";
    fetch('https://' + region + '.tts.speech.microsoft.com/cognitiveservices/v1', {
      method: 'POST',
      headers: {
        'Ocp-Apim-Subscription-Key': key,
        'Content-Type': 'application/ssml+xml',
        'X-Microsoft-OutputFormat': 'audio-24khz-48kbitrate-mono-mp3'
      },
      body: ssml
    }).then(function (r) {
      if (!r.ok) throw new Error('HTTP ' + r.status);
      return r.blob();
    }).then(function (b) {
      window.robotStopSpeak();
      audio = new Audio(URL.createObjectURL(b));
      audio.onended = function () { onDone(); };
      return audio.play();
    }).catch(function (e) { onError(String(e)); });
  };
})();
