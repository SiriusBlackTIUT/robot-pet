# robot-pet

Eilik uslubidagi ko'zli robot-uy hayvoni (Flutter). Web versiyasi GitHub Pages orqali ishlaydi.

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
