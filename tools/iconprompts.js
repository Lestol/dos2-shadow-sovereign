// Prompts for our own painted icons (tools/icongen.js makes them with fal flux/dev, 768², 2 variants each).
// key -> { kind, prompt }. Skills and statuses: a bold symbol, cut to the rough square of the vanilla icon they replace
// (mask). Items: one object on a flat green background, keyed out into a silhouette like vanilla item icons.
// STATUS_KEYS / item ids say which stats entries use which key.
const SKILL_STYLE = ', extreme close-up, one bold object filling the whole frame, high contrast, vivid saturated purple and pale ' +
  'lilac glow against deep black, painterly hand-painted RPG spell icon in the style of Divinity Original Sin 2, thick brush ' +
  'strokes, simple readable silhouette, no background scene, no ground, no text, no frame';
const ITEM_STYLE = ', single object centered with a small margin, whole object visible, painterly hand-painted fantasy RPG ' +
  'inventory item icon in the style of Divinity Original Sin 2, thick brush strokes, dramatic rim light, isolated on a flat ' +
  'solid pure green background, no shadow, no text, no frame';

const S = (p) => ({ kind: 'skill', prompt: 'game ability icon: ' + p + SKILL_STYLE });
// Sir Kael Orven: the same style in his crimson instead of violet.
// Oddo the Chronicler: sepia ink and old paper.
const O = (p) => ({ kind: 'skill', prompt: 'game ability icon: ' + p + SKILL_STYLE.replace('vivid saturated purple and pale lilac glow', 'warm sepia ink brown and old parchment amber glow') });
const K = (p) => ({ kind: 'skill', prompt: 'game ability icon: ' + p + SKILL_STYLE.replace('vivid saturated purple and pale lilac glow', 'vivid saturated deep crimson red and pale gold glow') });
const SKILLS = {
  Target_SM_Arise: S('a bright glowing violet soul flame rising out of an open black clawed palm'),
  Shout_SM_ShadowArmy: S('a swirling violet vortex portal with three large black shadow warrior silhouettes striding out of it toward the viewer, silhouettes big and close'),
  Target_SM_CrushingGrip: S('a huge clenched black shadow fist crushing a steel plate, shattered metal shards and violet energy cracks exploding outward'),
  Rush_SM_ShadowRush: S('a black shadow figure dashing forward leaving a long violet smoke trail, strong motion streaks'),
  Shout_SM_Recall: S('violet shadow wisps spiraling inward into a dark glowing orb, curved arrows of smoke pulling back'),
  Shout_SM_Command: S('a black gauntlet pointing forward with a burning violet war banner behind it, aggressive'),
  Shout_SM_DarkRestoration: S('a dark violet heart wrapped in healing pale lilac smoke tendrils, soft glow'),
  Shout_SM_MonarchDomain: S('a black throne crown hovering over a glowing violet magic circle with runes'),
  Shout_SM_Awakening: S('a pair of fierce glowing violet eyes opening in total darkness, sparks around'),
  Shout_SM_ShadowBurst: S('a violent explosion of black and violet shadow energy bursting from a single point, radial shards'),
  Shout_SM_KillingIntent: S('a menacing black skull with glowing crimson-violet eyes and dripping dark aura'),
  Shout_SM_Stealth: S('a hooded figure half dissolving into black smoke, only a faint violet outline visible'),
  Shout_SM_ShadowArmor: S('a black breastplate with a glowing violet shield rune on it, shadow wisps around'),
  Shout_SM_Devotion: S('a kneeling black shadow knight holding up a glowing violet heart in both hands'),
  Shout_SM_DarkVeil: S('a heavy black veil of smoke curtain falling down, violet light leaking through its folds'),
  Shout_SM_Dismiss: S('a black shadow figure sinking down into a dark violet pool on the floor, ripples'),
  Shout_SM_CallMerchant: S('a hooded shadow merchant hand holding a glowing violet coin, pouch of coins'),
  Shout_SM_Order: S('a black war horn blowing a wave of violet sound energy'),
  Shout_SM_Eclipse: S('a black sun eclipse with a blazing violet corona ring'),
  Shout_SM_ArmyMenu: S('rows of small black shadow soldiers seen from above around a glowing violet banner, top-down'),
  Target_SM_ShadowExchange: S('two black silhouettes swapping places with crossed violet arcs of light between them'),
  Target_SM_Sacrifice: S('a black shadow figure shattering into violet glowing fragments that flow into an open hand'),
  Target_SM_RulersAuthority: S('a giant translucent violet ghostly hand reaching down from above with strings of light'),
  Target_SM_ArmorBreak: S('a steel helmet split in half by a violet crack of shadow energy, fragments flying'),
  Target_SM_Repulse: S('a violet shockwave ring blasting outward from a black palm, pushing dust away'),
  Target_SM_Execute: S('a huge black executioner sword blade coming down with a violet glowing edge'),
  Target_SM_ShadowClaws: S('three glowing violet claw slashes tearing through darkness'),
  Target_SM_MarkOfMonarch: S('a glowing violet crowned sigil rune branded in the air, burning'),
  Target_SM_ShadowCollapse: S('a black meteor of shadow crashing down with violet fire, collapsing ground cracks'),
};

const STATUSES = {
  shadow: S('a black hooded shadow soldier silhouette with glowing violet eyes'),
  elite: S('a black armored shadow knight silhouette with glowing violet eyes and a small crown of light above'),
  warrior: S('a black shadow warrior with a raised sword, glowing violet eyes'),
  hunter: S('a black shadow archer drawing a bow with a glowing violet arrow'),
  guardian: S('a black shadow guardian behind a big tower shield with a violet rune'),
  warlock: S('a black shadow warlock with a hood holding a dark green-violet cursed flame'),
  necro: S('a black shadow necromancer holding a glowing violet skull'),
  spawn: S('a twisted black void creature with many violet glowing eyes and tentacles'),
  beast: S('a snarling black shadow wolf head with glowing violet eyes'),
  knight: S('a black shadow knight on a dark horse with a lance, violet glow'),
  merchant: S('a hooded shadow merchant with a big sack and a glowing violet lantern'),
  monarch: S('a black crown floating above swirling violet shadows, regal'),
  shattered: S('a cracked steel shield breaking into pieces with violet light in the cracks'),
  defend: S('a black tower shield standing in front of small shadow soldiers, violet outline'),
  hold: S('a black banner spear planted into the ground with a violet glowing circle around'),
  set_dusk: S('a worn dark leather hood with a violet glow inside it, emblem'),
  set_crimson: S('a blackened steel knight helmet with deep crimson red glowing visor slit, emblem'),
  set_swarm: S('a dark chitin insect king crown with amber and sickly green glow, emblem'),
  set_sovereign: S('a black obsidian crown with glowing violet runes and silver trim, emblem'),
  aura_terror: S('a terrified eye surrounded by black creeping shadow tendrils, violet glow'),
  aura_oppression: S('a heavy black shadow pressing down on a small kneeling figure, violet glow'),
  kael: K('a cracked blackened steel knight helmet with deep crimson glowing eyes in the visor slit, crimson aura'),
  // Gifts of the quest «Осколки Даэрона»: shards of the First Sovereign's memory.
  shard_1: S('a glowing violet crystal shard holding a tiny image of a setting sun inside it'),
  shard_2: S('a glowing violet crystal shard with an ancient written oath and a drop of blood inside it'),
  shard_3: S('a glowing violet crystal shard with a jagged crack splitting a crown inside it'),
  shard_4: S('four violet crystal shards fused together into one whole glowing crown-shaped crystal'),
  oddo: S('a hooded scribe shadow with a quill behind its ear and glowing sepia ink stains, holding an open book, warm amber glow'),
  footnote: S('a tiny ink footnote asterisk burning on an old parchment page, sepia ink dripping, warm amber glow'),
  lantern: S('an old brass watchman lantern blazing with harsh white-gold holy light, a small dark figure trapped inside the glass'),
  rank_veteran: S('a battered black shadow soldier helmet with three violet notches carved into it, veteran'),
  rank_named: S('a black shadow warrior silhouette with a glowing violet name rune burning above its head, proud'),
  legacy: S('a black obsidian crown assembled from many glowing violet crystal shards and torn parchment pages, regal, ancient'),
};
// Status entries -> key. Not listed: keep the skill icon key (marked/command/eclipse/... use the skill art).
const STATUS_KEYS = {
  SM_SHADOW: 'shadow', SM_SHADOW_ELITE: 'elite', SMT_WARRIOR: 'warrior', SMT_HUNTER: 'hunter', SMT_GUARDIAN: 'guardian',
  SMT_WARLOCK: 'warlock', SMT_NECRO: 'necro', SMT_SPAWN: 'spawn', SMT_BEAST: 'beast', SMT_KNIGHT: 'knight',
  SM_MERCHANT: 'merchant', SM_MONARCH: 'monarch', SM_SHATTERED: 'shattered', SM_ORDER_DEFEND: 'defend',
  SM_ORDER_HOLD: 'hold', SM_HOLD: 'hold', SMSET_DUSK_5_AURA: 'aura_terror', SMSET_SOVEREIGN_5_AURA: 'aura_oppression',
  SM_MARKED: 'Target_SM_MarkOfMonarch', SM_COMMAND: 'Shout_SM_Command', SM_ECLIPSE: 'Shout_SM_Eclipse',
  SM_AWAKENED: 'Shout_SM_Awakening', SM_MONARCH_DOMAIN: 'Shout_SM_MonarchDomain', SM_SHADOW_ARMOR: 'Shout_SM_ShadowArmor',
  SM_DEVOTION: 'Shout_SM_Devotion', SM_KAEL: 'kael', SM_KAEL_BANNER: 'Shout_SMS_KaelBanner', SM_KAEL_OATH: 'Shout_SMS_KaelOath',
  SM_KAEL_MEMORY_1: 'kael', SM_KAEL_MEMORY_2: 'kael', SM_KAEL_MEMORY_3: 'kael',
  SM_LEGACY: 'legacy', SM_ODDO: 'oddo', SM_ODDO_LOOK: 'oddo', SM_RANK_VETERAN: 'rank_veteran', SM_RANK_NAMED: 'rank_named', SM_FOOTNOTE: 'footnote', SM_LANTERN: 'lantern',  // the shard gifts themselves have no icon (Legacy.lua)
};
// Set statuses (SMSET_<SET>_*) take the set emblem unless listed above.
const statusKey = (name) => STATUS_KEYS[name] || (/^SMSET_([A-Z]+)_/.test(name) ? 'set_' + name.match(/^SMSET_([A-Z]+)_/)[1].toLowerCase() : null);

const PAL = {
  dusk: 'dark worn leather and dull iron with muted violet accents',
  crimson: 'blackened steel with deep crimson red accents and gold rivets',
  swarm: 'glossy dark chitin carapace with amber and sickly green accents',
  sovereign: 'black obsidian metal with glowing violet runes and silver trim',
};
const I = (obj, pal) => ({ kind: 'item', prompt: 'RPG item icon: ' + obj + ', ' + PAL[pal] + ITEM_STYLE });
const ITEMS = {
  // Tier 1 – Duskwalker
  ARM_SM_ShadowHood: I('a deep cloth hood with darkness inside', 'dusk'),
  ARM_SM_DuskCoat: I('a worn hooded leather coat', 'dusk'),
  ARM_SM_DuskGloves: I('a pair of fingerless leather gloves', 'dusk'),
  ARM_SM_DuskPants: I('patched leather trousers', 'dusk'),
  ARM_SM_DuskBoots: I('a pair of soft leather boots', 'dusk'),
  WPN_SM_HunterStaff: I('a simple gnarled wooden staff with a small dark crystal at the top', 'dusk'),
  WPN_SM_SerpentFang: I('a curved dagger made from a green venomous serpent fang with a leather grip', 'dusk'),
  WPN_SM_DuskShield: I('a round light shield wrapped in dark leather', 'dusk'),
  WPN_SM_BoneShield: I('a shield bound with bones and skulls', 'dusk'),
  WPN_SM_DuskBlade: I('a plain one-handed sword with a dark blade', 'dusk'),
  WPN_SM_DuskGreatsword: I('a crude heavy two-handed greatsword', 'dusk'),
  ARM_SM_HunterRing: I('a simple silver ring with a small violet stone', 'dusk'),
  ARM_SM_AwakenedAmulet: I('an amulet with a dark violet gem on a cord', 'dusk'),
  ARM_SM_DuskBelt: I('a leather belt with pouches, keys and trophies hanging', 'dusk'),
  // Tier 2 – Crimson Knight
  ARM_SM_CrimsonHelm: I('a closed knight helmet with a glowing red visor slit', 'crimson'),
  ARM_SM_CrimsonCuirass: I('a heavy plate cuirass', 'crimson'),
  ARM_SM_CrimsonGauntlets: I('a pair of plate gauntlets', 'crimson'),
  ARM_SM_CrimsonGreaves: I('plate leg greaves', 'crimson'),
  ARM_SM_CrimsonSabatons: I('a pair of heavy plate sabatons', 'crimson'),
  WPN_SM_CrimsonShield: I('a large heater knight shield with a crimson crest', 'crimson'),
  WPN_SM_WardenShield: I('a heavy dwarven warden shield with riveted plates', 'crimson'),
  WPN_SM_MonarchScepter: I('an ornate black sceptre with a cold violet crystal pommel', 'sovereign'),
  WPN_SM_Armorbreaker: I('a narrow piercing stiletto sword', 'crimson'),
  WPN_SM_CrimsonSword: I('a knight longsword with a crimson glowing fuller', 'crimson'),
  WPN_SM_ExecutionerSword: I('a huge two-handed executioner greatsword with a square tip', 'crimson'),
  ARM_SM_CrimsonRing: I('a ring with a big crimson stone', 'crimson'),
  ARM_SM_CrimsonMedallion: I('a medallion with an old kingdom crest', 'crimson'),
  ARM_SM_CommanderBelt: I('a commander belt with a heavy metal buckle', 'crimson'),
  // Tier 3 – Swarm King
  ARM_SM_SwarmHelm: I('an insect chitin helmet with mandibles', 'swarm'),
  ARM_SM_SwarmCarapace: I('a chitin carapace armour chestpiece', 'swarm'),
  ARM_SM_SwarmClaws: I('a pair of clawed chitin gauntlets', 'swarm'),
  ARM_SM_SwarmLegguards: I('segmented chitin leg guards', 'swarm'),
  ARM_SM_SwarmTreads: I('a pair of chitin boots with insect claws', 'swarm'),
  WPN_SM_SwarmShield: I('a shield made from an insect queen carapace dripping venom', 'swarm'),
  WPN_SM_ThornShield: I('an elven shield of living blackened wood with thorns', 'swarm'),
  WPN_SM_SwarmSting: I('a curved blade studded with chitin thorns', 'swarm'),
  WPN_SM_FrostStaff: I('an icy elven staff with a frozen blue-violet crystal', 'sovereign'),
  WPN_SM_DemonDagger: I('a jagged demonic dagger with red-hot cracks', 'crimson'),
  WPN_SM_DemonGreatsword: I('a huge jagged demonic greatsword glowing with hungry red-violet cracks', 'crimson'),
  ARM_SM_DemonAmulet: I('a demonic necklace with a horned red gem', 'crimson'),
  ARM_SM_SwarmRing: I('a signet ring with an amber stone holding a trapped insect', 'swarm'),
  ARM_SM_DevourerBelt: I('a belt of chitin plates with fanged buckle', 'swarm'),
  // Tier 4 – Shadow Sovereign
  ARM_SM_MonarchCrown: I('a tall spiked crown', 'sovereign'),
  ARM_SM_MonarchCloak: I('a flowing royal cloak with high collar', 'sovereign'),
  ARM_SM_CommanderGloves: I('a pair of ornate warlord gauntlets', 'sovereign'),
  ARM_SM_MonarchLegs: I('ornate royal leg armour', 'sovereign'),
  ARM_SM_ShadowStep: I('a pair of tall boots trailing black smoke', 'sovereign'),
  WPN_SM_SovereignShield: I('a black kite shield with a glowing violet crowned sigil', 'sovereign'),
  WPN_SM_VoidShield: I('a pitch black round shield whose face is a swirling void abyss', 'sovereign'),
  WPN_SM_DragonStaff: I('a staff carved from dragon bone with a fiery violet gem in jaws', 'sovereign'),
  WPN_SM_DragonFang: I('a long dagger made from a huge ancient dragon fang', 'sovereign'),
  WPN_SM_FirstBlade: I('a legendary ancient longsword with a black blade and violet glowing runes along it', 'sovereign'),
  WPN_SM_AbyssRift: I('a jagged black sword like a crack in reality leaking violet light', 'sovereign'),
  ARM_SM_MonarchRing: I('a royal signet ring with a crowned violet gem', 'sovereign'),
  ARM_SM_FirstEye: I('an amulet shaped like an open eye with a violet glowing iris', 'sovereign'),
  ARM_SM_RulerBelt: I('a royal belt with a crown buckle', 'sovereign'),
  // Quest rewards and quest items (1.5.5)
  WPN_SM_OddoQuill: I('a thin steel stiletto shaped like a writing quill with an ink-stained feather grip and an ink drop on its tip', 'dusk'),
  WPN_SM_KaelSword: I('a worn knight bastard sword with a crimson wrapped grip and a small tower crest on the crossguard', 'crimson'),
  lore_page: I('a single torn page of old parchment with neat handwritten lines and a wax seal of a tower under a crescent moon', 'dusk'),
  lore_letter: I('a folded old letter with a torn bottom edge and a broken plain wax seal, written in a neat cold hand', 'dusk'),
  lore_shard: I('a small jagged shard of dark glowing violet crystal with a faint memory image swirling inside', 'sovereign'),
};

// Skills of the shadows themselves (SMS_*).
const SHADOW_SKILLS = {
  Rush_SMS_Pounce: S('a black shadow wolf leaping forward with claws out, violet motion trail'),
  Shout_SMS_Bulwark: S('a black tower shield slammed into the ground sending a violet shockwave ring, defiant'),
  Target_SMS_Cleave: S('a wide glowing violet arc slash left by a black greatsword swing'),
  Target_SMS_Arrow: S('a single glowing violet arrow flying straight at the viewer with a streak of light'),
  Target_SMS_Corrode: S('a black hand casting a sickly green and violet corrosive curse that melts metal'),
  Target_SMS_Mend: S('pale lilac glowing threads stitching together a cracked black heart'),
  Target_SMS_Devour: S('a gaping black void maw full of teeth swallowing violet soul wisps'),
  Target_SMS_OddoFootnote: O('a quill pen stabbing down and leaving a dripping ink asterisk mark on a dark enemy silhouette'),
  Target_SMS_OddoRewrite: O('a quill pen rewriting a torn page whole again, glowing ink lines mending the tears'),
  Target_SMS_KaelStrike: K('a blackened steel knight bastard sword cleaving down with a blazing crimson edge, red sparks'),
  Shout_SMS_KaelBanner: K('a tattered crimson war banner with a golden tower emblem planted on a spear, flapping'),
  Shout_SMS_KaelOath: K('a black steel knight gauntlet gripping a sword hilt planted point down, crimson glowing oath runes around'),
};
// Skillbooks: one painted tome; tools/iconcut.js puts each skill's icon on its cover (book_<skill>.png).
const BOOKS = {
  book_base: { kind: 'book', prompt: 'RPG item icon: a closed thick ancient grimoire seen straight from the front, flat front ' +
    'cover facing the viewer, black leather cover with silver corner guards and clasps, a large empty square recessed frame ' +
    'in the center of the cover, ' + PAL.sovereign + ITEM_STYLE },
};

const ALL = { ...SKILLS, ...SHADOW_SKILLS, ...STATUSES, ...BOOKS, ...ITEMS };
// Skills drawn with another skill's art (same picture, another owner): entry name -> key.
const SKILL_ICON_ALIAS = { Shout_SM_IssarBanner: 'Shout_SMS_KaelBanner' };
const skillKey = (name) => SKILL_ICON_ALIAS[name] || name;
module.exports = { skillKey, ALL, SKILLS, SHADOW_SKILLS, STATUSES, BOOKS, ITEMS, STATUS_KEYS, statusKey };
