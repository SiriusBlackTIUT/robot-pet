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
  var ctx = null;

  function esc(t) {
    return String(t).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');
  }

  // Kichkina "bip-bop" signal: robot gapirishdan oldin chiqadi.
  function beep(c, t0) {
    var o = c.createOscillator();
    var g = c.createGain();
    o.type = 'square';
    o.frequency.setValueAtTime(520, t0);
    o.frequency.linearRampToValueAtTime(880, t0 + 0.09);
    o.frequency.setValueAtTime(700, t0 + 0.12);
    o.frequency.linearRampToValueAtTime(1000, t0 + 0.2);
    g.gain.setValueAtTime(0.0001, t0);
    g.gain.exponentialRampToValueAtTime(0.08, t0 + 0.02);
    g.gain.exponentialRampToValueAtTime(0.0001, t0 + 0.24);
    o.connect(g); g.connect(c.destination);
    o.start(t0); o.stop(t0 + 0.26);
  }

  // Robot ovozi: balandroq ton + halqa modulyatsiya + metall aks-sado.
  function robotize(c, el) {
    var src = c.createMediaElementSource(el);
    var master = c.createGain();
    master.gain.value = 1.0;
    master.connect(c.destination);

    var dry = c.createGain();
    dry.gain.value = 0.65;
    src.connect(dry); dry.connect(master);

    var ring = c.createGain();
    ring.gain.value = 0;
    var osc = c.createOscillator();
    osc.type = 'sine';
    osc.frequency.value = 48;
    osc.connect(ring.gain);
    osc.start();
    var wet = c.createGain();
    wet.gain.value = 0.55;
    src.connect(ring); ring.connect(wet); wet.connect(master);

    var delay = c.createDelay(0.05);
    delay.delayTime.value = 0.011;
    var fb = c.createGain();
    fb.gain.value = 0.3;
    var echo = c.createGain();
    echo.gain.value = 0.35;
    src.connect(delay); delay.connect(fb); fb.connect(delay);
    delay.connect(echo); echo.connect(master);
    return osc;
  }

  window.robotStopSpeak = function () {
    try { if (audio) { audio.pause(); audio = null; } } catch (e) {}
  };


  function playBlob(b, onDone) {
    window.robotStopSpeak();
    var el = new Audio(URL.createObjectURL(b));
    audio = el;
    el.preservesPitch = false;
    el.webkitPreservesPitch = false;
    el.mozPreservesPitch = false;
    el.playbackRate = 1.18;
    var osc = null;
    try {
      if (!ctx) ctx = new (window.AudioContext || window.webkitAudioContext)();
      ctx.resume();
      osc = robotize(ctx, el);
      beep(ctx, ctx.currentTime);
    } catch (e) { /* effekt ishlamasa, oddiy ovoz bilan davom etadi */ }
    el.onended = function () {
      try { if (osc) osc.stop(); } catch (e) {}
      onDone();
    };
    return new Promise(function (res) { setTimeout(res, osc ? 280 : 0); }).then(function () {
      return el.play();
    });
  }

  // Aisha: o'zbek tilida maxsus o'qitilgan TTS.
  window.robotAishaSpeak = function (key, text, onDone, onError) {
    var base = 'https://back.aisha.group';
    var form = new FormData();
    form.append('transcript', text);
    form.append('language', 'uz');
    form.append('model', 'Gulnoza');
    form.append('mood', 'Cheerful');
    form.append('speed', '1.0');
    fetch(base + '/api/v1/tts/post/', {
      method: 'POST',
      headers: { 'X-Api-Key': key },
      body: form
    }).then(function (r) {
      if (!r.ok) throw new Error('HTTP ' + r.status);
      return r.json();
    }).then(function (j) {
      var url = /^https?:/.test(j.audio_path) ? j.audio_path : base + j.audio_path;
      return fetch(url).then(function (r) {
        if (!r.ok) throw new Error('HTTP ' + r.status);
        return r.blob();
      }).then(function (b) {
        return playBlob(b, onDone);
      }).catch(function () {
        // CORS bo'lmasa: effektsiz, oddiy ijro.
        window.robotStopSpeak();
        audio = new Audio(url);
        audio.onended = function () { onDone(); };
        return audio.play();
      });
    }).catch(function (e) { onError(String(e)); });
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
      return playBlob(b, onDone);
    }).catch(function (e) { onError(String(e)); });
  };
})();
