"""Reference-informed original visual packaging profiles; metric artwork, not physics trims."""
from dataclasses import dataclass

@dataclass(frozen=True)
class Car:
    key: str
    label: str
    kind: str
    year: int
    length: float
    width: float
    height: float
    wb: float
    track_f: float
    track_r: float
    radius: float
    tire: float
    front: float
    rocker: float
    belt: float
    cabin: tuple[float,float,float,float]
    roof_width: float
    width_run: tuple[float,...]
    nose_drop: float
    tail_drop: float
    face: str
    paint: str
    doors: int
    notes: str

CARS=[
Car("opel_astra_g","Opel Astra G Classic II","hatchback",2007,4.110,1.709,1.425,2.606,1.484,1.460,.301,.195,.862,.227,.818,
    (.252,.417,.745,.903),.733,(.785,.944,1,.998,.991,.947,.849),.143,.051,"astra","silver",4,
    "2007 Polish Z16XEP 1.6 Twinport five-door Classic II continued G (T98) body production in selected markets; not the then-current Astra H. Rounded hatch and swept lamps."),
Car("mercedes_s_class_1999","Mercedes-Benz S-Class W220","saloon",1999,5.038,1.855,1.444,2.960,1.574,1.574,.327,.225,.846,.245,.801,
    (.267,.449,.701,.873),.742,(.765,.957,1,.993,1,.967,.797),.109,.039,"sclass","black",4,
    "European short-wheelbase 1999 W220, not late-market W140 or long W220; soft flowing roof and paired oval lamp cues."),
Car("lada_niva_4x4","Lada Niva 21214","short_4x4",2019,3.740,1.680,1.640,2.200,1.440,1.420,.344,.185,.705,.351,1.015,
    (.290,.413,.846,.952),.828,(.900,.978,1,1,.997,.980,.916),.060,.013,"niva","muted_green",2,
    "AVTOVAZ short three-door body; narrow upright edges, round headlamps and figure-of-square hatch, no Urban add-on."),
Car("toyota_prado_120","Toyota Land Cruiser Prado 120","suv",2006,4.715,1.875,1.870,2.790,1.575,1.575,.387,.265,.855,.380,1.153,
    (.252,.408,.869,.967),.830,(.818,.969,1,1,.995,.983,.895),.115,.026,"prado","white",4,
    "Jan 2006 UK LC5 long five-door 4.0 V6; plain rear spare cover, high squared roof, vertical grille/lamps."),
Car("vaz_2107","VAZ-2107","classic_sedan",2010,4.145,1.620,1.446,2.424,1.365,1.321,.286,.175,.813,.233,.831,
    (.290,.405,.669,.818),.779,(.918,.976,1,.990,.990,.984,.903),.047,.009,"vaz07","beige",4,
    "Squared sedan, tall raised grille, large straight headlamp modules, large bumper skins and square roof edge."),
Car("vaz_2110","VAZ-2110","aero_sedan",2004,4.265,1.680,1.420,2.492,1.400,1.370,.289,.175,.829,.222,.771,
    (.245,.441,.703,.865),.744,(.744,.925,.988,1,.999,.982,.836),.126,.041,"vaz10","dark_blue",4,
    "Long sloping body lines and low wedge-shaped headlamp assemblies; not the 2111 wagon or 2112 hatch."),
Car("vaz_2106","VAZ-2106","classic_sedan",1985,4.166,1.611,1.440,2.424,1.365,1.321,.285,.175,.826,.225,.791,
    (.289,.404,.667,.811),.748,(.897,.979,1,.984,.987,.976,.891),.030,.017,"vaz06","dark_red",4,
    "Four round headlamps, shallow horizontal grille, thin metal bumpers and more softly radiused cabin than 2107."),
Car("daewoo_nexia","Daewoo Nexia N100","saloon",1996,4.482,1.662,1.393,2.520,1.400,1.406,.292,.185,.857,.215,.773,
    (.257,.424,.691,.870),.758,(.835,.946,1,.996,.991,.968,.855),.096,.035,"nexia","gray",4,
    "Early N100 European reference with analogous regional UzDaewoo first-body cue, rectangular slim front lamps and stepped trunk, not Nexia N150 or T250."),
]
PALETTE={
 "white":"#dedbd0","silver":"#adb2b7","gray":"#747c7e","black":"#272a2a",
 "dark_blue":"#344763","beige":"#b7a37e","muted_green":"#536850","dark_red":"#78453b",
}
