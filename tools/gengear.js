// Generates class gear: Weapon.txt, Armor.txt, ItemProgressionVisuals.txt, ItemProgressionNames.txt.
//   node tools/gengear.js   (build.js runs it)
// Each item: [stats id, type, base entry, act, sales tier, value, visual root template, icon, name, description, boosts]
// Sales tier N: sold from the Monarch's level TIER_LEVEL[N] (MinLevel); "Act part" stays 1, a higher one hides the
// item from treasure generated below an unknown engine level (part 8 needed level > 4, part 14 > 13).
const fs = require('fs');
const path = require('path');
const DATA = path.resolve(__dirname, '..', 'src', 'Public', 'Stats', 'Generated', 'Data');

const STAFF_A = ['14ecb80a-152b-40e1-8603-49239a035b6d', 'Item_WPN_Humans_Staff_2H_A'];
const STAFF_B = ['1a1ce704-9398-4670-83d0-866a604b8401', 'Item_WPN_Elves_Staff_2H_B'];
const STAFF_C = ['30f84930-88f0-48dd-8ab7-1bb6fe0b7437', 'Item_WPN_Elves_Staff_2H_A'];

// Shared with build.js (treasure tables) and Lua (SM.TierLevel).
const TIER_LEVEL = { 1: 1, 2: 4, 3: 9, 4: 13 };

const ITEMS = [
  // Act 1
  ['WPN_SM_HunterStaff', 'Weapon', '_Staffs', 1, 1, 150, ...STAFF_A, 'Посох охотника на тени',
    'Простой посох, в котором уже дремлет тьма. С ним начинал будущий Монарх.',
    { 'Damage Type': 'Physical', Summoning: 1, MemoryBoost: 1 }],
  ['ARM_SM_HunterRing', 'Armor', '_Rings', 1, 1, 150, '0aac893a-378d-4784-84cd-cc8c6ed3ff1c', 'Item_LOOT_Ring_A_Silver_Blue', 'Кольцо Охотника',
    'Простое кольцо охотника низшего ранга, в котором уже пробуждается сила.',
    { Summoning: 1, MemoryBoost: 1 }],
  ['ARM_SM_ShadowHood', 'Armor', '_MageHelmet', 1, 1, 150, 'e72aa8b5-344b-419a-ae41-6f56d279dd4e', 'Item_EQ_Armor_Mage_Robe_Helmet_A', 'Капюшон тени',
    'Тьма под капюшоном смотрит на врагов вместе с вами.',
    { Summoning: 1, Initiative: 2 }],
  // Act 2
  ['WPN_SM_MonarchScepter', 'Weapon', '_Staffs', 1, 2, 500, ...STAFF_B, 'Скипетр Монарха',
    'Навершие скипетра всегда холодное. Даёт навык «Метка Монарха».',
    { 'Damage Type': 'Physical', Summoning: 1, MemoryBoost: 1, ConstitutionBoost: 1, Skills: 'Target_SM_MarkOfMonarch', RuneSlots: 1 }],
  ['ARM_SM_MonarchCloak', 'Armor', '_MageUpperBody', 1, 2, 450, '4e83a968-857a-4d08-9ca5-9a9fb239a6a4', 'Item_EQ_Armor_Mage_Upperbody_C', 'Плащ Монарха Теней',
    'Тьма льнёт к его складкам, словно признаёт хозяина.',
    { Summoning: 1, MemoryBoost: 1, ConstitutionBoost: 1, RuneSlots: 1 }],
  ['ARM_SM_CommanderGloves', 'Armor', '_MageGloves', 1, 2, 400, '384e3766-653d-4c4a-8ca5-0b9091a75fbc', 'Item_EQ_Armor_Mage_Arms_C', 'Перчатки полководца',
    'Жест этих перчаток понимает любая тень.',
    { Summoning: 1, Leadership: 1 }],
  // Act 3
  ['WPN_SM_BarukaStaff', 'Weapon', '_Staffs', 1, 3, 1000, ...STAFF_C, 'Посох Баруки',
    'Оружие предводителя ледяных эльфов. Его тень служит теперь вам.',
    { 'Damage Type': 'Physical', Summoning: 2, MemoryBoost: 2, DamageBoost: 15, RuneSlots: 1 }],
  ['ARM_SM_DemonKingAmulet', 'Armor', '_Amulets', 1, 3, 900, '16fd48bc-26e0-4884-bd59-680a48b625f1', 'Item_LOOT_MagicAmulet_Green', 'Ожерелье Короля демонов',
    'Трофей из Замка демонов. Шепчет о силе, что ждёт впереди.',
    { Summoning: 1, MemoryBoost: 1, ConstitutionBoost: 1 }],
  ['ARM_SM_ShadowStep', 'Armor', '_MageBoots', 1, 3, 800, 'e1af285b-01d5-4887-998d-d5f18843ad31', 'Item_EQ_Armor_Mage_Legs_C', 'Поступь теней',
    'Шаги в этих сапогах не оставляют следов — только тени.',
    { Summoning: 1, Movement: 50 }],
  // Act 4
  ['WPN_SM_KamishStaff', 'Weapon', '_Staffs', 1, 4, 2500, ...STAFF_B, 'Посох Гнева Камиша',
    'Выкован из кости дракона Камиша. Даёт навык «Теневой взрыв».',
    { 'Damage Type': 'Physical', Summoning: 2, MemoryBoost: 2, ConstitutionBoost: 2, DamageBoost: 25, Skills: 'Shout_SM_ShadowBurst', RuneSlots: 1 }],
  ['ARM_SM_MonarchRing', 'Armor', '_Rings', 1, 4, 2000, '0beccb48-8c11-4607-a4e7-6e44a6753b89', 'Item_LOOT_Ring_C_Copper_Orange', 'Перстень Монарха Теней',
    'Знак истинного правителя теней.',
    { Summoning: 2, MemoryBoost: 2 }],
  ['ARM_SM_MonarchCrown', 'Armor', '_MageHelmet', 1, 4, 2000, '8b19add8-2cd8-4c20-b7e2-1d750a90c91c', 'Item_EQ_Armor_Mage_Helmet_C', 'Корона Монарха Теней',
    'Её не носят — ею правят.',
    { Summoning: 2, ConstitutionBoost: 1, Initiative: 3 }],
  ['ARM_SM_MonarchLegs', 'Armor', '_MageLowerBody', 1, 4, 1800, 'b27fe93e-cbd3-42c8-b5d9-f16afe6b974a', 'Item_EQ_Armor_Mage_Lowerbody_C', 'Поножи Монарха',
    'Тяжёлая тьма, лёгкая как шёлк.',
    { Summoning: 1, ConstitutionBoost: 1, MemoryBoost: 1 }],
];

let weapon = '', armor = '', visuals = '', names = '';
const gear = { 1: [], 2: [], 3: [], 4: [] };
for (const [id, type, base, act, tier, value, rootgroup, icon, name, desc, boosts] of ITEMS) {
  const lines = [`new entry "${id}"`, `type "${type}"`, `using "${base}"`, `data "ItemGroup" "${id}"`, `data "Act part" "1"`, `data "MinLevel" "${TIER_LEVEL[tier]}"`, `data "Value" "${value}"`]
    .concat(Object.entries(boosts).map(([k, v]) => `data "${k}" "${v}"`));
  (type === 'Weapon' ? (weapon += lines.join('\n') + '\n\n') : (armor += lines.join('\n') + '\n\n'));
  visuals += `new itemgroup "${id}"\n\nadd levelgroup 0,0,"All"\nadd rootgroup "${rootgroup}",""\nadd namegroup "${id}","","${icon}"\n\n`;
  names += `new namegroup "${id}"\nadd name "${name}","${desc}"\n\n`;
  gear[tier].push(id);
}
fs.writeFileSync(path.join(DATA, 'Weapon.txt'), weapon, 'utf8');
fs.writeFileSync(path.join(DATA, 'Armor.txt'), armor, 'utf8');
fs.writeFileSync(path.join(DATA, 'ItemProgressionVisuals.txt'), visuals, 'utf8');
fs.writeFileSync(path.join(DATA, 'ItemProgressionNames.txt'), names, 'utf8');
fs.writeFileSync(path.resolve(__dirname, '..', 'build_gear.json'), JSON.stringify(gear, null, 2));
console.log(`gear: ${ITEMS.length} items`);
Object.defineProperty(gear, 'TIER_LEVEL', { value: TIER_LEVEL });  // not enumerable: GEAR is iterated by tier
module.exports = gear;
