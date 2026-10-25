// Act 1 (docs/UNIQUE_SHADOWS.md): «Фонарь дозора» – brother Korvin, the last of the Dusk Watch, keeps the shadow of
// Oddo the Chronicler in his lantern. An easy fight; Oddo joins; quest «Вырванные страницы» (7 pages of the Code).
// Tone: Korvin – a tired bureaucrat of faith; Oddo – a pedant before the end of the world, funny and then guilty.
// Every text: [Russian, English]. Dialog format – see build.js makeDialog: nodes { key: { s, t, next, end, check, set } }
// (s: 0 = the NPC, 1 = the heir; check/set: [[flag, true|false]] – Global flags).

// Overhead lines (Lua: SM.T) – barks in the fight and around it.
const BARKS = {
  korvin_fight: ['Изъятие тени, форма семь-бэ! В двух экземплярах!', 'Shadow seizure, form seven-B! In duplicate!'],
  korvin_pull: ['В фонарь её! По описи!', 'Into the lantern! By the inventory!'],
  korvin_broken: ['Мой фонарь! Четыреста лет без единой царапины!', 'My lantern! Four hundred years without a scratch!'],
  oddo_inside1: ['Он заполнил форму без подписи! Это же недействительно!', 'He filled in the form without a signature! It is invalid!'],
  oddo_inside2: ['Бейте по стеклу! Нет, не по мне – по стеклу!', 'Hit the glass! No, not me – the glass!'],
  oddo_inside3: ['Сноска: магистры не умеют уклоняться.', 'Footnote: magisters cannot dodge.'],
  oddo_free: ['Свобода! И ни одной чистой страницы...', 'Freedom! And not a single clean page...'],
  lantern_hint: ['Фонарь держится на его броне. Расколите её – трижды.', 'The lantern draws on his armour. Break it – three times.'],
  korvin_flare: ['Фонарь, держать строй! По описи!', 'Lantern, hold the line! By the inventory!'],
  lantern_flares_2: ['Фонарь вспыхнул и вернул ему броню. Ещё дважды!', 'The lantern flared and gave his armour back. Twice more!'],
  lantern_flares_1: ['Стекло треснуло! Ещё раз!', 'The glass cracked! Once more!'],
  lantern_scorch_hero: ['*Вспышка фонаря обжигает и наследника!*', '*The lantern flare burns the heir too!*'],
  lantern_beam: ['*Луч фонаря бьёт в наследника!*', '*The lantern beam strikes the heir!*'],
  korvin_beam: ['Свет дозора – на нарушителя! Пункт четыре!', 'The light of the Watch on the offender! Clause four!'],
  lantern_scorch: ['*Свет фонаря жжёт тень!*', '*The lantern light burns the shadow!*'],
  // torn pages (Act1.lua): counts in the notifications and in Oddo's answer «Где искать страницы?»
  page_found: ['Тень вспомнила обрывок чужой памяти: вырванную страницу Устава (найдено %d из 7)', 'A shadow remembered a scrap of someone else\'s memory: a torn page of the Code (found %d of 7)'],
  page_slip: ['Тень что-то вспомнила, но обрывок ускользнул: в этих землях страниц Устава больше нет', 'A shadow remembered something, but the scrap slipped away: there are no more pages of the Code in these lands'],
  page_given: ['Оддо подшил страницу в Устав (отдано %d из 7)', 'Oddo bound the page into the Code (given %d of 7)'],
  pages_count: ['Страницы Устава: найдено %d из 7, отдано Оддо %d. %s', 'Pages of the Code: found %d of 7, given to Oddo %d. %s'],
  pages_here: ['В этих землях тени вспомнят ещё %d.', 'In these lands the shadows will remember %d more.'],
  pages_later: ['В этих землях больше нет: следующие – в новых землях.', 'No more in these lands: the next ones are in new lands.'],
  pages_all: ['Найдены все.', 'All found.'],
  pages_where: ['*Оддо возмущённо стучит пером по колену.* Не там. Не в земле, не в сундуках и не под камнями. Страницы вспоминают ваши тени, когда растут в ранге: ветеран – тридцать побед, тень с именем – шестьдесят. Сноска: память – не колодец, одна земля отдаёт не больше двух страниц. Остальные – дальше по дороге. Седьмая была со мной в фонаре. *Перелистывает.* И нет, это не обязанность. Это просьба. Каждая страница – пункт Устава на вас, а собранные откроют у теневого торговца вещи рати посерьёзнее.',
    '*Oddo taps his quill on his knee, offended.* Not there. Not in the ground, not in chests and not under stones. Your shadows remember the pages when they rise in rank: a veteran at thirty victories, a named shadow at sixty. Footnote: memory is not a well, one land gives up no more than two pages. The rest are further down the road. The seventh was in the lantern with me. *He turns a page.* And no, this is not a duty. It is a request. Each page puts an article of the Code on you, and enough of them open the host\'s more serious gear at the shadow merchant.'],
  pages_tally: ['*Сверяется с описью.* Найдено: %d из 7. Подшито в Устав: %d. %s', '*He checks the inventory.* Found: %d of 7. Bound into the Code: %d. %s'],
};

// Korvin: speaker 0. He meets the heir out of combat; «fight» answers set SM_KorvinFight (Lua starts the fight).
// When beaten he yields (Lua opens SM_KorvinYield): spare / bind / execute.
const KORVIN = {
  name: ['Брат Корвин', 'Brother Korvin'],
  dialog: {
    roots: ['kv_greet_first', 'kv_greet'],
    nodes: {
      kv_greet_first: { s: 0, set: [['SM_KorvinMet', true]], check: [['SM_KorvinMet', false]], next: ['kv_q_who', 'kv_q_lantern', 'kv_q_give', 'kv_leave'],
        t: ['*Магистр в потёртом плаще сверяет что-то в толстой книге при свете странного фонаря. Фонарь тихо гудит.* Стоять. Имя, сословие, цель прибытия. И... *он поднимает фонарь, свет дрожит* ...и почему от вас тянет тенью, как из склепа.',
            '*A magister in a worn cloak is checking something in a thick ledger by the light of a strange lantern. The lantern hums quietly.* Halt. Name, station, purpose of arrival. And... *he raises the lantern, the light trembles* ...and why you reek of shadow like a crypt.'] },
      kv_greet: { s: 0, next: ['kv_q_who', 'kv_q_lantern', 'kv_q_give', 'kv_leave'],
        t: ['*Корвин не поднимает глаз от книги.* Опять вы. Я уже внёс вас в реестр. Дважды.', '*Korvin does not look up from the ledger.* You again. I have already entered you in the register. Twice.'] },
      kv_q_who: { s: 1, next: ['kv_a_who'], t: ['Кто ты?', 'Who are you?'] },
      kv_a_who: { s: 0, next: ['kv_q_lantern', 'kv_q_give', 'kv_leave'],
        t: ['Брат Корвин, Божественный орден, отдел учёта. А до ордена был другой. Сумеречный дозор: мы ловили тени, когда вашего Магистра ещё в проекте не было. От дозора остался я, этот фонарь и долг по жалованью за четыреста лет.',
            'Brother Korvin, Divine Order, department of records. Before the Order there was another. The Dusk Watch: we hunted shadows before your Magisters were even drafted. What is left of the Watch is me, this lantern, and four hundred years of unpaid wages.'] },
      kv_q_lantern: { s: 1, next: ['kv_a_lantern'], t: ['Что у тебя в фонаре?', 'What is in your lantern?'] },
      kv_a_lantern: { s: 0, next: ['kv_q_who', 'kv_q_give', 'kv_leave'],
        t: ['*Из фонаря доносится тонкий, очень вежливый голос:* Помогите! То есть добрый день. Оддо, летописец, к вашим услугам. Меня держат здесь без описи имущества! *Корвин стучит по стеклу.* Тихо там. Изъятая тень, единица хранения номер один. Последняя в описи.',
            '*A thin, very polite voice comes from the lantern:* Help! I mean, good day. Oddo, chronicler, at your service. I am being held here without an inventory of property! *Korvin taps the glass.* Quiet in there. Seized shadow, storage unit number one. The last on the list.'] },
      kv_q_give: { s: 1, next: ['kv_a_give'], t: ['Отдай мне фонарь.', 'Give me the lantern.'] },
      kv_a_give: { s: 0, next: ['kv_q_fight', 'kv_q_deal'],
        t: ['Изъятие тени – форма семь-бэ, в двух экземплярах. Обратного бланка не существует. *Пауза. Он впервые смотрит прямо на вас.* А вы, значит, из этих. Повелитель. Дозор ждал вас тысячу лет... и вот я. Один. С формуляром.',
            'Seizing a shadow – form seven-B, in duplicate. There is no form for the reverse. *A pause. He looks straight at you for the first time.* So you are one of those. A Sovereign. The Watch waited a thousand years for you... and here I am. Alone. With a form.'] },
      kv_q_deal: { s: 1, next: ['kv_a_deal'], t: ['Может, договоримся?', 'Perhaps we can come to terms?'] },
      kv_a_deal: { s: 0, next: ['kv_q_fight'],
        t: ['Договориться? С Повелителем? *Он листает устав дозора.* Пункт двенадцать: «С тенью не торгуются». Пункт тринадцать: «Особенно если она вежливая». *Захлопывает книгу.* Нет.',
            'Come to terms? With a Sovereign? *He leafs through the Watch\'s rulebook.* Article twelve: "Do not bargain with a shadow." Article thirteen: "Especially a polite one." *He shuts the book.* No.'] },
      kv_q_fight: { s: 1, next: ['kv_a_fight'], t: ['Тогда я возьму его сам.', 'Then I will take it myself.'] },
      kv_a_fight: { s: 0, end: true, set: [['SM_KorvinFight', true]],
        t: ['*Корвин вздыхает так, будто вы испортили ему квартальный отчёт, и поднимает фонарь.* Изъятие тени. Форма семь-бэ. Подпишитесь вот здесь – кровью.',
            '*Korvin sighs as if you had ruined his quarterly report, and raises the lantern.* Shadow seizure. Form seven-B. Sign here, please – in blood.'] },
      kv_leave: { s: 1, end: true, t: ['*Уйти.*', '*Leave.*'] },
    },
  },
  // After the fight: beaten, he yields (dialog SM_KorvinYield). Each answer sets the outcome flag; Lua acts on it.
  yield: {
    roots: ['ky_greet'],
    nodes: {
      ky_greet: { s: 0, next: ['ky_q_spare', 'ky_q_bind', 'ky_q_kill'],
        t: ['*Корвин опускается на одно колено. Книга падает в грязь, страницы веером.* Довольно. Четыреста лет учёта, и всё для того, чтобы проиграть первому же Повелителю. *Он смотрит на разбитый фонарь.* Делайте, что положено. У вас ведь тоже есть устав.',
            '*Korvin sinks to one knee. The ledger falls into the mud, pages fanning out.* Enough. Four hundred years of record-keeping, all to lose to the very first Sovereign. *He looks at the broken lantern.* Do what is required. You have a rulebook too, I suppose.'] },
      ky_q_spare: { s: 1, next: ['ky_a_spare'], t: ['Иди. Тебя никто не держит.', 'Go. No one is holding you.'] },
      ky_a_spare: { s: 0, end: true, set: [['SM_KorvinSpared', true]],
        t: ['Вы... отпускаете? Дозор бы вас не отпустил. *Он поднимает книгу, бережно отряхивает.* Тогда последнее, бесплатно: если встретите капитана Сол – не ждите разговора. Она не я. Она верит.',
            'You... let me go? The Watch would not have let you go. *He picks up the ledger and carefully brushes it off.* Then one last thing, free of charge: if you meet Captain Sol, do not expect a conversation. She is not me. She believes.'] },
      ky_q_bind: { s: 1, next: ['ky_a_bind'], t: ['Твоя тень послужит мне.', 'Your shadow will serve me.'] },
      ky_a_bind: { s: 0, end: true, set: [['SM_KorvinBound', true]],
        t: ['*Корвин горько смеётся.* Охотник на тени – в тени. Сноска для истории: «и вот так закончился Сумеречный дозор». *Он закрывает глаза.* Только запишите правильно. Корвин. Через «о».',
            '*Korvin laughs bitterly.* A shadow hunter – a shadow. A footnote for history: "and that is how the Dusk Watch ended." *He closes his eyes.* Only write it down correctly. Korvin. With an "o".'] },
      ky_q_kill: { s: 1, next: ['ky_a_kill'], t: ['По уставу дозора ты бы меня казнил. Я не лучше.', 'By the Watch\'s rules you would have executed me. I am no better.'] },
      ky_a_kill: { s: 0, end: true, set: [['SM_KorvinExecuted', true]],
        t: ['*Корвин кивает, почти с облегчением.* Честно. По форме. *Он закрывает книгу и кладёт на неё ладонь.* Отметьте в графе «причина»: «служба».',
            '*Korvin nods, almost with relief.* Fair. By the form. *He closes the ledger and rests his palm on it.* Under "cause", write: "duty".'] },
    },
  },
};

// Oddo the Chronicler: a unique shadow (Unique = "ODDO"), dialog SM_Oddo. Hand-in of pages: Global SM_PageHave_<n>
// (found, not given) → «Вот страница» sets SM_PageGive_<n> (ShadowQuest/Act1.lua).
const ODDO = {
  name: ['Оддо, летописец рати', 'Oddo, Chronicler of the Host'],
  freed: ['*Стекло лопается. Из осколков, отряхиваясь, выходит тень в чернильных пятнах, с пером за ухом.* Наконец-то! Четыреста лет в фонаре, и ни одной чистой страницы. Оддо, летописец Безмолвной рати. А вы, должно быть... *прищуривается* ...наследник. Голос похож. Осанка – не очень. Ничего, поправим.',
    '*The glass bursts. From the shards, dusting himself off, steps a shadow covered in ink stains, with a quill behind his ear.* At last! Four hundred years in a lantern and not one clean page. Oddo, Chronicler of the Silent Host. And you must be... *he squints* ...the heir. The voice is similar. The posture – less so. Never mind, we will fix it.'],
  dialog: {
    roots: ['od_greet_first', 'od_greet'],
    nodes: {
      od_greet_first: { s: 0, check: [['SM_OddoMet', false]], set: [['SM_OddoMet', true]], next: 'HUB',
        t: ['*Оддо уже что-то пишет на обороте вашего плаща.* Не двигайтесь, я составляю опись войска. Так. Повелитель: один. Тени: несколько, неопрятные. Летописец: снова при деле. *Поднимает глаза.* Спрашивайте. Я помню всё. Почти всё. Кроме того, что на вырванных страницах. Это раздражает.',
            '*Oddo is already writing something on the back of your cloak.* Hold still, I am taking an inventory of the army. So. Sovereign: one. Shadows: several, untidy. Chronicler: back at work. *He looks up.* Ask. I remember everything. Almost everything. Except what was on the torn pages. That is irritating.'] },
      od_greet: { s: 0, next: 'HUB',
        t: ['*Оддо не отрывает пера от страницы.* Слушаю. Говорите медленно, я записываю.', '*Oddo does not lift his quill from the page.* I am listening. Speak slowly, I am writing this down.'] },
      od_q_who: { s: 1, next: ['od_a_who'], t: ['Кто ты, Оддо?', 'Who are you, Oddo?'] },
      od_a_who: { s: 0, next: 'HUB',
        t: ['Летописец. Я записал Устав, все свитки Повелителя, списки рати, счета обоза и одну очень плохую поэму, о которой сир Каэл обещал молчать. *Пауза.* Если вы его встретите – он сдержал слово? Конечно, сдержал. Он всегда держит. Это невыносимо.',
            'A chronicler. I wrote down the Code, every scroll of the Sovereign\'s, the rolls of the host, the baggage accounts and one very bad poem that Sir Kael promised never to mention. *A pause.* If you meet him – did he keep his word? Of course he did. He always does. It is unbearable.'] },
      od_q_lantern: { s: 1, next: ['od_a_lantern'], t: ['Как ты оказался в фонаре?', 'How did you end up in the lantern?'] },
      od_a_lantern: { s: 0, next: 'HUB',
        t: ['Через сто лет после Раскола я переписывал Устав в часовне. Глупо, конечно, но хорошая бумага была только там. Помню свет и голос: «Изъятие тени, форма семь». Дальше – стекло. Четыреста лет я смотрел на мир через фонарь и правил ошибки в отчётах Корвина. Мысленно. Их было много.',
            'A hundred years after the Shattering I was copying the Code in a chapel. Foolish, I know, but the only good paper was there. I remember light and a voice: "Shadow seizure, form seven." Then glass. For four hundred years I watched the world through a lantern and corrected the mistakes in Korvin\'s reports. In my head. There were many.'] },
      od_q_daeron: { s: 1, next: ['od_a_daeron'], t: ['Каким был Даэрон?', 'What was Daeron like?'] },
      od_a_daeron: { s: 0, next: 'HUB',
        t: ['Он диктовал быстрее, чем я писал, и злился, когда я переспрашивал. А потом читал всё и молча правил запятые. Я ненавидел эти запятые. *Перо замирает.* Я бы отдал все свои страницы, чтобы он поправил ещё одну.',
            'He dictated faster than I could write and got angry when I asked him to repeat. Then he read it all and silently fixed the commas. I hated those commas. *The quill stops.* I would give all my pages for him to fix one more.'] },
      od_q_pages: { s: 1, next: ['od_a_pages'], t: ['Что за вырванные страницы?', 'What torn pages?'] },
      od_a_pages: { s: 0, next: 'HUB', set: [['SM_PagesQuest', true]],
        t: ['Из моего Устава вырваны страницы. Семь. Я помню, что они были, но не помню, что на них. Странное чувство: будто читаешь собственную жизнь с дырками. Тени, что прожили долго, цепляются за обрывки. Когда ваши тени набираются опыта и вспоминают своё, вспоминают и чужое. Несите мне всё, что найдёте.',
            'Pages have been torn from my Code. Seven. I remember they were there, but not what was on them. A strange feeling: like reading your own life with holes in it. Shadows that have lived long cling to scraps. When your shadows grow seasoned and remember their own past, they remember other things too. Bring me everything you find.'] },
      // Rewritten by Lua before the dialog opens (the count of pages, Act1.lua PagesWhere); the answer also notifies it.
      od_q_where: { s: 1, next: ['od_a_where'], t: ['Где искать страницы?', 'Where do I find the pages?'] },
      od_a_where: { s: 0, next: 'HUB', dynamic: true, set: [['SM_PagesQuest', true], ['SM_PagesWhere', true]], t: BARKS.pages_where },
      od_q_chronicle: { s: 1, next: ['od_a_chronicle'], t: ['Что пишешь о моём войске?', 'What are you writing about my army?'] },
      // Rewritten by Lua before the dialog opens (the army's veterans and named shadows, Act1.lua OddoChronicle).
      od_a_chronicle: { s: 0, next: 'HUB', dynamic: true,
        t: ['Хроника войска, том первый. Пока пусто. Сноска: войско, которое ничего не совершило, – это просто толпа.', 'Chronicle of the army, volume one. Empty so far. Footnote: an army that has done nothing is just a crowd.'] },
      od_q_letter: { s: 1, check: [['SM_PageDone_7', true]], next: ['od_a_letter'], t: ['То письмо, «А.» – ты понял, кто это?', 'That letter, "A." – do you know who it is?'] },
      od_a_letter: { s: 0, next: 'HUB',
        t: ['*Оддо долго молчит. Это на него не похоже.* Нет. И это хуже всего. Я знал почерк каждого в рати. Каждого. А этот... Этот я хранил тысячу лет, подшитым в Устав, между пунктом о верности и пунктом о предательстве. Сноска, которую я не написал: «летописец не заметил».',
            '*Oddo is silent for a long time. That is not like him.* No. And that is the worst of it. I knew the hand of everyone in the host. Everyone. And this one... I kept it for a thousand years, bound into the Code, between the article on loyalty and the article on betrayal. A footnote I never wrote: "the chronicler did not notice."'] },
      od_leave: { s: 1, end: true, t: ['*Оставить его писать.*', '*Leave him to his writing.*'] },
    },
  },
};

// The torn pages of the Code (readable items; a hand-in gives a gift listed in «Наследие»). 1–6: articles with Oddo's
// marginal notes; 7: the letter in a stranger's hand – the first clue to the traitor (it was in the lantern with Oddo).
// gift: [name ru, name en, desc ru, desc en, boosts on the heir]
const PAGES = [
  { n: 1, title: ['Страница Устава: пункт первый', 'Page of the Code: Article One'],
    text: ['I. Тень служит, пока верна. Верность – единственное, что я прошу у мёртвых.<br><br><i>На полях, мелко: «Повелитель сказал "прошу", а не "требую". Я спросил, не ошибка ли. Он сказал: не ошибка. Оставил». Ниже другой рукой, размашисто: «Оставил. – Д.»</i>',
           'I. A shadow serves while it is loyal. Loyalty is the only thing I ask of the dead.<br><br><i>In the margin, small: "The Sovereign said \'ask\', not \'demand\'. I asked if it was a mistake. He said: it is not. Kept it." Below, in another hand, sweeping: "Kept it. – D."</i>'],
    reply: ['*Оддо гладит страницу, как кошку.* Его рука. «Оставил». Он всегда подписывался одной буквой, как будто ему было жаль чернил.', '*Oddo strokes the page like a cat.* His hand. "Kept it." He always signed with one letter, as if he begrudged the ink.'],
    gift: ['Устав: верность', 'The Code: Loyalty', 'Пункт первый Устава: Повелитель получает Лидерство +1.', 'Article One of the Code: the Sovereign gains Leadership +1.', { Leadership: 1 }] },
  { n: 2, title: ['Страница Устава: пункт второй', 'Page of the Code: Article Two'],
    text: ['II. Тень не поднимает руки на беззащитного. Мы мертвы, но мы не звери.<br><br><i>На полях: «Сир Каэл спросил, считается ли беззащитным враг, уронивший меч. Повелитель ответил: да. Сир Каэл ответил: тогда я буду подбирать им мечи. Записываю дословно, потому что смешно»</i>',
           'II. A shadow does not raise its hand against the defenceless. We are dead, but we are not beasts.<br><br><i>In the margin: "Sir Kael asked whether an enemy who has dropped his sword counts as defenceless. The Sovereign said: yes. Sir Kael said: then I will hand them their swords back. Writing it down word for word, because it is funny."</i>'],
    reply: ['*Оддо фыркает.* Он ведь правда подбирал. Однажды подал меч разбойнику и сказал «держи крепче». Разбойник сбежал.', '*Oddo snorts.* He really did hand them back. Once he gave a bandit his sword and said "hold it tighter." The bandit ran.'],
    gift: ['Устав: милосердие', 'The Code: Mercy', 'Пункт второй Устава: Повелитель получает Телосложение +1.', 'Article Two of the Code: the Sovereign gains Constitution +1.', { Constitution: 1 }] },
  { n: 3, title: ['Страница Устава: пункт третий', 'Page of the Code: Article Three'],
    text: ['III. Тень, предавшая Повелителя, рассеивается навсегда. Клинок палача для того и выкован, чтобы рать не боялась своих.<br><br><i>На полях: «Повелитель диктовал этот пункт три дня. Каждое утро вычёркивал и писал заново. На четвёртый сказал: пусть будет. Надеюсь, никогда не понадобится»</i>',
           'III. A shadow that betrays the Sovereign is dispersed for ever. The executioner\'s blade was forged so that the host need not fear its own.<br><br><i>In the margin: "The Sovereign dictated this article for three days. Every morning he struck it out and wrote it again. On the fourth he said: let it be. I hope it is never needed."</i>'],
    reply: ['«Надеюсь, никогда не понадобится». *Оддо смотрит на свою же приписку.* Я был тогда моложе. Ну, относительно.', '"I hope it is never needed." *Oddo looks at his own note.* I was younger then. Relatively speaking.'],
    gift: ['Устав: палач', 'The Code: The Executioner', 'Пункт третий Устава: Повелитель получает шанс критического удара +5%.', 'Article Three of the Code: the Sovereign gains +5% critical chance.', { CriticalChance: 5 }] },
  { n: 4, title: ['Страница Устава: пункт четвёртый', 'Page of the Code: Article Four'],
    text: ['IV. Повелитель не держит тень, что просит покоя. Кто хочет уйти – уходит.<br><br><i>Пункт вписан позже остальных, другими чернилами. На полях ничего нет. Только пятно, будто на страницу что-то капнуло</i>',
           'IV. The Sovereign does not hold a shadow that asks for rest. Whoever wishes to go, goes.<br><br><i>The article was added later than the rest, in different ink. Nothing in the margin. Only a stain, as if something had dripped onto the page.</i>'],
    reply: ['*Оддо не шутит.* Это после Илны. Я записывал, а он стоял у окна. Пятно – это не чернила. Больше ничего не скажу.', '*Oddo does not joke.* This was after Ilna. I wrote, and he stood at the window. The stain is not ink. I will say nothing more.'],
    gift: ['Устав: покой', 'The Code: Rest', 'Пункт четвёртый Устава: Повелитель получает Память +1.', 'Article Four of the Code: the Sovereign gains Memory +1.', { Memory: 1 }] },
  { n: 5, title: ['Страница Устава: пункт пятый', 'Page of the Code: Article Five'],
    text: ['V. Войско, которое нельзя убить, должно быть войском, которого не нужно бояться живым. Если рать станет страхом для Иссара – пусть рассеется вся.<br><br><i>На полях: «Самый длинный пункт. Повелитель сказал: самый важный. Сир Каэл сказал: самый невыполнимый. Оба были правы»</i>',
           'V. An army that cannot be killed must be an army the living need not fear. If the host becomes a terror to Issar – let all of it disperse.<br><br><i>In the margin: "The longest article. The Sovereign said: the most important. Sir Kael said: the most impossible. Both were right."</i>'],
    reply: ['Вот этот пункт Семеро, по-моему, и не дочитали. *Оддо аккуратно расправляет загнутый угол.* Или дочитали – и не поверили.', 'This is the article the Seven never read to the end, I think. *Oddo carefully smooths a folded corner.* Or they read it – and did not believe it.'],
    gift: ['Устав: страх живых', 'The Code: The Fear of the Living', 'Пункт пятый Устава: Повелитель получает Инициативу +2.', 'Article Five of the Code: the Sovereign gains +2 Initiative.', { Initiative: 2 }] },
  { n: 6, title: ['Страница Устава: пункт шестой', 'Page of the Code: Article Six'],
    text: ['VI. Имя каждой тени записывается. Пока имя записано, тень не исчезла.<br><br><i>На полях: «Этого пункта нет в копиях. Повелитель велел вписать его только в подлинник. Сказал: это не для войска, это для тебя, Оддо. Чтобы ты знал, зачем пишешь»</i>',
           'VI. The name of every shadow is written down. While the name is written, the shadow is not gone.<br><br><i>In the margin: "This article is not in the copies. The Sovereign ordered it written only in the original. He said: this is not for the host, it is for you, Oddo. So you know why you write."</i>'],
    reply: ['*Оддо держит страницу двумя руками и долго молчит.* Я забыл этот пункт. Я забыл единственный пункт, написанный для меня. *Тихо.* Спасибо, наследник. Запишу вас. Аккуратно.', '*Oddo holds the page in both hands and is silent for a long time.* I forgot this article. I forgot the only article written for me. *Quietly.* Thank you, heir. I will write you down. Neatly.'],
    gift: ['Устав: имена', 'The Code: Names', 'Пункт шестой Устава: тени, которых вы ведёте, быстрее получают ранги (победа над элитой засчитывается дважды).', 'Article Six of the Code: your shadows rank up faster (a victory over an elite counts twice).', {}] },
  { n: 7, title: ['Страница, написанная чужой рукой', 'A page in a stranger\'s hand'],
    text: ['<i>Почерк не Оддо и не Даэрона: ровный, аккуратный, без единой помарки</i><br><br>Он придёт на перевал один, на рассвете третьего дня. Рать будет спать: я прикажу. Не трогайте Иссар. Заберите его.<br><br>– А.<br><br><i>Нижний край страницы оторван</i>',
           '<i>The hand is neither Oddo\'s nor Daeron\'s: even, neat, without a single blot.</i><br><br>He will come to the pass alone, at dawn on the third day. The host will be asleep: I will order it. Do not touch Issar. Take him.<br><br>– A.<br><br><i>The bottom edge of the page is torn off.</i>'],
    reply: ['*Оддо читает. Потом ещё раз. Улыбка медленно сползает с его лица.* Это не мой почерк. *Долгая пауза.* Я подшил это в Устав. Сам. Между первым пунктом и третьим. Я хранил это тысячу лет и ни разу не прочитал. *Он садится прямо на землю.* «А.». Кто такой «А.»?',
            '*Oddo reads. Then again. The smile slowly slides off his face.* This is not my hand. *A long pause.* I bound this into the Code. Myself. Between the first article and the third. I kept it for a thousand years and never once read it. *He sits down right on the ground.* "A." Who is "A."?'],
    gift: null },
];

const JOURNAL = {
  OBJECTIVES: {
    SM_Obj_FindLantern: ['Найдите магистра с фонарём: он бродит на берегу у форта.', 'Find the magister with the lantern: he wanders the shore by the fort.'],
    SM_Obj_FreeOddo: ['Отберите у брата Корвина фонарь с тенью летописца.', 'Take the lantern with the chronicler\'s shadow from Brother Korvin.'],
    SM_Obj_FindPages: ['Растите тени в ранге: ветеран (30 побед) или тень с именем (60) вспоминает вырванную страницу Устава, не больше двух в каждой новой земле.', 'Raise your shadows in rank: a veteran (30 victories) or a named shadow (60) remembers a torn page of the Code, no more than two in each new land.'],
    SM_Obj_BringPage: ['Отдайте страницу Оддо.', 'Give the page to Oddo.'],
  },
  QUESTS: [
    { id: 'SM_Lantern', title: ['Фонарь дозора', 'The Watch\'s Lantern'], states: [
      { id: 'SM_Lantern_Hint', objective: 'SM_Obj_FindLantern',
        text: ['Теневой торговец прислушался и сказал: «Слышите? Скрип пера. У форта, на берегу, бродит магистр с фонарём. В фонаре – один из наших».',
               'The shadow merchant listened and said: "Do you hear it? The scratch of a quill. A magister with a lantern wanders the shore by the fort. One of ours is inside."'] },
      { id: 'SM_Lantern_Met', objective: 'SM_Obj_FreeOddo',
        text: ['Брат Корвин, последний из Сумеречного дозора, держит в фонаре тень летописца Оддо. Отдавать её он не собирается: «обратного бланка не существует».',
               'Brother Korvin, the last of the Dusk Watch, keeps the shadow of Oddo the Chronicler in his lantern. He has no intention of giving it up: "there is no form for the reverse."'] },
      { id: 'SM_Lantern_Spared', objective: 'COMPLETION',
        text: ['Фонарь разбит, Оддо свободен. Я отпустил Корвина. Уходя, он предупредил: капитан Сол не станет разговаривать.',
               'The lantern is broken and Oddo is free. I let Korvin go. Leaving, he warned me: Captain Sol will not talk.'] },
      { id: 'SM_Lantern_Bound', objective: 'COMPLETION',
        text: ['Фонарь разбит, Оддо свободен. Тень брата Корвина теперь служит мне. Охотник на тени стал тенью.',
               'The lantern is broken and Oddo is free. Brother Korvin\'s shadow now serves me. The shadow hunter became a shadow.'] },
      { id: 'SM_Lantern_Executed', objective: 'COMPLETION',
        text: ['Фонарь разбит, Оддо свободен. Корвин принял смерть, как принимают отчёт: по форме. Сумеречного дозора больше нет.',
               'The lantern is broken and Oddo is free. Korvin accepted death the way one accepts a report: by the form. The Dusk Watch is no more.'] },
    ] },
    { id: 'SM_Pages', title: ['Вырванные страницы', 'The Torn Pages'], states: [
      { id: 'SM_Pages_Start', objective: 'SM_Obj_FindPages',
        text: ['Из Устава Безмолвной рати, подлинника Оддо, вырваны семь страниц. Искать их на земле бесполезно: страницы вспоминают мои тени, когда получают ранг (ветеран – 30 побед, тень с именем – 60). В каждой новой земле тени вспомнят не больше двух страниц, остальные – дальше по пути. Седьмая была в фонаре вместе с Оддо. Страницы необязательны, но каждая, отданная Оддо, – дар в «Наследии», а собранные открывают у теневого торговца остальное облачение реликвий, не только шлем и перчатки. Сколько найдено – знает Оддо.',
               'Seven pages have been torn from the Code of the Silent Host, Oddo\'s original. There is no use searching the ground for them: my shadows remember the pages when they gain a rank (veteran – 30 victories, named shadow – 60). In each new land the shadows recall no more than two pages, the rest lie further down the road. The seventh was in the lantern with Oddo. The pages are optional, but each one given to Oddo is a gift in the “Legacy”, and enough of them open the rest of the relic garb at the shadow merchant, not just helmet and gloves. Oddo knows how many are found.'] },
      { id: 'SM_Pages_Letter', objective: 'SM_Obj_FindPages',
        text: ['В фонаре вместе с Оддо была страница, написанная чужой рукой: письмо Семерым о том, где и когда будет Даэрон. Подпись – «А.». Оддо хранил его тысячу лет, не прочитав.',
               'In the lantern, along with Oddo, there was a page in a stranger\'s hand: a letter to the Seven saying where and when Daeron would be. Signed "A.". Oddo kept it for a thousand years without reading it.'] },
      { id: 'SM_Pages_Done', objective: 'COMPLETION',
        text: ['Все страницы Устава вернулись к Оддо. Он переписывает их начисто, а письмо «А.» держит отдельно, как улику.',
               'All the pages of the Code are back with Oddo. He is copying them out fair, and keeps the letter from "A." apart, like evidence.'] },
    ] },
  ],
};

// Hand-in lines in Oddo's dialog: one question + his reply per page (shown while the page is found and not given).
for (const p of PAGES) {
  ODDO.dialog.nodes['od_q_page_' + p.n] = { s: 1, check: [['SM_PageHave_' + p.n, true], ['SM_PageDone_' + p.n, false]], next: ['od_a_page_' + p.n],
    t: ['Вот страница: «' + p.title[0] + '».', 'Here is a page: "' + p.title[1] + '".'] };
  ODDO.dialog.nodes['od_a_page_' + p.n] = { s: 0, set: [['SM_PageGive_' + p.n, true]], next: 'HUB', t: p.reply };
}
// the leave line last in the hub
{ const leave = ODDO.dialog.nodes.od_leave; delete ODDO.dialog.nodes.od_leave; ODDO.dialog.nodes.od_leave = leave; }


// Loot of act 1 (user decision 2026-10-20, item 10): one keepsake of Brother Korvin per ending, a report of the Order on
// his magisters, and «echoes of a past life» – a rare trinket from an elite shadow at its binding. Readable items
// (build.js LORE_READ); Korvin's gear – tools/gengear.js (WPN_SM_KorvinStaff, ARM_SM_WatchLantern).
const LOOT = {
  korvinBook: { id: 'KorvinBook', icon: 'Item_BOOK_Book_D', title: ['Книга форм брата Корвина', 'Brother Korvin\'s Book of Forms'],
    text: [
      'КНИГА ФОРМ. ОТДЕЛ УЧЁТА СУМЕРЕЧНОГО ДОЗОРА. Брат Корвин, хранитель.<br><br>Форма семь-бэ. Изъятие тени. Изъято – 1. Возвращено – 0. Причина: «некому возвращать».<br><br>Форма двенадцать. Отчёт хранителя за год. Фонарь цел. Тень в фонаре разговаривает. Тень просит перо. Перо не выдано: не положено.<br><br>Форма двенадцать, на следующий год. Тень в фонаре разговаривает. Перо не выдано. Тень рассказала, как правильно пишется «хранитель». Исправлено.<br><br><i>Дальше почерк меняется – тот же, но старше.</i><br><br>Форма тридцать. Запрос капитану Сол о смене хранителя. Ответа нет. Запрос повторён. Ответа нет. Запрос повторён.<br><br>Форма без номера. Я больше не знаю, кому писать. Пишу тебе, Оддо, раз ты всё равно читаешь через стекло. Если однажды фонарь откроет тот, кто пришёл за тобой, – значит, капитан ошиблась, а я был прав, что не сжёг тебя. Пусть так. Хоть одна форма закроется.',
      'BOOK OF FORMS. RECORDS OFFICE OF THE DUSK WATCH. Brother Korvin, keeper.<br><br>Form seven-B. Seizure of a shadow. Seized – 1. Returned – 0. Reason: "nobody to return it to".<br><br>Form twelve. Keeper\'s report for the year. Lantern intact. The shadow in the lantern talks. The shadow asks for a quill. Quill not issued: not permitted.<br><br>Form twelve, the following year. The shadow in the lantern talks. Quill not issued. The shadow explained how "keeper" is spelled. Corrected.<br><br><i>Further on the hand changes – the same hand, but older.</i><br><br>Form thirty. Request to Captain Sol for a new keeper. No answer. Request repeated. No answer. Request repeated.<br><br>Form without a number. I no longer know whom to write to. I write to you, Oddo, since you read through the glass anyway. If one day the lantern is opened by one who came for you, then the captain was wrong and I was right not to burn you. So be it. At least one form will be closed.'] },
  orderReport: { id: 'OrderReport', icon: 'Item_BOOK_Letter_A', title: ['Донесение Божественного ордена', 'A Report of the Divine Order'],
    text: [
      '<i>Печать сорвана. Почерк торопливый.</i><br><br>Брату Корвину, лично.<br><br>Вам велено сдать фонарь в Арксе до конца сезона. Вы не ответили на четыре письма. Магистры, которых я посылаю, – не конвой, а напоминание.<br><br>Ещё. С Безымянного острова пришла весть: там видели женщину в доспехе дозора. Свет вокруг неё не гаснет даже ночью. Она спрашивает о вас. Если это та, о ком я думаю, – молитесь, чтобы она нашла вас раньше, чем тот, кого вы стережёте, найдёт её.<br><br><i>Подписи нет. Только оттиск: глаз, закрытый наполовину.</i>',
      '<i>The seal is broken. The hand is hurried.</i><br><br>To Brother Korvin, in person.<br><br>You were ordered to surrender the lantern in Arx before the season\'s end. You have not answered four letters. The magisters I send are not an escort but a reminder.<br><br>One more thing. Word came from the Nameless Isle: a woman in the armour of the Watch was seen there. The light around her does not go out even at night. She asks about you. If she is who I think she is, pray she finds you before the one you guard finds her.<br><br><i>No signature. Only an imprint: an eye, half closed.</i>'] },
  // An echo: a thing the shadow held in its last moment. Title the same, the text one of these.
  echoTitle: ['Эхо прошлой жизни', 'Echo of a Past Life'],
  echoes: [
    ['Пуговица от солдатского мундира. На обороте процарапано: «Вернусь к жатве». Жатва была давно.', 'A button from a soldier\'s coat. Scratched on the back: "Back by harvest." The harvest was long ago.'],
    ['Детская деревянная лошадка, обожжённая с одного бока. Тень держала её, как держат оружие.', 'A child\'s wooden horse, burnt on one side. The shadow held it the way one holds a weapon.'],
    ['Половина игральной кости. Вторую, наверное, унёс тот, с кем шла игра.', 'Half of a die. The other half was probably taken by whoever was playing.'],
    ['Кольцо из скрученной проволоки. Слишком мало для пальца того, кто его носил.', 'A ring of twisted wire. Too small for the finger of whoever wore it.'],
    ['Свёрнутая записка: «Если читаешь это – значит, я не успел. Корми собаку». Почерк неровный, писали на ходу.', 'A folded note: "If you are reading this, I did not make it. Feed the dog." The hand is uneven, written on the move.'],
    ['Медный жетон наёмника с выбитым номером. Номер стёрт пальцем почти до блеска – его часто трогали.', 'A mercenary\'s copper tag with a stamped number. The number is rubbed almost to a shine – it was touched often.'],
  ],
  echoChance: 10,      // % at the binding of an elite shadow
  reportChance: 35,    // % on each of Korvin\'s magisters
};

module.exports = { BARKS, KORVIN, ODDO, PAGES, JOURNAL, LOOT };
