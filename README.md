# robot-pet

Eilik uslubidagi ko'zli robot-uy hayvoni (Flutter). Web versiyasi GitHub Pages orqali ishlaydi.

## Ko'zlar va mimika

Ko'zlar qora ekranda ikkita katta ko'k oval, ichida eski ekrandagi kabi to'lqinli,
asta oqib turadigan chiziqlar. Hammasi kod bilan chiziladi (rasm yo'q), kod: `app/eyes.dart`.
Kayfiyatga qarab ko'z silliq shaklini o'zgartiradi: xursand bo'lsa pastdan yarim oy (^^),
xafa bo'lsa qovoq tashqi tomonga tushadi, jahli chiqsa ichkariga qiya tushadi va qizaradi,
uyqusi kelsa yarim yumuq, hayron bo'lsa kattalashadi, yaxshi ko'rsa yurakka aylanadi.
Pirpiraydi va yon tomonlarga qaraydi.

![Ko'zlar](docs/eyes.png)

## Sozlamalarni ko'chirish (eksport/import)

Kalitlar faqat shu brauzerda saqlanadi. Boshqa brauzer yoki telefonda ochsangiz, ⚙ da
**Eksport** bosing: sozlamalar (kalitlar, ovozlar, ism, eslab qolganlari, rekordlar) faylga
(iPhone'da «Fayllarga saqlash») yoki nusxa olinadigan `ROBO1:...` kodga saqlanadi. Yangi
brauzerda ⚙ → **Import** → faylni tanlang yoki kodni qo'ying. Faylda kalitlaringiz bor:
uni hech kimga yubormang. Hech narsa serverga yuborilmaydi.

## Qo'llar

Eilik ekranidagi kabi, Robo'ning qo'llari pastdan chiqib, kayfiyatiga mos ishora qiladi:
salom-xayrda qo'l silkitadi, xursand bo'lsa qo'llarini ko'taradi, xafa bo'lsa ko'zini yopadi,
jahli chiqsa mushtlarini silkitadi, tinglayotganda qo'li qulog'ida, o'ylayotganda iyagida,
chap-o'ng o'yinida tomonni ko'rsatadi, siz yutsangiz qarsak chaladi. Kod: `app/hands.dart`.

![Qo'llar](docs/hands.png)

O'yinlarda qo'llar ham o'ynaydi:
- **Tosh-qaychi-qog'oz:** mushtlar 3 marta sakraydi, keyin Robo tanlaganini qo'lida ko'rsatadi.
- **Topishmoq:** kaftlarini ochib so'raydi, xato bo'lsa barmog'ini silkitadi, yordamda "aha!" deb barmoq ko'taradi, topsangiz qarsak.
- **Son topish:** barmog'i bilan tepaga (kattaroq) yoki pastga (kichikroq) ko'rsatadi.
- **Chaqqonlik:** qizilda "kuting" deb kaftlarini ko'taradi, yashilda barmoqlari bilan ekranni ko'rsatadi.
- **Chap-o'ng:** barmog'i bilan tomonni ko'rsatadi, to'g'ri bossangiz bosh barmog'ini ko'taradi.
- **To'tiqush:** takrorlayotganda qo'li og'izdek ochilib-yopiladi.

![O'yindagi qo'llar](docs/hand-games.png)

## O'yinlar

🎮 tugmasi yoki "o'ynaymiz" desangiz, o'yin menyusi ochiladi. O'yin nomini aytsangiz ham bo'ladi:

- **Tosh-qaychi-qog'oz:** "tosh", "qaychi", "qog'oz" deng yoki yuqoridagi tugmani bosing.
- **Topishmoq:** javobni ayting; "bilmayman" desangiz javobini aytadi.
- **Son topish:** Robo 1 dan 100 gacha son o'ylaydi, "kattaroq/kichikroq" deb yordam beradi.
- **Chaqqonlik:** ko'z qizil bo'lsa kuting, yashil bo'lishi bilan ekranga teging (3 marta, rekord saqlanadi).
- **Chap-o'ng:** Robo qaysi tomonga qarasa, ekranning o'sha tomoniga teging; har safar tezlashadi.
- **To'tiqush:** gapingizni ingichka robot ovozida qaytaradi.

"Bas" yoki ✖ o'yinni tugatadi.

## Jonli ko'z (kamera)

📷 bosilganda old kamera ochiq qoladi (tugma yashil bo'ladi, yuqorida "● kamera yoniq").
Yana bosilsa yoki "kamerani o'chir" desangiz, kamera o'chadi.

- **Telefonning o'zida, internetsiz, ~10 marta/soniya:** yuzni topadi va ko'zlar
  sizga ergashadi. Kelsangiz salomlashadi, uxlab yotgan bo'lsa uyg'onadi, ketsangiz
  "Qayerga ketdingiz?" deydi, juda yaqin kelsangiz hayron bo'ladi. Siz qarab
  turganingizda zerikmaydi va uxlamaydi.
  Yuz topish: brauzerning `FaceDetector`i, bo'lmasa MediaPipe BlazeFace
  (birinchi marta CDN'dan yuklanadi), u ham bo'lmasa harakatni kuzatish.
- **Gemini (⚙️ da kalit bo'lsa):** kamera ochilganda bir marta qaraydi. Keyin
  🎤 yoki ⌨️ bilan gapirsangiz, hozirgi kadr gap bilan birga ketadi: "bu nima?"
  deyish kifoya, alohida rasmga olish kerak emas.
- **Tezlik:** kamera qayta ochilmaydi (avval har safar ~1 soniya ketardi), kadr
  384px va past aniqlikda (`MEDIA_RESOLUTION_LOW`) yuboriladi, model kam o'ylaydi
  (`thinkingLevel: minimal`). Model bu sozlamalarni qabul qilmasa, ularsiz so'raydi.

Hozircha faqat web versiyada ishlaydi.
