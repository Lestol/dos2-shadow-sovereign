// Generates class gear: Weapon.txt, Armor.txt, Shield.txt, ItemProgressionVisuals.txt, ItemProgressionNames.txt.
//   node tools/gengear.js   (build.js runs it)
// Each item: [stats id, type, base entry, act, sales tier, value, visual root template, icon, name, description, boosts]
// Sales tier N: sold from the Monarch's level TIER_LEVEL[N] (MinLevel); "Act part" stays 1, a higher one hides the
// item from treasure generated below an unknown engine level (part 8 needed level > 4, part 14 > 13).
// Stats ids of released items never change (saves hold them); their tier, look and boosts may.
const fs = require('fs');
const path = require('path');
const DATA = path.resolve(__dirname, '..', 'src', 'Public', 'Stats', 'Generated', 'Data');

// Shared with build.js (treasure tables) and Lua (SM.TierLevel).
const TIER_LEVEL = { 1: 1, 2: 4, 3: 9, 4: 13 };

// The base entries ask for Intelligence/Strength/Finesse (scaled by level); the Monarch builds Memory and Constitution.
const REQUIREMENTS = 'Constitution 0';

// Shop price: the game multiplies the base Value by level and rarity (ours roll Divine). The old values (120–2800)
// came out 10–40x vanilla at the trader (bench_prices 2026-10-18: a tier-4 sword 61 448 gold, vanilla Divine 270–1650).
// The listed values keep their order; the base is their square root (tier 1 ~ vanilla, tier 4 ~ a vanilla Divine).
const gearValue = (v) => Math.max(10, Math.round(Math.sqrt(v)));  // /15 still left tier 4 at 3-5x vanilla

const STAFF_A = ['14ecb80a-152b-40e1-8603-49239a035b6d', 'Item_WPN_Humans_Staff_2H_A'];
const STAFF_B = ['1a1ce704-9398-4670-83d0-866a604b8401', 'Item_WPN_Elves_Staff_2H_B'];
const STAFF_C = ['30f84930-88f0-48dd-8ab7-1bb6fe0b7437', 'Item_WPN_Elves_Staff_2H_A'];
const LEATHER_BELT = ['05691bac-6fb3-4cb7-902e-c5231337db14', 'Item_ARM_Leather_Belt_A'];
const PLATE_BELT = ['092b9b0d-9b22-4176-a890-07c6f6b9e3f8', 'Item_ARM_Metal_Belt_A'];

const ITEMS = [
  // ===== Tier 1 (level 1): «Сумеречный странник» =====
  ['ARM_SM_ShadowHood', 'Armor', '_MageHelmet', 1, 1, 150, 'e72aa8b5-344b-419a-ae41-6f56d279dd4e', 'Item_EQ_Armor_Mage_Robe_Helmet_A', 'Капюшон тени',
    "Капюшон дозорного. Изнутри вышит девиз Сумеречного дозора: «Смотри во тьму, пока она не моргнёт».",
    { Summoning: 1, Initiative: 2 }],
  ['ARM_SM_DuskCoat', 'Armor', '_MageUpperBody', 1, 1, 160, '8f702276-a27f-421e-8f84-ce927c89fea9', 'Item_EQ_Armor_Mage_Upperbody_B', 'Куртка сумеречного странника',
    "Куртка Сумеречного дозора. На подкладке опись: «выдано – 1, возвращено – 0». Дозор так и не узнал, куда девались его люди.",
    { ConstitutionBoost: 1 }],
  ['ARM_SM_DuskGloves', 'Armor', '_MageGloves', 1, 1, 120, '38975d28-1198-4970-829f-b5c02b4f1f7d', 'Item_EQ_Armor_Mage_Arms_B', 'Перчатки сумеречного странника',
    "Перчатки дозорного. Пальцы протёрты там, где держат фонарь.",
    { MemoryBoost: 1 }],
  ['ARM_SM_DuskPants', 'Armor', '_MageLowerBody', 1, 1, 130, '0e62c379-f54b-4407-950f-5f16c06c0096', 'Item_EQ_Armor_Mage_Lowerbody_B', 'Штаны сумеречного странника',
    "Штаны дозорного, залатанные много раз. Одна заплата из чужого плаща – с гербом Божественного ордена.",
    { Initiative: 2 }],
  ['ARM_SM_DuskBoots', 'Armor', '_MageBoots', 1, 1, 120, 'a9086733-5b30-4a4d-8354-92ddfd538de5', 'Item_EQ_Armor_Mage_Legs_B', 'Сапоги сумеречного странника',
    "Сапоги дозорного. Дозор ходил тихо: тени слышат шаги раньше, чем живые.",
    { Movement: 50 }],
  ['WPN_SM_HunterStaff', 'Weapon', '_Staffs', 1, 1, 150, ...STAFF_A, 'Посох охотника на тени',
    "Посох из склада дозора, с меткой «изъято». Тьма в нём дремлет, будто ждёт того, кто её не боится.",
    { 'Damage Type': 'Physical', Summoning: 1, MemoryBoost: 1 }],
  ['WPN_SM_SerpentFang', 'Weapon', '_Daggers', 1, 1, 180, '2f7e5bf9-fd51-4747-8b20-9f1c9b5a2fd3', 'Item_WPN_Lizards_Dagger_1H_A', 'Клык болотного змея',
    "Клык змея с болот, где дозор хоронил тех, кого не смог удержать. Змеи там жирные.",
    { 'Damage Type': 'Poison', Summoning: 1, CriticalChance: 5 }],
  ['WPN_SM_DuskShield', 'Shield', '_Shields', 1, 1, 170, '75f01b32-1804-460a-806d-5b8209a8a47b', 'Item_WPN_Humans_Shield_A', 'Щит сумеречного странника',
    "Лёгкий щит дозора, обтянутый тёмной кожей. На ободе выцарапано: «Сол. Не отступать».",
    { Summoning: 1, Initiative: 1 }],
  ['WPN_SM_BoneShield', 'Shield', '_Shields', 1, 1, 160, '37457094-18dc-45c0-87ef-06fb8f408d67', 'Item_WPN_Dwarves_Shield_A', 'Костяной щит',
    "Окован костями тех, кого дозор поймал. Тени охотнее встают рядом с ним – они узнают своих.",
    { Summoning: 1, VitalityBoost: 5 }],
  ['WPN_SM_DuskBlade', 'Weapon', '_Swords', 1, 1, 170, '3e9b9eb5-b6c6-4f9b-9bd2-de84fec24a09', 'Item_WPN_Dwarves_Sword_1H_C', 'Клинок сумеречного дозора',
    "Простой клинок Сумеречного дозора – тех, кто стережёт границу тьмы. Теперь он по другую сторону границы.",
    { 'Damage Type': 'Physical', Summoning: 1, Initiative: 2 }],
  ['WPN_SM_DuskGreatsword', 'Weapon', '_TwoHandedSwords', 1, 1, 190, 'a59ac111-dfe9-4dcc-8ede-9ebd757b1bfc', 'Item_WPN_Common_Sword_2H_A1', 'Тяжёлый клинок сумерек',
    "Тяжёлый клинок дозора. Им рубили тени; он до сих пор вздрагивает, когда рядом встаёт ваша.",
    { 'Damage Type': 'Physical', Summoning: 1, ConstitutionBoost: 1 }],
  ['ARM_SM_HunterRing', 'Armor', '_Rings', 1, 1, 150, '0aac893a-378d-4784-84cd-cc8c6ed3ff1c', 'Item_LOOT_Ring_A_Silver_Blue', 'Кольцо странника',
    "Кольцо дозорного. Внутри ободка – имя, стёртое почти до гладкости.",
    { Summoning: 1, MemoryBoost: 1 }],
  ['ARM_SM_AwakenedAmulet', 'Armor', '_Amulets', 1, 1, 160, '37f38ca0-5322-4492-963c-8ce0a44716ea', 'Item_LOOT_Silver_Amulet_A', 'Амулет пробуждённого',
    "Теплеет, когда рядом сгущается тьма. Дозор носил его как предупреждение. Вам оно – приглашение.",
    { ConstitutionBoost: 1, Initiative: 1 }],
  ['ARM_SM_DuskBelt', 'Armor', '_Belts', 1, 1, 110, ...LEATHER_BELT, 'Пояс странника',
    "Пояс дозорного. На нём фонарный крюк, ключи от чужих клеток и пустая фляга.",
    { Leadership: 1 }],

  // ===== Tier 2 (level 4): «Алый рыцарь» =====
  ['ARM_SM_CrimsonHelm', 'Armor', '_HeavyHelmet', 1, 2, 450, '2a660a28-25c5-44bc-b31c-df9ab7de3e82', 'Item_EQ_Armor_Platemail_Helmet_B', 'Шлем алого рыцаря',
    "Шлем стражи Иссара. Под забралом горят алые глаза того, кто служит до конца.",
    { Summoning: 1, Initiative: 2 }],
  ['ARM_SM_CrimsonCuirass', 'Armor', '_HeavyUpperBody', 1, 2, 520, '1bf5d328-f4e8-40d8-bf1b-0577adb7cdbb', 'Item_EQ_Armor_Platemail_UpperBody_E', 'Кираса алого рыцаря',
    "Кираса стражи Иссара. На груди – вмятина от удара, которого её хозяин не должен был пережить. И не пережил.",
    { ConstitutionBoost: 1, Leadership: 1 }],
  ['ARM_SM_CrimsonGauntlets', 'Armor', '_HeavyGloves', 1, 2, 400, '6100deb9-451b-4f7c-89ab-b1dd39a4ebec', 'Item_EQ_Armor_Platemail_Arms_A', 'Латные рукавицы алого рыцаря',
    "Рукавицы стражи. Устав Иссара: подними меч врага, если он его уронил.",
    { MemoryBoost: 1, CriticalChance: 5 }],
  ['ARM_SM_CrimsonGreaves', 'Armor', '_HeavyLowerBody', 1, 2, 420, 'c7d42c37-1401-4df0-9a38-e053c35e67c2', 'Item_EQ_Armor_Platemail_Lowerbody_A', 'Набедренники алого рыцаря',
    "Ни шагу назад. Это не девиз – это клятва, которую стража давала у ворот.",
    { ConstitutionBoost: 1 }],
  ['ARM_SM_CrimsonSabatons', 'Armor', '_HeavyBoots', 1, 2, 400, 'f91a2518-7f51-4c92-96a9-17ef41c0928f', 'Item_EQ_Armor_Platemail_Legs_A', 'Сабатоны алого рыцаря',
    "Тяжёлая поступь стражи. Иссар слышал её каждую ночь и спал спокойно.",
    { Summoning: 1, Movement: 50 }],
  ['WPN_SM_CrimsonShield', 'Shield', '_Shields', 1, 2, 520, '60a82f10-ed3e-417f-b000-5b0a2099d129', 'Item_WPN_Humans_Paladin_Shield_A', 'Щит алого рыцаря',
    "Щит стражи Иссара. На внутренней стороне – детская зарубка: кто-то маленький учился держать его.",
    { Summoning: 1, ConstitutionBoost: 1, Blocking: 5 }],
  ['WPN_SM_WardenShield', 'Shield', '_Shields', 1, 2, 500, 'd3620dff-36af-4fc8-96ba-818ead1d4865', 'Item_WPN_Dwarves_Shield_B', 'Щит теневого стража',
    "Щит гнома-стража. Гномы не служили Иссару, но один встал у его ворот и не ушёл. Его тень служит вам до сих пор.",
    { Summoning: 1, ArmorBoost: 10, MagicArmorBoost: 10 }],
  ['WPN_SM_MonarchScepter', 'Weapon', '_Staffs', 1, 2, 500, ...STAFF_B, 'Скипетр Повелителя',
    "Скипетр, которым Повелитель отмечал цели. Навершие всегда холодное. Даёт навык «Метка Повелителя».",
    { 'Damage Type': 'Physical', Summoning: 1, MemoryBoost: 1, ConstitutionBoost: 1, Skills: 'Target_SM_MarkOfMonarch', RuneSlots: 1 }],
  ['WPN_SM_Armorbreaker', 'Weapon', '_Daggers', 1, 2, 480, '70f43374-543f-4c08-bc73-f739e223c10d', 'Item_WPN_Human_Normal_Mercygiver_A', 'Бронебой',
    "Узкий клинок стражи для одной работы: найти щель в броне. Иссар был мал – ему приходилось бить точно.",
    { 'Damage Type': 'Physical', Summoning: 1, CriticalChance: 10, AccuracyBoost: 5 }],
  ['WPN_SM_CrimsonSword', 'Weapon', '_Swords', 1, 2, 520, '374cf6c2-3606-49a9-875b-be0adf103807', 'Item_WPN_Human_Normal_BastardSword_A', 'Меч алого рыцаря',
    "Меч офицера стражи. Тени рядом с ним бьются яростнее – они помнят, за кем шли.",
    { 'Damage Type': 'Physical', Summoning: 1, Leadership: 1, ConstitutionBoost: 1 }],
  ['WPN_SM_ExecutionerSword', 'Weapon', '_TwoHandedSwords', 1, 2, 560, '16600f2c-3817-42e7-be9d-5804f8ac77c8', 'Item_WPN_Human_Normal_2H_Sword_A', 'Меч теневого палача',
    "Тяжёлый клинок, которым по Уставу рати казнили тени-предателей. Он помнит каждый удар – и ждёт ещё одного.",
    { 'Damage Type': 'Physical', Summoning: 1, ConstitutionBoost: 1, CriticalChance: 5 }],
  ['ARM_SM_CrimsonRing', 'Armor', '_Rings', 1, 2, 420, 'f6fd6b73-191d-4ba1-b844-cec875608fe3', 'Item_LOOT_Ring_C_Gold_Red', 'Кольцо алого рыцаря',
    "Алый камень пульсирует в такт сердцу, которого у хозяина давно нет.",
    { Summoning: 1, ConstitutionBoost: 1 }],
  ['ARM_SM_CrimsonMedallion', 'Armor', '_Amulets', 1, 2, 440, '8691db32-e103-4cc5-8470-c18a6df98650', 'Item_LOOT_Amulet_B_Gold', 'Медальон алого рыцаря',
    "Башня под полумесяцем – герб Иссара, павшего королевства, которому сир Каэл Орвен хранил верность до конца.",
    { MemoryBoost: 1, Initiative: 2 }],
  ['ARM_SM_CommanderBelt', 'Armor', '_Belts', 1, 2, 380, ...PLATE_BELT, 'Пояс командира',
    "Пояс полководца рати. Пряжка – две буквы, «Д.» и «А.»: так подписывали общие приказы. Вторую кто-то пытался соскоблить.",
    { Leadership: 1, ConstitutionBoost: 1 }],

  // ===== Tier 3 (level 9): «Король роя» (Leather look: Rogue/Shadowblade templates have no per-race visuals) =====
  ['ARM_SM_SwarmHelm', 'Armor', '_LightHelmet', 1, 3, 850, 'b33cfc65-c121-4804-b60b-6aa82517a46e', 'Item_EQ_Armor_Leather_A_Helmet_B', 'Хитиновый шлем роя',
    "Шлем из панциря Ксар-Вохта, Короля роя, что пожирал Источник сильнейших воинов. Внутри – следы зубов.",
    { Summoning: 1, Initiative: 3 }],
  ['ARM_SM_SwarmCarapace', 'Armor', '_LightUpperBody', 1, 3, 950, '90197584-35a2-4a18-9e5c-3804da9d969f', 'Item_EQ_Armor_Leather_UpperBody_D', 'Панцирь короля роя',
    "Панцирь Короля роя. Даэрон сразил его, но не всех его детей: где-то в нём ещё шевелится тепло.",
    { ConstitutionBoost: 2 }],
  ['ARM_SM_SwarmClaws', 'Armor', '_LightGloves', 1, 3, 800, 'fe0754e3-5f0b-409e-a856-31e646201ee4', 'Item_EQ_Armor_Leather_Arms_A', 'Когти короля роя',
    "Когти Ксар-Вохта. Пальцы сами сжимаются, когда рядом труп: для него мёртвые были пищей.",
    { MemoryBoost: 1, CriticalChance: 5, Summoning: 1 }],
  ['ARM_SM_SwarmLegguards', 'Armor', '_LightLowerBody', 1, 3, 820, '5d6862f9-6963-40bf-9acb-42ec7fb0e1a1', 'Item_EQ_Armor_Leather_LowerBody_A', 'Набедренники роя',
    "Сегменты панциря двигаются бесшумно. Рой не ходит – рой подкрадывается.",
    { ConstitutionBoost: 1, MemoryBoost: 1 }],
  ['ARM_SM_SwarmTreads', 'Armor', '_LightBoots', 1, 3, 800, '125974b5-0322-4167-bce5-264f251f9d5f', 'Item_EQ_Armor_Leather_Legs_A', 'Поступь роя',
    "Король роя настигал раньше, чем его замечали. Его выводок, говорят, до сих пор так делает.",
    { Movement: 100, Initiative: 2 }],
  ['WPN_SM_SwarmShield', 'Shield', '_Shields', 1, 3, 1050, '4192940d-c4bb-4893-aaf3-15641b30d04e', 'Item_WPN_Lizards_Shield_C', 'Панцирь короля роя',
    "Щит из панциря матки роя. Яд стекает с него, не причиняя вреда. Матки откладывают яйца там, где много мёртвых.",
    { Summoning: 2, PoisonResistance: 15 }],
  ['WPN_SM_ThornShield', 'Shield', '_Shields', 1, 3, 1000, '4d8339c7-590d-42b1-aac0-8714b36d6fd7', 'Item_WPN_Elves_Shield_B', 'Терновый щит охотника',
    "Эльфийский щит из живого дерева, почерневшего от тьмы. Эльфы прокляли его и выбросили. Тьма подобрала.",
    { Summoning: 2, Initiative: 2, DodgeBoost: 5 }],
  ['WPN_SM_FrostStaff', 'Weapon', '_Staffs', 1, 3, 1000, ...STAFF_C, 'Посох ледяного вождя',
    "Посох вождя ледяных эльфов. Он не воевал с Иссаром – просто оказался рядом, когда пришли Семеро. Его тень служит теперь вам.",
    { 'Damage Type': 'Physical', Summoning: 2, MemoryBoost: 2, DamageBoost: 15, RuneSlots: 1 }],
  ['WPN_SM_DemonDagger', 'Weapon', '_Daggers', 1, 3, 1100, 'b5010438-0270-4fa5-b3ce-4e5153d1fd3b', 'Item_WPN_Elves_Dagger_1H_A', 'Демонический кинжал',
    "Добыча из демонической крепости. Демоны торговали с роем: одни давали яд, другие – трупы.",
    { 'Damage Type': 'Physical', Summoning: 2, CriticalChance: 10, DamageBoost: 10 }],
  ['WPN_SM_SwarmSting', 'Weapon', '_Swords', 1, 3, 1050, 'f1a18280-56f9-4e99-b9c4-867a7c5770a9', 'Item_WPN_Elves_Sword_1H_B', 'Жало короля роя',
    "Клинок в шипах хитина. Рой чует его издалека – и до сих пор считает своим.",
    { 'Damage Type': 'Physical', Summoning: 2, ConstitutionBoost: 1, DamageBoost: 10, AccuracyBoost: 5 }],
  ['WPN_SM_DemonGreatsword', 'Weapon', '_TwoHandedSwords', 1, 3, 1150, '537a06a5-0619-4d57-b77d-b4c319eab3e6', 'Item_WPN_Dwarves_Sword_2H_A', 'Клинок демонической крепости',
    "Тяжёлая добыча из логова демонов. Тьма в нём голодна, как Ксар-Вохт в последний день.",
    { 'Damage Type': 'Physical', Summoning: 2, ConstitutionBoost: 2, CriticalChance: 10, DamageBoost: 10, RuneSlots: 1 }],
  ['ARM_SM_DemonAmulet', 'Armor', '_Amulets', 1, 3, 900, '16fd48bc-26e0-4884-bd59-680a48b625f1', 'Item_LOOT_MagicAmulet_Green', 'Демоническое ожерелье',
    "Трофей демонической крепости. Шепчет, что сила – это то, что ты съел. Даэрон не слушал. Рой послушал.",
    { Summoning: 1, MemoryBoost: 1, ConstitutionBoost: 1 }],
  ['ARM_SM_SwarmRing', 'Armor', '_Rings', 1, 3, 850, 'ecd56f0c-85ff-4faa-9f01-56fda3f83e83', 'Item_LOOT_Ring_D_Yellow', 'Перстень роя',
    "Янтарь, в котором застыл крик последней жертвы роя. Если прислушаться, она называет имя.",
    { Summoning: 1, Initiative: 3 }],
  ['ARM_SM_DevourerBelt', 'Armor', '_Belts', 1, 3, 780, ...LEATHER_BELT, 'Пояс Пожирателя',
    "Пояс Пожирателя. Чем больше съедено, тем туже затянут. Ксар-Вохт так и не затянул его до конца.",
    { ConstitutionBoost: 1, Leadership: 1 }],

  // ===== Tier 4 (level 13): «Повелитель Теней» =====
  ['ARM_SM_MonarchCrown', 'Armor', '_MageHelmet', 1, 4, 2000, '8b19add8-2cd8-4c20-b7e2-1d750a90c91c', 'Item_EQ_Armor_Mage_Helmet_C', 'Корона Повелителя Теней',
    "Корона Даэрона. Её не носят – ею правят. Семеро не взяли её: корона без тени ничего не стоит.",
    { Summoning: 2, ConstitutionBoost: 1, Initiative: 3 }],
  ['ARM_SM_MonarchCloak', 'Armor', '_MageUpperBody', 1, 4, 2100, '4e83a968-857a-4d08-9ca5-9a9fb239a6a4', 'Item_EQ_Armor_Mage_Upperbody_C', 'Плащ Повелителя Теней',
    "Плащ Первого Повелителя. Тьма льнёт к его складкам, словно узнаёт хозяина. Или наследника.",
    { Summoning: 1, MemoryBoost: 2, ConstitutionBoost: 2, RuneSlots: 1 }],
  ['ARM_SM_CommanderGloves', 'Armor', '_MageGloves', 1, 4, 1800, '384e3766-653d-4c4a-8ca5-0b9091a75fbc', 'Item_EQ_Armor_Mage_Arms_C', 'Перчатки полководца',
    "Перчатки полководца. Жест этих рук понимала вся рать. Даэрон носил левую, правую – тот, кому доверял больше всех.",
    { Summoning: 1, Leadership: 2, MemoryBoost: 1 }],
  ['ARM_SM_MonarchLegs', 'Armor', '_MageLowerBody', 1, 4, 1800, 'b27fe93e-cbd3-42c8-b5d9-f16afe6b974a', 'Item_EQ_Armor_Mage_Lowerbody_C', 'Поножи Повелителя',
    "Поножи Повелителя. Тяжёлая тьма, лёгкая как шёлк: Даэрон не любил стоять на месте.",
    { Summoning: 1, ConstitutionBoost: 1, MemoryBoost: 1 }],
  ['ARM_SM_ShadowStep', 'Armor', '_MageBoots', 1, 4, 1800, 'e1af285b-01d5-4887-998d-d5f18843ad31', 'Item_EQ_Armor_Mage_Legs_C', 'Поступь теней',
    "Шаги в этих сапогах не оставляют следов – только тени. Так Даэрон пришёл на перевал. Один. На рассвете.",
    { Summoning: 1, Movement: 100, Initiative: 2 }],
  ['WPN_SM_SovereignShield', 'Shield', '_Shields', 1, 4, 2600, 'dd21719f-0070-48c2-84fb-c5fe4198d800', 'Item_WPN_Humans_Blackring_Shield_A', 'Эгида Повелителя Теней',
    "Чёрный щит Даэрона, первого Повелителя. Безмолвная рать собиралась за ним, как за знаменем. В ту ночь у перевала щит был пуст.",
    { Summoning: 2, MemoryBoost: 1, Blocking: 10 }],
  ['WPN_SM_VoidShield', 'Shield', '_Shields', 1, 4, 2500, '3ed85068-706d-4efa-846e-1e4da45e8da7', 'Item_WPN_Humans_Blackring_Shield_B', 'Щит Пустоты',
    "В его чёрной глади отражается не лицо, а бездна. У тени нет Источника – бездне нечего в ней взять.",
    { Summoning: 2, ConstitutionBoost: 1, MagicArmorBoost: 15 }],
  ['WPN_SM_DragonStaff', 'Weapon', '_Staffs', 1, 4, 2500, ...STAFF_B, 'Посох драконьей ярости',
    "Посох из кости древнего дракона, что отказался служить и Семерым, и Вечным. Даёт навык «Теневой взрыв».",
    { 'Damage Type': 'Physical', Summoning: 2, MemoryBoost: 2, ConstitutionBoost: 2, DamageBoost: 25, Skills: 'Shout_SM_ShadowBurst', RuneSlots: 1 }],
  ['WPN_SM_DragonFang', 'Weapon', '_Daggers', 1, 4, 2400, 'f9774adb-c1e7-4577-9d96-0113783a1cd9', 'Item_WPN_Dwarves_Dagger_1H_D', 'Клык древнего дракона',
    "Клык дракона, перед которым пали целые армии. Рать не пала: ей было нечем.",
    { 'Damage Type': 'Physical', Summoning: 2, CriticalChance: 15, DamageBoost: 20, RuneSlots: 1 }],
  ['WPN_SM_FirstBlade', 'Weapon', '_Swords', 1, 4, 2600, '81c2251b-097f-43b7-8138-9a70a2716788', 'Item_WPN_Dwarves_Sword_1H_D', 'Клинок первого Повелителя',
    'Меч Даэрона, первого Повелителя Теней. Он узнаёт руку наследника: удар клинком с шансом 25% раскалывает броню врага (−20% физической брони и сопротивления на 2 хода). Даёт навык «Казнь Повелителя».',
    { 'Damage Type': 'Physical', Summoning: 2, Leadership: 1, ConstitutionBoost: 2, DamageBoost: 10, Skills: 'Target_SM_Execute', RuneSlots: 1 }],
  ['WPN_SM_AbyssRift', 'Weapon', '_TwoHandedSwords', 1, 4, 2800, '3220d68f-2651-4f88-b387-5bfa36514f3b', 'Item_WPN_Dwarves_Sword_2H_C', 'Разлом бездны',
    "Зазубренный клинок, похожий на трещину в мире. Таким был свет Семерых изнутри. Его удар раскалывает любую броню. Даёт навык «Раскол брони».",
    { 'Damage Type': 'Physical', Summoning: 2, ConstitutionBoost: 2, Leadership: 1, DamageBoost: 15, Skills: 'Target_SM_ArmorBreak', RuneSlots: 1 }],
  ['ARM_SM_MonarchRing', 'Armor', '_Rings', 1, 4, 2000, '0beccb48-8c11-4607-a4e7-6e44a6753b89', 'Item_LOOT_Ring_C_Copper_Orange', 'Перстень Повелителя Теней',
    "Перстень Первого Повелителя. Печать на нём оттиснута на каждом приказе рати – кроме одного.",
    { Summoning: 2, MemoryBoost: 2 }],
  ['ARM_SM_FirstEye', 'Armor', '_Amulets', 1, 4, 2200, '33f061a5-8fec-4a27-a9a2-86651e6fcfa4', 'Item_LOOT_EerieEye_Amulet_A', 'Око первого Повелителя',
    "Око Даэрона, что видело войну древних владык – и свет Семерых. Последнее, что оно видело, – не свет. Лицо.",
    { Summoning: 1, ConstitutionBoost: 2, Initiative: 3 }],
  ['ARM_SM_RulerBelt', 'Armor', '_Belts', 1, 4, 1800, ...PLATE_BELT, 'Пояс Повелителя теней',
    "Пояс Повелителя. Устав пункт V: войско, которое нельзя убить, не должно быть страшно живым.",
    { Leadership: 2, MemoryBoost: 1 }],
  // ===== Quest (tier 'Q': never sold, MinLevel 1 – a reward at any level; MinLevel 13 made the table give nothing below
  // 13, found 2026-10-18; ST_SM_<name> tables) =====
  ['WPN_SM_OddoQuill', 'Weapon', '_Daggers', 1, 'Q', 400, '70f43374-543f-4c08-bc73-f739e223c10d', 'Item_WPN_Human_Normal_Mercygiver_A', 'Перо летописца',
    "Тонкий стилет, заточенный как перо. Оддо уверяет, что пишет им. Оддо врёт: он им колет. На рукояти – чужие инициалы, стёртые почти до гладкости. Первая буква похожа на «А».",
    { 'Damage Type': 'Physical', CriticalChance: 10 }],
  // Brother Korvin's keepsakes (Act1.lua Outcome): spared – his lantern on a chain; executed – his staff.
  ['ARM_SM_WatchLantern', 'Armor', '_Amulets', 1, 'Q', 600, '37f38ca0-5322-4492-963c-8ce0a44716ea', 'Item_LOOT_Silver_Amulet_A', 'Фонарь дозора',
    'Разбитый фонарь Корвина на цепочке. Стекло треснуло, но огонёк внутри не гаснет – брат Корвин сказал, что он и не должен: «Смотри во тьму, пока она не моргнёт».',
    { Summoning: 1, Initiative: 2, ConstitutionBoost: 1 }],
  ['WPN_SM_KorvinStaff', 'Weapon', '_Staffs', 1, 'Q', 700, ...STAFF_A, 'Посох брата Корвина',
    'Посох магистра с крюком для фонаря на навершии. Крюк пуст. На древке – зарубки, по одной на год службы. Их четыреста восемь.',
    { 'Damage Type': 'Physical', Summoning: 1, Leadership: 1, MemoryBoost: 1 }],
  // Act 2 (Act2.lua): the Brood Mother's head grown into a crown – the heir's shadows heal on every kill (SM.CrownHeal).
  ['ARM_SM_ChitinCrown', 'Armor', '_LightHelmet', 1, 'Q', 1500, 'b33cfc65-c121-4804-b60b-6aa82517a46e', 'Item_EQ_Armor_Leather_A_Helmet_B', 'Хитиновый венец',
    'Голова Матки гнезда, сросшаяся в венец. Пока он на вас, тени Повелителя затягивают раны каждым убийством. Если прислушаться, внутри кто-то шепчет. Если прислушаться дольше – просит.',
    { Summoning: 1, Initiative: 2, ConstitutionBoost: 1 }],
  ['WPN_SM_KaelSword', 'Weapon', '_Swords', 1, 'Q', 2500, '374cf6c2-3606-49a9-875b-be0adf103807', 'Item_WPN_Human_Normal_BastardSword_A', 'Меч сира Каэла',
    'Меч командира стражи Иссара. Он стоял у ворот павшего королевства тысячу лет и теперь стоит рядом с вами. Даёт навык «Знамя Иссара».',
    { 'Damage Type': 'Physical', Summoning: 1, Leadership: 1, ConstitutionBoost: 2, DamageBoost: 15, CriticalChance: 5, Skills: 'Shout_SM_IssarBanner', RuneSlots: 1 }],
];

// Set bonuses (Lua: SetBonuses.lua). Monarch statuses SMSET_<KEY>_<n>; "shadow" ones go on every live shadow of the
// wearer. Lua-only effects: ARISE (+% extraction chance) and ARMY (+army limit) – read from SM.Sets in Generated.lua.
// aura: enemies within radius of the wearer get SMSET_<KEY>_<n>_AURA (SetBonuses.lua, every 2 s).
// onHit: hits by shadows that carry SMSET_<KEY>_<n>_S apply these statuses to the target (SetBonuses.lua, NRD_OnHit).
const SETS = [
  { key: 'DUSK', name: 'Сумеречный странник',
    pieces: ['ARM_SM_ShadowHood', 'ARM_SM_DuskCoat', 'ARM_SM_DuskGloves', 'ARM_SM_DuskPants', 'ARM_SM_DuskBoots'],
    bonus: {
      2: { text: '+1 Призывание', monarch: { Summoning: 1 } },
      3: { text: '+1 Память, +2 Инициатива', monarch: { Memory: 1, Initiative: 2 } },
      5: { text: '«Пробуждение»: шанс пленения тени +20%, тени наносят +10% урона; у врагов в 4 м −10% точности', arise: 20,
        shadow: { DamageBoost: 10 }, aura: { radius: 4, name: 'Ужас пробуждённого', text: 'Точность −10%.', boosts: { AccuracyBoost: -10 } } },
    } },
  { key: 'CRIMSON', name: 'Алый рыцарь',
    pieces: ['ARM_SM_CrimsonHelm', 'ARM_SM_CrimsonCuirass', 'ARM_SM_CrimsonGauntlets', 'ARM_SM_CrimsonGreaves', 'ARM_SM_CrimsonSabatons'],
    bonus: {
      2: { text: '+1 Лидерство', monarch: { Leadership: 1 } },
      3: { text: 'тени: физическая броня +20%', shadow: { ArmorBoost: 20 } },
      5: { text: '«Клятва рыцаря»: +1 тень в войске, тени наносят +15% урона, их удары с шансом 25% раскалывают броню врага', army: 1,
        shadow: { DamageBoost: 15 }, onHit: [{ status: 'SM_SHATTERED', chance: 25, seconds: 12 }] },
    } },
  { key: 'SWARM', name: 'Король роя',
    pieces: ['ARM_SM_SwarmHelm', 'ARM_SM_SwarmCarapace', 'ARM_SM_SwarmClaws', 'ARM_SM_SwarmLegguards', 'ARM_SM_SwarmTreads'],
    bonus: {
      2: { text: '+1 Призывание', monarch: { Summoning: 1 } },
      3: { text: 'тени: вампиризм +15%', shadow: { LifeSteal: 15 } },
      5: { text: '«Пожиратель»: тени наносят +20% урона и двигаются на 1 м дальше, их удары с шансом 30% отравляют и с шансом 30% вызывают кровотечение',
        shadow: { DamageBoost: 20, Movement: 100 }, onHit: [{ status: 'POISONED', chance: 30, seconds: 6 }, { status: 'BLEEDING', chance: 30, seconds: 6 }] },
    } },
  { key: 'SOVEREIGN', name: 'Повелитель Теней',
    pieces: ['ARM_SM_MonarchCrown', 'ARM_SM_MonarchCloak', 'ARM_SM_CommanderGloves', 'ARM_SM_MonarchLegs', 'ARM_SM_ShadowStep'],
    bonus: {
      2: { text: '+2 Память', monarch: { Memory: 2 } },
      3: { text: '+1 тень в войске', army: 1 },
      5: { text: '«Владыка тьмы»: +1 Призывание, тени наносят +25% урона и получают +20% здоровья; у врагов в 5 м −15% физического и −10% стихийного сопротивления',
        monarch: { Summoning: 1 }, shadow: { DamageBoost: 25, VitalityBoost: 20 },
        aura: { radius: 5, name: 'Гнёт тьмы', text: 'Физическое сопротивление −15%, сопротивление огню, воде, земле, воздуху и яду −10%.',
          boosts: { PhysicalResistance: -15, FireResistance: -10, WaterResistance: -10, EarthResistance: -10, AirResistance: -10, PoisonResistance: -10 } } },
    } },
];
// English texts (the Russian ones above stay the source). Item: [name, flavour]; set: name, bonus texts, aura.
const EN_ITEMS = {
  WPN_SM_DuskBlade: ['Dusk Watch Blade', "A plain blade of the Dusk Watch – those who guard the border of the dark. Now it is on the other side."],
  WPN_SM_DuskGreatsword: ['Heavy Dusk Greatsword', "A heavy Watch blade. It was made to cut shadows; it still flinches when yours rises nearby."],
  WPN_SM_SwarmSting: ['Sting of the Swarm King', "A blade studded with chitin thorns. The swarm smells it from afar – and still counts it as its own."],
  WPN_SM_DemonGreatsword: ['Greatsword of the Demon Keep', "Heavy spoils from a demons' lair. The dark in it is hungry, like Xar-Vokht on his last day."],
  ARM_SM_ShadowHood: ['Shadow Hood', "A watchman's hood. The Dusk Watch's motto is stitched inside: \"Stare into the dark until it blinks.\""],
  ARM_SM_DuskCoat: ['Duskwalker Coat', "A Dusk Watch coat. An inventory note on the lining: \"issued – 1, returned – 0.\" The Watch never learned where its people went."],
  ARM_SM_DuskGloves: ['Duskwalker Gloves', "A watchman's gloves. Worn through where the fingers hold a lantern."],
  ARM_SM_DuskPants: ['Duskwalker Trousers', "A watchman's trousers, patched many times. One patch is cut from someone else's cloak – it bears the crest of the Divine Order."],
  ARM_SM_DuskBoots: ['Duskwalker Boots', "A watchman's boots. The Watch walked softly: shadows hear footsteps before the living do."],
  WPN_SM_BoneShield: ['Bone Shield', "Bound with the bones of those the Watch caught. Shadows rise more willingly beside it – they know their own."],
  WPN_SM_WardenShield: ['Shadow Warden Shield', "A dwarven warden's shield. Dwarves did not serve Issar, but one stood at its gate and never left. His shadow serves you still."],
  WPN_SM_ThornShield: ["Hunter's Thorn Shield", "An elven shield of living wood blackened by the dark. The elves cursed it and threw it away. The dark picked it up."],
  WPN_SM_VoidShield: ['Void Shield', "Its black surface reflects not a face but the abyss. A shadow has no Source – the abyss has nothing to take from it."],
  WPN_SM_DuskShield: ['Duskwalker Shield', "A light Watch shield wrapped in dark leather. Scratched on the rim: \"Sol. Do not fall back.\""],
  WPN_SM_CrimsonShield: ['Crimson Knight Shield', "A shield of Issar's guard. A child's notch on the inside: someone small once learned to hold it."],
  WPN_SM_SwarmShield: ['Swarm King Carapace', "A shield from the shell of a swarm queen. Venom runs off it harmlessly. Queens lay their eggs where the dead are many."],
  WPN_SM_SovereignShield: ['Aegis of the Shadow Sovereign', "The black shield of Daeron, the First Sovereign. The Silent Host gathered behind it as behind a banner. That night at the pass, no one stood behind it."],
  WPN_SM_HunterStaff: ['Shadow Hunter Staff', "A staff from the Watch's stores, marked \"seized.\" The dark in it dozes, as if waiting for someone who does not fear it."],
  WPN_SM_SerpentFang: ['Marsh Serpent Fang', "A serpent's fang from the marshes where the Watch buried those it could not hold. The serpents there are fat."],
  ARM_SM_HunterRing: ["Wanderer's Ring", "A watchman's ring. Inside the band – a name worn almost smooth."],
  ARM_SM_AwakenedAmulet: ['Amulet of the Awakened', "It warms when the dark gathers near. The Watch wore it as a warning. For you, it is an invitation."],
  ARM_SM_DuskBelt: ["Wanderer's Belt", "A watchman's belt. A lantern hook, keys to other people's cells and an empty flask."],
  ARM_SM_CrimsonHelm: ['Crimson Knight Helm', "A helm of Issar's guard. Behind the visor burn the crimson eyes of one who serves to the end."],
  ARM_SM_CrimsonCuirass: ['Crimson Knight Cuirass', "A cuirass of Issar's guard. A dent over the heart from a blow its owner should not have survived. He did not."],
  ARM_SM_CrimsonGauntlets: ['Crimson Knight Gauntlets', "Gauntlets of the guard. Issar's rule: pick up your enemy's sword if he drops it."],
  ARM_SM_CrimsonGreaves: ['Crimson Knight Greaves', "Not one step back. Not a motto – an oath the guard swore at the gate."],
  ARM_SM_CrimsonSabatons: ['Crimson Knight Sabatons', "The heavy tread of the guard. Issar heard it every night and slept soundly."],
  WPN_SM_MonarchScepter: ["Sovereign's Sceptre", "The sceptre the Sovereign marked his targets with. Its pommel is always cold. Grants the skill “Sovereign's Mark”."],
  WPN_SM_Armorbreaker: ['Armourbreaker', "A narrow guard blade for one job: finding the gap in armour. Issar was small – it had to strike true."],
  WPN_SM_CrimsonSword: ['Crimson Knight Sword', "A guard officer's sword. Shadows fight harder beside it – they remember whom they followed."],
  WPN_SM_ExecutionerSword: ["Shadow Executioner's Greatsword","The heavy blade with which, by the Code of the host, traitor shadows were executed. It remembers every stroke – and waits for one more."],
  ARM_SM_CrimsonRing: ['Crimson Knight Ring', "The crimson stone beats in time with a heart its owner no longer has."],
  ARM_SM_CrimsonMedallion: ['Crimson Knight Medallion', "A tower beneath a crescent moon – the arms of Issar, the fallen kingdom Sir Kael Orven kept faith with to the end."],
  ARM_SM_CommanderBelt: ["Commander's Belt", "A belt of the host's commanders. Its buckle bears two letters, \"D.\" and \"A.\": joint orders were signed so. Someone tried to scrape the second away."],
  ARM_SM_SwarmHelm: ['Chitin Helm of the Swarm', "A helm from the shell of Xar-Vokht, the Swarm King, who devoured the Source of the strongest warriors. Inside – teeth marks."],
  ARM_SM_SwarmCarapace: ['Swarm King Carapace', "The Swarm King's carapace. Daeron slew him, but not all his children: somewhere inside, warmth still stirs."],
  ARM_SM_SwarmClaws: ['Swarm King Claws', "Xar-Vokht's claws. The fingers curl on their own near a corpse: to him the dead were food."],
  ARM_SM_SwarmLegguards: ['Swarm Legguards', "The shell segments move without a sound. A swarm does not walk – it creeps."],
  ARM_SM_SwarmTreads: ['Swarm Treads', "The Swarm King struck before he was seen. His brood, they say, still does."],
  WPN_SM_FrostStaff: ['Staff of the Frost Chieftain', "The staff of an ice-elf chieftain. He never fought Issar – he was simply near when the Seven came. His shadow serves you now."],
  WPN_SM_DemonDagger: ['Demonic Dagger', "Spoils of the demon fortress. Demons traded with the swarm: one gave venom, the other corpses."],
  ARM_SM_DemonAmulet: ['Demonic Necklace', "A trophy of the demon fortress. It whispers that strength is what you have eaten. Daeron did not listen. The swarm did."],
  ARM_SM_SwarmRing: ['Swarm Signet', "Amber holding the scream of the swarm's last victim. Listen closely and it speaks a name."],
  ARM_SM_DevourerBelt: ["Devourer's Belt", "The Devourer's belt. The more eaten, the tighter it cinches. Xar-Vokht never cinched it all the way."],
  ARM_SM_MonarchCrown: ['Crown of the Shadow Sovereign', "Daeron's crown. One does not wear it – one rules with it. The Seven did not take it: a crown without a shadow is worth nothing."],
  ARM_SM_MonarchCloak: ['Cloak of the Shadow Sovereign', "The First Sovereign's cloak. The dark clings to its folds, as if it knows its master. Or his heir."],
  ARM_SM_CommanderGloves: ["Warlord's Gloves", "A warlord's gloves. The whole host understood the gesture of these hands. Daeron wore the left; the right was worn by the one he trusted most."],
  ARM_SM_MonarchLegs: ["Sovereign's Legguards", "The Sovereign's greaves. Heavy dark, light as silk: Daeron never liked to stand still."],
  ARM_SM_ShadowStep: ['Shadowstep', "Steps in these boots leave no tracks – only shadows. So Daeron came to the pass. Alone. At dawn."],
  WPN_SM_DragonStaff: ['Staff of Draconic Fury', "A staff of the bone of an ancient dragon who refused to serve both the Seven and the Eternals. Grants the skill “Shadow Burst”."],
  WPN_SM_DragonFang: ['Fang of the Ancient Dragon', "The fang of a dragon before which whole armies fell. The host did not fall: it had nothing left to fall with."],
  ARM_SM_WatchLantern: ['The Watch\'s Lantern', 'Korvin\'s broken lantern on a chain. The glass is cracked, but the little flame inside does not go out – Brother Korvin said it is not supposed to: "Watch the dark until it blinks."'],
  ARM_SM_ChitinCrown: ['The Chitin Crown', "The Brood Mother's head grown into a crown. While you wear it, the Sovereign's shadows close their wounds with every kill. Listen closely and someone is whispering inside. Listen longer and they are begging."],
  WPN_SM_KorvinStaff: ['Brother Korvin\'s Staff', 'A magister\'s staff with a lantern hook on its head. The hook is empty. Notches on the shaft, one for each year of service. There are four hundred and eight.'],
  WPN_SM_OddoQuill: ['The Chronicler\'s Quill', "A thin stiletto sharpened like a quill. Oddo insists he writes with it. Oddo lies: he stabs with it. On the grip – someone else's initials, worn almost smooth. The first letter looks like an \"A\"."],
  WPN_SM_KaelSword: ['Sword of Sir Kael', "The sword of the captain of Issar's guard. It stood at the gate of the fallen kingdom for a thousand years, and now it stands beside you. Grants the skill “Banner of Issar”."],
  WPN_SM_FirstBlade: ['Blade of the First Sovereign', "The sword of Daeron, the first Shadow Sovereign. It knows the hand of its heir: a strike with the blade has a 25% chance to crack the enemy's armour (−20% physical armour and resistance for 2 turns). Grants the skill “Sovereign's Execution”."],
  WPN_SM_AbyssRift: ['Rift of the Abyss', "A jagged blade like a crack in the world. That is what the Seven's light looked like from inside. Its strike splits any armour. Grants the skill “Armour Break”."],
  ARM_SM_MonarchRing: ['Signet of the Shadow Sovereign', "The First Sovereign's signet. Its seal is pressed into every order of the host – but one."],
  ARM_SM_FirstEye: ['Eye of the First Sovereign', "Daeron's eye, which saw the war of the ancient lords – and the light of the Seven. The last thing it saw was not light. A face."],
  ARM_SM_RulerBelt: ["Shadow Sovereign's Belt", "The Sovereign's belt. The Code, article V: an army that cannot be killed must not be feared by the living."],
};
const EN_SETS = {
  DUSK: { name: 'Duskwalker', bonus: {
    2: '+1 Summoning', 3: '+1 Memory, +2 Initiative',
    5: '“Awakening”: shadow binding chance +20%, shadows deal +10% damage; enemies within 4m: −10% Accuracy' },
    aura: ['Dread of the Awakened', 'Accuracy −10%.'] },
  CRIMSON: { name: 'Crimson Knight', bonus: {
    2: '+1 Leadership', 3: 'shadows: Physical Armour +20%',
    5: '“Knight\'s Oath”: +1 shadow in the army, shadows deal +15% damage, their hits have a 25% chance to shatter the enemy\'s armour' } },
  SWARM: { name: 'Swarm King', bonus: {
    2: '+1 Summoning', 3: 'shadows: Lifesteal +15%',
    5: '“Devourer”: shadows deal +20% damage and move 1m further, their hits have a 30% chance to poison and a 30% chance to cause bleeding' } },
  SOVEREIGN: { name: 'Shadow Sovereign', bonus: {
    2: '+2 Memory', 3: '+1 shadow in the army',
    5: '“Lord of Darkness”: +1 Summoning, shadows deal +25% damage and gain +20% Vitality; enemies within 5m: −15% Physical and −10% elemental resistance' },
    aura: ['Weight of Darkness', 'Physical Resistance −15%, Fire, Water, Earth, Air and Poison Resistance −10%.'] },
};
const setTextEn = (s) => `“${EN_SETS[s.key].name}” set (5 pieces): ` +
  Object.keys(s.bonus).map((n) => `${n} – ${EN_SETS[s.key].bonus[n]}`).join('; ') + '.';

// Set statuses (genstatus.js, SetBonuses.lua): ONE visible status per set on the wearer and one on each shadow
// (user note 2026-10-23: three or four equal set icons in a row, texts said everything twice). SMSET_<KEY>_<c> holds
// the boosts of every bonus reached with c pieces worn (c = first bonus .. all pieces); only the one for the current
// count is kept. SMSET_<KEY>_<c>_S is the same for the shadows. The tooltip lists the status's own boosts by itself,
// so the description tells only what the engine does not show: Lua effects, the shadows' share on the wearer, hits,
// the aura and the next bonus.
const BONUS_TITLE = {
  DUSK: ['Пробуждение', 'Awakening'], CRIMSON: ['Клятва рыцаря', 'Knight\'s Oath'],
  SWARM: ['Пожиратель', 'Devourer'], SOVEREIGN: ['Владыка тьмы', 'Lord of Darkness'],
};
const STAT_TEXT = {  // [ru, en] for a boost value v
  Summoning: (v) => [`+${v} Призывание`, `+${v} Summoning`], Leadership: (v) => [`+${v} Лидерство`, `+${v} Leadership`],
  Memory: (v) => [`+${v} Память`, `+${v} Memory`], Initiative: (v) => [`+${v} Инициатива`, `+${v} Initiative`],
  DamageBoost: (v) => [`урон +${v}%`, `damage +${v}%`], ArmorBoost: (v) => [`физическая броня +${v}%`, `Physical Armour +${v}%`],
  LifeSteal: (v) => [`вампиризм +${v}%`, `Lifesteal +${v}%`], Movement: (v) => [`перемещение +${v / 100} м`, `movement +${v / 100} m`],
  VitalityBoost: (v) => [`здоровье +${v}%`, `Vitality +${v}%`],
};
const HIT_TEXT = { SM_SHATTERED: ['раскалывают броню врага', 'shatter the enemy\'s armour'], POISONED: ['отравляют', 'poison'],
  BLEEDING: ['вызывают кровотечение', 'cause bleeding'] };
const AURA_TEXT_EN = (s) => (EN_SETS[s.key].aura || [])[1];
const lcFirst = (t) => t[0].toLowerCase() + t.slice(1);
const ucFirst = (t) => t[0].toUpperCase() + t.slice(1);
const addBoosts = (into, b) => { for (const [k, v] of Object.entries(b || {})) into[k] = (into[k] || 0) + v; return into; };
const statList = (b, lang) => Object.entries(b).map(([k, v]) => {
  if (!STAT_TEXT[k]) throw new Error('set bonus: no text for ' + k);
  return STAT_TEXT[k](v)[lang];
});
// What a group of bonuses gives beyond the status's own boosts: [ru, en] sentence lists.
function bonusParts(s, tiers, withOwnStats, sep = ': ') {
  const parts = [[], []];
  const own = {}, shadow = {}, hits = [];
  let arise = 0, army = 0, aura = null;
  for (const n of tiers) {
    const b = s.bonus[n];
    addBoosts(own, b.monarch); addBoosts(shadow, b.shadow);
    arise += b.arise || 0; army += b.army || 0;
    if (b.onHit) hits.push(...b.onHit);
    if (b.aura) aura = b.aura;
  }
  for (const lang of [0, 1]) {
    const first = [];
    if (withOwnStats) first.push(...statList(own, lang));
    if (arise) first.push([`шанс пленения тени +${arise}%`, `shadow binding chance +${arise}%`][lang]);
    if (army) first.push([`+${army} тень в войске`, `+${army} shadow in the army`][lang]);
    if (first.length) parts[lang].push(ucFirst(first.join(', ')));
    const sh = statList(shadow, lang);
    if (hits.length) sh.push(hitPhrase(hits, lang));
    if (sh.length) parts[lang].push([`Тени`, `Shadows`][lang] + sep + sh.join(', '));
    if (aura) parts[lang].push([`Враги в ${aura.radius} м${sep}${lcFirst(aura.text).replace(/\.$/, '')}`,
      `Enemies within ${aura.radius}m${sep}${AURA_TEXT_EN(s).replace(/\.$/, '')}`][lang]);
  }
  return parts;
}
const SET_STATUSES = [];  // { id, name: [ru, en], desc: [ru, en], boosts }
const quote = (t, lang) => lang ? `“${t}”` : `«${t}»`;
const hitPhrase = (hits, lang, who = [`их удары `, `their hits `]) => who[lang] + hits.map((h, i) => [`с шансом ${h.chance}% ${HIT_TEXT[h.status][0]}`,
  `${i ? '' : 'have '}a ${h.chance}% chance to ${HIT_TEXT[h.status][1]}`][lang]).join([' и ', ' and '][lang]);
for (const s of SETS) {
  const tiers = Object.keys(s.bonus).map(Number).sort((a, b) => a - b);
  const all = s.pieces.length, es = EN_SETS[s.key], top = tiers[tiers.length - 1];
  for (let c = tiers[0]; c <= all; c++) {
    const reached = tiers.filter((n) => n <= c), next = tiers.find((n) => n > c);
    const own = {}, shadow = {}, hits = [];
    for (const n of reached) { addBoosts(own, s.bonus[n].monarch); addBoosts(shadow, s.bonus[n].shadow); if (s.bonus[n].onHit) hits.push(...s.bonus[n].onHit); }
    const now = bonusParts(s, reached, false), later = next && bonusParts(s, [next], true, ' – ');
    const desc = [0, 1].map((lang) => {
      let text = now[lang].map((p) => p + '.').join(' ');
      if (c >= top && text) text = quote(BONUS_TITLE[s.key][lang], lang) + (/^[^.]*:/.test(text) ? '. ' + text : ': ' + lcFirst(text));
      if (later) {
        const head = [`С ${next} вещами`, `With ${next} pieces`][lang] + (next === top ? ', ' + quote(BONUS_TITLE[s.key][lang], lang) : '');
        text += (text ? ' ' : '') + head + ': ' + later[lang].map(lcFirst).join('; ') + '.';
      }
      return text;
    });
    SET_STATUSES.push({ id: `SMSET_${s.key}_${c}`, boosts: own,
      name: [`Комплект «${s.name}»: ${c} из ${all}`, `“${es.name}” set: ${c} of ${all}`], desc });
    if (Object.keys(shadow).length || hits.length) {
      SET_STATUSES.push({ id: `SMSET_${s.key}_${c}_S`, boosts: shadow,
        name: [`Комплект хозяина «${s.name}»: ${c} из ${all}`, `Master's “${es.name}” set: ${c} of ${all}`],
        desc: [0, 1].map((lang) => ['Сила комплекта хозяина.', "The power of the master's set."][lang] + (hits.length ? ' ' + ucFirst(hitPhrase(hits, lang, ['удары тени ', "the shadow's hits "])) + '.' : '')) });
    }
  }
}

const SET_OF = {};
for (const s of SETS) for (const p of s.pieces) SET_OF[p] = s;
const setText = (s) => `Комплект «${s.name}» (5 частей): ` +
  Object.entries(s.bonus).map(([n, b]) => `${n} – ${b.text}`).join('; ') + '.';

let weapon = '', armor = '', shield = '', visuals = '', names = '';
const gear = { 1: [], 2: [], 3: [], 4: [] };
const QUEST = [];  // quest rewards: not in the shops (build.js: one table each, ST_SM_<name without WPN_SM_>)
// Items with an own 3D model (tools/weaponforge.js) use its root template instead of the vanilla look.
const OWN_MODEL = Object.fromEntries(Object.values(require('./weaponforge.js').MODELS).filter((m) => m.enabled).map((m) => [m.item, m.ourTemplate]));
for (const [id, type, base, act, tier, value, vanillaRoot, icon, name, desc, boosts] of ITEMS) {
  const rootgroup = OWN_MODEL[id] || vanillaRoot;
  const lines = [`new entry "${id}"`, `type "${type}"`, `using "${base}"`, `data "ItemGroup" "${id}"`, `data "Act part" "1"`,
    `data "MinLevel" "${TIER_LEVEL[tier] || 1}"`, `data "Value" "${gearValue(value)}"`, `data "Requirements" "${REQUIREMENTS}"`]
    .concat(Object.entries(boosts).map(([k, v]) => `data "${k}" "${v}"`));
  const block = lines.join('\n') + '\n\n';
  if (type === 'Weapon') weapon += block; else if (type === 'Shield') shield += block; else armor += block;
  visuals += `new itemgroup "${id}"\n\nadd levelgroup 0,0,"All"\nadd rootgroup "${rootgroup}",""\nadd namegroup "${id}","","${icon}"\n\n`;
  const full = SET_OF[id] ? `${desc} ${setText(SET_OF[id])}` : desc;
  names += `new namegroup "${id}"\nadd name "${name}","${full}"\n\n`;
  if (tier === 'Q') QUEST.push(id); else gear[tier].push(id);
}
// Character creation preview (src/Public/Stats/Generated/Equipment.txt → Class_ShadowSovereign_Preview): copies of
// the starting Duskwalker look WITHOUT boosts – the creation screen counted the real items' boosts into the points to
// distribute (user note 2026-10-15). SetBonuses.lua counts "<id>_Preview" for the set's look only.
const PREVIEW = ['ARM_SM_ShadowHood', 'ARM_SM_DuskCoat', 'ARM_SM_DuskGloves', 'ARM_SM_DuskPants', 'ARM_SM_DuskBoots', 'WPN_SM_HunterStaff'];
for (const [id, type, base, , , value, vanillaRoot, icon, name, desc] of ITEMS.filter((i) => PREVIEW.includes(i[0]))) {
  const pid = id + '_Preview';
  const block = [`new entry "${pid}"`, `type "${type}"`, `using "${base}"`, `data "ItemGroup" "${pid}"`, `data "Act part" "1"`,
    `data "MinLevel" "1"`, `data "Value" "${value}"`, `data "Requirements" "${REQUIREMENTS}"`].join('\n') + '\n\n';
  if (type === 'Weapon') weapon += block; else if (type === 'Shield') shield += block; else armor += block;
  visuals += `new itemgroup "${pid}"\n\nadd levelgroup 0,0,"All"\nadd rootgroup "${OWN_MODEL[id] || vanillaRoot}",""\nadd namegroup "${pid}","","${icon}"\n\n`;
  names += `new namegroup "${pid}"\nadd name "${name}","${desc}"\n\n`;
}
for (const s of SETS) for (const p of s.pieces) if (!ITEMS.some((i) => i[0] === p)) throw new Error(`set ${s.key}: no item ${p}`);
fs.writeFileSync(path.join(DATA, 'Weapon.txt'), weapon, 'utf8');
fs.writeFileSync(path.join(DATA, 'Armor.txt'), armor, 'utf8');
fs.writeFileSync(path.join(DATA, 'Shield.txt'), shield, 'utf8');
fs.writeFileSync(path.join(DATA, 'ItemProgressionVisuals.txt'), visuals, 'utf8');
fs.writeFileSync(path.join(DATA, 'ItemProgressionNames.txt'), names, 'utf8');
fs.writeFileSync(path.resolve(__dirname, '..', 'build_gear.json'), JSON.stringify(gear, null, 2));
console.log(`gear: ${ITEMS.length} items, ${SETS.length} sets`);
// Not enumerable: GEAR is iterated by tier.
Object.defineProperty(gear, 'TIER_LEVEL', { value: TIER_LEVEL });
Object.defineProperty(gear, 'SETS', { value: SETS });
Object.defineProperty(gear, 'SET_STATUSES', { value: SET_STATUSES });
Object.defineProperty(gear, 'QUEST', { value: QUEST });
// English strings for build.js, keyed like the Russian ones: item names/descriptions (build.js turns them into
// SMItem_<id>_Name/Desc) and the set bonus statuses (genstatus.js: SMSET_<KEY>_<n>[_S|_AURA]).
const EN = {};
for (const [id] of ITEMS) {
  const e = EN_ITEMS[id];
  if (!e) throw new Error('no English for ' + id);
  EN[`SMItem_${id}_Name`] = e[0];
  EN[`SMItem_${id}_Desc`] = SET_OF[id] ? `${e[1]} ${setTextEn(SET_OF[id])}` : e[1];
}
for (const id of PREVIEW) {
  EN[`SMItem_${id}_Preview_Name`] = EN_ITEMS[id][0];
  EN[`SMItem_${id}_Preview_Desc`] = EN_ITEMS[id][1];
}
for (const s of SETS) {
  const es = EN_SETS[s.key];
  for (const [n, b] of Object.entries(s.bonus)) {
    const id = `SMSET_${s.key}_${n}`;
    if (b.aura) { EN[id + '_AURA_DisplayName'] = es.aura[0]; EN[id + '_AURA_Description'] = es.aura[1]; }
  }
}
for (const st of SET_STATUSES) { EN[st.id + '_DisplayName'] = st.name[1]; EN[st.id + '_Description'] = st.desc[1]; }
Object.defineProperty(gear, 'EN', { value: EN });
module.exports = gear;
