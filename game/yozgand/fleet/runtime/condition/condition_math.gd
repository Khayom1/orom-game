extends RefCounted
## Native sub-metre/sub-second lift of accepted d1b37f19 LR-119 tuning.
## Pure integer algebra. Never reads a save or decides service authority.
const COMPONENTS := ["tires","brakes","suspension","steering","engine","cooling","transmission","battery","body"]
const PHYS := ["tires","brakes","suspension","steering","engine","transmission"]
const MAX := 9_007_199_254_740_991
const WEAR_DEN := 30_000_000_000_000
const FUEL_DEN := 270_000_000_000
const PROFILE := {"rural_hatch":[45000,75,650,10000],
 "farm_pickup":[70000,115,850,10800],"district_minibus":[80000,128,950,11500]}
const THRESHOLDS := {"tires":1000,"brakes":1700,"suspension":1400,"steering":1700,
 "engine":1300,"cooling":1000,"transmission":1500,"body":2000}
const SHARES := {
 "front":[1800,2400,5800,6800,5500,9500,2700,3500,9600],
 "side":[5100,2400,7800,3700,700,1300,1000,500,9500],
 "rear":[2500,1900,4900,800,900,900,1000,1000,8900],
 "underbody":[3500,5400,7800,4500,2200,1700,6800,500,3300],
}
const CAPS := {"front":["cooling",2600],"side":["suspension",2700],
 "rear":["suspension",3200],"underbody":["transmission",2500]}
const FAULT_CHECKS := ["tires","brakes","suspension","steering","engine","cooling","transmission"]
const JOB := {
 "replace_tires":["tires",9800,10000,38],
 "replace_brakes":["brakes",9400,10000,55],
 "repair_suspension":["suspension",8900,6400,75],
 "repair_steering":["steering",9100,6900,65],
 "rebuild_engine":["engine",8500,6100,150],
 "repair_cooling":["cooling",9350,8900,52],
 "repair_transmission":["transmission",8750,6400,120],
 "replace_battery":["battery",9850,10000,25],
 "repair_body":["body",8500,6400,125],
}
const TOY_TICKS_PER_WORKSHOP_MINUTE := 6

static func allowed(c: Dictionary, fuel: int) -> Dictionary:
 var reasons: Array[String] = []
 for k: String in THRESHOLDS:
  if c[k] <= THRESHOLDS[k]:
   reasons.append(k)
 if not reasons.is_empty():
  return {"drive_permission":"tow_only","recovery_hint":"recover_to_workshop","reasons":reasons,"can_start":false}
 if fuel <= 0:
  return {"drive_permission":"stationary","recovery_hint":"refuel","reasons":["fuel"],"can_start":false}
 if c.battery <= 900:
  return {"drive_permission":"limp","recovery_hint":"inspect_battery","reasons":["battery"],"can_start":false}
 for k: String in FAULT_CHECKS:
  if c[k] <= 4000:
   reasons.append(k)
 return {"drive_permission":"drive" if reasons.is_empty() else "limp",
  "recovery_hint":null if reasons.is_empty() else "inspect_condition","reasons":reasons,"can_start":true}

static func damage_variant(body_bp: int) -> String:
 if body_bp <= 3000:
  return "severe"
 if body_bp <= 6500:
  return "moderate"
 if body_bp <= 9250:
  return "light"
 return "clean"

static func handling(c: Dictionary) -> Dictionary:
 return {"tire_grip":5700+4300*int(c.tires)/10000,
  "brake_authority":5200+4800*int(c.brakes)/10000,
  "suspension_damping":5500+4500*int(c.suspension)/10000,
  "steering_precision":6100+3900*int(c.steering)/10000,
  "engine_power":4800+5200*mini(c.engine,mini(c.cooling,c.transmission))/10000,
  "start_reliability":1500+8500*int(c.battery)/10000,
  "mechanical_reliability":4500+5500*mini(c.engine,mini(c.cooling,c.transmission))/10000,
  "rolling_noise_added":((10000-int(c.tires))*12+(10000-int(c.suspension))*7+(10000-int(c.body))*4)/100,
  "body_damage":10000-int(c.body)}

static func factors(c: Dictionary) -> Dictionary:
 var result := {}
 for k: String in PHYS:
  result[k] = float(c[k])/10000.0
 result.engine = float(mini(c.engine,c.cooling))/10000.0
 return result

static func _rolling(value: int, profile_factor: int) -> int:
 return value*profile_factor/10000

static func _apply_contact(state: Dictionary, row: Dictionary) -> int:
 var c: Dictionary = state.components
 var wear: Dictionary = state.wear_sub
 var severity := 0
 var dv: int = row.impact_delta_v_mm_s
 if dv > 0:
  var zone: String = row.impact_zone
  var dv_over := maxi(0,dv-1200)
  severity = mini(10000,dv_over*dv_over*10000/(19000*19000))
  var distribution: Array = SHARES[zone]
  for j in COMPONENTS.size():
   var k: String = COMPONENTS[j]
   c[k] = maxi(0,c[k]-severity*int(distribution[j])/10000)
  if dv >= 12000:
   var cap: Array = CAPS[zone]
   c.body = mini(c.body,2000)
   c[cap[0]] = mini(c[cap[0]],cap[1])
  for k in COMPONENTS:
   if c[k] == 0:
    wear[k] = 0
 return severity

static func step_with_profile(state: Dictionary, row: Dictionary, combustion: bool, started: bool, pack: Array, free_drive: bool = false) -> Dictionary:
 # The playable district has unlimited fuel and no maintenance grind. Contact
 # damage is still explicit and odometers still progress; the workshop model
 # below keeps its original fuel, wear and servicing rules for other clients.
 if free_drive:
  state.odometer_mm += int(row.distance_mm)
  var hit: int = _apply_contact(state,row) if row.impact_delta_v_mm_s>0 else 0
  return {"fuel_burned_ml":0,"impact_severity_bp":hit,"impact_severe":row.impact_delta_v_mm_s>=12000,
   "coolant_hot":combustion and row.coolant_deci_c>1080}
 # 3000 = lcm(1000 mm/m, 60 ticks/s); the retained remainders therefore
 # preserve the exact LR119 formulas on any compatible uniform whole window.
 var rolling_factor: int = pack[3]
 var mm: int = row.distance_mm
 var moving := 3*mm
 var driven := moving if combustion and row.powered else 0
 var brakes := moving if row.hard_brake else 0
 var on_load := maxi(0,row.load_bp-7000)
 var rough: int = row.roughness_bp
 var thermal := maxi(0,row.coolant_deci_c-1080)*50 if combustion else 0
 var rev := 50 if combustion and row.overrev else 0
 var tire_factor := 10000+rough*7/10+on_load*3/5
 var brake_factor := 10000+on_load*3/5
 var shares := [
  moving*160*_rolling(tire_factor,rolling_factor)+brakes*190*10000,
  (0 if row.towed else moving*95*_rolling(brake_factor,rolling_factor))+brakes*750*brake_factor,
  moving*65*_rolling(10000+rough*2+on_load,rolling_factor),
  moving*25*_rolling(10000+rough*14/10+on_load*3/10,rolling_factor),
  driven*28*(10000+on_load)+(thermal*640+rev*330000)*10000,
  driven*24*(10000+on_load*4/5)+thermal*1600*10000,
  driven*32*(10000+on_load*13/10)+rev*125000*10000,
  driven*10*10000+(3_000_000_000_000 if started else 0),
  moving*15*(maxi(0,rough-7000)+maxi(0,on_load-8000))]
 var c: Dictionary = state.components
 var wear: Dictionary = state.wear_sub
 for j in COMPONENTS.size():
  var k: String = COMPONENTS[j]
  var total: int = wear[k]+shares[j]
  c[k] = maxi(0,c[k]-total/WEAR_DEN)
  wear[k] = total%WEAR_DEN if c[k] > 0 else 0
 var severity := _apply_contact(state,row)
 var mult := 10000+int(row.load_bp)*24/100+rough*22/100
 var burn_num: int = driven*int(pack[1])*mult*9+(50*int(pack[2])*25000 if combustion and not row.powered else 0)
 var fuel_total: int = state.fuel_sub+burn_num
 var prior: int = state.fuel_ml
 state.fuel_ml = maxi(0,prior-fuel_total/FUEL_DEN)
 state.fuel_sub = fuel_total%FUEL_DEN if state.fuel_ml > 0 else 0
 state.odometer_mm += mm
 return {"fuel_burned_ml":prior-int(state.fuel_ml),"impact_severity_bp":severity,
  "impact_severe":row.impact_delta_v_mm_s>=12000,"coolant_hot":combustion and row.coolant_deci_c>1080}

static func repair_plan(k: String, old: int) -> Dictionary:
 if not JOB.has(k):
  return {}
 var job: Array = JOB[k]
 var component: String = job[0]
 if old >= (5000 if component=="body" else 6500):
  return {}
 var after := mini(job[1],old+int(job[2]))
 var minutes: int = int(job[3])+maxi(0,5000-old)/500
 return {"component":component,"before":old,"after":after,"duration_ticks":minutes*TOY_TICKS_PER_WORKSHOP_MINUTE}
