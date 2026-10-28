// Lore of the mod (docs/LORE.md is the canon): the shadow merchant's talk by act and the readable lore books.
// build.js turns this into dialog nodes (SM_ShadowMerchant), book items (root templates + Localization/SM_Books.lsb)
// and English strings. Texts: <br> = line break.

// The merchant knows more the further the heir has come: a question opens from act `act` on (Global SM_LoreAct_<n>,
// set by Merchants.lua when a level of that act loads). Greetings: the last one whose act is reached is used.
const GREETINGS = [
  { act: 1, ru: '*Тень склоняет голову, но не сводит с вас глаз.* Наследник. Всё, что добыто во тьме, ждёт вас.',
    en: '*The shadow bows its head, but never takes its eyes off you.* Heir. All that was taken in the dark awaits you.' },
  { act: 2, ru: '*Тень склоняет голову ниже, чем прежде.* Наследник. Тьма шепчет о вас всё громче.',
    en: '*The shadow bows lower than before.* Heir. The dark whispers of you ever louder.' },
  { act: 3, ru: '*Тень вздрагивает и оглядывается на небо.* Это место помнит их шаги. Говорите тише, наследник.',
    en: '*The shadow flinches and glances at the sky.* This place remembers their steps. Speak softly, heir.' },
  { act: 4, ru: '*Тень опускается на колено.* Мой Повелитель. Всё, что добыто во тьме, принадлежит вам.',
    en: '*The shadow kneels.* My Sovereign. All that was taken in the dark belongs to you.' },
];

const TALK = [
  // ---------- Act 1: wary ----------
  { act: 1, key: 'who',
    q: ['Кто ты такой?', 'Who are you?'],
    a: ['Тень. Когда-то я вёл счёт мечам и хлебу в обозе великого войска. Больше пока не скажу. В вас горит его тень, но вы ещё не он.',
        'A shadow. Once I kept count of swords and bread in the baggage train of a great army. I will say no more for now. His shadow burns in you, but you are not him yet.'] },
  { act: 1, key: 'shadows',
    q: ['Что такое тени, которых я пленяю?', 'What are the shadows I bind?'],
    a: ['Когда живое умирает, душа уходит – к богам, в Зал Эха или в пасть Пустоты. А в теле остаётся тень: последняя ярость, привычка руки к клинку, всё, чему оно училось в бою. Тень не помнит имени и не знает, кем была. Обычно она тает за несколько часов, как тепло остывшего тела. Вы умеете её удержать. Немногим это дано.',
        'When the living die, the soul departs – to the gods, to the Hall of Echoes or into the maw of the Void. But a shadow stays in the body: the last fury, the hand\'s habit of the blade, all it learned in battle. A shadow remembers no name and knows not what it was. Most fade within hours, like the warmth of a cooling body. You can hold them. Few are given that.'] },
  { act: 1, key: 'goods',
    q: ['Откуда твой товар?', 'Where do your goods come from?'],
    a: ['Что-то – из сокровищницы, которую мы хранили во тьме дольше, чем стоят ваши города. Что-то – со складов тех, кто когда-то охотился на нас. Они звали себя Сумеречным дозором. Дозора больше нет. Склады остались.',
        'Some from a treasury we kept in the dark longer than your cities have stood. Some from the stores of those who once hunted us. They called themselves the Dusk Watch. The Watch is gone. The stores remained.'] },
  // ---------- Act 2: the name ----------
  { act: 2, key: 'master',
    q: ['Кому вы служили?', 'Whom did you serve?'],
    a: ['Даэрону. Полководцу Иссара – маленького королевства, что не встало ни за богов, ни за Вечных в войне древних владык и было растоптано обеими сторонами. Когда пала последняя армия Иссара, Даэрон не дал теням своих солдат растаять. Так родилась Безмолвная рать – войско, которое нельзя убить, потому что оно уже мертво.',
        'Daeron. Warlord of Issar – a small kingdom that stood neither with the gods nor with the Eternals in the war of the ancient lords, and was trampled by both. When Issar\'s last army fell, Daeron would not let his soldiers\' shadows fade. So the Silent Host was born – an army that cannot be killed, for it is already dead.'] },
  { act: 2, key: 'knight',
    q: ['Кто такой Алый рыцарь?', 'Who was the Crimson Knight?'],
    a: ['Сир Каэл Орвен, командир стражи Иссара. Он пал первым – и сам попросил Даэрона связать его тень, чтобы служить до конца. Тени не помнят имён. Каэл помнил своё. Так сильна была его клятва. Если наденете его доспех, вы поймёте, почему за его щитом стояло целое войско.',
        'Sir Kael Orven, captain of Issar\'s guard. He fell first – and asked Daeron himself to bind his shadow, so he could serve to the end. Shadows remember no names. Kael remembered his. That is how strong his oath was. Wear his armour and you will understand why a whole army stood behind his shield.'] },
  { act: 2, key: 'code',
    q: ['Тени слушаются меня без вопросов. Так было всегда?', 'The shadows obey me without question. Was it always so?'],
    a: ['У Даэрона был Устав. Тень служит, пока верна. Тень, что предала Повелителя или подняла руку на беззащитного, – казнится. Клинок теневого палача помнит каждый такой удар. Даэрон говорил: войско, которое нельзя убить, должно быть войском, которого не нужно бояться своим.',
        'Daeron had a Code. A shadow serves while it is loyal. A shadow that betrays its Sovereign or raises a hand against the defenceless is executed. The shadow executioner\'s blade remembers every such stroke. Daeron used to say: an army that cannot be killed must be an army its own people need not fear.'] },
  // ---------- Act 3: the Shattering ----------
  { act: 3, key: 'fate',
    q: ['Что случилось с Даэроном?', 'What happened to Daeron?'],
    a: ['Семеро победили Вечных – и увидели рать, которая им неподвластна. Войско без Источника не склонится перед теми, кто правит Источником. Убить Даэрона было нечем. Тогда они вырвали из него тень, раскололи её и рассеяли осколки по миру, а его самого запечатали. Здесь, на этом острове, ещё помнят их шаги. Раскол – вот почему ваша сила раскалывает броню.',
        'The Seven defeated the Eternals – and saw a host they could not rule. An army without Source will not kneel before those who rule Source. There was nothing to kill Daeron with. So they tore his shadow out of him, shattered it and scattered the shards across the world, and sealed him away. Here, on this island, their steps are still remembered. The Shattering – that is why your power shatters armour.'] },
  { act: 3, key: 'why',
    q: ['Почему именно я?', 'Why me?'],
    a: ['Осколок его тени тянется к сильному Источнику. Тысячи лет он спал. Он проснулся, когда Пустота снова подступила к миру – и нашёл вас в Форте Радость. Вы не его кровь. Вы его наследник по тени. С каждым боем осколок в вас крепнет – потому я и говорю вам больше, чем прежде.',
        'A shard of his shadow reaches for a strong Source. It slept for thousands of years. It woke when the Void crept close to the world again – and found you at Fort Joy. You are not his blood. You are his heir by shadow. With every battle the shard in you grows stronger – that is why I tell you more than before.'] },
  { act: 3, key: 'swarm',
    q: ['Кем был Король роя?', 'Who was the Swarm King?'],
    a: ['Ксар-Вохт. Воитель-Источник, что пожирал Источник павших и копил их силу под хитином, пока не стал роем в одном теле. Для него мёртвые были пищей. Для Даэрона – солдатами. Они не могли не встретиться. Даэрон победил, а панцирь Ксар-Вохта стал трофеем рати.',
        'Xar-Vokht. A Source warlord who devoured the Source of the fallen and hoarded their power beneath chitin until he became a swarm in one body. To him the dead were food. To Daeron – soldiers. They were bound to meet. Daeron won, and Xar-Vokht\'s carapace became a trophy of the host.'] },
  // ---------- Act 4: the truth ----------
  { act: 4, key: 'truth',
    q: ['Чего на самом деле боялись Семеро?', 'What did the Seven truly fear?'],
    a: ['У тени нет Источника. Пустота пожирает Источник – тень ей не по зубам. Ни боги не могут её подчинить, ни Пустота не может её съесть. Безмолвная рать – единственное войско в этом мире, которое не возьмут ни те, ни другие. Вот чего они боялись. И вот почему осколок проснулся именно сейчас.',
        'A shadow has no Source. The Void devours Source – a shadow is beyond its teeth. The gods cannot rule it, and the Void cannot eat it. The Silent Host is the only army in this world that neither can take. That is what they feared. And that is why the shard woke now, of all times.'] },
  { act: 4, key: 'next',
    q: ['Что мне делать дальше?', 'What should I do now?'],
    a: ['*Тень долго молчит.* Даэрон проиграл богам. Вы не обязаны идти его путём – ни ради Иссара, ни ради нас. Но куда бы вы ни пошли, войско пойдёт за вами. Мы ждали достаточно долго.',
        '*The shadow is silent for a long time.* Daeron lost to the gods. You are not bound to walk his path – not for Issar, not for us. But wherever you go, the host will follow. We have waited long enough.'] },
];

// Lore books: sold by the shadow merchants from tier `tier` (see TIER_LEVEL in gengear.js).
const BOOKS = [
  { id: 'Watch', tier: 1, value: 60, icon: 'Item_BOOK_Book_A',
    title: ['Наставление дозорного', 'A Watchman\'s Instructions'],
    text: [
      'НАСТАВЛЕНИЕ НОВОБРАНЦУ СУМЕРЕЧНОГО ДОЗОРА<br><br>Ты принёс клятву стеречь границу тьмы. Запомни, что стережёшь.<br><br>Первое. Тень – не душа. Душа уходит к богам. Тень остаётся в теле и тает до рассвета. Не мешай ей таять.<br><br>Второе. Если тень не тает, рядом тот, кто её держит. Ищи его, а не тень.<br><br>Третье. Держащий тень не обязательно злодей. Обычно он сам не знает, что несёт. Осколок липнет к сильному Источнику, как пепел к мокрой руке.<br><br>Четвёртое. Не руби тень мечом. Меч проходит сквозь. Руби связь – убей держащего или запри его, пока осколок не уйдёт.<br><br>Пятое. Если увидишь войско, которое не падает, – не вступай в бой. Беги и доложи. Мы служим Семерым не затем, чтобы умирать зря.<br><br><i>Приписка на полях, другой рукой:</i> «Склад на юге разграблен. Говорят, тени в капюшонах. Капитан велел не записывать.»',
      'INSTRUCTIONS FOR A RECRUIT OF THE DUSK WATCH<br><br>You have sworn to guard the border of the dark. Remember what you guard.<br><br>First. A shadow is not a soul. The soul goes to the gods. The shadow stays in the body and fades before dawn. Do not keep it from fading.<br><br>Second. If a shadow does not fade, someone near is holding it. Look for the holder, not for the shadow.<br><br>Third. The one who holds a shadow is not always a villain. Most often they do not know what they carry. A shard clings to a strong Source like ash to a wet hand.<br><br>Fourth. Do not cut a shadow with a sword. The sword goes through. Cut the bond – kill the holder or lock them away until the shard leaves.<br><br>Fifth. If you see an army that does not fall, do not fight. Run and report. We serve the Seven not to die for nothing.<br><br><i>A note in the margin, another hand:</i> "The southern store has been looted. They say hooded shadows. The captain told us not to write it down."'] },
  { id: 'Nature', tier: 1, value: 80, icon: 'Item_BOOK_Book_B',
    title: ['О природе теней', 'On the Nature of Shadows'],
    text: [
      '<i>Свиток писца Безмолвной рати.</i><br><br>Повелитель велел записать, что такое тень, чтобы те, кто придёт после, не путали её с душой.<br><br>Душа – это Источник. Она уходит. Тень – это след, который душа оставляет в теле, как сапог в грязи. В следе нет ноги, но по нему видно, какой она была.<br><br>Тень не помнит имени. Она помнит руку. Лучник, ставший тенью, всё так же тянется к тетиве. Маг всё так же складывает пальцы для заклинания. Поэтому тени сражаются сами – им не нужно учиться заново.<br><br>Чем сильнее была воля живого, тем упрямее тень. Тень великого воина сопротивляется узам и порой рвётся из них. Но если удержать её – она встаёт сильнее прочих. Повелитель называл таких «теми, кто не до конца ушёл».<br><br>Тень нельзя убить. Можно лишь рассеять её облик – и она вернётся в тень Повелителя, пока он не позовёт снова.',
      '<i>A scroll by a scribe of the Silent Host.</i><br><br>The Sovereign ordered that we write down what a shadow is, so that those who come after would not mistake it for a soul.<br><br>The soul is Source. It departs. The shadow is the trace a soul leaves in the body, like a boot in mud. There is no foot in the print, but you can see what it was like.<br><br>A shadow does not remember a name. It remembers the hand. An archer turned shadow still reaches for the string. A mage still folds his fingers for a spell. That is why shadows fight on their own – they need not learn again.<br><br>The stronger the will of the living, the more stubborn the shadow. The shadow of a great warrior resists the bonds and sometimes tears free. But held fast, it rises stronger than the rest. The Sovereign called them "those who did not quite leave".<br><br>A shadow cannot be killed. Its shape can only be scattered – and it returns into the Sovereign\'s shadow until he calls again.'] },
  { id: 'Code', tier: 2, value: 150, icon: 'Item_BOOK_Book_C',
    title: ['Устав Безмолвной рати', 'The Code of the Silent Host'],
    text: [
      'УСТАВ БЕЗМОЛВНОЙ РАТИ<br><i>Записан со слов Даэрона, полководца Иссара.</i><br><br>I. Тень служит, пока верна. Верность – единственное, что я прошу у мёртвых.<br><br>II. Тень не поднимает руки на беззащитного. Мы мертвы, но мы не звери.<br><br>III. Тень, предавшая Повелителя, рассеивается навсегда. Клинок палача для того и выкован, чтобы рать не боялась своих.<br><br>IV. Повелитель не держит тень, что просит покоя. Кто хочет уйти – уходит.<br><br>V. Войско, которое нельзя убить, должно быть войском, которого не нужно бояться живым. Если рать станет страхом для Иссара – пусть рассеется вся.<br><br><i>Внизу – печать с гербом: башня под полумесяцем. Герб Иссара.</i>',
      'THE CODE OF THE SILENT HOST<br><i>Written from the words of Daeron, warlord of Issar.</i><br><br>I. A shadow serves while it is loyal. Loyalty is the only thing I ask of the dead.<br><br>II. A shadow does not raise its hand against the defenceless. We are dead, but we are not beasts.<br><br>III. A shadow that betrays its Sovereign is scattered for ever. The executioner\'s blade was forged so that the host need not fear its own.<br><br>IV. The Sovereign does not hold a shadow that asks for rest. Whoever wishes to go, goes.<br><br>V. An army that cannot be killed must be an army the living need not fear. If the host becomes a terror to Issar – let all of it be scattered.<br><br><i>Below, a seal with a crest: a tower beneath a crescent moon. The crest of Issar.</i>'] },
  { id: 'Oath', tier: 2, value: 150, icon: 'Item_BOOK_Book_D',
    title: ['Клятва Алого рыцаря', 'The Oath of the Crimson Knight'],
    text: [
      '<i>Записано писцом рати у тела сира Каэла Орвена, командира стражи Иссара.</i><br><br>– Даэрон. Не трать на меня время, я знаю, что ухожу. Слушай.<br><br>Я клялся стоять у ворот, пока стоит Иссар. Иссар ещё стоит – я вижу дым над башней. Значит, моя клятва не кончилась.<br><br>Свяжи меня. Я знаю, что ты умеешь. Я видел, как встают наши мальчишки у южной стены, без голосов, но с мечами. Пусть я встану так же.<br><br>Говорят, тени не помнят имён. Я запомню своё. Я – Каэл Орвен, и я не сделаю ни шагу назад.<br><br>– Ни шагу назад, – ответил Повелитель.<br><br><i>Приписка писца:</i> «Тень сира Каэла встала в алом. Она одна из всей рати назвала своё имя. Мы перестали удивляться через неделю. Он перестал говорить через год. Но шага назад так и не сделал.»',
      '<i>Written by a scribe of the host beside the body of Sir Kael Orven, captain of Issar\'s guard.</i><br><br>"Daeron. Don\'t waste time on me, I know I\'m going. Listen.<br><br>I swore to stand at the gate as long as Issar stands. Issar still stands – I can see the smoke over the tower. So my oath is not over.<br><br>Bind me. I know you can. I saw our boys rise at the south wall, voiceless but with swords. Let me rise the same.<br><br>They say shadows don\'t remember names. I will remember mine. I am Kael Orven, and I will not take one step back."<br><br>"Not one step back," the Sovereign answered.<br><br><i>The scribe\'s note:</i> "Sir Kael\'s shadow rose in crimson. Of the whole host it alone spoke its name. We stopped wondering after a week. He stopped speaking after a year. But he never took a step back."'] },
  { id: 'Devourer', tier: 3, value: 300, icon: 'Item_BOOK_Book_E',
    title: ['Пожиратель', 'The Devourer'],
    text: [
      '<i>Летопись войны с Ксар-Вохтом, Королём роя.</i><br><br>Ксар-Вохт пришёл с востока, когда рать уже насчитывала тысячи. Он был Источником, как многие в те времена, но не довольствовался своим. Он пил Источник павших – врагов и своих – и сила их оседала в нём хитином, слой за слоем.<br><br>Когда мы встретили его, в одном теле жил целый рой. Говорили, что он слышит голоса всех, кого съел.<br><br>Для Ксар-Вохта мёртвые были пищей. Для Повелителя – солдатами. Ксар-Вохт смеялся: «Ты держишь объедки». Повелитель ответил: «Я держу то, что ты не смог съесть».<br><br>Битва длилась три дня. Рой не мог пожрать рать – у теней нет Источника, ему нечем было питаться. На третий день Повелитель расколол панцирь Короля, и рой разлетелся.<br><br>Панцирь мы оставили себе. Говорят, если надеть его, рой узнаёт хозяина и снова чует добычу.',
      '<i>A chronicle of the war with Xar-Vokht, the Swarm King.</i><br><br>Xar-Vokht came from the east when the host already numbered thousands. He was a Source wielder, like many in those days, but his own was not enough for him. He drank the Source of the fallen – foes and allies alike – and their power settled in him as chitin, layer upon layer.<br><br>When we met him, a whole swarm lived in one body. They said he heard the voices of everyone he had eaten.<br><br>To Xar-Vokht the dead were food. To the Sovereign – soldiers. Xar-Vokht laughed: "You hold scraps." The Sovereign answered: "I hold what you could not eat."<br><br>The battle lasted three days. The swarm could not devour the host – shadows have no Source, it had nothing to feed on. On the third day the Sovereign shattered the King\'s carapace, and the swarm scattered.<br><br>We kept the carapace. They say that whoever wears it, the swarm knows its master and smells prey again.'] },
  { id: 'Shattering', tier: 3, value: 300, icon: 'Item_BOOK_Book_F',
    title: ['Раскол', 'The Shattering'],
    text: [
      '<i>Свидетельство последнего писца рати. Почерк дрожит.</i><br><br>Вечные пали. Семеро сели на их место и посмотрели на нас.<br><br>Они не пришли с войском. Им не нужно было войско. Они пришли со светом, от которого тени не отбрасывают тени.<br><br>Повелитель вышел к ним один. Он сказал: «Иссар не воевал с вами. Мы хотим лишь покоя для наших мёртвых». Они ответили, что мёртвые без Источника – непорядок, и порядок будет восстановлен.<br><br>Его не убили. Убить его было нечем. Они взяли его тень – вырвали, как вырывают меч из раны, – и раскололи. Я видел, как осколки разлетелись чёрными искрами за горизонт, во все стороны.<br><br>Самого Повелителя они запечатали. Где – я не знаю. Рать осталась без голоса и разошлась по тьме.<br><br>Я записываю это, пока ещё помню, кто я. Скоро забуду. Тени забывают.',
      '<i>The testimony of the host\'s last scribe. The handwriting trembles.</i><br><br>The Eternals fell. The Seven took their place and looked at us.<br><br>They did not come with an army. They had no need of one. They came with a light in which shadows cast no shadow.<br><br>The Sovereign went out to them alone. He said: "Issar did not fight you. We want only rest for our dead." They answered that the dead without Source were disorder, and order would be restored.<br><br>They did not kill him. There was nothing to kill him with. They took his shadow – tore it out, as a sword is torn from a wound – and shattered it. I saw the shards fly beyond the horizon as black sparks, in every direction.<br><br>The Sovereign himself they sealed away. Where, I do not know. The host was left without a voice and scattered into the dark.<br><br>I write this while I still remember who I am. Soon I will forget. Shadows forget.'] },
  { id: 'LastWord', tier: 4, value: 600, icon: 'Item_BOOK_Journal_A',
    title: ['Последнее слово Первого Повелителя', 'The Last Word of the First Sovereign'],
    text: [
      '<i>Слова Даэрона перед печатью. Их передавали из тени в тень, пока кто-то не записал.</i><br><br>Тому, кто найдёт осколок.<br><br>Я не знаю твоего имени. Знаю только, что ты силён – иначе осколок прошёл бы мимо.<br><br>Тебе скажут, что ты держишь мёртвых. Это правда. Скажут, что это противно богам. Возможно, и это правда. Но запомни: те, кого ты держишь, сражаются за тебя потому, что ты не дал им исчезнуть. Не забывай этого, когда будешь отдавать приказ.<br><br>Мне не удалось. Я хотел покоя для Иссара и получил печать. Ты не обязан повторять мой путь. Ты не обязан мстить за меня. Ты вообще ничего мне не должен.<br><br>Но если однажды придёт то, что пожирает всё, – встань. Рать встанет вместе с тобой. Её не съесть.<br><br>– Даэрон, Первый Повелитель Теней',
      '<i>Daeron\'s words before the seal. They were passed from shadow to shadow until someone wrote them down.</i><br><br>To whoever finds the shard.<br><br>I do not know your name. I know only that you are strong – or the shard would have passed you by.<br><br>They will tell you that you hold the dead. That is true. They will say it offends the gods. Perhaps that is true too. But remember: those you hold fight for you because you did not let them vanish. Do not forget it when you give an order.<br><br>I failed. I wanted rest for Issar and got a seal. You are not bound to walk my path. You are not bound to avenge me. You owe me nothing at all.<br><br>But if one day the thing that devours everything comes – stand. The host will stand with you. It cannot be eaten.<br><br>– Daeron, the First Shadow Sovereign'] },
];

// Quest «Осколки Даэрона» (docs/LORE.md §9): a shard of memory drops when the heir binds an elite shadow (one per act,
// the earliest not found yet, never above the current act). It is a readable item; the merchant takes it and the
// heir gets a part of Daeron's strength (status SM_SHARD_<n>; the 4th brings Sir Kael Orven into the army).
const SHARDS = [
  { n: 1, title: ['Осколок памяти: Последний закат', 'Shard of Memory: The Last Sunset'],
    text: [
      '<i>Обрывок чужой памяти. Он холодный на ощупь и пахнет дымом.</i><br><br>Город горит. Я стою на стене и смотрю, как огонь доедает то, что не доели враги. Моё королевство было маленьким. Мы никому не мешали. Это не спасло.<br><br>У моих ног лежит стражник. Совсем мальчишка, он просил меня поставить его на стену. Я поставил.<br><br>Я вижу, как от него поднимается тень. Она ещё держит копьё. Она ещё смотрит на ворота. Она не знает, что всё кончено.<br><br>Я протягиваю руку и говорю: «Останься».<br><br>И она остаётся.',
      '<i>A fragment of someone else\'s memory. It is cold to the touch and smells of smoke.</i><br><br>The city burns. I stand on the wall and watch the fire finish what the enemy left. My kingdom was small. We stood in no one\'s way. It did not save us.<br><br>A guard lies at my feet. Just a boy; he begged me to put him on the wall. I did.<br><br>I see a shadow rise from him. It still holds the spear. It still watches the gate. It does not know that it is over.<br><br>I reach out my hand and say: "Stay."<br><br>And it stays.'],
    reply: [
      '*Тень берёт осколок, и он тает в её ладонях чёрным дымом. Дым тянется к вам.* Его первая тень. С неё всё началось. Теперь вы будете помнить чуть больше, чем помнили.',
      '*The shadow takes the shard, and it melts in its palms into black smoke. The smoke reaches for you.* His first shadow. That is where it all began. Now you will remember a little more than you did.'],
    reward: ['Память о закате', 'Memory of the Sunset', 'Обрывок памяти Первого Повелителя: Память +1.', 'A fragment of the First Sovereign\'s memory: Memory +1.', { Memory: 1 }] },
  { n: 2, title: ['Осколок памяти: Тень, что просила покоя', 'Shard of Memory: The Shadow That Asked for Rest'],
    text: [
      '<i>Обрывок памяти Даэрона. Он тяжелее, чем должен быть.</i><br><br>Илна держала южные ворота до конца. Мне сказали об этом, когда всё уже кончилось.<br><br>Её тень стояла над ней. Я узнал бы её из тысячи: она всегда держала голову чуть набок, когда о чём-то думала.<br><br>Я мог связать её. Одно слово, и моя дочь осталась бы со мной навсегда. Рать уже была большой. Никто бы не осудил.<br><br>Тень повернулась ко мне. Тени не говорят, но я понял. Она устала. Она хотела уйти.<br><br>Я опустил руку.<br><br>В тот же вечер я велел писцу добавить в Устав четвёртый пункт.',
      '<i>A fragment of Daeron\'s memory. It is heavier than it should be.</i><br><br>Ilna held the south gate to the end. They told me when it was already over.<br><br>Her shadow stood over her. I would have known it among a thousand: she always tilted her head a little when she was thinking.<br><br>I could have bound her. One word, and my daughter would have stayed with me for ever. The host was already large. No one would have judged.<br><br>The shadow turned to me. Shadows do not speak, but I understood. She was tired. She wanted to go.<br><br>I lowered my hand.<br><br>That same evening I told the scribe to add a fourth article to the Code.'],
    reply: [
      '*Тень долго держит осколок, прежде чем отпустить.* Илна. Мы не говорили о ней при нём. Теперь вы знаете, почему тень, что просит покоя, отпускают. Пусть его выдержка станет вашей.',
      '*The shadow holds the shard a long time before letting it go.* Ilna. We never spoke of her in front of him. Now you know why a shadow that asks for rest is let go. May his restraint become yours.'],
    // The same answer brings the Crimson Knight (ShadowQuest.lua JoinKael): the merchant warns he is not like the others.
    kael: [
      '*Из темноты за спиной тени медленно выступает фигура в алом доспехе. Она молчит.* А этот... Этот – не просто тень, Повелитель. Он помнит. Немного, но помнит. Берегите его: в нём ещё спят осколки Даэрона. Каждый, что вы найдёте, вернёт ему кусочек его самого.',
      '*From the dark behind the shadow a figure in crimson armour slowly steps forward. It is silent.* And this one... This is not just a shadow, Sovereign. He remembers. A little, but he remembers. Keep him safe: shards of Daeron still sleep in him. Each one you find will give him back a piece of himself.'],
    reward: ['Устав в крови', 'The Code in the Blood', 'Обрывок памяти Первого Повелителя: Лидерство +1.', 'A fragment of the First Sovereign\'s memory: Leadership +1.', { Leadership: 1 }] },
  { n: 3, title: ['Осколок памяти: Свет Семерых', 'Shard of Memory: The Light of the Seven'],
    text: [
      '<i>Обрывок памяти Даэрона. Смотреть на него больно, как на солнце.</i><br><br>Свет. Только свет, со всех сторон, и в нём нет ни одной тени.<br><br>Они тянут. Это не боль, это хуже: будто из тебя вынимают всё, чем ты был, и оставляют только оболочку. Я чувствую, как моя тень трескается.<br><br>Они не смотрят на мелочи. Боги никогда не смотрят на мелочи.<br><br>Самый малый осколок я успеваю спрятать туда, куда свет не заглядывает: в тень собственного меча. Меч упадёт, его подберут, продадут, забудут. Пусть. Однажды его возьмёт рука, в которой горит остальное.<br><br>Тогда меч узнает её.',
      '<i>A fragment of Daeron\'s memory. Looking at it hurts, like looking at the sun.</i><br><br>Light. Only light, on every side, and not a single shadow in it.<br><br>They pull. It is not pain, it is worse: as if everything you were is drawn out of you, leaving only the shell. I feel my shadow cracking.<br><br>They do not look at small things. Gods never look at small things.<br><br>The smallest shard I manage to hide where the light does not reach: in the shadow of my own sword. The sword will fall, someone will pick it up, sell it, forget it. Let them. One day a hand will take it in which the rest is burning.<br><br>Then the sword will know it.'],
    reply: [
      '*Тень смотрит на осколок так, будто он обжигает.* Он спрятал часть себя в клинке. Если вы когда-нибудь держали его меч, вы знаете, о чём я. Возьмите и эту частицу.',
      '*The shadow looks at the shard as if it burned.* He hid a part of himself in the blade. If you have ever held his sword, you know what I mean. Take this piece too.'],
    reward: ['Отблеск Раскола', 'Glimmer of the Shattering', 'Обрывок памяти Первого Повелителя: Призывание +1.', 'A fragment of the First Sovereign\'s memory: Summoning +1.', { Summoning: 1 }] },
  { n: 4, title: ['Осколок памяти: Последний приказ', 'Shard of Memory: The Last Order'],
    text: [
      '<i>Последний обрывок памяти Даэрона. Он тёплый.</i><br><br>Они дали мне время попрощаться. Боги бывают великодушны, когда уже победили.<br><br>Каэл стоит передо мной в алом. Он не помнит, как выглядело его лицо, но помнит своё имя и свою клятву.<br><br>«Я ухожу, Каэл. Не знаю куда».<br><br>Он молчит. Он давно молчит.<br><br>«Слушай мой последний приказ. Жди. Сколько понадобится. Когда придёт тот, кого выберет осколок, служи ему, как служил Иссару. Ни шагу назад».<br><br>Каэл опускается на колено. Это единственный ответ, который мне нужен.',
      '<i>The last fragment of Daeron\'s memory. It is warm.</i><br><br>They gave me time to say farewell. Gods can be generous once they have won.<br><br>Kael stands before me in crimson. He no longer remembers what his face looked like, but he remembers his name and his oath.<br><br>"I am leaving, Kael. I do not know where."<br><br>He is silent. He has been silent for a long time.<br><br>"Hear my last order. Wait. As long as it takes. When the one the shard chooses comes, serve that one as you served Issar. Not one step back."<br><br>Kael kneels. It is the only answer I need.'],
    reply: [
      '*Тень замирает. Где-то в войске алый рыцарь впервые за тысячу лет опускается на колено.* Он вспомнил. Последний приказ – «жди и служи тому, кого выберет осколок». Он ждал. Всё это время он ждал вас, наследник. Поговорите с ним.',
      '*The shadow freezes. Somewhere in the army the crimson knight kneels for the first time in a thousand years.* He remembers. The last order – "wait, and serve the one the shard chooses". He waited. All this time he waited for you, heir. Speak with him.'],
    reward: ['Последний приказ', 'The Last Order', 'Все осколки памяти Первого Повелителя собраны. Сир Каэл Орвен вспомнил последний приказ.', 'All shards of the First Sovereign\'s memory are gathered. Sir Kael Orven remembers the last order.', {}] },
];

// The hook: the merchant tells where to look (act 1 on).
TALK.splice(3, 0, { act: 1, key: 'shards',
  q: ['Как мне узнать о нём больше?', 'How can I learn more about him?'],
  a: ['*Тень медлит.* Его тень расколота, наследник. Осколки цепляются за сильную волю. Пленяйте тех, чья воля не растаяла, тех, что встают элитными тенями. Иногда в них застревает кусок его памяти. Принесите его мне. Я верну его туда, где ему место.',
      '*The shadow hesitates.* His shadow is shattered, heir. The shards cling to a strong will. Bind those whose will did not fade, those who rise as elite shadows. Sometimes a piece of his memory is caught in them. Bring it to me. I will return it where it belongs.'] });

// Sir Kael Orven: the only shadow the heir can talk to (dialog SM_Kael). He fell silent a year after binding
// (book «Клятва Алого рыцаря»); the shards of Daeron's memory give him back himself, stage by stage (docs/LORE.md §9):
//   stage 1 (shard 2) – the nameless Crimson Knight: NAMELESS greetings and topics only;
//   stage 2 (shard 3) – his name and Issar: NAME_FIRST once, then GREET; TALK topics with stage <= 2;
//   stage 3 (shard 4) – the last order: GREET_FIRST (the visor) once, then GREET; all topics, FREE (release).
// First greetings set Global SM_KaelMet / SM_KaelMet2 / SM_KaelMet3.
const KAEL = {
  NAMELESS: {
    GREET_FIRST: ['*Алая тень поворачивает к вам голову. Голос глухой, будто из-под земли.* ...ты... Этот голос. Я слышал его. На стене. Чей это голос?',
      '*The crimson shadow turns its head to you. Its voice is muffled, as if from under the earth.* ...you... That voice. I heard it. On the wall. Whose voice is it?'],
    GREET: ['*Алый рыцарь молча ждёт. Рука лежит на рукояти меча.*', '*The crimson knight waits in silence. His hand rests on the hilt of his sword.*'],
    TALK: [
      { key: 'n_who', q: ['Кто ты?', 'Who are you?'],
        a: ['*Долгая пауза.* Не помню. Помню стену. Ворота. Помню, что нельзя отходить. *Он сжимает кулак.* Имя было. Его забрали. Осколки... В них оно. Найди их.',
            '*A long pause.* I do not remember. I remember a wall. A gate. I remember that I must not step back. *He clenches his fist.* There was a name. It was taken. The shards... it is in them. Find them.'] },
      { key: 'n_remember', q: ['Что ты помнишь?', 'What do you remember?'],
        a: ['Огонь. Башню под луной. Человека, который смеялся над плохими шутками. *Огоньки под забралом вздрагивают.* Больше нет. Пока нет.',
            'Fire. A tower beneath the moon. A man who laughed at bad jokes. *The embers under the visor flicker.* Nothing more. Not yet.'] },
    ],
    LEAVE: ['*Кивнуть и отойти.*', '*Nod and step away.*'],
  },
  NAME_FIRST: ['*Алый рыцарь выпрямляется. Голос стал твёрже, почти живой.* Каэл. Каэл Орвен. Я вспомнил, Повелитель. Командир стражи Иссара. Я стоял у ворот, пока ворота стояли. *Он ударяет кулаком в нагрудник.* Сир Каэл Орвен к вашим услугам. Остальное... ещё в тумане.',
    '*The crimson knight straightens. His voice is firmer now, almost alive.* Kael. Kael Orven. I remember, Sovereign. Captain of Issar\'s guard. I stood at the gate while the gate stood. *He strikes his breastplate with his fist.* Sir Kael Orven, at your service. The rest... is still in the fog.'],
  GREET_FIRST: ['*Каэл поднимает забрало. Под ним нет лица – только тьма и два алых уголька.* Теперь я помню всё, наследник. Раскол. Илну. Его последний приказ. У вас его голос – я узнал его ещё тогда, в первый день, но не знал, чей он. Я ждал вас тысячу лет. Ни шагу назад.',
    '*Kael raises his visor. There is no face beneath – only darkness and two crimson embers.* Now I remember everything, heir. The Shattering. Ilna. His last order. You have his voice – I knew it on the very first day, but did not know whose it was. I waited a thousand years for you. Not one step back.'],
  GREET: ['*Каэл ударяет кулаком в нагрудник.* Повелитель. Что прикажете?',
    '*Kael strikes his breastplate with his fist.* Sovereign. Your orders?'],
  TALK: [
    { key: 'who', stage: 2, q: ['Кто ты, Каэл?', 'Who are you, Kael?'],
      a: ['Командир стражи Иссара. Был им, когда Иссар ещё стоял. Остаюсь им, пока стоит хоть одна его тень. Я поклялся стоять у ворот. Ворот больше нет. Поэтому я стою рядом с вами.',
          'Captain of Issar\'s guard. I was, while Issar still stood. I remain so while even one of its shadows stands. I swore to stand at the gate. There is no gate any more. So I stand beside you.'] },
    { key: 'daeron', stage: 2, q: ['Каким был Даэрон?', 'What was Daeron like?'],
      a: ['Он смеялся над моими шутками. Даже над плохими. Он не хотел войны и ненавидел приказывать мёртвым. Говорил мне: «Каждый приказ – долг, Каэл. Я плачу его каждую ночь». Я не знаю, сколько ночей у него было после печати. Надеюсь, ни одной.',
          'He laughed at my jokes. Even the bad ones. He did not want war, and he hated giving orders to the dead. He told me: "Every order is a debt, Kael. I pay it every night." I do not know how many nights he had after the seal. I hope none.'] },
    { key: 'ilna', stage: 3, q: ['Ты знал Илну?', 'Did you know Ilna?'],
      a: ['*Каэл долго молчит.* Я учил её держать щит. Через год она держала его лучше меня. Когда он опустил руку над её тенью, я понял, что служу правильному человеку. Не спрашивайте меня о ней больше, Повелитель. Не потому что больно. Потому что это – его.',
          '*Kael is silent for a long time.* I taught her to hold a shield. A year later she held it better than I did. When he lowered his hand over her shadow, I knew I served the right man. Do not ask me about her again, Sovereign. Not because it hurts. Because it is his.'] },
    { key: 'issar', stage: 2, q: ['Каким был Иссар?', 'What was Issar like?'],
      a: ['Маленьким. Башня под полумесяцем, три деревни, рынок по четвергам, где пекли хлеб с тмином. Ничего, ради чего стоило бы нас уничтожать. Нас всё равно уничтожили. Боги и Вечные спорили о мире, а растоптали нас. Так бывает с теми, кто стоит между.',
          'Small. A tower beneath a crescent moon, three villages, a market on Thursdays where they baked caraway bread. Nothing worth destroying us for. They destroyed us anyway. The gods and the Eternals argued over the world and trampled us. That is what happens to those who stand in between.'] },
    { key: 'shadows', stage: 2, q: ['Каково это – быть тенью?', 'What is it like to be a shadow?'],
      a: ['Холодно и тихо. Я не помню вкуса хлеба и лица матери. Помню, как держать меч, и помню клятву. Другие тени не помнят и этого. Не жалейте их, Повелитель. Им не больно. Просто ведите их достойно, как он вёл.',
          'Cold and quiet. I do not remember the taste of bread or my mother\'s face. I remember how to hold a sword, and I remember my oath. The other shadows do not remember even that. Do not pity them, Sovereign. They feel no pain. Just lead them with honour, as he did.'] },
    { key: 'want', stage: 3, q: ['Чего ты хочешь, Каэл?', 'What do you want, Kael?'],
      a: ['Хотеть – это для живых. *Пауза.* Но если спрашиваете... Я хочу, чтобы последний приказ был исполнен до конца. Чтобы тот, кого выбрал осколок, дошёл туда, куда не дошёл он. А потом, может быть, покоя.',
          'Wanting is for the living. *A pause.* But if you ask... I want the last order fulfilled to the end. I want the one the shard chose to reach where he could not. And then, perhaps, rest.'] },
  ],
  // Stage 3 only. By the Code (article IV) a shadow that wants rest is let go: Kael asks if it is an order; "a gift"
  // releases him (Global SM_KaelRelease, ShadowQuest.lua: his sword to the heir, Kael leaves the army for good).
  FREE: {
    q: ['Ты свободен, Каэл. По Уставу ты можешь уйти.', 'You are free, Kael. By the Code you may go.'],
    a: ['*Тишина. Огоньки под забралом на миг гаснут – и загораются снова.* По Уставу – могу. Он сам писал этот пункт. Это приказ, Повелитель?',
        '*Silence. The embers under the visor go dark for a moment – and light again.* By the Code – I may. He wrote that article himself. Is that an order, Sovereign?'],
    yes: ['Это не приказ. Это дар. Иди, Каэл: ты заслужил покой.', 'It is not an order. It is a gift. Go, Kael: you have earned your rest.'],
    yesA: ['*Каэл долго смотрит на вас. Потом снимает с пояса меч и протягивает его рукоятью вперёд.* Тогда возьмите это. Он стоял у ворот Иссара дольше меня. Пусть теперь стоит рядом с вами. *Алые огни под забралом медленно гаснут.* Спасибо, наследник. Ни шагу назад.',
           '*Kael looks at you for a long time. Then he unbuckles his sword and offers it hilt first.* Then take this. It stood at the gate of Issar longer than I did. Let it stand beside you now. *The crimson embers under the visor slowly fade.* Thank you, heir. Not one step back.'],
    no: ['Нет. Останься, Каэл.', 'No. Stay, Kael.'],
    noA: ['Тогда я остаюсь. Не по приказу – по выбору. Это первое, что я выбираю за тысячу лет. *Он ударяет кулаком в нагрудник.*',
          'Then I stay. Not by order – by choice. It is the first thing I have chosen in a thousand years. *He strikes his breastplate with his fist.*'],
  },
  LEAVE: ['Ни шагу назад, Каэл.', 'Not one step back, Kael.'],
};

// Ranks of shadows (Ranks.lua): a shadow with enough victories becomes a veteran, then remembers a name from its
// past life. Humanoids: a name by the body's sex + an epithet (Russian has both genders); beasts and void spawn: a
// single creature name. Our own names – no references to other worlds.
const RANKS = {
  male: [['Ирвин', 'Irwin'], ['Брам', 'Bram'], ['Тарен', 'Taren'], ['Осгар', 'Osgar'], ['Дорн', 'Dorn'], ['Каспар', 'Caspar'],
    ['Эдвин', 'Edwin'], ['Рольф', 'Rolf'], ['Мирон', 'Miron'], ['Ансельм', 'Anselm'], ['Гарет', 'Gareth'], ['Ульрик', 'Ulric'],
    ['Сорен', 'Soren'], ['Тибальт', 'Tibalt'], ['Лукан', 'Lucan'], ['Хальвар', 'Halvar']],
  female: [['Лейна', 'Leyna'], ['Мира', 'Mira'], ['Агата', 'Agatha'], ['Ирса', 'Irsa'], ['Вельда', 'Velda'], ['Сельма', 'Selma'],
    ['Ханна', 'Hanna'], ['Дара', 'Dara'], ['Ровена', 'Rowena'], ['Тесса', 'Tessa'], ['Гильда', 'Gilda'], ['Эльса', 'Elsa']],
  creature: [['Шрам', 'Scar'], ['Клык', 'Fang'], ['Мгла', 'Gloom'], ['Пепел', 'Ash'], ['Коготь', 'Claw'], ['Гром', 'Thunder'],
    ['Тлен', 'Rot'], ['Вой', 'Howl'], ['Хребет', 'Spine'], ['Полночь', 'Midnight']],
  // [male, female, English]
  epithet: [['Неумолимый', 'Неумолимая', 'the Relentless'], ['Стойкий', 'Стойкая', 'the Steadfast'], ['Безмолвный', 'Безмолвная', 'the Silent'],
    ['Последний', 'Последняя', 'the Last'], ['Пепельный', 'Пепельная', 'the Ashen'], ['Верный', 'Верная', 'the Faithful'],
    ['Неспящий', 'Неспящая', 'the Sleepless'], ['Хмурый', 'Хмурая', 'the Grim'], ['Быстрый', 'Быстрая', 'the Swift'],
    ['Железный', 'Железная', 'the Iron']],
};

// The game's quest journal (build.js → Story/Journal/*.lsx; Lua: SM.Quest(id, state) in Journal.lua). One category for
// the whole mod. A state: { id, text, objective } – objective is a key of OBJECTIVES or 'COMPLETION' (closes the quest).
const JOURNAL = {
  category: ['Повелитель Теней', 'Shadow Sovereign'],
  OBJECTIVES: {
    SM_Obj_FindShards: ['Пленяйте элитные тени и ищите в них осколки памяти Даэрона.', "Bind elite shadows and look for shards of Daeron's memory in them."],
    SM_Obj_BringShard: ['Отнесите осколок памяти теневому торговцу.', 'Bring the shard of memory to a shadow merchant.'],
    SM_Obj_KaelMemory: ['Ищите осколки дальше: каждый вернёт Алому рыцарю часть памяти. Поговорите с ним.', 'Keep looking for shards: each gives the Crimson Knight back part of his memory. Talk to him.'],
  },
  QUESTS: [
    { id: 'SM_Shards', title: ['Осколки Даэрона', 'Shards of Daeron'], states: [
      { id: 'SM_Shards_Hint', objective: 'SM_Obj_FindShards',
        text: ['Теневой торговец рассказал, что тень Даэрона, Первого Повелителя, расколота. Осколки его памяти цепляются за сильную волю и застревают в тенях великих врагов.',
               'A shadow merchant told me that the shadow of Daeron, the First Sovereign, is shattered. Shards of his memory cling to a strong will and get caught in the shadows of great enemies.'] },
      { id: 'SM_Shards_Found', objective: 'SM_Obj_BringShard',
        text: ['Из тени элиты выпал осколок памяти – холодный, как пепел, и тяжелее, чем должен быть. Торговцы-тени знают, что с ним делать.',
               'A shard of memory fell out of an elite shadow – cold as ash and heavier than it should be. The shadow merchants know what to do with it.'] },
      { id: 'SM_Shards_Given', objective: 'SM_Obj_FindShards',
        text: ['Торговец вплёл осколок в мою тень. Я помню теперь то, чего никогда не видел. Остальные осколки ещё где-то там.',
               'The merchant wove the shard into my shadow. Now I remember things I never saw. The other shards are still out there.'] },
      { id: 'SM_Shards_Kael', objective: 'SM_Obj_KaelMemory',
        text: ['Вместе со вторым осколком из тьмы вышел алый рыцарь. Он не помнит своего имени, но узнал мой голос. Торговец велел беречь его: в нём спят осколки Даэрона.',
               'With the second shard a crimson knight stepped out of the dark. He does not remember his name, but he knew my voice. The merchant told me to keep him safe: shards of Daeron sleep in him.'] },
      { id: 'SM_Shards_Name', objective: 'SM_Obj_KaelMemory',
        text: ['Алый рыцарь вспомнил своё имя: сир Каэл Орвен, командир стражи павшего Иссара. Остался последний осколок.',
               'The crimson knight remembered his name: Sir Kael Orven, captain of the guard of fallen Issar. One shard remains.'] },
      { id: 'SM_Shards_Done', objective: 'COMPLETION',
        text: ['Все четыре осколка вернулись. Каэл вспомнил последний приказ Даэрона: ждать и служить тому, кого выберет осколок. Он ждал тысячу лет. Он ждал меня.',
               "All four shards have returned. Kael remembers Daeron's last order: wait, and serve the one the shard chooses. He waited a thousand years. He waited for me."] },
    ] },
  ],
};

// Act 1 (src/Lore/act1.js): Korvin, Oddo, the torn pages; its quests join the journal.
const ACT1 = require('./act1.js');
Object.assign(JOURNAL.OBJECTIVES, ACT1.JOURNAL.OBJECTIVES);
JOURNAL.QUESTS.push(...ACT1.JOURNAL.QUESTS);

// Act 2 (src/Lore/act2.js): the Devourer's Nest, the Brood Mother, the voices of the eaten.
const ACT2 = require('./act2.js');
Object.assign(JOURNAL.OBJECTIVES, ACT2.JOURNAL.OBJECTIVES);
JOURNAL.QUESTS.push(...ACT2.JOURNAL.QUESTS);

const RELICS = require('./relics.js');
Object.assign(JOURNAL.OBJECTIVES, RELICS.JOURNAL.OBJECTIVES);
JOURNAL.QUESTS.push(...RELICS.JOURNAL.QUESTS);

module.exports = { GREETINGS, TALK, BOOKS, SHARDS, KAEL, RANKS, JOURNAL, ACT1, ACT2, RELICS };
