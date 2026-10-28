// Act 2 (docs/UNIQUE_SHADOWS.md): «Гнездо Пожирателя» – the last brood of Xar-Vokht, the Swarm King, has eaten the
// dead of Reaper's Coast for a thousand years. The Brood Mother keeps the 2nd shard (and with it Sir Kael); the voices
// of the eaten speak from her belly. The choice: take the Chitin Crown (the dead as food) or burn the nest.
// Tone: the voices – the dead who still remember being people, sad and a little absurd; Kael – grave, he fought here.
// Every text: [Russian, English]. Dialog format – build.js makeDialog (see act1.js).

const BARKS = {
  nest_wake: ['*Скрежет хитина. Из-под песка поднимается Матка.*', '*A grinding of chitin. The Brood Mother rises from the sand.*'],
  nest_hint: ['Яйца! Пока они целы, рой не кончится.', 'The eggs! While they stand, the swarm never ends.'],
  nest_hatch: ['*Яйцо лопается. Личинка уже голодна.*', '*An egg bursts. The larva is already hungry.*'],
  nest_eat: ['*Хруст. Труп исчез в пасти личинки.*', '*A crunch. The corpse vanishes into the larva\'s maw.*'],
  nest_burrow: ['*Личинка зарывается в песок – туда, где пахнет мёртвым.*', '*The larva burrows into the sand – towards the smell of the dead.*'],
  nest_lash: ['*Матка хлещет хвостом по рядам теней!*', '*The Brood Mother lashes the ranks of shadows with her tail!*'],
  nest_shell: ['*Матка сворачивается в хитин – удары соскальзывают.*', '*The Brood Mother curls into her chitin – blows glance off.*'],
  nest_lash_hero: ['*Хвост Матки достаёт и наследника!*', '*The Brood Mother lashes the heir as well!*'],
  nest_spit_hero: ['*Матка плюёт кислотой в наследника!*', '*The Brood Mother spits acid at the heir!*'],
  nest_eaten: ['Личинка съела труп: из него тень уже не поднять.', 'A larva ate a corpse: no shadow will rise from it now.'],
  nest_feed: ['*Матка пожирает павшую тень и затягивает раны.*', '*The Brood Mother devours the fallen shadow and her wounds close.*'],
  nest_dead: ['*Матка рушится. Яйца гаснут одно за другим.*', '*The Brood Mother collapses. The eggs go dark one by one.*'],
  // voices of the eaten, from her belly (one per turn, in order, then random)
  voice1: ['*Из брюха:* Тут темно... кто-нибудь видел мою левую ногу?', '*From the belly:* It is dark in here... has anyone seen my left leg?'],
  voice2: ['*Из брюха:* Не слушайте её! То есть... слушайте, но не подходите.', '*From the belly:* Do not listen to her! I mean... listen, but do not come closer.'],
  voice3: ['*Из брюха:* Я рыбак. Был. Я всего лишь хотел, чтобы меня похоронили.', '*From the belly:* I was a fisherman. I only wanted to be buried.'],
  voice4: ['*Из брюха:* Она ест не тела. Она ест то, что остаётся после.', '*From the belly:* It is not the bodies she eats. It is what remains after.'],
  voice5: ['*Из брюха:* Тысяча лет в желудке. Даже скучать уже скучно.', '*From the belly:* A thousand years in a stomach. Even boredom got boring.'],
  voice6: ['*Из брюха, хором:* Повелитель! Повелитель пришёл! Скажите ему про ногу!', '*From the belly, in chorus:* A Sovereign! A Sovereign has come! Tell the Sovereign about the leg!'],
  voice_feed: ['*Из брюха:* Новенький! Подвиньтесь, тут тесно. Ничего, привыкнешь. Это хуже всего.', '*From the belly:* A new one! Move over, it is crowded. Never mind, you get used to it. That is the worst part.'],
  // Sir Kael remembers the war with Xar-Vokht (only when he is in the army)
  kael_nest1: ['Этот запах... Я уже стоял в таком гнезде. Тогда нас было больше. Лица помню, имена – нет.', 'That smell... I have stood in a nest like this before. There were more of us then. I remember the faces, not the names.'],
  kael_nest2: ['Ксар-Вохт ел наших павших, пока мы держали строй. Бейте яйца, наследник!', 'Xar-Vokht ate our fallen while we held the line. Break the eggs, heir!'],
  kael_nest3: ['Последний выводок... Даэрон говорил, мы не оставили ни одного. Мы ошиблись.', 'The last brood... Daeron said we left none alive. We were wrong.'],
  kael_crown: ['*Каэл отворачивается.* Мёртвые не пища, наследник. Даже для нас. Особенно для нас.', '*Kael turns away.* The dead are not food, heir. Not even for us. Least of all for us.'],
  kael_burn: ['*Каэл склоняет голову.* Хорошо. Так поступил бы Даэрон. Рад, что ты помнишь, чей ты наследник.', '*Kael bows his head.* Good. Daeron would have done the same. I am glad you remember whose heir you are.'],
};

// The voices of the eaten: they speak through the dying nest after the fight (dialog SM_NestVoices, NPC «Голоса
// гнезда»). Lua sets SM_NestKael when Sir Kael stands in the army – his lines show only then.
const VOICES = {
  name: ['Голоса гнезда', 'Voices of the Nest'],
  dialog: {
    roots: ['nv_greet'],
    nodes: {
      nv_greet: { s: 0, next: ['nv_q_who', 'nv_q_crown', 'nv_q_kael', 'nv_q_take', 'nv_q_burn'],
        t: ['*Над разорванным гнездом дрожит воздух. Из хитина, из песка, из пустых яиц говорят десятки голосов – наперебой, как на базаре.* Она умерла? Умерла! Тише, вы! Дайте сказать Повелителю. *Один голос, старческий, перекрывает остальные:* Мы – те, кого она съела. Рыбаки, гномы, утопленники, два контрабандиста и одна очень обиженная коза. Тысячу лет мы были её ужином. Теперь решай, что будет дальше.',
            '*The air trembles above the torn nest. Dozens of voices speak from the chitin, the sand, the empty eggs – all at once, like a market.* Is she dead? She is dead! Quiet, you lot! Let the Sovereign speak. *One voice, old, rises over the rest:* We are the ones she ate. Fishermen, dwarves, the drowned, two smugglers and one very offended goat. For a thousand years we were her supper. Now you decide what comes next.'] },
      nv_q_who: { s: 1, next: ['nv_a_who'], t: ['Кто она была?', 'What was she?'] },
      nv_a_who: { s: 0, next: ['nv_q_crown', 'nv_q_kael', 'nv_q_take', 'nv_q_burn'],
        t: ['Последняя дочь Ксар-Вохта. Король роя ел мёртвых, и ваш Даэрон его сразил – мы слышали, как об этом пели. А про одну кладку забыли. Она росла медленно. Ела только тех, кого выносило морем, – никто не хватится. *Пауза.* Никто и не хватился.',
            'The last daughter of Xar-Vokht. The Swarm King ate the dead, and your Daeron struck him down – we heard the songs. But one clutch was forgotten. She grew slowly. She ate only those the sea washed up – no one would miss them. *A pause.* No one did.'] },
      nv_q_crown: { s: 1, next: ['nv_a_crown'], t: ['Что это блестит в хитине?', 'What is that gleaming in the chitin?'] },
      nv_a_crown: { s: 0, next: ['nv_q_who', 'nv_q_kael', 'nv_q_take', 'nv_q_burn'],
        t: ['Венец. Её голова, если честно. Хитин, сросшийся в корону. В нём – её голод. Надень – и твои тени будут затягивать раны каждым убийством, как она. Удобно. *Другой голос, тоньше:* Только мы останемся внутри. Навсегда. *Старческий:* Не дави на Повелителя, Мика.',
            'A crown. Her head, to be honest. Chitin grown into a circlet. Her hunger lives in it. Wear it, and your shadows will close their wounds with every kill, the way she did. Convenient. *Another voice, thinner:* Only we stay inside. Forever. *The old one:* Do not pressure the Sovereign, Mika.'] },
      nv_q_kael: { s: 1, check: [['SM_NestKael', true]], next: ['nv_a_kael'], t: ['*Посмотреть на Каэла.*', '*Look at Kael.*'] },
      nv_a_kael: { s: 0, next: ['nv_q_who', 'nv_q_crown', 'nv_q_take', 'nv_q_burn'],
        t: ['*Безымянный рыцарь стоит у края гнезда, не опуская меча.* Я помню такое же гнездо. Мы жгли его три дня. Даэрон не дал нам взять из него ни одной вещи: «Что ело мёртвых, не будет служить живым». *Он долго молчит.* Я не помню своего имени, наследник. А это – помню.',
            '*The nameless knight stands at the edge of the nest, his sword still raised.* I remember a nest like this. We burned it for three days. Daeron would not let us take a single thing from it: "What fed on the dead will not serve the living." *A long silence.* I do not remember my own name, heir. But that I remember.'] },
      nv_q_take: { s: 1, next: ['nv_a_take'], t: ['Я забираю венец.', 'I am taking the crown.'] },
      nv_a_take: { s: 0, end: true, set: [['SM_NestCrown', true]],
        t: ['*Голоса стихают разом, как обрубленные.* ...Ну что ж. Хозяин – барин. *Старческий голос, тише:* Носи его с умом, Повелитель. Мы будем рядом. Очень рядом. *Кто-то внутри венца тихо плачет. Потом и это смолкает.*',
            '*The voices fall silent at once, as if cut off.* ...Well then. The master knows best. *The old voice, quieter:* Wear it wisely, Sovereign. We will be close. Very close. *Someone inside the crown weeps quietly. Then even that stops.*'] },
      nv_q_burn: { s: 1, next: ['nv_a_burn'], t: ['Я сожгу гнездо. Идите с миром.', 'I will burn the nest. Go in peace.'] },
      nv_a_burn: { s: 0, end: true, set: [['SM_NestBurn', true]],
        t: ['*Голоса поднимаются радостным гулом.* Огонь! Наконец-то нормальные похороны! *Старческий, сквозь треск:* Спасибо, Повелитель. Мы не можем дать тебе венец – но кое-что ты от нас унесёшь. Мы тысячу лет смотрели, как она ест. Теперь твои тени будут знать, как не стать едой. *Коза, судя по звуку, тоже согласна.*',
            '*The voices rise in a joyful roar.* Fire! At last, a proper funeral! *The old one, through the crackling:* Thank you, Sovereign. We cannot give you the crown – but you will carry something from us. For a thousand years we watched her eat. Now your shadows will know how not to become food. *The goat, by the sound of it, agrees.*'] },
    },
  },
};

const JOURNAL = {
  OBJECTIVES: {
    SM_Obj_FindNest: ['Найдите гнездо: на южной оконечности Побережья Жнеца, у самого моря, пропадают трупы.', 'Find the nest: on the southern tip of Reaper\'s Coast, by the sea, corpses vanish.'],
    SM_Obj_KillQueen: ['Убейте Матку гнезда и пленните её тень. Бейте яйца, берегите войско.', 'Kill the Brood Mother and bind her shadow. Break the eggs, keep the army alive.'],
    SM_Obj_NestChoice: ['Решите судьбу гнезда: голоса съеденных ждут.', 'Decide the fate of the nest: the voices of the eaten are waiting.'],
  },
  QUESTS: [
    { id: 'SM_Nest', title: ['Гнездо Пожирателя', 'The Devourer\'s Nest'], states: [
      { id: 'SM_Nest_Hint', objective: 'SM_Obj_FindNest',
        text: ['Теневой торговец сказал: «Ксар-Вохт, Король роя, ел мёртвых. Даэрон его сразил – но кто-то доедает за ним до сих пор. Там, где пропадают трупы, ищите гнездо». Говорят, у южной оконечности берега море выносит утопленников – и к утру их уже нет.',
               'The shadow merchant said: "Xar-Vokht, the Swarm King, ate the dead. Daeron struck him down – but someone is still finishing his meal. Where the corpses vanish, look for the nest." They say on the southern tip of the coast the sea washes up the drowned – and by morning they are gone.'] },
      { id: 'SM_Nest_Found', objective: 'SM_Obj_KillQueen',
        text: ['Я нашёл гнездо – и его Матку, последнюю дочь Ксар-Вохта. Её личинки пожирают трупы, а сама она ест павшие тени. Из её брюха говорят голоса.',
               'I found the nest – and its Brood Mother, the last daughter of Xar-Vokht. Her larvae devour corpses, and she herself eats fallen shadows. Voices speak from her belly.'] },
      { id: 'SM_Nest_Killed', objective: 'SM_Obj_NestChoice',
        text: ['Матка мертва. Над гнездом заговорили голоса тех, кого она съела за тысячу лет. Из её хитина вырос венец – в нём живёт её голод.',
               'The Brood Mother is dead. Over the nest the voices of those she ate in a thousand years began to speak. A crown has grown from her chitin – her hunger lives in it.'] },
      { id: 'SM_Nest_Crown', objective: 'COMPLETION',
        text: ['Я забрал Хитиновый венец. Мои тени затягивают раны каждым убийством – а голоса съеденных остались внутри, и Мика плакала, пока я уходил. Рыцарь не одобрил бы. Такое не забывается.',
               'I took the Chitin Crown. My shadows close their wounds with every kill – and the voices of the eaten stayed inside, and Mika wept as I walked away. The knight would not approve. This is not the kind of thing one forgets.'] },
      { id: 'SM_Nest_Burn', objective: 'COMPLETION',
        text: ['Я сжёг гнездо, и голоса ушли – наконец похороненные. Венец сгорел вместе с ними: я выбрал чистые руки. На прощание голоса научили мои тени не становиться едой.',
               'I burned the nest, and the voices left – buried at last. The crown burned with them: I chose clean hands. In parting the voices taught my shadows how not to become food.'] },
    ] },
  ],
};

// The rewards: the crown (tools/gengear.js ARM_SM_ChitinCrown, Act2.lua – shadows heal on kills) and the gift of the
// burned nest (genstatus.js SM_NEST_BURN, listed in «Наследие»): [name ru, name en, desc ru, desc en, boosts]
const GIFT = ['Похороны гнезда', 'The Nest\'s Funeral', 'Голоса съеденных научили войско не становиться едой: Повелитель получает Призывание +1 и Лидерство +1.',
  'The voices of the eaten taught the army not to become food: the Sovereign gains Summoning +1 and Leadership +1.', { Summoning: 1, Leadership: 1 }];
const CROWN_HEAL = 15;  // % of a shadow's vitality back for each kill while the heir wears the crown

const NAMES = { queen: ['Матка гнезда', 'Brood Mother'], larva: ['Личинка роя', 'Swarm Larva'] };

module.exports = { BARKS, VOICES, JOURNAL, GIFT, CROWN_HEAL, NAMES };
