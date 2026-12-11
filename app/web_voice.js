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

  // ElevenLabs: eng tabiiy o'zbekcha ovoz (Eleven v4). Kalit sozlamalarda.
  window.robotElevenSpeak = function (key, voiceId, text, onDone, onError) {
    var models = ['eleven_v4_turbo', 'eleven_v4', 'eleven_v3'];
    var voice = voiceId || 'JBFqnCBsd6RMkjVDRZzb';
    function attempt(i, lastErr) {
      if (i >= models.length) { onError(lastErr); return; }
      fetch('https://api.elevenlabs.io/v1/text-to-speech/' + encodeURIComponent(voice) +
          '?output_format=mp3_44100_128', {
        method: 'POST',
        headers: { 'xi-api-key': key, 'Content-Type': 'application/json', 'Accept': 'audio/mpeg' },
        body: JSON.stringify({ text: text, model_id: models[i], language_code: 'uz' })
      }).then(function (r) {
        if (!r.ok) throw new Error('HTTP ' + r.status);
        return r.blob();
      }).then(function (b) {
        return playBlob(b, onDone);
      }).catch(function (e) {
        var msg = String(e);
        // Kalit yoki limit muammosi bo'lsa, boshqa modelni sinashdan foyda yo'q.
        if (/HTTP (401|402|429)/.test(msg)) { onError(msg); return; }
        attempt(i + 1, msg);
      });
    }
    attempt(0, 'model yo\'q');
  };

  // Gemini TTS: o'zbek tilini biladi, Gemini kalitining o'zi yetadi.
  // Avval yangi modelni, bo'lmasa preview modelni sinab ko'radi.
  function findAudio(o) {
    if (!o || typeof o !== 'object') return null;
    var mt = String(o.mime_type || o.mimeType || '');
    if (typeof o.data === 'string' && (o.type === 'audio' || mt.indexOf('audio') === 0)) {
      return { data: o.data, mime: mt || 'audio/wav' };
    }
    for (var k in o) {
      if (Object.prototype.hasOwnProperty.call(o, k)) {
        var r = findAudio(o[k]);
        if (r) return r;
      }
    }
    return null;
  }

  function wavFromPcm(bytes, rate) {
    var h = new ArrayBuffer(44), v = new DataView(h);
    function s(o, t) { for (var i = 0; i < t.length; i++) v.setUint8(o + i, t.charCodeAt(i)); }
    s(0, 'RIFF'); v.setUint32(4, 36 + bytes.length, true); s(8, 'WAVE');
    s(12, 'fmt '); v.setUint32(16, 16, true); v.setUint16(20, 1, true); v.setUint16(22, 1, true);
    v.setUint32(24, rate, true); v.setUint32(28, rate * 2, true); v.setUint16(32, 2, true); v.setUint16(34, 16, true);
    s(36, 'data'); v.setUint32(40, bytes.length, true);
    return new Blob([h, bytes], { type: 'audio/wav' });
  }

  window.robotGeminiSpeak = function (key, text, onDone, onError) {
    var models = ['gemini-3.8-flash-tts', 'gemini-3.1-flash-tts-preview'];
    function attempt(i, lastErr) {
      if (i >= models.length) { onError(lastErr); return; }
      fetch('https://generativelanguage.googleapis.com/v1beta/interactions', {
        method: 'POST',
        headers: { 'x-goog-api-key': key, 'Content-Type': 'application/json' },
        body: JSON.stringify({
          model: models[i],
          input: [{
            type: 'user_input',
            content: [{
              type: 'text',
              text: text,
              annotations: [{ type: 'speech_metadata', style: "quvnoq, qiziquvchan kichkina robot, o'zbek tilida" }]
            }]
          }],
          response_format: { type: 'audio' },
          generation_config: { speech_config: [{ voice: 'Puck' }] }
        })
      }).then(function (r) {
        if (!r.ok) throw new Error('HTTP ' + r.status);
        return r.json();
      }).then(function (j) {
        var a = findAudio(j);
        if (!a) throw new Error('audio yo\'q');
        var bin = atob(a.data);
        var bytes = new Uint8Array(bin.length);
        for (var n = 0; n < bin.length; n++) bytes[n] = bin.charCodeAt(n);
        var blob = /l16|pcm/i.test(a.mime)
          ? wavFromPcm(bytes, parseInt((a.mime.match(/rate=(\d+)/) || [0, 24000])[1], 10))
          : new Blob([bytes], { type: a.mime.indexOf('audio/') === 0 ? a.mime : 'audio/wav' });
        return playBlob(blob, onDone);
      }).catch(function (e) {
        var msg = String(e);
        // Kalit xato bo'lsa, boshqa modelni sinashdan foyda yo'q.
        if (/HTTP 40[13]/.test(msg)) { onError(msg); return; }
        attempt(i + 1, msg);
      });
    }
    attempt(0, 'model yo\'q');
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

// Kamera: bitta kadr olib, base64 JPEG qaytaradi.
(function () {
  window.robotCapture = function (facing, onImage, onError) {
    if (!navigator.mediaDevices || !navigator.mediaDevices.getUserMedia) {
      onError('kamera qo\'llab-quvvatlanmaydi'); return;
    }
    navigator.mediaDevices.getUserMedia({
      video: { facingMode: facing || 'environment', width: { ideal: 960 } },
      audio: false
    }).then(function (stream) {
      var v = document.createElement('video');
      v.setAttribute('playsinline', '');
      v.muted = true;
      v.srcObject = stream;
      return v.play().then(function () {
        return new Promise(function (r) { setTimeout(r, 700); });
      }).then(function () {
        var w = v.videoWidth, h = v.videoHeight;
        var k = Math.min(1, 640 / Math.max(w, h));
        var c = document.createElement('canvas');
        c.width = Math.round(w * k); c.height = Math.round(h * k);
        c.getContext('2d').drawImage(v, 0, 0, c.width, c.height);
        stream.getTracks().forEach(function (t) { t.stop(); });
        onImage(c.toDataURL('image/jpeg', 0.7).split(',')[1]);
      });
    }).catch(function (e) { onError(String(e && e.name ? e.name : e)); });
  };
})();

// Datchik: silkitishni sezadi (iPhone'da ruxsat so'raydi).
(function () {
  var started = false;
  var lastShake = 0;
  function begin(onShake) {
    if (started) return;
    started = true;
    window.addEventListener('devicemotion', function (e) {
      var a = e.accelerationIncludingGravity;
      if (!a) return;
      var m = Math.sqrt((a.x || 0) * (a.x || 0) + (a.y || 0) * (a.y || 0) + (a.z || 0) * (a.z || 0));
      var now = Date.now();
      if (Math.abs(m - 9.8) > 18 && now - lastShake > 2000) {
        lastShake = now;
        onShake();
      }
    });
  }
  window.robotMotionStart = function (onShake, onError) {
    try {
      if (typeof DeviceMotionEvent !== 'undefined' &&
          typeof DeviceMotionEvent.requestPermission === 'function') {
        DeviceMotionEvent.requestPermission().then(function (s) {
          if (s === 'granted') begin(onShake); else onError('denied');
        }).catch(function (e) { onError(String(e)); });
      } else {
        begin(onShake);
      }
    } catch (e) { onError(String(e)); }
  };
})();
