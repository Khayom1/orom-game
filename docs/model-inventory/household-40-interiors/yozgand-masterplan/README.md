# OROM / Ёзғанд · Нақшаи маҳаллии деҳа

**Ин тарҳи пешниҳодӣ аст, на скриншоти бозӣ ва на нақшаи деҳаи воқеӣ.** Масштаб ва ҷойҳои хонаҳо аз феҳристи OROM гирифта шудаанд. Боми ранга рамзи шумораи ошёна аст, на нусхаи модели сеандозаи хона. Нишон додани қитъа маънои онро надорад, ки модели он аллакай ба бозӣ гузошта шудааст.

## Бист ҳавлӣ дар як маҳалла

№121–140: 20 хонавода, 81 сокин, аз ҷумла 35 нафари 7–17-сола; 13 хона якқабата ва 7 хона дуқабата. Суроғаи ҳар оила, тарафи кӯча, меҳвари дарвоза, андозаи ҳавлӣ, марказу андозаи тахминии хона ва самти даромад тағйир наёфтаанд. Рақамҳои тоқ ва ҷуфт дар ду тарафи кӯча меоянд. Ду кӯча ба якдигар мепайванданд; хонаҳои Ёзғанд байни шаҳрак ва деҳаи дигар пароканда нашудаанд.

Тарҳи намуди деҳа: девори ҳавлӣ аз хишт ё андоваи гилранг, сояи айвон, дарахти мева, дари даромад ва полезча унсурҳои муштараканд. Ҳавлӣ набояд нусхаи якдигар шавад: тарзи айвон, рӯйи хона, паҳнои бом ва биноҳои хизматӣ аз феҳристи ҳамон оила гирифта мешаванд. Ранги бом дар ин нақша танҳо барои хондани ошёна аст. Ҳафт хонаи баландтар дар байни хонаҳои якошёна мемонанд, на дар қатори биноҳои шаҳрӣ.

## Деҳа чӣ гуна кор мекунад

- Аз ҳар дарвоза роҳи пиёда ба мактаби хурд, масҷид, мағоза, бунгоҳи ёрии аввал, истгоҳ ва ҷумаки об мерасад. Гузаргоҳҳо дар паҳлуи мактаб ҷой гирифтаанд; барои амалисозӣ равшанӣ, нишебиҳо ва дастрасии аробача санҷида мешаванд.
- Мактаби хурд: пешниҳоди ду синф бо ҳамагӣ то 24 ҷой, ҳоҷатхона, дастшӯяк, ҳавлӣ барои бозӣ ва ҷойи захиравӣ барои калон кардан. Ин ҷойгиркунӣ қарори қабули хонандагон нест. Аз 35 кӯдаки 7–17-солаи Ёзғанд дар феҳристи ҳозира касе ба мактаби нави деҳа гузаронида нашуд. Васеъ кардани мактаби шаҳраки Панҷ лоиҳаи алоҳида аст.
- Бунгоҳи тиббӣ як утоқи хурди фелдшер ва ёрии аввал аст, на беморхонаи дуюм. Дӯкон ва истгоҳ рӯ ба роҳи шаҳраканд. Гӯшаи сояафкани назди боғ барои ҷудо кардану бастани мева аст.
- Оби нӯшокӣ бо зарф, ҷумак ва ҳудуди муҳофизатӣ ҷудо аст. Барои замини кишт ҷӯйбор, обтақсимкунак, обпарто ва гузаргоҳи ҷӯйбор пешбинӣ шудаанд. Ин ҳанӯз нақшаи муҳандисии об нест: манбаъ, нишебӣ ва вазъи обҳои зеризаминӣ санҷиши алоҳида мехоҳанд. Партовгоҳ ба роҳи хизматрасонӣ мебарояд, на ба ҷӯйбор.
- Барои чӯпон ва чорво чарогоҳ, оғил, охур, обхӯра ва ҷойи муоинаи байтор пешбинӣ шудаанд. Пода аз роҳи берунии алоҳида ворид мешавад, на аз кӯчаи мактаб. Дарвозаи дигар барои байтор ё овардани хошок аз роҳи хоҷагӣ аст. Пайванди берунии чарогоҳ ба замини ҷаҳони бозӣ санҷида нашудааст.
- Хатти бозӣ: **Ёзғанд → шаҳраки Панҷ → Дебланд**. Деҳаҳо аз ду тарафи шаҳраканд. Барои ҳар деҳа ҳадаф ҳудуди 3 км бо роҳ аз шаҳрак аст; на масофаи ченшуда ва на координати ниҳоӣ. Дар тарафи чапи расм ба Панҷ ишора шудааст, на ба самти воқеии ҷуғрофӣ. Пайваст кардани роҳ ва ба замини ҷаҳон шинондани тамоми маҳалла марҳилаи ҷудогона аст.

## Assets and checks

- `yozgand-map.png`: 1920 × 1260 Tajik preview; `yozgand-map.svg`: self-contained scalable master.
- `yozgand-plan.json`: 20 source homes, gates, civic clusters, pond-free drinking-water yard, farm and pedestrian graph in **village-local X/Z metres** only. No world anchor.
- `validate.py` → `validation.json`: household totals, parity, footprints and zoning, route reachability for 20 gates and six daily facilities, utility/vet access, isolated animal track and drain setbacks. Planning geometry only, not AAA art certification, Godot navigation, or a terrain/handset test.
- This plan deliberately expands the earlier house-lot-only reservation. A full pad/corridor check must include agricultural and public land before assigning a world anchor.

Branch/data reference: `orom/yanj-two-villages-housing`, verified blobs at `a919be5ab9b30e5a4cf30aa15276ed02a74e0f13`:
`docs/model-inventory/household-40-interiors/{panj-village-building-register.json,panj-address-school-register.json}`.
To regenerate from any checkout: `python3 make.py /path/to/docs/model-inventory/household-40-interiors`, then `python3 validate.py`, then `inkscape yozgand-map.svg --export-type=png --export-filename=yozgand-map.png`. Fonts: DejaVu Sans with Cyrillic; SVG contains no external resource references. All placements of services are project proposals, not legal Tajik construction standards.

### Манбаъҳои мисолӣ барои тарҳ

- [Оби нӯшокӣ дар деҳоти Тоҷикистон (Бонки ҷаҳонӣ)](https://www.worldbank.org/en/news/press-release/2023/02/11/a-new-water-supply-system-to-improve-access-to-water-in-rural-tajikistan-supported-by-the-world-bank).
- [Обёрӣ ва заҳбур (Бонки ҷаҳонӣ)](https://www.worldbank.org/en/news/feature/2020/03/13/in-tajikistan-better-water-resource-management-is-critical-to-food-security-and-livelihoods).
- [Чорводорӣ ва хизматҳои байторӣ, Лолазор (FAO)](https://www.fao.org/digital-villages-initiative/europe/lolazor-village/digital-villages-in-action-in-europe-and-central-asia--focus-on-tajikistan/en).
