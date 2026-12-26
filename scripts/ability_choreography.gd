extends RefCounted
## Authored solo presentation beats. These are replay seconds only, never
## Combat timing, stats, damage, target selection, rewards, RNG, or proc rules.
## Each actual direct style owns a different anticipation, strike, contact
## hold and recovery. No sprite vertical lift or scale distortion is allowed.
# anticipation, strike, hold, recovery, rest, back-step, backward lean,
# forward lean, contact gap, FX scale.
const PROFILES={
	"steel_slice":[.105,.160,.070,.215,.060,10.0,.085,.115,7.0,.91],
	"shield_bash":[.125,.145,.105,.260,.075,14.0,.095,.135,4.0,1.10],
	"guard_cut":[.080,.145,.065,.185,.060,5.0,.045,.080,12.0,.80],
	"quick_blade":[.055,.112,.040,.150,.045,8.0,.060,.155,6.0,.88],
	"hidden_blade":[.090,.105,.065,.180,.055,12.0,.095,.145,5.0,.96],
	"shadow_cut":[.120,.105,.055,.190,.060,16.0,.075,.105,8.0,1.00],
	"arcane_orb":[.100,.193,.055,.175,.070,4.0,.050,.065,0.0,.88],
	"fire_wave":[.145,.220,.085,.200,.080,5.0,.070,.085,0.0,1.00],
	"arcane_bolt":[.090,.165,.045,.160,.070,3.0,.040,.045,0.0,.86],
	"great_swing":[.125,.165,.090,.245,.070,12.0,.0,.0,7.0,1.03],
	"cleave":[.150,.176,.105,.260,.080,14.0,.0,.0,4.0,1.14],
	"blood_rush":[.105,.143,.090,.245,.070,18.0,.0,.0,5.0,1.12],
	"arrow":[.105,.210,.045,.160,.060,0.0,.0,.0,0.0,.85],
	"aim_arrow":[.205,.180,.070,.195,.065,0.0,.0,.0,0.0,1.03],
	"volley_arrow":[.080,.175,.045,.145,.045,0.0,.0,.0,0.0,.91]
}
static func profile(style:String)->Dictionary:
	if not PROFILES.has(style):return {}
	var p:Array=PROFILES[style]
	return {"anticipation":p[0],"strike":p[1],"hold":p[2],"recovery":p[3],"rest":p[4],"back":p[5],"lean_back":p[6],"lean_forward":p[7],"gap":p[8],"fx_scale":p[9]}
