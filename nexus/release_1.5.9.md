# Shadow Sovereign 1.5.9 – тексты для Nexus

## 1. Описание файла (Files → Add file, версия 1.5.9, Main files; ≤ 255 знаков)
```
New: the Code (Lenient/Strict army rules in Muster the Army) and 4 guide books. Fixes: a Sovereign left on the ship, shadows stuck in Hold position. Put ShadowSovereign.pak into the game's Documents Mods folder. Requires Script Extender.
```

## 2. Add changelog (по одной строке)
```
New: the Code – a difficulty switch in Muster the Army. Lenient keeps everything as before. Strict makes elites and boss shadows weigh more in the army, sends enemy bosses after the Sovereign and makes shadows save their strong moves for a target under the Sovereign's Mark or Armour Break. New games start Strict, old saves stay Lenient.
New: four guide books on the class (the host, orders, skills, gear). Every Sovereign gets them once – in a new game and in an old save – and every Shadow Merchant sells them.
Fix: a Sovereign who leaves the party (a companion left aboard the Lady Vengeance) takes the shadows back into the shadow. Before, they kept following, stood right on top of the Sovereign and made it impossible to talk to the Sovereign and take them back into the party. The army is not lost: once back in the party, Shadow Army calls it as usual.
Fix: a shadow with a bow or crossbow that climbs to high ground now shoots as soon as it gets there – the game sometimes ended its turn first and the shot was lost (follow-up to the 1.5.8 fix).
Fix: melee shadows get stuck in Hold position less often. After a blow a shadow stays in place only while a living enemy is still next to it; once it kills the last one, it is free for the rest of the turn. A skill another mod makes a shadow use at the start of its turn (for example Boon of Chaos from Odin's Enhanced Summon Scaling) no longer pins it in place before it has reached an enemy.
Fix: Muster the Army no longer opens during a story scene or a conversation, or in the Hall of Echoes ("Not during a scene").
```

## 3. Пост (по желанию)
```
v1.5.9 is out!

Two new things. The Code, a switch in Muster the Army: Lenient plays as before, Strict makes the great shadows weigh more, sends bosses straight for you and has your shadows save their strongest moves for the target you marked. New games start Strict, your current save stays Lenient until you rewrite it. And four guide books on the class – every Sovereign gets them once, old saves too, and the Shadow Merchants sell spares.

Fixes: a Sovereign left aboard the Lady Vengeance takes the army along into the shadow and can be talked to again, melee shadows stop freezing in Hold position (also with Odin's Enhanced Summon Scaling), archers no longer lose their shot after climbing, and Muster the Army stays closed during scenes. Thanks to everyone who sent reports!
```

## 4. Описание мода
`nexus/description_en_dashes.bbcode` – добавлены Устав (Lenient/Strict) в «Muster the Army» и в Features, книги-справки в Features и в разделе торговцев; «The Sovereign himself … what he started» без he.

## 5. Ответы в баг-репортах (статус → Fixed)
Тени застревают в «Держать позицию», Boon of Chaos (по-английски):
```
Thank you for the report and for naming the mod – that made it easy to track down. Two things were pinning melee shadows in place: after a blow a shadow kept holding its spot even with no enemy left beside it, and a skill Odin's Enhanced Summon Scaling casts at the start of the turn (Boon of Chaos) made the shadow hold still as if it had already struck, before it had walked anywhere. Fixed in v1.5.9, out now: a shadow holds only while a living enemy is next to it and walks on after the mod's skill.
```
Повелитель-напарник на «Леди Мести» (по-английски):
```
Thank you for the report, and sorry for the trouble with Fane. A Sovereign who left the party kept the shadows following, they crowded right on top and blocked the conversation to take the Sovereign back. Fixed in v1.5.9, out now: leaving the party sends the shadows back into the shadow, so you can talk and recruit again. Nothing is lost – once back in the party, cast Shadow Army and the whole army returns.
```

Фиолетовые тени – ответ уже дан (чужой мод), отдельного текста не нужно.

Старый файл 1.5.8 → Archived (не удалять).
