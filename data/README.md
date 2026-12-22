# Панҷ (шаҳрак), Хатлон: public points and unplaced records

Checked 2026-12-22. All coordinates are WGS84 in GeoJSON longitude, latitude
order. The OSM Overpass response available on the public Kumi replica was at
2026-07-24 11:04:51 UTC, not a December 2026 database dump or field survey.
Each map object's own edit date is retained independently in panj-pois.geojson.
No positioning has been copied from app imagery, and no old OROM assets were used.

## Mapped points: usable as anchors, not footprints

| Feature | Coordinates (lat, lon for reading) | Source |
|---|---|---|
| Панҷ, settlement label | 37.2422965, 69.0947128 | [OSM node](https://www.openstreetmap.org/node/271755152), edited 2026-02-03 |
| Дорухона, OSM name «нохияи Панч марказ» | 37.2324685, 69.0978871 | [OSM node](https://www.openstreetmap.org/node/5522172621), edited 2018-04-02; business status not verified |
| Меҳмонхонаи «Панҷ» | 37.2363204, 69.0914793 | [OSM node](https://www.openstreetmap.org/node/7071571089), edited 2019-12-20; business status not verified |

The town point is the administrative *seat* in [the Panj District relation](https://www.openstreetmap.org/relation/3281958), not a municipal boundary. The district (OSM admin_level=6) is much larger; do not clip the town to it. The query rectangle (south 37.224, west 69.078, north 37.254, east 69.122) is only a search extent, not the town line.

## Independently reported places: leave unplaced pending an open map or user coordinates

| Place | Public evidence | Geometry status |
|---|---|---|
| Бозори марказии Панҷ | [District administration, 2024-05-02](https://panj.tj/2024/05/02/%D0%B4%D0%B0%D1%80-%D0%BF%D1%80%D0%BE%D0%BA%D1%83%D1%80%D0%B0%D1%82%D1%83%D1%80%D0%B0%D0%B8-%D0%BD%D0%BE%D2%B3%D0%B8%D1%8F%D0%B8-%D0%BF%D0%B0%D0%BD%D2%B7-%D2%B7%D0%B0%D0%BB%D0%B0%D1%81%D0%B0%D0%B8/) discusses market traffic; [2023-08-26 briefing](https://panj.tj/2023/08/26/%D0%BD%D0%B8%D1%88%D0%B0%D1%81%D1%82%D0%B8-%D0%BC%D0%B0%D1%82%D0%B1%D1%83%D0%BE%D1%82%D3%A3-%D0%B4%D0%B0%D1%80-%D0%BD%D0%B0%D0%B7%D0%B4%D0%B8-%D1%80%D0%B0%D0%B8%D1%81%D0%B8-%D0%BD%D0%BE%D2%B3%D0%B8/) discussed moving it. | No relocated venue, entrance, named footprint, or current coordinates verified. |
| Беморхонаи марказии ноҳияи Панҷ | [Tajik government procurement notice](https://eprocurement.gov.tj/tj/announce/index/434604) and [purchasing registry](https://eprocurement.gov.tj/en/register/kzoreg?page=6): 71 Rudaki Street, institution 370002919. | Address confirmed; no open coordinates/footprint matched. |
| Маркази саломатии ноҳияи Панҷ | [Tajik government procurement registry](https://eprocurement.gov.tj/tj/register/kzoreg?page=3) records A. Rudaki Street, Panj township, institution 370002454. | Street confirmed; house/entrance unknown. Do not merge with hospital. |
| Мактаби №1-и Панҷ | [NSIFT education project ESIA, public consultation record p.70](https://sersp.nsift.tj/uploads/1642742114.pdf#page=70) names No.1 as the meeting venue in the Panj township project. | No verified school coordinates; the document's text coordinates describe the settlement, not the school. |
| Маркази таълимии ҷавонон | [NSIFT document p.59](https://sersp.nsift.tj/uploads/1642742114.pdf#page=59): 50 Solagii Kushunhoi Sarhadi Street, Panj township, 8 classrooms, plot No. 2 of quarter 5. | Official project/parcel reference; verified completion/geodetic position not available from these text sources. No map imagery reused. |
| Кӯдакистон №1, №3 | [Tajik procurement registry](https://eprocurement.gov.tj/en/register/kzoreg?page=23) reports Nos.1/3 on 20-solagii Istiqloliyat and M. Atovulloev Streets respectively. | Streets only; neither school nor coordinates. |
| New shopping center / hotel | [Khatlon regional administration, 2024-09-02](https://khatlon.tj/?p=8387&lang=en) reports shopping on first floor, hotel on second floor in the district center. | No tie to the 2019 OSM Panj Hotel marker; do not assume they are the same building. |
| «Дилноз», grocery shop | [Bank Eskhata’s participating merchant listing, p.37](https://eskhata.com/upload/sprint.editor/4bf/7bpod93n9j5we5snz7rslw01s3zain5j/%D0%A2%D0%BE%D1%80%D0%B3%D0%BE%D0%B2%D1%8B%D0%B5%20%D1%82%D0%BE%D1%87%D0%BA%D0%B8%20QR.pdf#page=37): 56 A. Rudaki Street, Panj township. | Business operator's list, not survey. No found matching coordinate. |

Do not import the misleading search results for [the bazaar in Balkh](https://www.openstreetmap.org/node/7012471263) and [N:10 in Balkh](https://www.openstreetmap.org/way/749602981). Also excluded: Ministerial STEM project for school №10 in [16 Solagii Istiqloliyat village](https://maorif.tj/index.php/ads/invitation-for-bids) in Panj *District*, not verified as town; the similarly named Panj free economic zone is in [Jayhun District](https://fezpanj.tj/en/general-information/).

## Reuse

Compile with python make_pois.py inside this directory. This reads the recorded raw Overpass fetch, not a downloaded screenshot. © OpenStreetMap contributors, [ODbL 1.0](https://www.openstreetmap.org/copyright): retain attribution next to a published OSM-derived map, and keep the source extract separately attributable. Government and merchant links are independent factual references, not sources of included geometry.

### Unresolved map listing
[Google Maps town view](https://www.google.com/maps/search/Panj%2C%20Panj%20District%2C%20Khatlon%20Region%2C%20Tajikistan) was available in limited view. A map-linked listing calls a hospital Karabolo (`64G3+R7P`, A-385); independent records confirm the Central Hospital at 71 Rudaki Street, but no source checked so far establishes that those are the same feature or pins the entrance. Keep the hospital, market and School No. 1 unplaced until corroborated. Candidates and source links are evidence, not feature geometry.
