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

  // EVE uslubidagi robot ovozi: baland, elektron, metall jarangli.
  // Kirish tuguni qaytadi: unga ulangan har qanday ovoz shu effektdan o'tadi.
  function robotChain(c) {
    var input = c.createGain();
    var master = c.createGain();
    master.gain.value = 1.0;
    master.connect(c.destination);

    // Pastki shovqinni kesib, ovozni ingichka va tiniq qiladi.
    var hp = c.createBiquadFilter();
    hp.type = 'highpass'; hp.frequency.value = 260;
    var air = c.createBiquadFilter();
    air.type = 'peaking'; air.frequency.value = 3200; air.Q.value = 0.9; air.gain.value = 5;
    input.connect(hp); hp.connect(air);

    var dry = c.createGain();
    dry.gain.value = 0.55;
    air.connect(dry); dry.connect(master);

    // Halqa modulyatsiya: "elektron" jarang.
    var ring = c.createGain();
    ring.gain.value = 0;
    var osc = c.createOscillator();
    osc.type = 'sine';
    osc.frequency.value = 72;
    osc.connect(ring.gain);
    osc.start();
    var wet = c.createGain();
    wet.gain.value = 0.6;
    air.connect(ring); ring.connect(wet); wet.connect(master);

    // Qisqa metall aks-sado.
    var delay = c.createDelay(0.05);
    delay.delayTime.value = 0.008;
    var fb = c.createGain();
    fb.gain.value = 0.35;
    var echo = c.createGain();
    echo.gain.value = 0.3;
    air.connect(delay); delay.connect(fb); fb.connect(delay);
    delay.connect(echo); echo.connect(master);
    return input;
  }
  // Ovoz balandligi (1 = o'zgarishsiz). Tezlik ham shunga mos ortadi.
  var ROBOT_PITCH = 1.22;
  // Jonli suhbat (boshqa blokda) ham shu ovozdan foydalanadi.
  window.robotVoiceChain = robotChain;
  window.robotVoicePitch = ROBOT_PITCH;

  function robotize(c, el) {
    var src = c.createMediaElementSource(el);
    src.connect(robotChain(c));
  }

  // Telefonda (ayniqsa iPhone'da) ovoz faqat barmoq tekkan paytda "ochiladi".
  // Robot javobi internetdan keyin keladi, u payt teginish tugagan bo'ladi.
  // Shuning uchun birinchi teginishda ikkita doimiy audio element va
  // AudioContext'ni ochib qo'yamiz, keyin hamma ovoz shular orqali chiqadi.
  var silentUrl = null;
  var fxEl = null;     // robot effekti bilan (AudioContext orqali)
  var plainEl = null;  // effektsiz: AudioContext uxlab qolsa ham eshitiladi
  var fxReady = false;
  var ttsUnlocked = false;

  function prime(el) {
    try {
      // 0,1 soniyalik jimlik (wavFromPcm pastda e'lon qilingan).
      if (!silentUrl) silentUrl = URL.createObjectURL(wavFromPcm(new Uint8Array(1600), 8000));
      el.src = silentUrl;
      var p = el.play();
      if (p && p.then) p.then(function () { el.pause(); }).catch(function () {});
    } catch (e) {}
  }

  function unlock() {
    try {
      if (!plainEl) { plainEl = new Audio(); plainEl.setAttribute('playsinline', ''); prime(plainEl); }
      if (!fxEl) { fxEl = new Audio(); fxEl.setAttribute('playsinline', ''); prime(fxEl); }
      if (!ctx) ctx = new (window.AudioContext || window.webkitAudioContext)();
      if (ctx.state !== 'running') ctx.resume();
      if (!fxReady) { robotize(ctx, fxEl); fxReady = true; }
      // Jim tovush: iPhone'da AudioContext'ni haqiqatan uyg'otadi.
      var b = ctx.createBuffer(1, 1, 22050);
      var s = ctx.createBufferSource();
      s.buffer = b; s.connect(ctx.destination); s.start(0);
    } catch (e) {}
    // Brauzer ovozi (speechSynthesis) ham iPhone'da birinchi marta teginishda.
    if (!ttsUnlocked && window.speechSynthesis) {
      ttsUnlocked = true;
      try {
        var u = new SpeechSynthesisUtterance(' ');
        u.volume = 0;
        window.speechSynthesis.speak(u);
      } catch (e) {}
    }
  }
  // Har teginishda: iPhone qo'ng'iroq yoki fon rejimidan keyin ovozni yana o'chiradi.
  ['touchend', 'pointerup', 'click', 'keydown'].forEach(function (ev) {
    window.addEventListener(ev, function () {
      if (!ctx || ctx.state !== 'running' || !fxEl) unlock();
    }, true);
  });

  window.robotStopSpeak = function () {
    try { if (audio) { audio.pause(); audio.onended = null; audio = null; } } catch (e) {}
  };

  function playBlob(b, onDone) {
    window.robotStopSpeak();
    var useFx = !!(fxEl && fxReady && ctx && ctx.state === 'running');
    var el = useFx ? fxEl : (plainEl || new Audio());
    audio = el;
    var old = el.src;
    el.src = URL.createObjectURL(b);
    if (old && old !== silentUrl && old.indexOf('blob:') === 0) { try { URL.revokeObjectURL(old); } catch (e) {} }
    el.preservesPitch = false;
    el.webkitPreservesPitch = false;
    el.mozPreservesPitch = false;
    el.playbackRate = 1.3;
    if (useFx) { try { beep(ctx, ctx.currentTime); } catch (e) {} }
    el.onended = function () { el.onended = null; onDone(); };
    return new Promise(function (res) { setTimeout(res, useFx ? 280 : 0); }).then(function () {
      if (audio !== el) return;
      var p = el.play();
      // Brauzer ijroni to'xtatsa, boshqa modelni sinash foydasiz: "play:" xatosi.
      return p && p.catch ? p.catch(function (e) {
        throw new Error('play: ' + (e && e.name ? e.name : e));
      }) : p;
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
        var el = plainEl || new Audio();
        audio = el;
        el.src = url;
        el.onended = function () { el.onended = null; onDone(); };
        return el.play();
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
        if (/HTTP (401|402|429)|play:/.test(msg)) { onError(msg); return; }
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

  // Topilmagan (404) model ro'yxatdan chiqadi: keyingi gapda vaqt yo'qotilmaydi.
  var geminiTtsModels = ['gemini-3.8-flash-tts', 'gemini-3.1-flash-tts-preview'];
  window.robotGeminiSpeak = function (key, text, onDone, onError) {
    var models = geminiTtsModels;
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
              annotations: [{ type: 'speech_metadata', style: "baland, ingichka, quvnoq kichkina robot qiz ovozi, qisqa so'zlar, o'zbek tilida" }]
            }]
          }],
          response_format: { type: 'audio' },
          generation_config: { speech_config: [{ voice: 'Leda' }] }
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
        if (/HTTP 40[13]|play:/.test(msg)) { onError(msg); return; }
        if (/HTTP 404/.test(msg) && models.length > 1) {
          models.splice(i, 1);
          attempt(i, msg);
          return;
        }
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

// Jonli ko'z: kamera ochiq turadi, yuzni telefonning o'zida ~10 marta/soniya
// topadi (internetsiz), Gemini'ga esa faqat kerak paytda kichik kadr ketadi.
// Yuz topish: brauzerning FaceDetector'i, bo'lmasa MediaPipe (bir marta
// yuklanadi), u ham bo'lmasa harakatni kuzatish.
(function () {
  var MP_VER = '0.10.14';
  var MP_URL = 'https://cdn.jsdelivr.net/npm/@mediapipe/tasks-vision@' + MP_VER;
  var MP_MODEL = 'https://storage.googleapis.com/mediapipe-models/face_detector/' +
      'blaze_face_short_range/float16/1/blaze_face_short_range.tflite';

  var stream = null, video = null, timer = null, run = 0;
  var mirror = true;
  var detector = null, kind = 'motion';
  var mpPromise = null, mpBroken = false;
  var small = null, prev = null;
  var snapCanvas = null;

  function loadMediaPipe() {
    if (!mpPromise) {
      mpPromise = import(MP_URL + '/vision_bundle.mjs').then(function (mp) {
        return mp.FilesetResolver.forVisionTasks(MP_URL + '/wasm').then(function (files) {
          var opts = function (delegate) {
            return {
              baseOptions: { modelAssetPath: MP_MODEL, delegate: delegate },
              runningMode: 'VIDEO',
              minDetectionConfidence: 0.5
            };
          };
          return mp.FaceDetector.createFromOptions(files, opts('GPU')).catch(function () {
            return mp.FaceDetector.createFromOptions(files, opts('CPU'));
          });
        });
      });
      mpPromise.catch(function () { mpPromise = null; });
    }
    return mpPromise;
  }

  // Harakat: 48x36 kadrlar farqidan harakat markazini topadi.
  function motion() {
    if (!small) {
      small = document.createElement('canvas');
      small.width = 48; small.height = 36;
    }
    var g = small.getContext('2d', { willReadFrequently: true });
    g.drawImage(video, 0, 0, 48, 36);
    var d = g.getImageData(0, 0, 48, 36).data;
    var cur = new Uint8Array(48 * 36);
    for (var i = 0; i < cur.length; i++) {
      cur[i] = (d[i * 4] + d[i * 4 + 1] * 2 + d[i * 4 + 2]) >> 2;
    }
    var res = null;
    if (prev) {
      var sx = 0, sy = 0, n = 0;
      for (var y = 0; y < 36; y++) {
        for (var x = 0; x < 48; x++) {
          if (Math.abs(cur[y * 48 + x] - prev[y * 48 + x]) > 28) { sx += x; sy += y; n++; }
        }
      }
      if (n > 25) res = { x: sx / n / 48, y: sy / n / 36, s: Math.min(1, n / 600) };
    }
    prev = cur;
    return res;
  }

  function detect() {
    var w = video.videoWidth, h = video.videoHeight;
    if (!w || !h) return Promise.resolve(null);
    if (kind === 'native') {
      return detector.detect(video).then(function (fs) {
        return fs.map(function (f) {
          var b = f.boundingBox;
          return { x: (b.x + b.width / 2) / w, y: (b.y + b.height / 2) / h, s: b.width / w };
        });
      });
    }
    if (kind === 'mediapipe') {
      var r = detector.detectForVideo(video, performance.now());
      return Promise.resolve((r.detections || []).map(function (f) {
        var b = f.boundingBox;
        return { x: (b.originX + b.width / 2) / w, y: (b.originY + b.height / 2) / h, s: b.width / w };
      }));
    }
    return Promise.resolve(null);
  }

  window.robotEyeStart = function (facing, onFace, onReady, onError) {
    window.robotEyeStop();
    var my = ++run;
    mirror = (facing || 'user') === 'user';
    if (!navigator.mediaDevices || !navigator.mediaDevices.getUserMedia) {
      onError('kamera qo\'llab-quvvatlanmaydi'); return;
    }
    navigator.mediaDevices.getUserMedia({
      video: { facingMode: facing || 'user', width: { ideal: 640 }, height: { ideal: 480 } },
      audio: false
    }).then(function (s) {
      if (my !== run) { s.getTracks().forEach(function (t) { t.stop(); }); return; }
      stream = s;
      stream.getVideoTracks().forEach(function (t) {
        t.onended = function () { if (my === run) { window.robotEyeStop(); onError('kamera o\'chdi'); } };
      });
      video = document.createElement('video');
      video.setAttribute('playsinline', '');
      video.setAttribute('muted', '');
      video.muted = true;
      video.autoplay = true;
      // iPhone Safari sahifada bo'lmagan videoning kadrlarini yangilamaydi:
      // ko'rinmas qilib sahifaga qo'yamiz (display:none ham to'xtatadi).
      video.style.cssText = 'position:fixed;left:0;top:0;width:2px;height:2px;' +
          'opacity:0;pointer-events:none;z-index:-1';
      document.body.appendChild(video);
      video.srcObject = s;
      return video.play().then(function () {
        if (my !== run) return;
        kind = 'motion';
        if ('FaceDetector' in window) {
          try {
            detector = new window.FaceDetector({ fastMode: true, maxDetectedFaces: 3 });
            kind = 'native';
          } catch (e) { detector = null; }
        }
        // Yuklanguncha harakatni kuzatadi, MediaPipe tayyor bo'lgach yuzga o'tadi.
        function useMediaPipe() {
          if (mpBroken) return;
          loadMediaPipe().then(function (d) {
            if (my !== run) return;
            detector = d; kind = 'mediapipe';
            onReady(kind);
          }).catch(function () { /* harakat bilan qoladi */ });
        }
        onReady(kind);
        if (kind === 'motion') useMediaPipe();
        var busy = false;
        function step() {
          if (my !== run) return;
          if (!busy && video && video.readyState >= 2) {
            busy = true;
            var p;
            try { p = detect(); } catch (e) { p = Promise.reject(e); }
            p.then(function (fs) {
              if (my !== run) return;
              if (fs === null) {
                var m = motion();
                if (m) onFace((mirror ? 1 - m.x : m.x) * 2 - 1, m.y * 2 - 1, m.s, -1);
                else onFace(0, 0, 0, 0);
                return;
              }
              if (!fs.length) { onFace(0, 0, 0, 0); return; }
              fs.sort(function (a, b) { return b.s - a.s; });
              var f = fs[0];
              onFace((mirror ? 1 - f.x : f.x) * 2 - 1, f.y * 2 - 1, f.s, fs.length);
            }).catch(function () {
              // Detektor ishlamasa, harakat kuzatishga o'tadi.
              if (kind === 'native') {
                kind = 'motion'; detector = null; onReady(kind);
                useMediaPipe();
              } else if (kind === 'mediapipe') {
                // Telefonda MediaPipe ishlamasa: qayta yuklamay, harakat bilan qoladi.
                mpBroken = true;
                kind = 'motion'; detector = null; onReady(kind);
              }
            }).then(function () { busy = false; });
          }
          timer = setTimeout(step, 100);
        }
        step();
      });
    }).catch(function (e) {
      if (my !== run) return;
      window.robotEyeStop();
      var n = String(e && e.name ? e.name : e);
      var uz = {
        NotAllowedError: 'ruxsat berilmadi (NotAllowedError)',
        SecurityError: 'ruxsat berilmadi (SecurityError)',
        NotFoundError: 'kamera topilmadi (NotFoundError)',
        OverconstrainedError: 'old kamera topilmadi (OverconstrainedError)',
        NotReadableError: 'kamerani boshqa ilova band qilgan (NotReadableError)',
        AbortError: 'kamera ochilmadi (AbortError)'
      };
      onError(uz[n] || n);
    });
  };

  window.robotEyeStop = function () {
    run++;
    if (timer) { clearTimeout(timer); timer = null; }
    if (stream) { stream.getTracks().forEach(function (t) { t.stop(); }); stream = null; }
    if (video) {
      try { video.srcObject = null; } catch (e) {}
      try { if (video.parentNode) video.parentNode.removeChild(video); } catch (e) {}
      video = null;
    }
    prev = null;
  };

  window.robotEyeOn = function () { return !!(stream && video && video.readyState >= 2); };
  window.robotEyeVideo = function () { return video; };

  // Ochiq kameradan darhol kichik JPEG kadr (kutish yo'q). Bo'lmasa ''.
  window.robotEyeSnap = function (maxSide, quality) {
    if (!video || video.readyState < 2 || !video.videoWidth) return '';
    var w = video.videoWidth, h = video.videoHeight;
    var k = Math.min(1, (maxSide || 384) / Math.max(w, h));
    if (!snapCanvas) snapCanvas = document.createElement('canvas');
    snapCanvas.width = Math.round(w * k); snapCanvas.height = Math.round(h * k);
    snapCanvas.getContext('2d').drawImage(video, 0, 0, snapCanvas.width, snapCanvas.height);
    return snapCanvas.toDataURL('image/jpeg', quality || 0.6).split(',')[1];
  };

  // Sahifa yopilsa yoki yashirilsa kamera chirog'i yonib qolmasin.
  window.addEventListener('pagehide', function () { window.robotEyeStop(); });
})();

// Datchik: silkitishni sezadi (iPhone'da ruxsat so'raydi). Har bir kuchli
// turtki onShake(kuch) bo'lib keladi; Dart tomoni ketma-ket turtkilarni sanab,
// "boshi aylandi"ni ajratadi.
(function () {
  var started = false;
  var lastJolt = 0;
  function begin(onShake) {
    if (started) return;
    started = true;
    window.addEventListener('devicemotion', function (e) {
      var a = e.acceleration, d = 0;
      if (a && a.x != null) {
        d = Math.sqrt(a.x * a.x + a.y * a.y + a.z * a.z);
      } else {
        a = e.accelerationIncludingGravity;
        if (!a) return;
        var m = Math.sqrt((a.x || 0) * (a.x || 0) + (a.y || 0) * (a.y || 0) + (a.z || 0) * (a.z || 0));
        d = Math.abs(m - 9.8);
      }
      var now = Date.now();
      if (d > 13 && now - lastJolt > 220) {
        lastJolt = now;
        onShake(d);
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
  // Titrash (faqat Android; iPhone Safari'da yo'q, jim o'tadi).
  window.robotVibrate = function (ms) {
    try { if (navigator.vibrate) navigator.vibrate(ms); } catch (e) {}
  };
})();

// Telefonga ilova kabi o'rnatish (PWA). Android Chrome "o'rnatish" oynasini
// beradi; iPhone'da faqat Safari → Ulashish → "Bosh ekranga" orqali.
(function () {
  var deferred = null;
  window.addEventListener('beforeinstallprompt', function (e) {
    e.preventDefault();
    deferred = e;
  });
  window.addEventListener('appinstalled', function () { deferred = null; });
  window.robotStandalone = function () {
    try {
      return !!(window.navigator.standalone ||
        window.matchMedia('(display-mode: standalone)').matches ||
        window.matchMedia('(display-mode: fullscreen)').matches);
    } catch (e) { return false; }
  };
  window.robotIsIOS = function () {
    var u = navigator.userAgent || '';
    return /iPhone|iPad|iPod/.test(u) ||
      (navigator.platform === 'MacIntel' && navigator.maxTouchPoints > 1);
  };
  window.robotCanInstall = function () { return !!deferred; };
  window.robotInstall = function (onDone) {
    if (!deferred) { onDone('none'); return; }
    var d = deferred;
    deferred = null;
    try {
      d.prompt();
      d.userChoice.then(function (c) { onDone(c && c.outcome ? c.outcome : 'unknown'); })
        .catch(function (e) { onDone('error'); });
    } catch (e) { onDone('error'); }
  };
})();

// Gemini quloq: mikrofondan ovozni yozib oladi (16 kHz WAV) va gap tugagach
// beradi. Brauzerning o'z ovoz tanishi o'zbekchani bilmasa yoki ishlamasa,
// shu ovoz Gemini'ga yuboriladi. Har brauzerda ishlaydi (iPhone ham).
(function () {
  var rec = null;

  function toWav(chunks, inRate) {
    var outRate = 16000, ratio = inRate / outRate, total = 0, i;
    for (i = 0; i < chunks.length; i++) total += chunks[i].length;
    var n = Math.floor(total / ratio);
    var pcm = new DataView(new ArrayBuffer(44 + n * 2));
    function s(o, t) { for (var k = 0; k < t.length; k++) pcm.setUint8(o + k, t.charCodeAt(k)); }
    s(0, 'RIFF'); pcm.setUint32(4, 36 + n * 2, true); s(8, 'WAVE');
    s(12, 'fmt '); pcm.setUint32(16, 16, true); pcm.setUint16(20, 1, true); pcm.setUint16(22, 1, true);
    pcm.setUint32(24, outRate, true); pcm.setUint32(28, outRate * 2, true);
    pcm.setUint16(32, 2, true); pcm.setUint16(34, 16, true);
    s(36, 'data'); pcm.setUint32(40, n * 2, true);
    // Hamma bo'laklarni bitta massivga, keyin o'rtacha olib 16 kHz ga tushiradi.
    var all = new Float32Array(total), off = 0;
    for (i = 0; i < chunks.length; i++) { all.set(chunks[i], off); off += chunks[i].length; }
    for (i = 0; i < n; i++) {
      var a = Math.floor(i * ratio), b = Math.min(total, Math.floor((i + 1) * ratio)), sum = 0;
      for (var j = a; j < b; j++) sum += all[j];
      var v = b > a ? sum / (b - a) : 0;
      v = Math.max(-1, Math.min(1, v * 1.5));
      pcm.setInt16(44 + i * 2, v < 0 ? v * 0x8000 : v * 0x7fff, true);
    }
    var bytes = new Uint8Array(pcm.buffer), bin = '';
    for (i = 0; i < bytes.length; i += 0x8000) {
      bin += String.fromCharCode.apply(null, bytes.subarray(i, i + 0x8000));
    }
    return btoa(bin);
  }

  function finish(r, cancelled) {
    if (r.done) return;
    r.done = true;
    clearInterval(r.timer);
    try { r.proc.disconnect(); r.src.disconnect(); } catch (e) {}
    try { r.stream.getTracks().forEach(function (t) { t.stop(); }); } catch (e) {}
    try { r.ctx.close(); } catch (e) {}
    if (rec === r) rec = null;
    if (cancelled) { r.onEnd(''); return; }
    // Gap bo'lmagan bo'lsa, Gemini'ga bo'sh narsa yubormaymiz.
    if (!r.spoke && !(r.manual && r.chunks.length > 4)) { r.onEnd(''); return; }
    var b64 = '';
    try { b64 = toWav(r.chunks, r.ctx.sampleRate); } catch (e) {}
    r.onEnd(b64);
  }

  window.robotEarSupported = function () {
    return !!(navigator.mediaDevices && navigator.mediaDevices.getUserMedia &&
        (window.AudioContext || window.webkitAudioContext));
  };

  // onLevel(0..1) ovoz balandligi, onEnd(base64Wav yoki '' agar gap bo'lmasa).
  window.robotEarStart = function (onLevel, onEnd, onError) {
    if (rec) finish(rec, true);
    var AC = window.AudioContext || window.webkitAudioContext;
    // AudioContext teginish ichida yaratiladi: iPhone shuni talab qiladi.
    var ctx;
    try { ctx = new AC(); ctx.resume(); } catch (e) { onError(String(e)); return; }
    var r = { ctx: ctx, chunks: [], spoke: false, done: false, onEnd: onEnd };
    rec = r;
    navigator.mediaDevices.getUserMedia({
      audio: { echoCancellation: true, noiseSuppression: true, autoGainControl: true }
    }).then(function (stream) {
      r.stream = stream;
      if (r.done) { stream.getTracks().forEach(function (t) { t.stop(); }); return; }
      r.src = ctx.createMediaStreamSource(stream);
      r.proc = ctx.createScriptProcessor(4096, 1, 1);
      var started = Date.now(), lastVoice = 0, floor = 0, frames = 0;
      r.proc.onaudioprocess = function (e) {
        if (r.done) return;
        var d = e.inputBuffer.getChannelData(0);
        r.chunks.push(new Float32Array(d));
        var sum = 0;
        for (var i = 0; i < d.length; i++) sum += d[i] * d[i];
        var rms = Math.sqrt(sum / d.length);
        frames++;
        // Birinchi ~0,3 s: xonadagi shovqin darajasi.
        if (frames <= 3) { floor = Math.min(0.05, Math.max(floor, rms)); return; }
        var th = Math.max(0.015, floor * 2.5);
        if (rms > th) { r.spoke = true; lastVoice = Date.now(); }
        try { onLevel(Math.min(1, rms / (th * 4))); } catch (e2) {}
      };
      // Zero gain: ScriptProcessor ishlashi uchun ulanadi, ovoz chiqmaydi.
      var mute = ctx.createGain(); mute.gain.value = 0;
      r.src.connect(r.proc); r.proc.connect(mute); mute.connect(ctx.destination);
      r.timer = setInterval(function () {
        var now = Date.now();
        if (r.spoke && now - lastVoice > 1300) finish(r, false);       // gap tugadi
        else if (!r.spoke && now - started > 6000) finish(r, false);  // jimlik
        else if (now - started > 12000) finish(r, false);             // eng ko'pi 12 s
      }, 150);
    }).catch(function (e) {
      finish(r, true);
      var n = String(e && e.name ? e.name : e);
      onError(n === 'NotAllowedError' || n === 'SecurityError'
          ? 'mikrofonga ruxsat berilmadi' : n);
    });
  };

  // Tugmani yana bossa: yozilganini darhol yuboradi.
  window.robotEarStop = function () { if (rec) { rec.manual = true; finish(rec, false); } };
  window.robotEarCancel = function () { if (rec) finish(rec, true); };
  window.addEventListener('pagehide', function () { if (rec) finish(rec, true); });
})();


// Jonli suhbat (Gemini Live): mikrofon ovozi to'xtovsiz Gemini'ga oqadi,
// javob ham ovoz bo'lib bo'laklab keladi. Matnga aylantirib, keyin alohida
// ovozga aylantirish yo'q: javob soniya ichida boshlanadi.
(function () {
  var L = null;
  var URL_WS = 'wss://generativelanguage.googleapis.com/ws/' +
      'google.ai.generativelanguage.v1beta.GenerativeService.BidiGenerateContent?key=';

  function b64FromBytes(u8) {
    var bin = '';
    for (var i = 0; i < u8.length; i += 0x8000) {
      bin += String.fromCharCode.apply(null, u8.subarray(i, i + 0x8000));
    }
    return btoa(bin);
  }

  function send(s, obj) {
    try { if (s.ws && s.ws.readyState === 1) s.ws.send(JSON.stringify(obj)); } catch (e) {}
  }

  function stopPlay(s) {
    s.sources.forEach(function (x) { try { x.stop(); } catch (e) {} });
    s.sources = [];
    s.next = 0;
  }

  function playPcm(s, data, mime) {
    var rate = parseInt(((mime || '').match(/rate=(\d+)/) || [0, 24000])[1], 10);
    var bin = atob(data), n = bin.length >> 1;
    if (!n) return;
    var buf = s.ctx.createBuffer(1, n, rate), ch = buf.getChannelData(0);
    for (var i = 0; i < n; i++) {
      var v = bin.charCodeAt(2 * i) | (bin.charCodeAt(2 * i + 1) << 8);
      ch[i] = (v >= 0x8000 ? v - 0x10000 : v) / 0x8000;
    }
    var src = s.ctx.createBufferSource();
    src.buffer = buf;
    var pitch = window.robotVoicePitch || 1;
    src.playbackRate.value = pitch;
    if (!s.fx) { try { s.fx = window.robotVoiceChain(s.ctx); } catch (e) { s.fx = s.ctx.destination; } }
    src.connect(s.fx);
    var at = Math.max(s.ctx.currentTime + 0.04, s.next);
    src.start(at);
    s.next = at + buf.duration / pitch;
    s.sources.push(src);
    src.onended = function () {
      var k = s.sources.indexOf(src);
      if (k >= 0) s.sources.splice(k, 1);
    };
  }

  function cleanup(s) {
    s.closed = true;
    clearInterval(s.timer);
    try { if (s.proc) { s.proc.disconnect(); s.src.disconnect(); } } catch (e) {}
    try { if (s.stream) s.stream.getTracks().forEach(function (t) { t.stop(); }); } catch (e) {}
    stopPlay(s);
    try { s.ctx.close(); } catch (e) {}
    if (L === s) L = null;
  }

  // onEvent(turi, matn): ready, user, robo, speaking(1/0), turn, interrupted,
  // remember, error, closed.
  window.robotLiveStart = function (key, model, voice, system, onEvent) {
    window.robotLiveStop();
    var AC = window.AudioContext || window.webkitAudioContext;
    var ctx;
    try { ctx = new AC(); ctx.resume(); } catch (e) { onEvent('error', String(e)); return; }
    var s = { ctx: ctx, sources: [], next: 0, ready: false, closed: false,
              speaking: false, attempt: 0, lastFrame: 0, chain: Promise.resolve() };
    L = s;
    function ev(t, x) { if (L === s || t === 'closed' || t === 'error') { try { onEvent(t, x || ''); } catch (e) {} } }

    // Sozlamalar: avval ovoz va eslab qolish bilan, rad etilsa soddaroq.
    function setupMsg(n) {
      var st = {
        model: 'models/' + model,
        generationConfig: { responseModalities: ['AUDIO'] },
        systemInstruction: { parts: [{ text: system }] },
        inputAudioTranscription: {},
        outputAudioTranscription: {}
      };
      if (n === 0 && voice) {
        st.generationConfig.speechConfig = { voiceConfig: { prebuiltVoiceConfig: { voiceName: voice } } };
      }
      if (n <= 1) {
        st.contextWindowCompression = { slidingWindow: {} };
        st.tools = [{ functionDeclarations: [{
          name: 'remember',
          description: "Foydalanuvchi haqida keyin ham kerak bo'ladigan yangi muhim narsani eslab qolish " +
              "(yoqtirgan narsalari, yaqinlari, ishi, rejalari). Parol, karta, kasallik yozilmaydi.",
          parameters: { type: 'OBJECT', properties: { fact: { type: 'STRING' } }, required: ['fact'] }
        }] }];
      }
      return { setup: st };
    }

    function handle(m) {
      if (s.closed) return;
      if (m.setupComplete) { s.ready = true; ev('ready'); return; }
      var sc = m.serverContent;
      if (sc) {
        if (sc.interrupted) { stopPlay(s); ev('interrupted'); }
        if (sc.inputTranscription && sc.inputTranscription.text) ev('user', sc.inputTranscription.text);
        if (sc.outputTranscription && sc.outputTranscription.text) ev('robo', sc.outputTranscription.text);
        var parts = (sc.modelTurn && sc.modelTurn.parts) || [];
        parts.forEach(function (p) {
          var d = p.inlineData || p.inline_data;
          if (d && d.data && String(d.mimeType || d.mime_type || 'audio').indexOf('audio') === 0) {
            playPcm(s, d.data, d.mimeType || d.mime_type);
            if (!s.speaking) { s.speaking = true; ev('speaking', '1'); }
          }
        });
        if (sc.turnComplete) ev('turn');
      }
      var calls = m.toolCall && m.toolCall.functionCalls;
      if (calls && calls.length) {
        send(s, { toolResponse: { functionResponses: calls.map(function (c) {
          if (c.name === 'remember' && c.args && c.args.fact) ev('remember', String(c.args.fact));
          return { id: c.id, name: c.name, response: { result: 'ok' } };
        }) } });
      }
    }

    function connect() {
      var ws;
      try { ws = new WebSocket(URL_WS + encodeURIComponent(key)); } catch (e) { ev('error', String(e)); cleanup(s); return; }
      s.ws = ws;
      ws.onopen = function () { send(s, setupMsg(s.attempt)); };
      ws.onmessage = function (e) {
        var d = e.data;
        s.chain = s.chain.then(function () {
          return typeof d === 'string' ? d : (d.text ? d.text() : new Response(d).text());
        }).then(function (t) {
          try { handle(JSON.parse(t)); } catch (x) {}
        });
      };
      ws.onclose = function (e) {
        if (s.closed || ws !== s.ws) return;
        // Sozlash rad etildi: soddaroq sozlama bilan qayta urinadi.
        if (!s.ready && s.attempt < 2) { s.attempt++; connect(); return; }
        var why = (e.code || '') + (e.reason ? ' ' + e.reason : '');
        ev(s.ready ? 'closed' : 'error', why);
        cleanup(s);
      };
    }

    navigator.mediaDevices.getUserMedia({
      audio: { echoCancellation: true, noiseSuppression: true, autoGainControl: true }
    }).then(function (stream) {
      if (s.closed) { stream.getTracks().forEach(function (t) { t.stop(); }); return; }
      s.stream = stream;
      s.src = ctx.createMediaStreamSource(stream);
      s.proc = ctx.createScriptProcessor(4096, 1, 1);
      var ratio = ctx.sampleRate / 16000;
      s.proc.onaudioprocess = function (e) {
        if (!s.ready || s.closed) return;
        var d = e.inputBuffer.getChannelData(0);
        var n = Math.floor(d.length / ratio);
        var out = new Int16Array(n);
        // Robo gapirayotganda o'z ovozini eshitib, o'zini to'xtatmasin:
        // shu payt jimlik yuboriladi. To'xtatish uchun ekranga teging.
        var quiet = ctx.currentTime < s.next + 0.3;
        var sum = 0;
        if (!quiet) {
          for (var i = 0; i < n; i++) {
            var a = Math.floor(i * ratio), b = Math.floor((i + 1) * ratio), v = 0;
            for (var j = a; j < b; j++) v += d[j];
            v = Math.max(-1, Math.min(1, v / Math.max(1, b - a)));
            sum += v * v;
            out[i] = v < 0 ? v * 0x8000 : v * 0x7fff;
          }
        }
        send(s, { realtimeInput: { audio: {
          data: b64FromBytes(new Uint8Array(out.buffer)), mimeType: 'audio/pcm;rate=16000' } } });
        // Gapirayotganda kamera yoniq bo'lsa, bitta kadr ham ketadi (3 s da bir).
        var now = Date.now();
        if (!quiet && n && Math.sqrt(sum / n) > 0.03 && now - s.lastFrame > 3000 &&
            window.robotEyeOn && window.robotEyeOn()) {
          s.lastFrame = now;
          var jpg = window.robotEyeSnap(512, 0.6);
          if (jpg) send(s, { realtimeInput: { video: { data: jpg, mimeType: 'image/jpeg' } } });
        }
      };
      var mute = ctx.createGain(); mute.gain.value = 0;
      s.src.connect(s.proc); s.proc.connect(mute); mute.connect(ctx.destination);
      connect();
    }).catch(function (e) {
      var n = String(e && e.name ? e.name : e);
      ev('error', n === 'NotAllowedError' || n === 'SecurityError' ? 'mikrofonga ruxsat berilmadi' : n);
      cleanup(s);
    });

    s.timer = setInterval(function () {
      if (s.speaking && ctx.currentTime > s.next + 0.05) { s.speaking = false; ev('speaking', '0'); }
    }, 150);
  };

  // Robo gapini bo'lish (ekranga teginganda).
  window.robotLiveInterrupt = function () { if (L) stopPlay(L); };

  window.robotLiveStop = function () {
    var s = L;
    if (!s) return;
    try { if (s.ws) s.ws.close(1000); } catch (e) {}
    cleanup(s);
  };
  window.addEventListener('pagehide', function () { window.robotLiveStop(); });
})();

// Qo'l ishoralari kamerada (MediaPipe GestureRecognizer): musht, kaft,
// V-belgi, bosh barmoq va h.k. Ko'z (kamera) yoniq bo'lishi kerak.
(function () {
  var MP_URL = 'https://cdn.jsdelivr.net/npm/@mediapipe/tasks-vision@0.10.14';
  var MODEL = 'https://storage.googleapis.com/mediapipe-models/gesture_recognizer/' +
      'gesture_recognizer/float16/1/gesture_recognizer.task';
  var rec = null, loading = null, timer = null, run = 0;

  function load() {
    if (rec) return Promise.resolve(rec);
    if (!loading) {
      loading = import(MP_URL + '/vision_bundle.mjs').then(function (mp) {
        return mp.FilesetResolver.forVisionTasks(MP_URL + '/wasm').then(function (files) {
          var o = function (delegate) {
            return { baseOptions: { modelAssetPath: MODEL, delegate: delegate },
                     runningMode: 'VIDEO', numHands: 1 };
          };
          return mp.GestureRecognizer.createFromOptions(files, o('GPU')).catch(function () {
            return mp.GestureRecognizer.createFromOptions(files, o('CPU'));
          });
        });
      }).then(function (r) { rec = r; return r; });
      loading.catch(function () { loading = null; });
    }
    return loading;
  }

  // onGesture(nom, ishonch): Closed_Fist, Open_Palm, Victory, Thumb_Up,
  // Thumb_Down, Pointing_Up, ILoveYou yoki 'none'. Xato bo'lsa 'error:...'.
  window.robotHandsStart = function (onGesture) {
    window.robotHandsStop();
    var my = ++run, lastT = 0;
    load().then(function (r) {
      if (my !== run) return;
      onGesture('ready', 1);
      function step() {
        if (my !== run) return;
        var v = window.robotEyeVideo && window.robotEyeVideo();
        if (v && v.readyState >= 2 && v.videoWidth) {
          try {
            var t = Math.max(performance.now(), lastT + 1);
            lastT = t;
            var res = r.recognizeForVideo(v, t);
            var g = res.gestures && res.gestures[0] && res.gestures[0][0];
            if (g && g.categoryName && g.categoryName !== 'None') onGesture(g.categoryName, g.score);
            else onGesture('none', 0);
          } catch (e) { onGesture('error:' + e, 0); return; }
        }
        timer = setTimeout(step, 180);
      }
      step();
    }).catch(function (e) { if (my === run) onGesture('error:' + e, 0); });
  };

  window.robotHandsStop = function () {
    run++;
    if (timer) { clearTimeout(timer); timer = null; }
  };
})();

// ---- Sozlamalarni faylga saqlash / fayldan ochish (eksport/import) ----
// Kalitlar hech qayerga yuborilmaydi: fayl faqat shu telefonda yaratiladi.
(function () {
  // iPhone Safari: "Ulashish" oynasi orqali "Fayllarga saqlash".
  // Boshqa brauzerlar: oddiy yuklab olish.
  window.robotSaveFile = function (name, text, onDone, onError) {
    var blob = new Blob([text], { type: 'text/plain' });
    var file = null;
    try { file = new File([blob], name, { type: 'text/plain' }); } catch (e) { file = null; }
    var ios = /iPad|iPhone|iPod/.test(navigator.userAgent) ||
      (navigator.platform === 'MacIntel' && navigator.maxTouchPoints > 1);
    if (file && ios && navigator.canShare && navigator.share) {
      var ok = false;
      try { ok = navigator.canShare({ files: [file] }); } catch (e) { ok = false; }
      if (ok) {
        navigator.share({ files: [file], title: name }).then(function () {
          onDone('share');
        }).catch(function (e) {
          if (e && e.name === 'AbortError') onError('bekor');
          else download();
        });
        return;
      }
    }
    download();
    function download() {
      try {
        var url = URL.createObjectURL(blob);
        var a = document.createElement('a');
        a.href = url;
        a.download = name;
        a.style.display = 'none';
        document.body.appendChild(a);
        a.click();
        setTimeout(function () { URL.revokeObjectURL(url); a.remove(); }, 4000);
        onDone('download');
      } catch (e) { onError('' + e); }
    }
  };

  window.robotPickFile = function (onText, onError) {
    var inp = document.createElement('input');
    inp.type = 'file';
    inp.accept = '.txt,.json,text/plain,application/json';
    inp.style.display = 'none';
    document.body.appendChild(inp);
    inp.onchange = function () {
      var f = inp.files && inp.files[0];
      inp.remove();
      if (!f) return;
      if (f.size > 2000000) { onError('fayl juda katta'); return; }
      var r = new FileReader();
      r.onload = function () { onText('' + r.result); };
      r.onerror = function () { onError('o\'qib bo\'lmadi'); };
      r.readAsText(f);
    };
    inp.click();
  };
})();
