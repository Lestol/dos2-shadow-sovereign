// Relics of the host (user decision 2026-10-20, variant A+B): class sets and accessories are not sold for the level
// alone. Each set opens in two steps – helmet, gloves and the set's weapons first, the rest of the set and the tier's
// accessories after more pages of the Code. Lua: src/Lua/Server/Relics.lua; texts [ru, en].
const SETS = [
  { key: 'DUSK',
    hint1: ['Облачение Сумеречного дозора не продают тем, кто не видел его фонаря. На берегу у форта бродит последний из них.',
            'The garb of the Dusk Watch is not sold to those who have not seen its lantern. The last of them wanders the shore by the fort.'],
    hint2: ['Шлем и перчатки дозора – ваши. Остальное – для того, кто держит рать по Уставу: отдайте летописцу две страницы.',
            'The helmet and gloves of the Watch are yours. The rest is for one who keeps the host by the Code: give the chronicler two pages.'],
    open1: ['Теневой торговец готов показать облачение Сумеречного дозора: шлем, перчатки и оружие.',
            'The shadow merchant is ready to show the garb of the Dusk Watch: helmet, gloves and weapons.'],
    rest: ['Остальное облачение и украшения дозора – когда Оддо получит две страницы Устава.',
           'The rest of the Watch\'s garb and its trinkets – once Oddo holds two pages of the Code.'],
    open2: ['Теневой торговец открыл всё облачение дозора и его украшения.',
            'The shadow merchant has opened the whole garb of the Watch and its trinkets.'] },
  { key: 'CRIMSON',
    hint1: ['Доспех стражи Иссара ждёт своего капитана. Пока рядом с вами нет алого рыцаря, я его не трону.',
            'The armour of Issar\'s guard waits for its captain. While no crimson knight stands beside you, I will not touch it.'],
    hint2: ['Капитан вернулся – шлем и латные перчатки ваши. Кираса Иссара – для того, кто вернул летописцу четыре страницы.',
            'The captain is back – the helmet and gauntlets are yours. Issar\'s cuirass is for one who has returned four pages to the chronicler.'],
    open1: ['Теневой торговец готов показать доспех алого рыцаря: шлем, перчатки и оружие.',
            'The shadow merchant is ready to show the Crimson Knight\'s armour: helmet, gauntlets and weapons.'],
    rest: ['Кираса Иссара и остальной доспех – когда Оддо получит четыре страницы Устава.',
           'Issar\'s cuirass and the rest of the armour – once Oddo holds four pages of the Code.'],
    open2: ['Теневой торговец открыл весь доспех алого рыцаря и его украшения.',
            'The shadow merchant has opened the whole Crimson Knight armour and its trinkets.'] },
  { key: 'SWARM',
    hint1: ['Панцирь короля роя – трофей Раскола. Его отдают тому, кто держал в руках третий осколок памяти.',
            'The Swarm King\'s carapace is a trophy of the Shattering. It goes to one who has held the third shard of memory.'],
    hint2: ['Шлем и когти роя ваши. Остальное – когда летописец соберёт шесть страниц.',
            'The swarm helm and claws are yours. The rest – when the chronicler has gathered six pages.'],
    open1: ['Теневой торговец готов показать панцирь короля роя: шлем, когти и оружие.',
            'The shadow merchant is ready to show the Swarm King\'s carapace: helm, claws and weapons.'],
    rest: ['Остальной панцирь и украшения роя – когда Оддо получит шесть страниц Устава.',
           'The rest of the carapace and the swarm\'s trinkets – once Oddo holds six pages of the Code.'],
    open2: ['Теневой торговец открыл весь панцирь короля роя и его украшения.',
            'The shadow merchant has opened the whole Swarm King carapace and its trinkets.'] },
  { key: 'SOVEREIGN',
    hint1: ['Облачение самого Даэрона. Я покажу его, когда в вас сойдутся все осколки его памяти.',
            'The garb of Daeron himself. I will show it when all the shards of his memory have come together in you.'],
    hint2: ['Корона и перчатки ваши. Его клинки, его кольцо и всё остальное – когда Устав будет собран целиком, все семь страниц.',
            'The crown and gloves are yours. His blades, his ring and the rest – when the Code is whole again, all seven pages.'],
    open1: ['Теневой торговец готов показать облачение Первого Повелителя: корону, перчатки и щит.',
            'The shadow merchant is ready to show the First Sovereign\'s garb: crown, gloves and shield.'],
    rest: ['Клинки, кольцо и остальное облачение Даэрона – когда Оддо получит все семь страниц Устава.',
           'Daeron\'s blades, his ring and the rest of his garb – once Oddo holds all seven pages of the Code.'],
    open2: ['Теневой торговец открыл всё облачение Первого Повелителя, его клинки и украшения.',
            'The shadow merchant has opened the whole garb of the First Sovereign, his blades and trinkets.'] },
];

const TALK = {
  q: ['Что ещё ты можешь мне предложить?', 'What else can you offer me?'],
  intro: ['*Торговец понижает голос.* Кроме книг у меня хранятся реликвии рати. Их не продают – их отдают тем, кто заслужил.',
          '*The merchant lowers his voice.* Besides the books I keep the relics of the host. They are not sold – they are given to those who have earned them.'],
  done: ['Всё, что я хранил, теперь ваше. Даэрон бы не узнал свою рать – она снова стала ратью.',
         'All I kept is yours now. Daeron would not know his host – it has become a host again.'],
  // appended in Lua to the step-1 notification (the journal cannot count): pages given so far
  pagesNow: ['Отдано Оддо: %d из 7.', 'Given to Oddo so far: %d of 7.'],
};

// Journal: one quest; every opened step adds an entry (Lua: SM.Quest('SM_Relics', 'SM_Relics_<KEY>_<step>')).
const JOURNAL = {
  OBJECTIVES: {
    SM_Obj_Relics: ['Заслужите реликвии рати. Шлем, перчатки и оружие комплекта открывает путь по сюжету, остальное облачение и украшения – страницы Устава, отданные летописцу рати. Чего не хватает сейчас, подскажет теневой торговец («Что ещё ты можешь мне предложить?»).',
                    'Earn the relics of the host. The story opens a set\'s helmet, gloves and weapons; the rest of the garb and the trinkets open with pages of the Code given to the host\'s chronicler. The shadow merchant will tell what is missing now ("What else can you offer me?").'],
  },
  QUESTS: [
    { id: 'SM_Relics', title: ['Реликвии рати', 'Relics of the Host'], states: [
      { id: 'SM_Relics_Hint', objective: 'SM_Obj_Relics',
        text: ['Теневой торговец хранит реликвии Безмолвной рати – облачения, оружие и украшения её воинов. Их не продают за золото: их отдают тому, кто их заслужил.',
               'The shadow merchant keeps the relics of the Silent Host – the garb, weapons and trinkets of its warriors. They are not sold for gold: they go to one who has earned them.'] },
      ...SETS.flatMap((s) => [1, 2].map((n) => ({ id: `SM_Relics_${s.key}_${n}`, objective: 'SM_Obj_Relics',
        text: n === 1 ? [s.open1[0] + ' ' + s.rest[0], s.open1[1] + ' ' + s.rest[1]] : [s.open2[0], s.open2[1]] }))),
    ] },
  ],
};

module.exports = { SETS, TALK, JOURNAL };
