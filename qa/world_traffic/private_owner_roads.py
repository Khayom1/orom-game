"""Independently check both recorded lanes for every new household against the shipped road and home maps.

Usage: python3 qa/world_traffic/private_owner_roads.py [game_checkout]
No production generator, network, renderer, or external packages required.
"""
import collections
import json
import math
import pathlib
import sys


def verify(root):
    def read(path):
        return json.loads((root / path).read_text())

    def line_distance(p, a, b):
        dx, dz = b[0] - a[0], b[1] - a[1]
        ll = dx * dx + dz * dz
        t = min(1, max(0, ((p[0] - a[0]) * dx + (p[1] - a[1]) * dz) / ll)) if ll else 0
        return math.dist(p, (a[0] + t * dx, a[1] + t * dz))

    homes = {h['id']: h for h in read('game/people/facade_homes.json')}
    roads = {}
    for name, zone in [('yozgand', 'yozgand'), ('west-neighborhood', 'dehbaland'), ('panj-quarter', 'panj')]:
        area = read(f'game/yozgand/{name}.json')
        roads.update({(zone, r['id']): r for r in area['roads'] + area.get('game_access', [])})
    roster = read('game/people/private_home_cars.json')
    catalog = {x['model'] for x in read('assets/traffic_fleet/roster.json')['models']}
    catalog |= {'opel_astra_g', 'toyota_corolla_s_2012'}
    models, regions = collections.Counter(), collections.Counter()
    pairs, addresses, vehicles = set(), set(), set()
    worst_curb = 0.0
    samples = 0
    for driver, trip in roster.items():
        home, dest = homes[trip['home_id']], homes[trip['destination']]
        assert home['resident_id'] == driver and home['id'] != dest['id'], driver
        assert home['zone'] == dest['zone'] == trip['village'], driver
        assert home['road'] == dest['road'] == trip['road'], driver
        assert trip['model'] in catalog, driver
        models[trip['model']] += 1
        regions[home['zone']] += 1
        pairs.add((driver, home['id']))
        addresses.add((trip['village'], trip['address']))
        vehicles.add(trip['serial'])
        road = roads[(home['zone'], trip['road'])]
        assert not road.get('oneway'), driver
        center = list(zip(road['points'], road['points'][1:]))
        width = road['width_m']
        assert 0 <= trip['start'] < trip['arrival'] < trip['back'] < trip['finish'] < 1440, driver
        for points, (start, end), hours in [(trip['out'], (home, dest), trip['arrival'] - trip['start']), (trip['into'], (dest, home), trip['finish'] - trip['back'])]:
            assert math.dist(points[0], points[-1]) > 20, driver
            for p, place in [(points[0], start), (points[-1], end)]:
                gap = math.dist(p, place['verge'])
                # Across at most a real two-lane road and a reasonable curb.
                assert gap <= width + 2, (driver, gap, width)
                worst_curb = max(worst_curb, gap)
            length = 0
            for a, b in zip(points, points[1:]):
                n = max(1, math.ceil(math.dist(a, b) / 8))
                length += math.dist(a, b)
                for j in range(n + 1):
                    t = j / n
                    p = (a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t)
                    assert min(line_distance(p, c, d) for c, d in center) <= width / 2 + .05, (driver, p)
                samples += n + 1
            expected_speed = 4.8 if home['zone'] == 'panj' else 4.05
            assert abs(length / hours - expected_speed) < .001, driver
    assert len(roster) == len(pairs) == len(addresses) == len(vehicles) == 98
    assert set(regions) == {'yozgand', 'dehbaland', 'panj'} and len(models) > 1
    print(json.dumps({'new_homeowners': len(pairs), 'two_way_routes': len(pairs) * 2, 'on_road_samples': samples, 'max_curb_gap_m': round(worst_curb, 3), 'models': dict(sorted(models.items())), 'new_owner_regions': dict(sorted(regions.items()))}))


if __name__ == '__main__':
    verify(pathlib.Path(sys.argv[1]) if len(sys.argv) > 1 else pathlib.Path(__file__).resolve().parents[2])
