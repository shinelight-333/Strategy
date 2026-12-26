# Вариант № 8. Смена освещения в течение суток

**Утверждённый художественный стиль игры** (ответы 140, 149 и 160 в [решениях по MVP](../../MVP-ANSWERS.md)). В течение суток меняются свет, тени и атмосферные эффекты. Лес, обычные жители и животные сохраняют простые силуэты. Лорд, дом, портал, купол и интерфейс выделяются детализацией.

| Утро | День |
| --- | --- |
| [![Утренние лучи и дымка](01-morning.png)](01-morning.png) | [![Дневной свет и короткие тени](02-day.png)](02-day.png) |
| **Вечер** | **Ночь** |
| [![Закат и свет в окнах](03-evening.png)](03-evening.png) | [![Поляна под куполом и багровый туман за границей владения](04-night.png)](04-night.png) |

## Как подготовлены макеты

Для четырёх статичных макетов использован один [исходный кадр варианта № 5](../art-options/d-focus.png). Встроенный генератор изображений OpenAI получил общий запрос и отдельное описание освещения для каждого кадра.

Положение работников сохранено для сравнения освещения. Время на часах приведено для примера. Распорядок жителей и точное время смены освещения эти макеты не задают.

## Общий запрос

Use case: lighting-weather. Edit the attached original strategy game screenshot (Image 1) to demonstrate a time-of-day lighting pass in an economical 2D game. Return ONE landscape 16:9 screenshot at the same medium zoom, no frames, no comparison layout. Lock the camera, crop, positions and shapes exactly. ONLY change time lighting, atmospheric effects in the game world and the time indicator in the top right. Preserve the original graphic economy: simplified round scalloped 2–3 tone flat tree canopies, plain smooth grass in broad color patches, basic rocks, flat outlined simple villagers and grey wolves. Preserve the highly detailed pixel art of the house, the portal, the crowned lord and the navy UI. Do not redraw the scene as a textured painting or more detailed pixel forest. No blades of grass, no intricate leaves, no additional structures, props or characters. Same red-roofed cottage left, turquoise rune portal right, crowned blue-caped lord in center, exactly FIVE workers in original positions and poses and TWO wolves outside on right, same thin cyan ellipse of the dome, same stream and paths. Keep the lord and every worker easy to see. Lighting is a few beautifully composed, translucent layers, contact shadows and selective small magical accents. Preserve the whole unchanged full-width top resource strip and bottom interface including portrait, minimap, Russian labels and icons, at the same size, sharp and unaffected by environmental color. Keep all Cyrillic overhead names, rank diamonds and health bars. No added titles or lettering.

## [Утро, 06:30](01-morning.png)

Early spring dawn, 06:30. Change top clock to "06:30", with a sunrise icon and "День 1". Quiet, fresh, cool mint and periwinkle shade. First pale honey sunlight from the upper LEFT through the trees forms a few translucent slanted rays and long soft shadows extending lower right. A thin low ribbon of silvery morning mist between the distant tree trunks, delicate glints of dew, pale mist just above the water, a slender wisp of cool white smoke from the chimney. Preserve the fresh luminous green clearing and clear blue stream. The feeling of the world waking up, distinctly early, no orange sunset grade.

## [День, 12:45](02-day.png)

Bright fresh midday. Keep "День 1", sun icon and "12:45". High sunshine from overhead, short distinct cool green shadows grounded beneath workers, cottage, trees and log piles. Create stylized broad cast shadows from the rounded crowns across the edges of the clearing and a few bright irregular pools of light, rich clean spring green grass in the center. A few chips from the axe, two fluttering green leaves, soft short puffs of chimney smoke, tiny white glints on flowing blue water, a few blue sparks from the magic portal. Clear air, saturated balanced daylight, no haze, no dusk, no glow wash. Match the simple flat graphic look of Image 1.

## [Вечер, 18:40](03-evening.png)

Distinct golden-hour sunset, change top time to "18:40" and keep "День 1" with a setting sun icon. Low light from the upper RIGHT cuts through trees, warm apricot sunbeams on the house and clearing, long stylized violet shadows reaching lower left, a golden band across the green grass and amber light skimming tree edges. The outer woods are falling into dusky purple shade, a glimpse of copper reflection in the river, windows and door lantern now warmly illuminated, warm smoke curling left. Crisp contrast cool turquoise portal and protective ring against inviting amber cottage. A few tiny early fireflies. No red mist yet, still light enough to see the workers clearly. Same green foliage; no seasonal change.

## [Ночь, 23:15](04-night.png)

Deep magical NIGHT. Replace top sun/time indicator by small crescent moon, "Ночь 1" and "23:15". Strong safe-vs-danger atmosphere. INSIDE thin cyan dome the meadow is clear dark blue-green, lit by pools of golden light from the cottage windows and lantern spilling over the doorstep, a gentle aqua pool on the portal path from the blue runes. Gentle moonlit blue rim on the central lord and workers, a few fireflies. Keep silhouettes and label readability. OUTSIDE ONLY: threatening dark indigo forest with unmistakable low bands of CRIMSON RED fog curling between trunks and behind the two visible wolves and over outer banks of stream. Mist stops precisely at the cyan dome edge. Leave visible cold moon highlights on the stream. Absolutely no red mist within the protected clearing. No sky or moon disc in the game world, no daylight. Keep a clean crisp simple 2D game scene and original UI brightness.
