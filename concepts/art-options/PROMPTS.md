# Первый день. Варианты графики

Владелец утвердил [вариант № 8](../option-8/PROMPTS.md). В его основе лежит [макет Д, вариант № 5](d-focus.png) с разной детализацией объектов. К нему добавлены освещение и атмосферные эффекты для четырёх времён суток.

Семь статичных макетов для сравнения на [среднем масштабе](../day-1-a-medium.png). Инструмент — встроенный генератор изображений OpenAI. Каждую картинку создавали отдельно по исходному макету. Общую часть запроса дополняли текстом из соответствующего раздела.

Буквы обозначают подходы к упрощению работы над графикой. В исходном сравнении вариант 1 объединяет А и Г, вариант 2 объединяет А, В, Г и Д, вариант 3 показан на макете Б. Объёмные персонажи и движение эффектов показаны условно. По кадрам нельзя оценить затраты на модели и анимацию.

## Общая часть запроса

Use case: style-transfer. Image 1 is the edit target. Produce ONE full-bleed widescreen 16:9 PC gameplay mockup for a fantasy settlement strategy game. Reinterpret the graphics of the WORLD in the image as directed below. Make the intended visual difference easy to see. LOCK the medium zoom, fixed isometric angle, scene coordinates, screen size of figures and buildings, top and bottom dark blue and cyan Russian interface including all icons, resource counts, names, time and portrait. Keep daylight unless specified. Keep EXACTLY one central crowned lord with dark blue cape and gold deer, five working peasants in the same locations (axe left, carrying logs lower left, picking berries at bottom and upper right, stacking logs right), two wolves outside on right, red roof lord's cottage with banner upper left, turquoise rune portal upper right, protective dome, deciduous forest and stream. Keep health bars and Cyrillic labels. No new structures, no titles, no comparison panels, no explanatory text, no watermark. Preserve a clear playable ground plane and crisp pixels.

## [А. Модульная графика](a-modular.png)

Rebuild the world as charming, precise, richly colored modular pixel tiles. The cottage has a distinct modular silhouette, stepped red tile roofs, a projecting timber gable with matching rectangular wall bays, interchangeable windows, stone foundation blocks and snap-on wooden porch. The portal uses repeated engraved stone segments. Reconstruct the forest from a limited set of beautifully handcrafted repeated compact oak crowns and slender birches, small recognizable flower and rock clusters repeated in different arrangements, and connected pale flagstone trail tiles. Match them seamlessly, avoid obvious grid lines. Distinct clean silhouettes and subtle outlines, even summer noon light, traditional handcrafted high-detail pixel characters.

## [Б. Укрупнённый пиксель](b-coarse.png)

A decisive resolution reduction of the entire playable world ONLY. Authentic low-resolution pixel art as if the map were drawn at 400 by 172 pixels then enlarged with nearest-neighbor. Very clearly visible chunky square pixels, 22-pixel-high worker sprites, 30-pixel-high lord, simplified expressive silhouettes, large leaf clumps and geometric light and shadow, restricted 32-color natural warm palette, simple red tiles and tiny gold highlights, clear readable gestures. Keep scene lush and charming. No fine brush texture, no smooth gradients, no anti-aliasing. Keep HUD and labels in original high resolution.

## [В. Спрайты на основе 3D](v-prerender.png)

Show how professionally pre-rendered 3D character and creature sprites read within an otherwise unchanged detailed 2D pixel-art forest. Distinctively sculpted miniature figures in physically grounded, natural three-quarter poses with angular planes of light, realistic proportions, carefully shaped clothes and folds, cylindrical limbs gripping actual tools, blue cape rippling to one side with visible gold deer. Handsome articulated 3D wolf anatomy, firm contact shadows. Render figures as crisp pixel-edged, subtly dithered high fidelity 3D-to-sprite artwork with dimensional painted highlights like a classic pre-rendered strategy RPG. The world, interface and architecture remain hand-pixelled. No toy bases or floating figures.

## [Г. Выборочная анимация](g-effects.png)

Capture a single beautiful still suggesting small ambient animations in an otherwise hand-pixelled world. Golden late afternoon, warm slanted light shafts passing through forest and leaf-shaped shadows. A few falling sunlit leaves, pennant fluttering, glowing amber windows, distinct curling puffs of chimney smoke, small wood chips flying at axe impact, little highlights and splashes in the stream. Clearly legible cyan energy ripples along the dome, a single luminous swirl and a few rising turquoise sparks in the portal. Preserve saturated green grass and sharp richly textured original pixel artwork. Localized effects, no haze obscuring the gameplay and no excessive particles.

## [Д. Разная детализация](d-focus.png)

Make an unmistakable, intentional contrast of sprite detail levels. Hero, cottage, rune portal and UI are exceptional intricate richly highlighted hand-pixelled showpieces. Ornate gold embroidery along the lord's blue cape, defined fur collar and boots; detailed stained timber, stone and tiled roof, luminous carved arch. By contrast all five ordinary workers and wolves are MUCH simpler economical sprites with clean large color shapes, two-tone tunics, legs, headscarves and instantly legible big tools. Trees and grass are simplified into broad flat graphic leafy masses in softer cooler greens with just a few edge highlights. Keep everything sharp and in focus. No camera blur. Clear visual hierarchy and calm uncluttered ground.

## [1. Модульная графика и эффекты (А + Г)](ag-classic.png)

Closest possible match to the original detailed hand-drawn pixel art with two subtle improvements. Use modular repeating timber bays, matching shutters, red roof tiles, snap-on porch and stone plinth on the cottage, repeated assembled patches of wildflowers, grasses, leafy trees and rocks in harmonious natural groupings. Add restrained local effects in bright midday: crisp chimney smoke, a couple of drifting leaves, luminous fine portal sparkles, bright glint on the dome, white animated-looking stream highlights. A richly textured lively classical pixel world, equally detailed hand-pixelled lord and villagers. Keep the cozy natural green noon palette. No lighting overhaul.

## [2. Рекомендованное сочетание (А + В + Г + Д)](avgd-combined.png)

Create the hero-quality finished combined concept, clear and captivating. Handcrafted isometric pixel art with a restrained sense of depth. Rich modular half-timber house with projecting red-roof gable, timber bays, flowers and warmly lit windows. Elegant portal stones carved with glowing cyan runes. Sculpted pre-rendered-to-pixel character sprites with natural anatomy and grounded shadows: magnificent central lord with flowing detailed embroidered gold stag blue cape and fur collar, workers in simpler large readable silhouettes, different earth-tone clothes and crisp dimensional tools. Small wood chips at the axe, curling smoke, rippling translucent dome, a few cyan motes and reflections, sunlit water glints. Lush simplified grouped oak and birch canopies, cooler shadow at forest edge, pools of warm summer midday light on the grass, balance rich detail at landmarks with relaxing open ground. High readability, crisp pixel clusters, atmospheric fantasy and a strong sense of home. No excessive bloom or visual noise.
