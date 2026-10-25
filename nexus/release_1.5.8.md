# Shadow Sovereign 1.5.8 – тексты для Nexus

## 1. Описание файла (Files → Add file, версия 1.5.8, Main files; ≤ 255 знаков)
```
Fixes: lost class buffs after the Fort Joy arena, fear screams copied from other mods, shadows leaving melee, puddles on dismiss. Shadow Army calls your vanguard first. Put ShadowSovereign.pak into Documents\Larian Studios\Divinity Original Sin 2 Definitive Edition\Mods. Requires Script Extender.
```

## 2. Add changelog (по одной строке)
```
Fix: the Fort Joy arena (and anything else that strips statuses: death and resurrection, story full restores) no longer removes "Shadow Sovereign", "Legacy of the First Sovereign" with its gifts and Memory, set bonuses or shadow ranks – they come back on their own. A save where they are already gone is fixed just by loading it.
Fix: shadows no longer scream fear around them every turn. Some mods give enemies area fear screams and shadows copied them from their past life; area fear screams are no longer kept, and already bound shadows lose them.
Fix: melee shadows already next to an enemy stay and fight it instead of walking off and taking attacks of opportunity.
Fix: dismissing a shadow no longer leaves a pool of blood or acid.
Fix: a shadow with a bow or crossbow that first climbs to high ground no longer loses its shot – it shoots once it gets there.
Change: Shadow Army always calls your vanguard (set it in Muster the Army), then the strongest. Every 10 victories add power, and Muster shows "power N, kills M" instead of the enemy's old level.
```

## 3. Пост (по желанию)
```
v1.5.8 is out!

A fix update built from your reports: class buffs survive the Fort Joy arena (and old saves get them back on load), no more fear shrieks every turn when you play with other mods, shadows hold their ground in melee, and no puddles when you send them away.

Shadow Army now calls your vanguard first, and Muster shows each shadow's power and kills. Thanks for the reports and the ideas!
```

## 4. Описание мода
`nexus/description_en_dashes.bbcode` – обновлены строки про Смотр войска и Войско теней (авангард, победы).

## 5. Ответы игрокам
Баг-репорт (арена, по-русски):
```
Спасибо за репорт! Исправлено в 1.5.8: в конце боя на арене игра снимает с бойцов «вредные» статусы, и под это попадали постоянные статусы мода. Теперь они возвращаются сами, что бы их ни сняло. Сейв чинить не нужно: просто загрузите его на 1.5.8, и «Повелитель теней», «Наследие» и +1 к памяти от осколка вернутся.
```
Письмо игрока (по-английски) – см. чат 2026-10-24; добавить в начало: "All of this is in v1.5.8, out now."

Старый файл 1.5.7 → Archived (не удалять).

## 6. Ответы на сообщения 2026-10-25
Комплект только шлем и перчатки (по-английски):
```
Thank you for the 10/10! It's not a bug, the set opens in two steps since 1.5.6 – the game just didn't say it clearly. After "The Watch's Lantern" the merchant gives the helmet, gloves and the set's weapons. The rest of the Duskwalker set and its trinkets open when Oddo holds two pages of the Code (pages come as your shadows rank up). Ask the merchant "What else can you offer me?" to see what is missing. In the next update the notification and the journal say this and show how many pages you have given.
```
Тени мечутся (по-английски):
```
Thank you, and you didn't mess anything up – that was a real bug. When no enemy was worth a skill nearby, the shadow's turn went to the game's own AI, which walked it toward one enemy, then another, and ended the turn without a blow. Distances on ledges and stairs were also measured in a straight line. In the next update shadows pick a target they can actually reach this turn (by real path length, with height), stick to it, walk up and strike, and ignore enemies they can't reach.
```
