"""OROM level-design calculator, not a real vehicle operation/safety guide.

Use SI units internally.  Mass and drag area from BMW's M5 CS tech sheet.
Rolling coefficient and air density are declared scenario assumptions.
This reports resistance, not acceleration; tyre/gear thrust must be modelled separately.
"""
import argparse,json,math
G=9.80665
BMW_MASS_KG=1900.0
BMW_DRAG_AREA_M2=.80
def road_load(speed_kmh, grade_percent, mass_kg=BMW_MASS_KG, cd_area=BMW_DRAG_AREA_M2, rho=1.225, crr=.013):
    if not all(map(math.isfinite,(speed_kmh,grade_percent,mass_kg,cd_area,rho,crr))) or min(speed_kmh,cd_area,rho,crr)<0 or mass_kg<=0:
        raise ValueError('invalid road-load inputs')
    speed=speed_kmh/3.6
    angle=math.atan(grade_percent/100.)
    rolling=mass_kg*G*crr*math.cos(angle)
    aero=.5*rho*cd_area*speed*speed
    climbing=mass_kg*G*math.sin(angle)
    return dict(speed_kmh=speed_kmh,grade_percent=grade_percent,rolling_n=rolling,aero_n=aero,grade_n=climbing,
                total_tractive_n=rolling+aero+climbing,required_wheel_kw=(rolling+aero+climbing)*speed/1000.)
def crest_support(speed_kmh,radius_m,angle_deg=0.):
    if not all(map(math.isfinite,(speed_kmh,radius_m,angle_deg))) or speed_kmh<0 or radius_m<=0 or abs(angle_deg)>=90:
        raise ValueError('invalid crest scenario')
    # Required normal load per kg at a convex circular crest. Nonpositive is
    # separation of an ideal point mass; tyres, wheelbase and mesh determine runtime behavior.
    return G*math.cos(math.radians(angle_deg))-(speed_kmh/3.6)**2/radius_m
def self_test():
    assert math.isclose(road_load(0,0)['aero_n'],0)
    assert math.isclose(road_load(100,0)['aero_n']/road_load(50,0)['aero_n'],4)
    assert road_load(75,10)['required_wheel_kw']>road_load(75,0)['required_wheel_kw']
    assert road_load(75,-10)['grade_n']<0
    assert math.isclose(road_load(75,0)['rolling_n'],BMW_MASS_KG*G*.013)
    assert crest_support(30,30)>0 and crest_support(80,30)<0
    assert abs(crest_support(3.6*math.sqrt(G*30),30))<1e-10
    print('7 analytical checks passed')
if __name__=='__main__':
    c=argparse.ArgumentParser(description=__doc__)
    c.add_argument('--test',action='store_true');p=c.parse_args()
    if p.test:self_test()
    else: print(json.dumps([road_load(v,g) for v in (50,100,150) for g in (0,10,20)],indent=2))
