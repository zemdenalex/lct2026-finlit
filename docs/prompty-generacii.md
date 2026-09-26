# Промпты для генерации в ChatGPT — тест 26.09

Цель вечера: **проверить, держит ли GPT стиль и персонажа**, а не нагенерировать всё. Завтра
команда смотрит результаты и выбирает Финни. Решения — в `CONCEPT.md` §2, §6, §8a, §9.

## 0. Порядок

1. Один чат = один персонаж или один набор. GPT держит стиль внутри чата лучше, чем между чатами.
2. Сначала вставить **блок стиля** (§1), потом конкретный промпт.
3. Понравившуюся картинку прикладывать к следующим запросам: «same character, same style as attached».
4. Каждую годную картинку прогнать через чистку:
   `python tools/pixel_clean.py путь/к/картинке.png` → `_px.png` (настоящий размер) и `_px4.png`
   (превью ×4). Для комнат и сцен — `--keep-bg`. Если сетка определилась криво — `--px 16`.
5. Складывать в `assets/gen-test/<что>/`, в имени файла — номер промпта (`finni-A-01.png`).

⚠ **ChillPulse** (`H004/ref/style/chillpulse/`) — только референс для глаз. Его картинки
в ChatGPT не прикладывать и «сделай как в ChillPulse» не писать: ассеты чужие, а сторонние
персонажи и стиль запрещены условиями хакатона. Стиль описан словами в §1.

## 1. Блок стиля — вставлять первым в каждый чат

```
Style for everything in this chat: detailed cozy lo-fi pixel art.
- Clean pixel grid, every pixel square and the same size, no anti-aliasing, no blur, no gradients.
- Soft volume: 3-5 shades per colour, small highlights, a soft dark oval shadow under objects.
- Outlines are a darker shade of the object's own colour, never pure black.
- Warm palette, gentle contrast, lamp-light mood. No neon.
- Plain flat light background (#EFE9DF) unless I ask for a scene, so it can be cut out.
- No text, no letters, no logos, no watermark.
- Original designs only — not resembling any existing game, film or brand character.
Answer with one image at a time. Keep the style identical in every image of this chat.
```

## 2. Финни — три силуэта (тест A)

Требования: антропоморфный, на двух ногах, **гендерно нейтральный**, «не слишком милый, не
слишком крутой», ~10–11 лет по ощущению. Под него потом делаются одежда, скины, аксессуары,
поэтому тело простое: одежду рисовать отдельным слоем. Три варианта — три отдельных чата.

**A1 — придуманный зверёк**
```
Design an original anthropomorphic creature character named Finni, the hero of a kids' money game.
Not an existing animal: round soft body, short legs, walks upright, small hands, ears shaped like
two leaves, a short tail that ends in a small round tuft. Gender-neutral, age feels like 10.
Personality: curious and calm — not too cute, not too cool. Simple plain T-shirt and shorts so clothes
can be swapped later. Full body, front 3/4 view, neutral standing pose, relaxed smile.
Pixel sprite about 64 px tall, shown enlarged.
```

**A2 — енотовидный**
```
Design an original anthropomorphic raccoon-like character named Finni for a kids' money game.
Stylised, not realistic: rounded head, mask markings softened, striped tail, walks upright.
Gender-neutral, age feels like 10, curious and calm — not too cute, not too cool.
Plain T-shirt and shorts so clothes can be swapped later. Full body, front 3/4 view, neutral pose.
Pixel sprite about 64 px tall, shown enlarged.
```

**A3 — хомячок-бурундучок** (из голосового)
```
Design an original anthropomorphic hamster-chipmunk character named Finni for a kids' money game.
Chubby cheeks, small round ears, walks upright, short fluffy tail. Gender-neutral, age feels like 10,
curious and calm — not too cute, not too cool. Plain T-shirt and shorts so clothes can be swapped.
Full body, front 3/4 view, neutral pose. Pixel sprite about 64 px tall, shown enlarged.
```

Проверка каждого варианта — следующие три запроса в том же чате:
```
Same character, same style. Character sheet in one row: front, side, back, walking step.
```
```
Same character, same style. Four face expressions in a row, head only: happy, calm, tired, sad (never crying).
```
```
Same character, same style, same pose. Only change clothes: a yellow raincoat and a small backpack.
```
✅ Вариант годится, если в 4 картинках одинаковы пропорции, цвет и мордочка, а одежда
легла без изменения тела.

## 3. Облик — 9 комбинаций (ТЗ 2.5.2)

Для выбранного Финни — 3 цвета × 3 вещи. Цвет потом можно перекрашивать в коде, поэтому здесь
только проверка, что перекраска не ломает персонажа.
```
Same character, same pose. Three colour variants side by side: warm orange fur, soft grey fur, sandy beige fur.
```
```
Same character, same pose, one image per item, nothing else changes: 1) a knitted beanie, 2) round glasses, 3) a scarf.
```

## 4. Настроение и достаток

```
Same character. Two versions side by side: left — tired after work, slouching, holding a paper bag;
right — happy and rested, stretching. Same clothes.
```
```
Same character, three outfits showing growing independence (not age): 1) simple home clothes,
2) neat casual with a backpack, 3) confident smart-casual with a bag and a watch.
```

## 5. Питомцы — по 3 кадра на животное

Как у референса: 2 кадра «живёт» (дыхание) + 1 кадр «на нажатие». Одно животное = один запрос.
```
Original pet sprite, small kitten curled up and sleeping, pixel sprite about 48 px wide.
Three frames in one row, identical size and position: 1) breathing in, 2) breathing out
(body slightly lower), 3) woke up — head raised, eyes open, happy. Same style as before.
```
Заменить «small kitten curled up and sleeping» на:
- `hamster curled up in a ball, sleeping`
- `puppy lying down, sleeping, head on paws`
- `goldfish in a small round glass bowl` (кадры: плывёт влево · плывёт вправо · пузырьки)
- `small turtle, sleeping with head half in shell`
- резерв: `small coiled snake, sleeping` · `little frog sitting` · `pink axolotl lying`

## 6. Комната Финни — главный экран, вид сбоку (тест B)

```
Side view of a small cosy room, pixel art scene, portrait phone screen 9:16.
A bed with a pet sleeping on it, a desk with a lamp glowing warm, a window with an evening city
outside, a shelf, a piggy bank on the shelf, a small plant. Leave the middle of the floor empty
for the character. Leave the top 15% calm and empty for the game interface.
Evening lamp light, cosy, lo-fi mood. No characters, no text.
```
Варианты стадий, в том же чате: `Same room, upgraded: a bigger window, a rug, a bookshelf, string
lights` · `Now a small flat: two rooms visible, a kitchen corner`.

## 7. Город — одно изометрическое здание (тест C)

```
Isometric building sprite, 2:1 isometric angle, pixel art: a small pet shop with a striped awning,
a shop window with a pet bed and bowls, a door, a potted plant by the door. Only the building on a
diamond-shaped tile of pavement, nothing around it. Same palette as before.
```
Если держится — тем же промптом: `job centre with a notice board by the door` · `corner shop` ·
`park tile with a bench and a tree` · `cinema with a small marquee (no letters)` · `bank with a coin sign`.

## 8. Что принести завтра

- По каждому A1–A3: 4 проверочные картинки → вывод «держит / не держит».
- Комната (B) и одно здание (C) — живут ли вместе в одной палитре.
- 2–3 питомца по 3 кадра после `pixel_clean.py`.
- Сколько попыток ушло на годную картинку: от этого зависит, успеем ли весь набор к 29.09.
