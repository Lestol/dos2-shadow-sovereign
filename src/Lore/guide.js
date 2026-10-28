// Player guides (readable books, build.js GUIDES): given once to every Sovereign (Guides.lua) and sold by every
// shadow merchant (Traders.lua). Texts: ['русский', 'english']; <br> is a line break, <br><br> a paragraph, <b>/<i> work.
// Each book is short sections (<b>HEADER</b><br>text), one section per page if the book must be split.
// Numbers are taken from the code (Shadows.lua, ShadowAI.lua, Ranks.lua, gengear.js, build.js BOOK_LIST) – change them
// together with the code. No story spoilers (Kael, Oddo, shards, endings).
const GUIDES = [
  { id: 'guide_army', title: ['Пленение и войско', 'Binding and the Host'],
    text: [
      '<i>Записки Безмолвной рати для нового Повелителя. Мёртвым спешить некуда, но и болтать незачем: читайте по разделу.</i>' +
      '<br><br><b>ПЛЕНЕНИЕ</b><br>«Пленение тени» бросают на труп. Тень врага не выше вас уровнем встаёт всегда. За каждый уровень сверх вашего она упирается сильнее: минус 20 к шансу из ста, но пять из ста остаются при любой разнице. Полный комплект «Сумеречный странник» добавляет ещё 20.' +
      '<br><br><b>ТРИ ПОПЫТКИ</b><br>Упрямая тень даёт три попытки, счёт виден над вашей головой. Третий провал – и она рассеивается: этот труп потерян навсегда. Не горюйте. Павших в Ривеллоне хватает.' +
      '<br><br><b>ЭЛИТА</b><br>Тень врага на два уровня выше вас или тень босса встаёт элитной: былая воля не растворилась в ней до конца. Элита сильнее прочих – и тяжелее, если Устав строг.' +
      '<br><br><b>ЗАПАС И ПОЛЕ</b><br>В войске держится до 16 теней. Встала семнадцатая – самая слабая уходит навсегда, авангард уходит последним. На поле стоит столько, сколько держит ваша воля: одна тень за каждый уровень Призывания и бонусы комплектов, не меньше одной и не больше десяти. Остальные ждут в запасе, в вашей тени.' +
      '<br><br><b>ТЕНЕВОЕ ВОЙСКО</b><br>«Теневое войско» поднимает тени из запаса: сначала авангард, затем сильнейшие. Отставших оно стягивает к вам. Павшая тень не умирает: она уходит в запас и встанет при следующем зове.' +
      '<br><br><b>ПОБЕДЫ</b><br>После 30 побед тень становится ветераном, после 60 вспоминает имя из прошлой жизни. Сильных войско зовёт раньше и держит дольше.' +
      '<br><br><b>СМОТР ВОЙСКА</b><br>Вне боя «Смотр войска» показывает весь строй, силу и победы каждой тени. Здесь тень призывают или возвращают в тень, ставят в авангард или изгоняют навсегда; можно призвать всех или отпустить всех. Первая строка задаёт, сколько теней держать на поле, если воля шире, чем нужно отряду.' +
      '<br><br><b>УСТАВ</b><br>Вторая строка смотра – Устав. <b>Вольный</b>: каждая тень занимает одно место. <b>Строгий</b>: элита весит два места, тень босса – три, лишние уходят в запас; вражеские боссы идут прямо к Повелителю; приёмы прошлой жизни тени берегут до вашего приказа. Посреди боя Устав не переписывают.',

      '<i>Notes of the Silent Host for a new Sovereign. The dead are in no hurry, but they waste no words either: read one section at a time.</i>' +
      '<br><br><b>BINDING</b><br>“Bind Shadow” is cast on a corpse. The shadow of a foe no higher in level than you always rises. Every level above yours makes it fight back harder: 20 less out of a hundred, though five in a hundred remain whatever the gap. The full Duskwalker set adds another 20.' +
      '<br><br><b>THREE TRIES</b><br>A stubborn shadow allows three tries; the count shows above your head. Fail the third and it scatters: that corpse is lost for good. Do not mourn it. Rivellon has no shortage of the fallen.' +
      '<br><br><b>ELITES</b><br>The shadow of a foe two levels above you, or of a boss, rises as an elite: its old will never fully dissolved. Elites are stronger than the rest, and heavier when the Code is strict.' +
      '<br><br><b>RESERVE AND FIELD</b><br>The host holds up to 16 shadows. When a seventeenth rises, the weakest leaves for good; the vanguard leaves last. On the field stand as many as your will can hold: one shadow per point of Summoning plus set bonuses, never fewer than one, never more than ten. The rest wait in reserve, in your shadow.' +
      '<br><br><b>SHADOW ARMY</b><br>“Shadow Army” raises shadows from the reserve: the vanguard first, then the strongest. It also pulls stragglers back to you. A fallen shadow does not die: it returns to the reserve and rises at the next call.' +
      '<br><br><b>VICTORIES</b><br>After 30 victories a shadow becomes a veteran; after 60 it remembers a name from its past life. The host calls the strong earlier and keeps them longer.' +
      '<br><br><b>MUSTER THE ARMY</b><br>Out of combat, “Muster the Army” shows the whole rank with each shadow\'s power and victories. Here you call a shadow or send it back, put it in the vanguard or banish it for good; you can also call or release them all. The first line sets how many shadows to keep on the field, if your will is wider than your party needs.' +
      '<br><br><b>THE CODE</b><br>The second line of the muster is the Code. <b>Lenient</b>: every shadow takes one place. <b>Strict</b>: an elite weighs two places, a boss\'s shadow three, and the excess falls back into reserve; enemy bosses come straight for the Sovereign; shadows save the moves of their past life for your order. The Code is not rewritten mid-battle.'] },

  { id: 'guide_orders', title: ['Приказы и тактика', 'Orders and Tactics'],
    text: [
      '<i>Записки Безмолвной рати, лист второй. Рать не ждёт слов. Но слышит их.</i>' +
      '<br><br><b>САМИ ПО СЕБЕ</b><br>Тени сражаются сами. В начале хода каждая делает главное дело своего рода, остальное доигрывает как умеет. Из огня и яда выходят, израненные отступают к некроманту или к вам, стрелки уходят от клинков и ищут высоту. Почти мёртвого врага добивают простым ударом.' +
      '<br><br><b>РОДЫ ТЕНЕЙ</b><br>Тень помнит тело. Человек встаёт Теневым воином и рубит достойную цель рядом. Эльф – Теневым охотником, стреляет в самую ценную. Гном – Теневым стражем: прикрывает вас и поднимает «Теневой оплот», когда свои стоят тесно. Ящер – Теневым чернокнижником, раскалывает броню самого крепкого врага. Нежить – Теневым некромантом, лечит раненых, вас первым. Зверь бросается на магов и лекарей, порождение Пустоты встаёт Теневым отродьем. Прочие – Теневые рыцари.' +
      '<br><br><b>ЦЕЛЬ ПОВЕЛИТЕЛЯ</b><br>Ваша цель – цель войска: кого вы ударили последним, того рать бьёт первым. «Метка Повелителя» и «Раскол брони» назначают цель и без удара. Метка на 3 хода открывает жертву физическому урону и мешает ей уклоняться. Раскол вскрывает броню.' +
      '<br><br><b>ПРИКАЗ ПО УСТАВУ</b><br>Под строгим Уставом тени не тратят приёмы прошлой жизни по своей воле. Метка или Раскол брони в этом раунде – это приказ: до начала вашего следующего хода войско бьёт всем, что помнит. Приёмы своего рода тени держат всегда.' +
      '<br><br><b>ПРИКАЗ ВОЙСКУ</b><br>«Приказ войску» меняет приказ по кругу. Атака – тени бьются как обычно. Защита – держатся рядом и бьют тех, кто подошёл к вам. Держать позицию – не сходят с места.' +
      '<br><br><b>КОМАНДЫ</b><br>«Возвращение» – все тени мгновенно у ваших ног. «Теневой перенос» – поменяйтесь местами с тенью до 30 м. «Жертва тени» – поглотите тень: 40% здоровья и 1 очко Истока, а тень остаётся в войске. «Вернуться в тень» – войско уходит в запас целиком.' +
      '<br><br><b>ТЕ, КТО ГОВОРИТ</b><br>Иные тени – не просто тени. Их нельзя изгнать, а в «Смотре войска» их можно взять под своё управление. Если тень заговорит с вами – ответьте.',

      '<i>Notes of the Silent Host, second leaf. The host does not wait for words. But it hears them.</i>' +
      '<br><br><b>ON THEIR OWN</b><br>Shadows fight on their own. At the start of its turn each does the main work of its kind and plays out the rest as it knows how. They step out of fire and poison, the badly wounded fall back to a necromancer or to you, archers step away from blades and seek high ground. A foe at death\'s door gets a plain blow.' +
      '<br><br><b>KINDS OF SHADOWS</b><br>A shadow remembers its body. A human rises as a Shadow Warrior and cuts down a worthy foe in reach. An elf, as a Shadow Hunter, shoots the most valuable one. A dwarf, as a Shadow Guardian, covers you and raises “Shadow Bulwark” when allies stand close. A lizard, as a Shadow Warlock, cracks the armour of the toughest foe. The undead, as Shadow Necromancers, heal the wounded, you first. A beast leaps at mages and healers; a Voidwoken rises as Shadow Spawn. All others are Shadow Knights.' +
      '<br><br><b>THE SOVEREIGN\'S TARGET</b><br>Your target is the host\'s target: whoever you struck last, the host strikes first. “Sovereign\'s Mark” and “Armour Break” name the target even without a blow. The Mark lays the victim open to physical damage for 3 turns and dulls its dodge. Armour Break splits its armour.' +
      '<br><br><b>ORDERS UNDER THE CODE</b><br>Under the Strict Code shadows do not spend the moves of their past life at will. A Mark or Armour Break this round is the order: until your next turn begins, the host strikes with all it remembers. The moves of their kind they always keep.' +
      '<br><br><b>ORDER THE ARMY</b><br>“Order the Army” cycles the order. Attack: shadows fight as usual. Defend: they stay close and strike whoever comes at you. Hold position: they do not move.' +
      '<br><br><b>COMMANDS</b><br>“Recall”: every shadow is at your feet at once. “Shadow Swap”: trade places with a shadow up to 30m away. “Shadow Sacrifice”: absorb a shadow for 40% health and 1 Source point; the shadow stays in the host. “Return to Shadow”: the whole host goes back into reserve.' +
      '<br><br><b>THOSE WHO SPEAK</b><br>Some shadows are more than shadows. They cannot be banished, and in “Muster the Army” you may take them under your own control. If a shadow speaks to you, answer it.'] },

  { id: 'guide_skills', title: ['Навыки и ломание брони', 'Skills and Breaking Armour'],
    text: [
      '<i>Записки Безмолвной рати, лист третий. Рать била так: сначала Повелитель, потом все.</i>' +
      '<br><br><b>ШКОЛА</b><br>Все навыки Повелителя – школа Призывания. Каждый уровень Призывания – ещё и одна тень на поле, так что очки не пропадают даром.' +
      '<br><br><b>ВОЙСКО</b><br>Зов и уход: «Пленение тени», «Теневое войско», «Возвращение», «Вернуться в тень», «Теневой перенос», «Жертва тени». Сила рати: Приказ: «В атаку!», «Теневое восстановление», «Царство теней», «Пробуждение войска».' +
      '<br><br><b>РАСКОЛ</b><br>Сам Повелитель бьёт тьмой, физическим уроном: «Сокрушающая длань», «Незримая длань», «Отбрасывание», «Теневой рывок», «Теневые когти», «Раскол брони», «Теневой взрыв», «Жажда убийства», «Казнь Повелителя», «Теневой обвал».' +
      '<br><br><b>ТЬМА</b><br>Покровы и проклятия: «Метка Повелителя», «Покров тени», «Теневая броня», «Вечная преданность», «Теневая завеса», «Затмение». Отдельно – «Зов теневого торговца»: лавка выходит из вашей тени, только вне боя.' +
      '<br><br><b>РАСКОЛОТАЯ БРОНЯ</b><br>Главный удар класса. Расколотая броня – минус 20% физической брони и 20% физического сопротивления. Её накладывают «Сокрушающая длань» (2 хода), «Раскол брони» (3 хода), «Теневой обвал», с шансом – «Теневой взрыв». Тени тоже: чернокнижник всегда, воин и рыцарь с шансом, а с полным «Алым рыцарем» – удар любой тени с шансом 25%.' +
      '<br><br><b>ПОРЯДОК</b><br>Расколите броню, отметьте цель – и спустите войско. «Казнь Повелителя» особенно страшна по расколотой цели. Под строгим Уставом Раскол брони ещё и отдаёт рати приказ.' +
      '<br><br><b>ГДЕ БРАТЬ КНИГИ</b><br>Книги навыков – переписанные свитки писцов рати. Их продают теневые торговцы. Новые ярусы открываются с ростом Повелителя: с 1, 4, 9 и 13 уровня, и открытые книги из лавки уже не уходят. Для заучивания нужно Призывание от 1 до 4, по ярусу.',

      '<i>Notes of the Silent Host, third leaf. The host struck like this: first the Sovereign, then everyone.</i>' +
      '<br><br><b>THE SCHOOL</b><br>Every skill of the Sovereign belongs to Summoning. Each point of Summoning is also one more shadow on the field, so no point is wasted.' +
      '<br><br><b>THE HOST</b><br>Calling and parting: “Bind Shadow”, “Shadow Army”, “Recall”, “Return to Shadow”, “Shadow Swap”, “Shadow Sacrifice”. The host\'s strength: Command: “Attack!”, “Shadow Mending”, “Realm of Shadows”, “Army Awakening”.' +
      '<br><br><b>THE SHATTERING</b><br>The Sovereign strikes with darkness, as physical damage: “Crushing Hand”, “Unseen Hand”, “Repulse”, “Shadow Rush”, “Shadow Claws”, “Armour Break”, “Shadow Burst”, “Killing Intent”, “Sovereign\'s Execution”, “Shadow Collapse”.' +
      '<br><br><b>THE DARK</b><br>Veils and curses: “Sovereign\'s Mark”, “Shadow Shroud”, “Shadow Armour”, “Eternal Devotion”, “Veil of Shadows”, “Eclipse”. On its own, “Call the Shadow Merchant”: the shop steps out of your shadow, out of combat only.' +
      '<br><br><b>SHATTERED ARMOUR</b><br>The class\'s main blow. Shattered Armour is 20% less physical armour and 20% less physical resistance. It comes from “Crushing Hand” (2 turns), “Armour Break” (3 turns), “Shadow Collapse”, and by chance “Shadow Burst”. Shadows bring it too: a warlock always, a warrior or knight by chance, and with the full Crimson Knight set any shadow\'s hit has a 25% chance.' +
      '<br><br><b>THE ORDER OF BLOWS</b><br>Shatter the armour, mark the target, then let the host loose. “Sovereign\'s Execution” is at its deadliest against shattered armour. Under the Strict Code, Armour Break also gives the host its order.' +
      '<br><br><b>WHERE TO FIND BOOKS</b><br>Skill books are copies of the scrolls kept by the host\'s scribes. Shadow merchants sell them. New tiers open as the Sovereign grows: from level 1, 4, 9 and 13, and a book once on the shelf stays there. Memorising one takes Summoning 1 to 4, by tier.'] },

  { id: 'guide_gear', title: ['Снаряжение и торговцы', 'Gear and Merchants'],
    text: [
      '<i>Записки Безмолвной рати, лист четвёртый. Обоз отстаёт от войска на тысячу лет. Но приходит.</i>' +
      '<br><br><b>ТЕНЕВЫЕ ТОРГОВЦЫ</b><br>Тени казначеев и обозных рати хранят сокровищницу Повелителя. Они ждут в форте Радость, на Побережье Жнеца, на Безымянном острове и в Арксе. «Зов теневого торговца» вызовет одного прямо из вашей тени. С каждым актом торговцу есть что рассказать – спрашивайте.' +
      '<br><br><b>ЧТО НА ПРИЛАВКЕ</b><br>Товар зависит от вашего уровня, не от торговца: новые ярусы с 1, 4, 9 и 13 уровня. Вещи – нынешнего яруса и прошлого, книги навыков копятся. Есть и летописи рати – их прибавляется с каждым актом.' +
      '<br><br><b>КОМПЛЕКТЫ</b><br>Четыре комплекта по 5 вещей, бонусы за 2, 3 и 5 надетых. Любое +1 к Призыванию – это ещё одна тень на поле.' +
      '<br><br><b>СУМЕРЕЧНЫЙ СТРАННИК</b> (ярус 1)<br>2 – +1 Призывание. 3 – +1 Память, +2 Инициатива. 5 – шанс пленения тени +20%, тени наносят +10% урона, у врагов в 4 м −10% точности.' +
      '<br><br><b>АЛЫЙ РЫЦАРЬ</b> (ярус 2)<br>2 – +1 Лидерство. 3 – тени: физическая броня +20%. 5 – +1 тень в войске, тени наносят +15% урона, их удары с шансом 25% раскалывают броню.' +
      '<br><br><b>КОРОЛЬ РОЯ</b> (ярус 3)<br>2 – +1 Призывание. 3 – тени: вампиризм +15%. 5 – тени наносят +20% урона и ходят на 1 м дальше, их удары травят и пускают кровь.' +
      '<br><br><b>ПОВЕЛИТЕЛЬ ТЕНЕЙ</b> (ярус 4)<br>2 – +2 Память. 3 – +1 тень в войске. 5 – +1 Призывание, тени наносят +25% урона и получают +20% здоровья, у врагов в 5 м слабеет сопротивление.' +
      '<br><br><b>РЕЛИКВИИ</b><br>Не всё лежит на прилавке. Комплекты, их оружие и украшения яруса торговцы зовут реликвиями рати: их не продают – их отдают тем, кто заслужил. Уровень открывает ярус, а реликвии открывают дела. Торговец намекнёт, чего ждёт, журнал запомнит.',

      '<i>Notes of the Silent Host, fourth leaf. The baggage train runs a thousand years behind the army. But it arrives.</i>' +
      '<br><br><b>SHADOW MERCHANTS</b><br>The shadows of the host\'s treasurers and quartermasters keep the Sovereign\'s treasury. They wait in Fort Joy, on the Reaper\'s Coast, on the Nameless Isle and in Arx. “Call the Shadow Merchant” brings one straight out of your shadow. With every act a merchant has more to tell, so ask.' +
      '<br><br><b>ON THE SHELF</b><br>The stock depends on your level, not the merchant\'s: new tiers open at level 1, 4, 9 and 13. Gear is of the current tier and the one before; skill books add up. There are chronicles of the host too, more with every act.' +
      '<br><br><b>SETS</b><br>Four sets of 5 pieces, with bonuses for 2, 3 and 5 worn. Every +1 Summoning is one more shadow on the field.' +
      '<br><br><b>DUSKWALKER</b> (tier 1)<br>2: +1 Summoning. 3: +1 Memory, +2 Initiative. 5: shadow binding chance +20%, shadows deal +10% damage, enemies within 4m lose 10% Accuracy.' +
      '<br><br><b>CRIMSON KNIGHT</b> (tier 2)<br>2: +1 Leadership. 3: shadows gain +20% Physical Armour. 5: +1 shadow in the army, shadows deal +15% damage, their hits have a 25% chance to shatter armour.' +
      '<br><br><b>SWARM KING</b> (tier 3)<br>2: +1 Summoning. 3: shadows gain +15% Lifesteal. 5: shadows deal +20% damage and move 1m further, their hits poison and draw blood.' +
      '<br><br><b>SHADOW SOVEREIGN</b> (tier 4)<br>2: +2 Memory. 3: +1 shadow in the army. 5: +1 Summoning, shadows deal +25% damage and gain +20% Vitality, enemies within 5m lose resistance.' +
      '<br><br><b>RELICS</b><br>Not everything lies on the shelf. The merchants call the sets, their weapons and the tier\'s trinkets relics of the host: they are not sold, they are given to those who have earned them. Level opens a tier; deeds open the relics. The merchant will hint at what it waits for, and your journal will remember.'] },
];
module.exports = { GUIDES };
