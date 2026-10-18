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
    'Тьма под капюшоном смотрит на врагов вместе с вами.',
    { Summoning: 1, Initiative: 2 }],
  ['ARM_SM_DuskCoat', 'Armor', '_MageUpperBody', 1, 1, 160, '8f702276-a27f-421e-8f84-ce927c89fea9', 'Item_EQ_Armor_Mage_Upperbody_B', 'Куртка сумеречного странника',
    'Потёртая куртка того, кто только учится ходить во тьме.',
    { ConstitutionBoost: 1 }],
  ['ARM_SM_DuskGloves', 'Armor', '_MageGloves', 1, 1, 120, '38975d28-1198-4970-829f-b5c02b4f1f7d', 'Item_EQ_Armor_Mage_Arms_B', 'Перчатки сумеречного странника',
    'В них удобно держать и кинжал, и посох.',
    { MemoryBoost: 1 }],
  ['ARM_SM_DuskPants', 'Armor', '_MageLowerBody', 1, 1, 130, '0e62c379-f54b-4407-950f-5f16c06c0096', 'Item_EQ_Armor_Mage_Lowerbody_B', 'Штаны сумеречного странника',
    'Залатаны после каждой вылазки.',
    { Initiative: 2 }],
  ['ARM_SM_DuskBoots', 'Armor', '_MageBoots', 1, 1, 120, 'a9086733-5b30-4a4d-8354-92ddfd538de5', 'Item_EQ_Armor_Mage_Legs_B', 'Сапоги сумеречного странника',
    'Кто ходит в сумерках, учится бегать быстро.',
    { Movement: 50 }],
  ['WPN_SM_HunterStaff', 'Weapon', '_Staffs', 1, 1, 150, ...STAFF_A, 'Посох охотника на тени',
    'Простой посох, в котором уже дремлет тьма. С ним начинал будущий Повелитель.',
    { 'Damage Type': 'Physical', Summoning: 1, MemoryBoost: 1 }],
  ['WPN_SM_SerpentFang', 'Weapon', '_Daggers', 1, 1, 180, '2f7e5bf9-fd51-4747-8b20-9f1c9b5a2fd3', 'Item_WPN_Lizards_Dagger_1H_A', 'Клык болотного змея',
    'Ядовитый клык змея-стража. Первая добыча, что сделала странника сильнее.',
    { 'Damage Type': 'Poison', Summoning: 1, CriticalChance: 5 }],
  ['WPN_SM_DuskShield', 'Shield', '_Shields', 1, 1, 170, '75f01b32-1804-460a-806d-5b8209a8a47b', 'Item_WPN_Humans_Shield_A', 'Щит сумеречного странника',
    'Лёгкий щит, обтянутый тёмной кожей. Призывателю нужна свободная рука – и надёжная защита.',
    { Summoning: 1, Initiative: 1 }],
  ['WPN_SM_BoneShield', 'Shield', '_Shields', 1, 1, 160, '37457094-18dc-45c0-87ef-06fb8f408d67', 'Item_WPN_Dwarves_Shield_A', 'Костяной щит',
    'Окован костями павших. Тени охотнее встают рядом с ним.',
    { Summoning: 1, VitalityBoost: 5 }],
  ['WPN_SM_DuskBlade', 'Weapon', '_Swords', 1, 1, 170, '3e9b9eb5-b6c6-4f9b-9bd2-de84fec24a09', 'Item_WPN_Dwarves_Sword_1H_C', 'Клинок сумеречного дозора',
    'Простой клинок Сумеречного дозора – тех, кто стережёт границу тьмы.',
    { 'Damage Type': 'Physical', Summoning: 1, Initiative: 2 }],
  ['WPN_SM_DuskGreatsword', 'Weapon', '_TwoHandedSwords', 1, 1, 190, 'a59ac111-dfe9-4dcc-8ede-9ebd757b1bfc', 'Item_WPN_Common_Sword_2H_A1', 'Тяжёлый клинок сумерек',
    'Грубая сталь, но тени слушаются того, кто его поднял.',
    { 'Damage Type': 'Physical', Summoning: 1, ConstitutionBoost: 1 }],
  ['ARM_SM_HunterRing', 'Armor', '_Rings', 1, 1, 150, '0aac893a-378d-4784-84cd-cc8c6ed3ff1c', 'Item_LOOT_Ring_A_Silver_Blue', 'Кольцо странника',
    'Простое кольцо, в котором уже пробуждается сила.',
    { Summoning: 1, MemoryBoost: 1 }],
  ['ARM_SM_AwakenedAmulet', 'Armor', '_Amulets', 1, 1, 160, '37f38ca0-5322-4492-963c-8ce0a44716ea', 'Item_LOOT_Silver_Amulet_A', 'Амулет пробуждённого',
    'Теплеет, когда рядом сгущается тьма.',
    { ConstitutionBoost: 1, Initiative: 1 }],
  ['ARM_SM_DuskBelt', 'Armor', '_Belts', 1, 1, 110, ...LEATHER_BELT, 'Пояс странника',
    'На нём висят зелья, ключи и чужие трофеи.',
    { Leadership: 1 }],

  // ===== Tier 2 (level 4): «Алый рыцарь» =====
  ['ARM_SM_CrimsonHelm', 'Armor', '_HeavyHelmet', 1, 2, 450, '2a660a28-25c5-44bc-b31c-df9ab7de3e82', 'Item_EQ_Armor_Platemail_Helmet_B', 'Шлем алого рыцаря',
    'Под забралом горят красные глаза рыцаря, что служит до конца.',
    { Summoning: 1, Initiative: 2 }],
  ['ARM_SM_CrimsonCuirass', 'Armor', '_HeavyUpperBody', 1, 2, 520, '1bf5d328-f4e8-40d8-bf1b-0577adb7cdbb', 'Item_EQ_Armor_Platemail_UpperBody_E', 'Кираса алого рыцаря',
    'Броня командира-тени, выкованная из преданности.',
    { ConstitutionBoost: 1, Leadership: 1 }],
  ['ARM_SM_CrimsonGauntlets', 'Armor', '_HeavyGloves', 1, 2, 400, '6100deb9-451b-4f7c-89ab-b1dd39a4ebec', 'Item_EQ_Armor_Platemail_Arms_A', 'Латные рукавицы алого рыцаря',
    'Ими он держал меч, не зная усталости.',
    { MemoryBoost: 1, CriticalChance: 5 }],
  ['ARM_SM_CrimsonGreaves', 'Armor', '_HeavyLowerBody', 1, 2, 420, 'c7d42c37-1401-4df0-9a38-e053c35e67c2', 'Item_EQ_Armor_Platemail_Lowerbody_A', 'Набедренники алого рыцаря',
    'Ни шагу назад.',
    { ConstitutionBoost: 1 }],
  ['ARM_SM_CrimsonSabatons', 'Armor', '_HeavyBoots', 1, 2, 400, 'f91a2518-7f51-4c92-96a9-17ef41c0928f', 'Item_EQ_Armor_Platemail_Legs_A', 'Сабатоны алого рыцаря',
    'Тяжёлая поступь, от которой дрожит пол.',
    { Summoning: 1, Movement: 50 }],
  ['WPN_SM_CrimsonShield', 'Shield', '_Shields', 1, 2, 520, '60a82f10-ed3e-417f-b000-5b0a2099d129', 'Item_WPN_Humans_Paladin_Shield_A', 'Щит алого рыцаря',
    'Щит, за которым стояло целое войско. Теперь за ним стоит ваше.',
    { Summoning: 1, ConstitutionBoost: 1, Blocking: 5 }],
  ['WPN_SM_WardenShield', 'Shield', '_Shields', 1, 2, 500, 'd3620dff-36af-4fc8-96ba-818ead1d4865', 'Item_WPN_Dwarves_Shield_B', 'Щит теневого стража',
    'Тяжёлый щит гнома-стража, чья тень служит вам до сих пор.',
    { Summoning: 1, ArmorBoost: 10, MagicArmorBoost: 10 }],
  ['WPN_SM_MonarchScepter', 'Weapon', '_Staffs', 1, 2, 500, ...STAFF_B, 'Скипетр Повелителя',
    'Навершие скипетра всегда холодное. Даёт навык «Метка Повелителя».',
    { 'Damage Type': 'Physical', Summoning: 1, MemoryBoost: 1, ConstitutionBoost: 1, Skills: 'Target_SM_MarkOfMonarch', RuneSlots: 1 }],
  ['WPN_SM_Armorbreaker', 'Weapon', '_Daggers', 1, 2, 480, '70f43374-543f-4c08-bc73-f739e223c10d', 'Item_WPN_Human_Normal_Mercygiver_A', 'Бронебой',
    'Узкий клинок, что находит щель в любой броне.',
    { 'Damage Type': 'Physical', Summoning: 1, CriticalChance: 10, AccuracyBoost: 5 }],
  ['WPN_SM_CrimsonSword', 'Weapon', '_Swords', 1, 2, 520, '374cf6c2-3606-49a9-875b-be0adf103807', 'Item_WPN_Human_Normal_BastardSword_A', 'Меч алого рыцаря',
    'Клинок алого командира. Тени рядом с ним бьются яростнее.',
    { 'Damage Type': 'Physical', Summoning: 1, Leadership: 1, ConstitutionBoost: 1 }],
  ['WPN_SM_ExecutionerSword', 'Weapon', '_TwoHandedSwords', 1, 2, 560, '16600f2c-3817-42e7-be9d-5804f8ac77c8', 'Item_WPN_Human_Normal_2H_Sword_A', 'Меч теневого палача',
    'Тяжёлый клинок, которым по Уставу рати казнили тени-предателей. Он помнит каждый удар.',
    { 'Damage Type': 'Physical', Summoning: 1, ConstitutionBoost: 1, CriticalChance: 5 }],
  ['ARM_SM_CrimsonRing', 'Armor', '_Rings', 1, 2, 420, 'f6fd6b73-191d-4ba1-b844-cec875608fe3', 'Item_LOOT_Ring_C_Gold_Red', 'Кольцо алого рыцаря',
    'Алый камень пульсирует в такт с сердцем командира.',
    { Summoning: 1, ConstitutionBoost: 1 }],
  ['ARM_SM_CrimsonMedallion', 'Armor', '_Amulets', 1, 2, 440, '8691db32-e103-4cc5-8470-c18a6df98650', 'Item_LOOT_Amulet_B_Gold', 'Медальон алого рыцаря',
    'Башня под полумесяцем – герб Иссара, павшего королевства, которому сир Каэл Орвен хранил верность до конца.',
    { MemoryBoost: 1, Initiative: 2 }],
  ['ARM_SM_CommanderBelt', 'Armor', '_Belts', 1, 2, 380, ...PLATE_BELT, 'Пояс командира',
    'Пояс того, кто ведёт войско в бой.',
    { Leadership: 1, ConstitutionBoost: 1 }],

  // ===== Tier 3 (level 9): «Король роя» (Leather look: Rogue/Shadowblade templates have no per-race visuals) =====
  ['ARM_SM_SwarmHelm', 'Armor', '_LightHelmet', 1, 3, 850, 'b33cfc65-c121-4804-b60b-6aa82517a46e', 'Item_EQ_Armor_Leather_A_Helmet_B', 'Хитиновый шлем роя',
    'Панцирь Ксар-Вохта, Короля роя, что пожирал Источник сильнейших воинов.',
    { Summoning: 1, Initiative: 3 }],
  ['ARM_SM_SwarmCarapace', 'Armor', '_LightUpperBody', 1, 3, 950, '90197584-35a2-4a18-9e5c-3804da9d969f', 'Item_EQ_Armor_Leather_UpperBody_D', 'Панцирь короля роя',
    'Лёгкий, как тень, и крепкий, как скала.',
    { ConstitutionBoost: 2 }],
  ['ARM_SM_SwarmClaws', 'Armor', '_LightGloves', 1, 3, 800, 'fe0754e3-5f0b-409e-a856-31e646201ee4', 'Item_EQ_Armor_Leather_Arms_A', 'Когти короля роя',
    'Пальцы сами сжимаются, когда рядом добыча.',
    { MemoryBoost: 1, CriticalChance: 5, Summoning: 1 }],
  ['ARM_SM_SwarmLegguards', 'Armor', '_LightLowerBody', 1, 3, 820, '5d6862f9-6963-40bf-9acb-42ec7fb0e1a1', 'Item_EQ_Armor_Leather_LowerBody_A', 'Набедренники роя',
    'Сегменты панциря двигаются бесшумно.',
    { ConstitutionBoost: 1, MemoryBoost: 1 }],
  ['ARM_SM_SwarmTreads', 'Armor', '_LightBoots', 1, 3, 800, '125974b5-0322-4167-bce5-264f251f9d5f', 'Item_EQ_Armor_Leather_Legs_A', 'Поступь роя',
    'Король роя настигает раньше, чем его заметят.',
    { Movement: 100, Initiative: 2 }],
  ['WPN_SM_SwarmShield', 'Shield', '_Shields', 1, 3, 1050, '4192940d-c4bb-4893-aaf3-15641b30d04e', 'Item_WPN_Lizards_Shield_C', 'Панцирь короля роя',
    'Хитиновый щит из панциря матки роя. Яд стекает с него, не причиняя вреда.',
    { Summoning: 2, PoisonResistance: 15 }],
  ['WPN_SM_ThornShield', 'Shield', '_Shields', 1, 3, 1000, '4d8339c7-590d-42b1-aac0-8714b36d6fd7', 'Item_WPN_Elves_Shield_B', 'Терновый щит охотника',
    'Эльфийский щит из живого дерева, почерневшего от тьмы.',
    { Summoning: 2, Initiative: 2, DodgeBoost: 5 }],
  ['WPN_SM_FrostStaff', 'Weapon', '_Staffs', 1, 3, 1000, ...STAFF_C, 'Посох ледяного вождя',
    'Оружие предводителя ледяных эльфов. Его тень служит теперь вам.',
    { 'Damage Type': 'Physical', Summoning: 2, MemoryBoost: 2, DamageBoost: 15, RuneSlots: 1 }],
  ['WPN_SM_DemonDagger', 'Weapon', '_Daggers', 1, 3, 1100, 'b5010438-0270-4fa5-b3ce-4e5153d1fd3b', 'Item_WPN_Elves_Dagger_1H_A', 'Демонический кинжал',
    'Добыча из демонической крепости. Режет и сталь, и тень.',
    { 'Damage Type': 'Physical', Summoning: 2, CriticalChance: 10, DamageBoost: 10 }],
  ['WPN_SM_SwarmSting', 'Weapon', '_Swords', 1, 3, 1050, 'f1a18280-56f9-4e99-b9c4-867a7c5770a9', 'Item_WPN_Elves_Sword_1H_B', 'Жало короля роя',
    'Изогнутый клинок в шипах хитина. Рой чует его издалека.',
    { 'Damage Type': 'Physical', Summoning: 2, ConstitutionBoost: 1, DamageBoost: 10, AccuracyBoost: 5 }],
  ['WPN_SM_DemonGreatsword', 'Weapon', '_TwoHandedSwords', 1, 3, 1150, '537a06a5-0619-4d57-b77d-b4c319eab3e6', 'Item_WPN_Dwarves_Sword_2H_A', 'Клинок демонической крепости',
    'Тяжёлая добыча из логова демонов. Тьма в нём голодна.',
    { 'Damage Type': 'Physical', Summoning: 2, ConstitutionBoost: 2, CriticalChance: 10, DamageBoost: 10, RuneSlots: 1 }],
  ['ARM_SM_DemonAmulet', 'Armor', '_Amulets', 1, 3, 900, '16fd48bc-26e0-4884-bd59-680a48b625f1', 'Item_LOOT_MagicAmulet_Green', 'Демоническое ожерелье',
    'Трофей из демонической крепости. Шепчет о силе, что ждёт впереди.',
    { Summoning: 1, MemoryBoost: 1, ConstitutionBoost: 1 }],
  ['ARM_SM_SwarmRing', 'Armor', '_Rings', 1, 3, 850, 'ecd56f0c-85ff-4faa-9f01-56fda3f83e83', 'Item_LOOT_Ring_D_Yellow', 'Перстень роя',
    'Янтарь, в котором застыл крик последней жертвы.',
    { Summoning: 1, Initiative: 3 }],
  ['ARM_SM_DevourerBelt', 'Armor', '_Belts', 1, 3, 780, ...LEATHER_BELT, 'Пояс Пожирателя',
    'Чем больше съедено, тем туже затянут.',
    { ConstitutionBoost: 1, Leadership: 1 }],

  // ===== Tier 4 (level 13): «Повелитель Теней» =====
  ['ARM_SM_MonarchCrown', 'Armor', '_MageHelmet', 1, 4, 2000, '8b19add8-2cd8-4c20-b7e2-1d750a90c91c', 'Item_EQ_Armor_Mage_Helmet_C', 'Корона Повелителя Теней',
    'Её не носят – ею правят.',
    { Summoning: 2, ConstitutionBoost: 1, Initiative: 3 }],
  ['ARM_SM_MonarchCloak', 'Armor', '_MageUpperBody', 1, 4, 2100, '4e83a968-857a-4d08-9ca5-9a9fb239a6a4', 'Item_EQ_Armor_Mage_Upperbody_C', 'Плащ Повелителя Теней',
    'Тьма льнёт к его складкам, словно признаёт хозяина.',
    { Summoning: 1, MemoryBoost: 2, ConstitutionBoost: 2, RuneSlots: 1 }],
  ['ARM_SM_CommanderGloves', 'Armor', '_MageGloves', 1, 4, 1800, '384e3766-653d-4c4a-8ca5-0b9091a75fbc', 'Item_EQ_Armor_Mage_Arms_C', 'Перчатки полководца',
    'Жест этих перчаток понимает любая тень.',
    { Summoning: 1, Leadership: 2, MemoryBoost: 1 }],
  ['ARM_SM_MonarchLegs', 'Armor', '_MageLowerBody', 1, 4, 1800, 'b27fe93e-cbd3-42c8-b5d9-f16afe6b974a', 'Item_EQ_Armor_Mage_Lowerbody_C', 'Поножи Повелителя',
    'Тяжёлая тьма, лёгкая как шёлк.',
    { Summoning: 1, ConstitutionBoost: 1, MemoryBoost: 1 }],
  ['ARM_SM_ShadowStep', 'Armor', '_MageBoots', 1, 4, 1800, 'e1af285b-01d5-4887-998d-d5f18843ad31', 'Item_EQ_Armor_Mage_Legs_C', 'Поступь теней',
    'Шаги в этих сапогах не оставляют следов – только тени.',
    { Summoning: 1, Movement: 100, Initiative: 2 }],
  ['WPN_SM_SovereignShield', 'Shield', '_Shields', 1, 4, 2600, 'dd21719f-0070-48c2-84fb-c5fe4198d800', 'Item_WPN_Humans_Blackring_Shield_A', 'Эгида Повелителя Теней',
    'Чёрный щит Даэрона, первого Повелителя. Безмолвная рать собиралась за ним, как за знаменем.',
    { Summoning: 2, MemoryBoost: 1, Blocking: 10 }],
  ['WPN_SM_VoidShield', 'Shield', '_Shields', 1, 4, 2500, '3ed85068-706d-4efa-846e-1e4da45e8da7', 'Item_WPN_Humans_Blackring_Shield_B', 'Щит Пустоты',
    'В его чёрной глади отражается не лицо, а бездна.',
    { Summoning: 2, ConstitutionBoost: 1, MagicArmorBoost: 15 }],
  ['WPN_SM_DragonStaff', 'Weapon', '_Staffs', 1, 4, 2500, ...STAFF_B, 'Посох драконьей ярости',
    'Выкован из кости древнего дракона. Даёт навык «Теневой взрыв».',
    { 'Damage Type': 'Physical', Summoning: 2, MemoryBoost: 2, ConstitutionBoost: 2, DamageBoost: 25, Skills: 'Shout_SM_ShadowBurst', RuneSlots: 1 }],
  ['WPN_SM_DragonFang', 'Weapon', '_Daggers', 1, 4, 2400, 'f9774adb-c1e7-4577-9d96-0113783a1cd9', 'Item_WPN_Dwarves_Dagger_1H_D', 'Клык древнего дракона',
    'Клык дракона, перед которым пали целые армии.',
    { 'Damage Type': 'Physical', Summoning: 2, CriticalChance: 15, DamageBoost: 20, RuneSlots: 1 }],
  ['WPN_SM_FirstBlade', 'Weapon', '_Swords', 1, 4, 2600, '81c2251b-097f-43b7-8138-9a70a2716788', 'Item_WPN_Dwarves_Sword_1H_D', 'Клинок первого Повелителя',
    'Меч Даэрона, первого Повелителя Теней. Он узнаёт руку наследника: удар клинком с шансом 25% раскалывает броню врага (−20% физической брони и сопротивления на 2 хода). Даёт навык «Казнь Повелителя».',
    { 'Damage Type': 'Physical', Summoning: 2, Leadership: 1, ConstitutionBoost: 2, DamageBoost: 10, Skills: 'Target_SM_Execute', RuneSlots: 1 }],
  ['WPN_SM_AbyssRift', 'Weapon', '_TwoHandedSwords', 1, 4, 2800, '3220d68f-2651-4f88-b387-5bfa36514f3b', 'Item_WPN_Dwarves_Sword_2H_C', 'Разлом бездны',
    'Зазубренный клинок из самой глубокой тьмы. Его удар раскалывает любую броню. Даёт навык «Раскол брони».',
    { 'Damage Type': 'Physical', Summoning: 2, ConstitutionBoost: 2, Leadership: 1, DamageBoost: 15, Skills: 'Target_SM_ArmorBreak', RuneSlots: 1 }],
  ['ARM_SM_MonarchRing', 'Armor', '_Rings', 1, 4, 2000, '0beccb48-8c11-4607-a4e7-6e44a6753b89', 'Item_LOOT_Ring_C_Copper_Orange', 'Перстень Повелителя Теней',
    'Знак истинного правителя теней.',
    { Summoning: 2, MemoryBoost: 2 }],
  ['ARM_SM_FirstEye', 'Armor', '_Amulets', 1, 4, 2200, '33f061a5-8fec-4a27-a9a2-86651e6fcfa4', 'Item_LOOT_EerieEye_Amulet_A', 'Око первого Повелителя',
    'Взгляд Даэрона, что видел войну древних владык – и свет Семерых.',
    { Summoning: 1, ConstitutionBoost: 2, Initiative: 3 }],
  ['ARM_SM_RulerBelt', 'Armor', '_Belts', 1, 4, 1800, ...PLATE_BELT, 'Пояс Повелителя теней',
    'Знак власти над бесконечным войском.',
    { Leadership: 2, MemoryBoost: 1 }],
  // ===== Quest (tier 'Q': never sold, MinLevel 1 – a reward at any level; MinLevel 13 made the table give nothing below
  // 13, found 2026-10-18; ST_SM_<name> tables) =====
  ['WPN_SM_OddoQuill', 'Weapon', '_Daggers', 1, 'Q', 400, '70f43374-543f-4c08-bc73-f739e223c10d', 'Item_WPN_Human_Normal_Mercygiver_A', 'Перо летописца',
    'Тонкий стальной стилет, заточенный как перо. Оддо уверяет, что пишет им. Оддо врёт: он им колет.',
    { 'Damage Type': 'Physical', CriticalChance: 10 }],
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
  WPN_SM_DuskBlade: ['Dusk Watch Blade', 'A plain blade of the Dusk Watch – those who guard the border of the dark.'],
  WPN_SM_DuskGreatsword: ['Heavy Dusk Greatsword', 'Crude steel, yet the shadows obey whoever lifts it.'],
  WPN_SM_SwarmSting: ['Sting of the Swarm King', 'A curved blade studded with chitin thorns. The swarm senses it from afar.'],
  WPN_SM_DemonGreatsword: ['Greatsword of the Demon Keep', 'Heavy spoils from the demons\' lair. The darkness inside it is hungry.'],
  ARM_SM_ShadowHood: ['Shadow Hood', 'The darkness under the hood watches your enemies with you.'],
  ARM_SM_DuskCoat: ['Duskwalker Coat', 'The worn coat of one who is only learning to walk in the dark.'],
  ARM_SM_DuskGloves: ['Duskwalker Gloves', 'Good for holding a dagger and a staff alike.'],
  ARM_SM_DuskPants: ['Duskwalker Trousers', 'Patched after every foray.'],
  ARM_SM_DuskBoots: ['Duskwalker Boots', 'Those who walk at dusk learn to run fast.'],
  WPN_SM_BoneShield: ['Bone Shield', 'Bound with the bones of the fallen. Shadows rise more willingly beside it.'],
  WPN_SM_WardenShield: ['Shadow Warden Shield', 'The heavy shield of a dwarf warden whose shadow still serves you.'],
  WPN_SM_ThornShield: ["Hunter's Thorn Shield", 'An elven shield of living wood, blackened by darkness.'],
  WPN_SM_VoidShield: ['Void Shield', 'Its black surface reflects no face – only the abyss.'],
  WPN_SM_DuskShield: ['Duskwalker Shield', 'A light shield wrapped in dark leather. A summoner needs a free hand – and solid protection.'],
  WPN_SM_CrimsonShield: ['Crimson Knight Shield', 'A shield a whole army once stood behind. Now yours does.'],
  WPN_SM_SwarmShield: ['Swarm King Carapace', 'A chitin shield from the carapace of a swarm queen. Venom drips off it harmlessly.'],
  WPN_SM_SovereignShield: ['Aegis of the Shadow Sovereign', 'The black shield of Daeron, the first Sovereign. The Silent Host gathered behind it as behind a banner.'],
  WPN_SM_HunterStaff: ['Shadow Hunter Staff', 'A plain staff with darkness already slumbering inside. The future Sovereign began with it.'],
  WPN_SM_SerpentFang: ['Marsh Serpent Fang', 'The venomous fang of a guardian serpent. The first prize that made the wanderer stronger.'],
  ARM_SM_HunterRing: ["Wanderer's Ring", 'A simple ring in which power is already stirring.'],
  ARM_SM_AwakenedAmulet: ['Amulet of the Awakened', 'It grows warm when darkness gathers near.'],
  ARM_SM_DuskBelt: ["Wanderer's Belt", "Potions, keys and other people's trophies hang from it."],
  ARM_SM_CrimsonHelm: ['Crimson Knight Helm', 'Behind the visor burn the red eyes of a knight who serves to the end.'],
  ARM_SM_CrimsonCuirass: ['Crimson Knight Cuirass', 'The armour of a shadow commander, forged from loyalty.'],
  ARM_SM_CrimsonGauntlets: ['Crimson Knight Gauntlets', 'He held his sword in them and never tired.'],
  ARM_SM_CrimsonGreaves: ['Crimson Knight Greaves', 'Not a step back.'],
  ARM_SM_CrimsonSabatons: ['Crimson Knight Sabatons', 'A heavy tread that makes the floor tremble.'],
  WPN_SM_MonarchScepter: ["Sovereign's Sceptre", "The sceptre's pommel is always cold. Grants the skill “Sovereign's Mark”."],
  WPN_SM_Armorbreaker: ['Armourbreaker', 'A narrow blade that finds the gap in any armour.'],
  WPN_SM_CrimsonSword: ['Crimson Knight Sword', 'The blade of the crimson commander. Shadows near it fight more fiercely.'],
  WPN_SM_ExecutionerSword: ["Shadow Executioner's Greatsword",'A heavy blade with which, by the Code of the host, traitor shadows were executed. It remembers every blow.'],
  ARM_SM_CrimsonRing: ['Crimson Knight Ring', "The crimson stone beats in time with the commander's heart."],
  ARM_SM_CrimsonMedallion: ['Crimson Knight Medallion', 'A tower beneath a crescent moon – the crest of Issar, the fallen kingdom Sir Kael Orven stayed true to the end.'],
  ARM_SM_CommanderBelt: ["Commander's Belt", 'The belt of one who leads an army into battle.'],
  ARM_SM_SwarmHelm: ['Chitin Helm of the Swarm', 'The shell of Xar-Vokht, the Swarm King, who devoured the Source of the mightiest warriors.'],
  ARM_SM_SwarmCarapace: ['Swarm King Carapace', 'Light as a shadow, hard as rock.'],
  ARM_SM_SwarmClaws: ['Swarm King Claws', 'The fingers clench on their own when prey is near.'],
  ARM_SM_SwarmLegguards: ['Swarm Legguards', 'The plates of the carapace move without a sound.'],
  ARM_SM_SwarmTreads: ['Swarm Treads', 'The swarm king strikes before anyone sees him coming.'],
  WPN_SM_FrostStaff: ['Staff of the Frost Chieftain', 'The weapon of the ice elves\' leader. Its shadow now serves you.'],
  WPN_SM_DemonDagger: ['Demonic Dagger', 'Loot from a demonic fortress. It cuts steel and shadow alike.'],
  ARM_SM_DemonAmulet: ['Demonic Necklace', 'A trophy from a demonic fortress. It whispers of the power that lies ahead.'],
  ARM_SM_SwarmRing: ['Swarm Signet', 'Amber holding the last scream of the final victim.'],
  ARM_SM_DevourerBelt: ["Devourer's Belt", 'The more it has eaten, the tighter it is cinched.'],
  ARM_SM_MonarchCrown: ['Crown of the Shadow Sovereign', 'It is not worn – it is ruled with.'],
  ARM_SM_MonarchCloak: ['Cloak of the Shadow Sovereign', 'Darkness clings to its folds as if it knew its master.'],
  ARM_SM_CommanderGloves: ["Warlord's Gloves", 'Every shadow understands a gesture of these gloves.'],
  ARM_SM_MonarchLegs: ["Sovereign's Legguards", 'Heavy darkness, light as silk.'],
  ARM_SM_ShadowStep: ['Shadowstep', 'Steps in these boots leave no tracks – only shadows.'],
  WPN_SM_DragonStaff: ['Staff of Draconic Fury', 'Carved from the bone of an ancient dragon. Grants the skill “Shadow Burst”.'],
  WPN_SM_DragonFang: ['Fang of the Ancient Dragon', 'The fang of a dragon before whom whole armies fell.'],
  WPN_SM_OddoQuill: ['The Chronicler\'s Quill', 'A thin steel stiletto sharpened like a quill. Oddo insists he writes with it. Oddo lies: he stabs with it.'],
  WPN_SM_KaelSword: ['Sword of Sir Kael', "The sword of the captain of Issar's guard. It stood at the gate of the fallen kingdom for a thousand years, and now it stands beside you. Grants the skill “Banner of Issar”."],
  WPN_SM_FirstBlade: ['Blade of the First Sovereign', "The sword of Daeron, the first Shadow Sovereign. It knows the hand of its heir: a strike with the blade has a 25% chance to crack the enemy's armour (−20% physical armour and resistance for 2 turns). Grants the skill “Sovereign's Execution”."],
  WPN_SM_AbyssRift: ['Rift of the Abyss', 'A jagged blade from the deepest dark. Its blow cracks any armour. Grants the skill “Armour Break”.'],
  ARM_SM_MonarchRing: ['Signet of the Shadow Sovereign', 'The mark of the true ruler of shadows.'],
  ARM_SM_FirstEye: ['Eye of the First Sovereign', 'The gaze of Daeron, who saw the war of the ancient lords – and the light of the Seven.'],
  ARM_SM_RulerBelt: ["Shadow Sovereign's Belt", 'A sign of power over an endless army.'],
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
    const id = `SMSET_${s.key}_${n}`, title = `“${es.name}” set (${n})`, text = es.bonus[n];
    if (b.monarch || b.arise || b.army || b.aura) { EN[id + '_DisplayName'] = title; EN[id + '_Description'] = text[0].toUpperCase() + text.slice(1) + '.'; }
    if (b.shadow) { EN[id + '_S_DisplayName'] = title; EN[id + '_S_Description'] = `Power of the master's set: ${text}.`; }
    if (b.aura) { EN[id + '_AURA_DisplayName'] = es.aura[0]; EN[id + '_AURA_Description'] = es.aura[1]; }
  }
}
Object.defineProperty(gear, 'EN', { value: EN });
module.exports = gear;
