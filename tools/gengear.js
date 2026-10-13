// Generates class gear: Weapon.txt, Armor.txt, ItemProgressionVisuals.txt, ItemProgressionNames.txt.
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

const STAFF_A = ['14ecb80a-152b-40e1-8603-49239a035b6d', 'Item_WPN_Humans_Staff_2H_A'];
const STAFF_B = ['1a1ce704-9398-4670-83d0-866a604b8401', 'Item_WPN_Elves_Staff_2H_B'];
const STAFF_C = ['30f84930-88f0-48dd-8ab7-1bb6fe0b7437', 'Item_WPN_Elves_Staff_2H_A'];
const LEATHER_BELT = ['05691bac-6fb3-4cb7-902e-c5231337db14', 'Item_ARM_Leather_Belt_A'];
const PLATE_BELT = ['092b9b0d-9b22-4176-a890-07c6f6b9e3f8', 'Item_ARM_Metal_Belt_A'];

const ITEMS = [
  // ===== Tier 1 (level 1): «Охотник E-ранга» =====
  ['ARM_SM_ShadowHood', 'Armor', '_MageHelmet', 1, 1, 150, 'e72aa8b5-344b-419a-ae41-6f56d279dd4e', 'Item_EQ_Armor_Mage_Robe_Helmet_A', 'Капюшон тени',
    'Тьма под капюшоном смотрит на врагов вместе с вами.',
    { Summoning: 1, Initiative: 2 }],
  ['ARM_SM_HunterCoat', 'Armor', '_MageUpperBody', 1, 1, 160, '8f702276-a27f-421e-8f84-ce927c89fea9', 'Item_EQ_Armor_Mage_Upperbody_B', 'Куртка охотника E-ранга',
    'Потёртая куртка слабейшего из охотников. Пока что.',
    { ConstitutionBoost: 1 }],
  ['ARM_SM_HunterGloves', 'Armor', '_MageGloves', 1, 1, 120, '38975d28-1198-4970-829f-b5c02b4f1f7d', 'Item_EQ_Armor_Mage_Arms_B', 'Перчатки охотника E-ранга',
    'В них удобно держать и кинжал, и ключ от врат.',
    { MemoryBoost: 1 }],
  ['ARM_SM_HunterPants', 'Armor', '_MageLowerBody', 1, 1, 130, '0e62c379-f54b-4407-950f-5f16c06c0096', 'Item_EQ_Armor_Mage_Lowerbody_B', 'Штаны охотника E-ранга',
    'Залатаны после каждого подземелья.',
    { Initiative: 2 }],
  ['ARM_SM_HunterBoots', 'Armor', '_MageBoots', 1, 1, 120, 'a9086733-5b30-4a4d-8354-92ddfd538de5', 'Item_EQ_Armor_Mage_Legs_B', 'Сапоги охотника E-ранга',
    'Тот, кто выжил в двойном подземелье, бегает быстро.',
    { Movement: 50 }],
  ['WPN_SM_HunterStaff', 'Weapon', '_Staffs', 1, 1, 150, ...STAFF_A, 'Посох охотника на тени',
    'Простой посох, в котором уже дремлет тьма. С ним начинал будущий Монарх.',
    { 'Damage Type': 'Physical', Summoning: 1, MemoryBoost: 1 }],
  ['WPN_SM_KasakaFang', 'Weapon', '_Daggers', 1, 1, 180, '2f7e5bf9-fd51-4747-8b20-9f1c9b5a2fd3', 'Item_WPN_Lizards_Dagger_1H_A', 'Клык Касаки',
    'Ядовитый клык змея-стража. Первая добыча, что сделала охотника сильнее.',
    { 'Damage Type': 'Poison', Summoning: 1, CriticalChance: 5 }],
  ['ARM_SM_HunterRing', 'Armor', '_Rings', 1, 1, 150, '0aac893a-378d-4784-84cd-cc8c6ed3ff1c', 'Item_LOOT_Ring_A_Silver_Blue', 'Кольцо Охотника',
    'Простое кольцо охотника низшего ранга, в котором уже пробуждается сила.',
    { Summoning: 1, MemoryBoost: 1 }],
  ['ARM_SM_AwakenedAmulet', 'Armor', '_Amulets', 1, 1, 160, '37f38ca0-5322-4492-963c-8ce0a44716ea', 'Item_LOOT_Silver_Amulet_A', 'Амулет пробуждённого',
    'Теплеет, когда рядом открываются врата.',
    { ConstitutionBoost: 1, Initiative: 1 }],
  ['ARM_SM_HunterBelt', 'Armor', '_Belts', 1, 1, 110, ...LEATHER_BELT, 'Пояс охотника',
    'На нём висят зелья, ключи и чужие трофеи.',
    { Leadership: 1 }],

  // ===== Tier 2 (level 4): «Рыцарь Игрис» =====
  ['ARM_SM_IgrisHelm', 'Armor', '_HeavyHelmet', 1, 2, 450, '2a660a28-25c5-44bc-b31c-df9ab7de3e82', 'Item_EQ_Armor_Platemail_Helmet_B', 'Шлем Игриса',
    'Под забралом горят красные глаза рыцаря, что служит до конца.',
    { Summoning: 1, Initiative: 2 }],
  ['ARM_SM_IgrisCuirass', 'Armor', '_HeavyUpperBody', 1, 2, 520, '1bf5d328-f4e8-40d8-bf1b-0577adb7cdbb', 'Item_EQ_Armor_Platemail_UpperBody_E', 'Кираса Игриса',
    'Броня командира-тени, выкованная из преданности.',
    { ConstitutionBoost: 1, Leadership: 1 }],
  ['ARM_SM_IgrisGauntlets', 'Armor', '_HeavyGloves', 1, 2, 400, '6100deb9-451b-4f7c-89ab-b1dd39a4ebec', 'Item_EQ_Armor_Platemail_Arms_A', 'Латные рукавицы Игриса',
    'Ими он держал меч у трона, ожидая короля.',
    { MemoryBoost: 1, CriticalChance: 5 }],
  ['ARM_SM_IgrisGreaves', 'Armor', '_HeavyLowerBody', 1, 2, 420, 'c7d42c37-1401-4df0-9a38-e053c35e67c2', 'Item_EQ_Armor_Platemail_Lowerbody_A', 'Набедренники Игриса',
    'Ни шагу назад.',
    { ConstitutionBoost: 1 }],
  ['ARM_SM_IgrisSabatons', 'Armor', '_HeavyBoots', 1, 2, 400, 'f91a2518-7f51-4c92-96a9-17ef41c0928f', 'Item_EQ_Armor_Platemail_Legs_A', 'Сабатоны Игриса',
    'Тяжёлая поступь, от которой дрожит пол.',
    { Summoning: 1, Movement: 50 }],
  ['WPN_SM_MonarchScepter', 'Weapon', '_Staffs', 1, 2, 500, ...STAFF_B, 'Скипетр Монарха',
    'Навершие скипетра всегда холодное. Даёт навык «Метка Монарха».',
    { 'Damage Type': 'Physical', Summoning: 1, MemoryBoost: 1, ConstitutionBoost: 1, Skills: 'Target_SM_MarkOfMonarch', RuneSlots: 1 }],
  ['WPN_SM_KnightKiller', 'Weapon', '_Daggers', 1, 2, 480, '70f43374-543f-4c08-bc73-f739e223c10d', 'Item_WPN_Human_Normal_Mercygiver_A', 'Кинжал Убийцы рыцарей',
    'Узкий клинок, что находит щель в любой броне.',
    { 'Damage Type': 'Physical', Summoning: 1, CriticalChance: 10, AccuracyBoost: 5 }],
  ['WPN_SM_IgrisSword', 'Weapon', '_Swords', 1, 2, 520, '374cf6c2-3606-49a9-875b-be0adf103807', 'Item_WPN_Human_Normal_BastardSword_A', 'Меч Игриса',
    'Клинок Кровавого-красного командира. Тени рядом с ним бьются яростнее.',
    { 'Damage Type': 'Physical', Summoning: 1, Leadership: 1, ConstitutionBoost: 1 }],
  ['ARM_SM_RedKnightRing', 'Armor', '_Rings', 1, 2, 420, 'f6fd6b73-191d-4ba1-b844-cec875608fe3', 'Item_LOOT_Ring_C_Gold_Red', 'Кольцо Красного рыцаря',
    'Алый камень пульсирует в такт с сердцем командира.',
    { Summoning: 1, ConstitutionBoost: 1 }],
  ['ARM_SM_IgrisMedallion', 'Armor', '_Amulets', 1, 2, 440, '8691db32-e103-4cc5-8470-c18a6df98650', 'Item_LOOT_Amulet_B_Gold', 'Медальон Игриса',
    'Герб давно павшего королевства, которому рыцарь хранил верность.',
    { MemoryBoost: 1, Initiative: 2 }],
  ['ARM_SM_CommanderBelt', 'Armor', '_Belts', 1, 2, 380, ...PLATE_BELT, 'Пояс командира',
    'Пояс того, кто ведёт войско в бой.',
    { Leadership: 1, ConstitutionBoost: 1 }],

  // ===== Tier 3 (level 9): «Беру, Король муравьёв» (Leather look: Rogue/Shadowblade templates have no per-race visuals) =====
  ['ARM_SM_BeruHelm', 'Armor', '_LightHelmet', 1, 3, 850, 'b33cfc65-c121-4804-b60b-6aa82517a46e', 'Item_EQ_Armor_Leather_A_Helmet_B', 'Хитиновый шлем Беру',
    'Панцирь короля муравьёв, что пожирал охотников S-ранга.',
    { Summoning: 1, Initiative: 3 }],
  ['ARM_SM_BeruCarapace', 'Armor', '_LightUpperBody', 1, 3, 950, '90197584-35a2-4a18-9e5c-3804da9d969f', 'Item_EQ_Armor_Leather_UpperBody_D', 'Панцирь Беру',
    'Лёгкий, как тень, и крепкий, как камень острова Чеджу.',
    { ConstitutionBoost: 2 }],
  ['ARM_SM_BeruClaws', 'Armor', '_LightGloves', 1, 3, 800, 'fe0754e3-5f0b-409e-a856-31e646201ee4', 'Item_EQ_Armor_Leather_Arms_A', 'Когти Беру',
    'Пальцы сами сжимаются, когда рядом добыча.',
    { MemoryBoost: 1, CriticalChance: 5, Summoning: 1 }],
  ['ARM_SM_BeruLegguards', 'Armor', '_LightLowerBody', 1, 3, 820, '5d6862f9-6963-40bf-9acb-42ec7fb0e1a1', 'Item_EQ_Armor_Leather_LowerBody_A', 'Набедренники Беру',
    'Сегменты панциря двигаются бесшумно.',
    { ConstitutionBoost: 1, MemoryBoost: 1 }],
  ['ARM_SM_BeruTreads', 'Armor', '_LightBoots', 1, 3, 800, '125974b5-0322-4167-bce5-264f251f9d5f', 'Item_EQ_Armor_Leather_Legs_A', 'Поступь Беру',
    'Король муравьёв настигает раньше, чем его заметят.',
    { Movement: 100, Initiative: 2 }],
  ['WPN_SM_BarukaStaff', 'Weapon', '_Staffs', 1, 3, 1000, ...STAFF_C, 'Посох Баруки',
    'Оружие предводителя ледяных эльфов. Его тень служит теперь вам.',
    { 'Damage Type': 'Physical', Summoning: 2, MemoryBoost: 2, DamageBoost: 15, RuneSlots: 1 }],
  ['WPN_SM_DemonKingDagger', 'Weapon', '_Daggers', 1, 3, 1100, 'b5010438-0270-4fa5-b3ce-4e5153d1fd3b', 'Item_WPN_Elves_Dagger_1H_A', 'Кинжал Короля демонов',
    'Добыча из Замка демонов. Режет и сталь, и тень.',
    { 'Damage Type': 'Physical', Summoning: 2, CriticalChance: 10, DamageBoost: 10 }],
  ['ARM_SM_DemonKingAmulet', 'Armor', '_Amulets', 1, 3, 900, '16fd48bc-26e0-4884-bd59-680a48b625f1', 'Item_LOOT_MagicAmulet_Green', 'Ожерелье Короля демонов',
    'Трофей из Замка демонов. Шепчет о силе, что ждёт впереди.',
    { Summoning: 1, MemoryBoost: 1, ConstitutionBoost: 1 }],
  ['ARM_SM_BeruRing', 'Armor', '_Rings', 1, 3, 850, 'ecd56f0c-85ff-4faa-9f01-56fda3f83e83', 'Item_LOOT_Ring_D_Yellow', 'Перстень Беру',
    'Янтарь, в котором застыл крик последней жертвы.',
    { Summoning: 1, Initiative: 3 }],
  ['ARM_SM_DevourerBelt', 'Armor', '_Belts', 1, 3, 780, ...LEATHER_BELT, 'Пояс Пожирателя',
    'Чем больше съедено, тем туже затянут.',
    { ConstitutionBoost: 1, Leadership: 1 }],

  // ===== Tier 4 (level 13): «Монарх Теней» =====
  ['ARM_SM_MonarchCrown', 'Armor', '_MageHelmet', 1, 4, 2000, '8b19add8-2cd8-4c20-b7e2-1d750a90c91c', 'Item_EQ_Armor_Mage_Helmet_C', 'Корона Монарха Теней',
    'Её не носят — ею правят.',
    { Summoning: 2, ConstitutionBoost: 1, Initiative: 3 }],
  ['ARM_SM_MonarchCloak', 'Armor', '_MageUpperBody', 1, 4, 2100, '4e83a968-857a-4d08-9ca5-9a9fb239a6a4', 'Item_EQ_Armor_Mage_Upperbody_C', 'Плащ Монарха Теней',
    'Тьма льнёт к его складкам, словно признаёт хозяина.',
    { Summoning: 1, MemoryBoost: 2, ConstitutionBoost: 2, RuneSlots: 1 }],
  ['ARM_SM_CommanderGloves', 'Armor', '_MageGloves', 1, 4, 1800, '384e3766-653d-4c4a-8ca5-0b9091a75fbc', 'Item_EQ_Armor_Mage_Arms_C', 'Перчатки полководца',
    'Жест этих перчаток понимает любая тень.',
    { Summoning: 1, Leadership: 2, MemoryBoost: 1 }],
  ['ARM_SM_MonarchLegs', 'Armor', '_MageLowerBody', 1, 4, 1800, 'b27fe93e-cbd3-42c8-b5d9-f16afe6b974a', 'Item_EQ_Armor_Mage_Lowerbody_C', 'Поножи Монарха',
    'Тяжёлая тьма, лёгкая как шёлк.',
    { Summoning: 1, ConstitutionBoost: 1, MemoryBoost: 1 }],
  ['ARM_SM_ShadowStep', 'Armor', '_MageBoots', 1, 4, 1800, 'e1af285b-01d5-4887-998d-d5f18843ad31', 'Item_EQ_Armor_Mage_Legs_C', 'Поступь теней',
    'Шаги в этих сапогах не оставляют следов — только тени.',
    { Summoning: 1, Movement: 100, Initiative: 2 }],
  ['WPN_SM_KamishStaff', 'Weapon', '_Staffs', 1, 4, 2500, ...STAFF_B, 'Посох Гнева Камиша',
    'Выкован из кости дракона Камиша. Даёт навык «Теневой взрыв».',
    { 'Damage Type': 'Physical', Summoning: 2, MemoryBoost: 2, ConstitutionBoost: 2, DamageBoost: 25, Skills: 'Shout_SM_ShadowBurst', RuneSlots: 1 }],
  ['WPN_SM_KamishDagger', 'Weapon', '_Daggers', 1, 4, 2400, 'f9774adb-c1e7-4577-9d96-0113783a1cd9', 'Item_WPN_Dwarves_Dagger_1H_D', 'Кинжал Гнева Камиша',
    'Клык дракона, убившего пятерых охотников национального уровня.',
    { 'Damage Type': 'Physical', Summoning: 2, CriticalChance: 15, DamageBoost: 20, RuneSlots: 1 }],
  ['WPN_SM_AshbornBlade', 'Weapon', '_Swords', 1, 4, 2600, '81c2251b-097f-43b7-8138-9a70a2716788', 'Item_WPN_Dwarves_Sword_1H_D', 'Клинок Ашборна',
    'Меч первого Монарха Теней. Он узнаёт руку наследника.',
    { 'Damage Type': 'Physical', Summoning: 2, Leadership: 1, ConstitutionBoost: 2, RuneSlots: 1 }],
  ['ARM_SM_MonarchRing', 'Armor', '_Rings', 1, 4, 2000, '0beccb48-8c11-4607-a4e7-6e44a6753b89', 'Item_LOOT_Ring_C_Copper_Orange', 'Перстень Монарха Теней',
    'Знак истинного правителя теней.',
    { Summoning: 2, MemoryBoost: 2 }],
  ['ARM_SM_AshbornAmulet', 'Armor', '_Amulets', 1, 4, 2200, '33f061a5-8fec-4a27-a9a2-86651e6fcfa4', 'Item_LOOT_EerieEye_Amulet_A', 'Око Ашборна',
    'Взгляд того, кто видел войну Монархов и Правителей.',
    { Summoning: 1, ConstitutionBoost: 2, Initiative: 3 }],
  ['ARM_SM_RulerBelt', 'Armor', '_Belts', 1, 4, 1800, ...PLATE_BELT, 'Пояс Правителя теней',
    'Знак власти над бесконечным войском.',
    { Leadership: 2, MemoryBoost: 1 }],
];

// Set bonuses (Lua: SetBonuses.lua). Monarch statuses SMSET_<KEY>_<n>; "shadow" ones go on every live shadow of the
// wearer. Lua-only effects: ARISE (+% extraction chance) and ARMY (+army limit) — read from SM.Sets in Generated.lua.
// aura: the wearer's status gets AuraRadius/AuraEnemies -> enemies nearby get SMSET_<KEY>_<n>_AURA (engine aura).
// onHit: hits by shadows that carry SMSET_<KEY>_<n>_S apply these statuses to the target (SetBonuses.lua, NRD_OnHit).
const SETS = [
  { key: 'HUNTER', name: 'Охотник E-ранга',
    pieces: ['ARM_SM_ShadowHood', 'ARM_SM_HunterCoat', 'ARM_SM_HunterGloves', 'ARM_SM_HunterPants', 'ARM_SM_HunterBoots'],
    bonus: {
      2: { text: '+1 Призывание', monarch: { Summoning: 1 } },
      3: { text: '+1 Память, +2 Инициатива', monarch: { Memory: 1, Initiative: 2 } },
      5: { text: '«Пробуждение игрока»: шанс извлечения тени +20%, тени наносят +10% урона; враги в 4 м теряют 10% точности', arise: 20,
        shadow: { DamageBoost: 10 }, aura: { radius: 4, name: 'Ужас пробуждённого', text: 'Точность −10%.', boosts: { AccuracyBoost: -10 } } },
    } },
  { key: 'IGRIS', name: 'Рыцарь Игрис',
    pieces: ['ARM_SM_IgrisHelm', 'ARM_SM_IgrisCuirass', 'ARM_SM_IgrisGauntlets', 'ARM_SM_IgrisGreaves', 'ARM_SM_IgrisSabatons'],
    bonus: {
      2: { text: '+1 Лидерство', monarch: { Leadership: 1 } },
      3: { text: 'тени: физическая броня +20%', shadow: { ArmorBoost: 20 } },
      5: { text: '«Клятва рыцаря»: +1 тень в войске, тени наносят +15% урона, их удары с шансом 25% раскалывают броню врага', army: 1,
        shadow: { DamageBoost: 15 }, onHit: [{ status: 'SM_SHATTERED', chance: 25, seconds: 12 }] },
    } },
  { key: 'BERU', name: 'Беру, Король муравьёв',
    pieces: ['ARM_SM_BeruHelm', 'ARM_SM_BeruCarapace', 'ARM_SM_BeruClaws', 'ARM_SM_BeruLegguards', 'ARM_SM_BeruTreads'],
    bonus: {
      2: { text: '+1 Призывание', monarch: { Summoning: 1 } },
      3: { text: 'тени: вампиризм +15%', shadow: { LifeSteal: 15 } },
      5: { text: '«Пожиратель»: тени наносят +20% урона и двигаются на 1 м дальше, их удары с шансом 30% отравляют и с шансом 30% вызывают кровотечение',
        shadow: { DamageBoost: 20, Movement: 100 }, onHit: [{ status: 'POISONED', chance: 30, seconds: 6 }, { status: 'BLEEDING', chance: 30, seconds: 6 }] },
    } },
  { key: 'MONARCH', name: 'Монарх Теней',
    pieces: ['ARM_SM_MonarchCrown', 'ARM_SM_MonarchCloak', 'ARM_SM_CommanderGloves', 'ARM_SM_MonarchLegs', 'ARM_SM_ShadowStep'],
    bonus: {
      2: { text: '+2 Память', monarch: { Memory: 2 } },
      3: { text: '+1 тень в войске', army: 1 },
      5: { text: '«Правитель теней»: +1 Призывание, тени наносят +25% урона и получают +20% здоровья; враги в 5 м теряют 15% физического и 10% стихийного сопротивления',
        monarch: { Summoning: 1 }, shadow: { DamageBoost: 25, VitalityBoost: 20 },
        aura: { radius: 5, name: 'Гнёт тьмы', text: 'Физическое сопротивление −15%, сопротивление огню, воде, земле, воздуху и яду −10%.',
          boosts: { PhysicalResistance: -15, FireResistance: -10, WaterResistance: -10, EarthResistance: -10, AirResistance: -10, PoisonResistance: -10 } } },
    } },
];
const SET_OF = {};
for (const s of SETS) for (const p of s.pieces) SET_OF[p] = s;
const setText = (s) => `Комплект «${s.name}» (5 частей): ` +
  Object.entries(s.bonus).map(([n, b]) => `${n} — ${b.text}`).join('; ') + '.';

let weapon = '', armor = '', visuals = '', names = '';
const gear = { 1: [], 2: [], 3: [], 4: [] };
for (const [id, type, base, act, tier, value, rootgroup, icon, name, desc, boosts] of ITEMS) {
  const lines = [`new entry "${id}"`, `type "${type}"`, `using "${base}"`, `data "ItemGroup" "${id}"`, `data "Act part" "1"`,
    `data "MinLevel" "${TIER_LEVEL[tier]}"`, `data "Value" "${value}"`, `data "Requirements" "${REQUIREMENTS}"`]
    .concat(Object.entries(boosts).map(([k, v]) => `data "${k}" "${v}"`));
  (type === 'Weapon' ? (weapon += lines.join('\n') + '\n\n') : (armor += lines.join('\n') + '\n\n'));
  visuals += `new itemgroup "${id}"\n\nadd levelgroup 0,0,"All"\nadd rootgroup "${rootgroup}",""\nadd namegroup "${id}","","${icon}"\n\n`;
  const full = SET_OF[id] ? `${desc} ${setText(SET_OF[id])}` : desc;
  names += `new namegroup "${id}"\nadd name "${name}","${full}"\n\n`;
  gear[tier].push(id);
}
for (const s of SETS) for (const p of s.pieces) if (!ITEMS.some((i) => i[0] === p)) throw new Error(`set ${s.key}: no item ${p}`);
fs.writeFileSync(path.join(DATA, 'Weapon.txt'), weapon, 'utf8');
fs.writeFileSync(path.join(DATA, 'Armor.txt'), armor, 'utf8');
fs.writeFileSync(path.join(DATA, 'ItemProgressionVisuals.txt'), visuals, 'utf8');
fs.writeFileSync(path.join(DATA, 'ItemProgressionNames.txt'), names, 'utf8');
fs.writeFileSync(path.resolve(__dirname, '..', 'build_gear.json'), JSON.stringify(gear, null, 2));
console.log(`gear: ${ITEMS.length} items, ${SETS.length} sets`);
// Not enumerable: GEAR is iterated by tier.
Object.defineProperty(gear, 'TIER_LEVEL', { value: TIER_LEVEL });
Object.defineProperty(gear, 'SETS', { value: SETS });
module.exports = gear;
