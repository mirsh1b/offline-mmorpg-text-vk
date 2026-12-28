extends RefCounted
## Pure presentation counters for the actually shown combat prefix.
## No actor lookup, combat calculation, RNG, clock or game mutation.
var consumed:int=0
var damage:Array[int]=[0,0]
var healing:Array[int]=[0,0]
var absorbed:Array[int]=[0,0]
var initiative_elapsed:float=0.0

func reset()->void:
	consumed=0;damage=[0,0];healing=[0,0];absorbed=[0,0];initiative_elapsed=0.0

func advance(events:Array,visible_count:int)->void:
	var limit:int=clampi(visible_count,0,events.size())
	if limit<consumed:reset()
	while consumed<limit:
		var ev:Variant=events[consumed];consumed+=1
		if not ev is Dictionary:continue
		var clock:Variant=ev.get("time")
		if (clock is float or clock is int) and is_finite(float(clock)) and float(clock)>=0.0:initiative_elapsed=maxf(initiative_elapsed,float(clock))
		var side:Variant=ev.get("actor_side");var target:Variant=ev.get("target_side")
		if not side is int or not side in [0,1] or not target is int or not target in [0,1]:continue
		if ev.get("kind") in ["attack","dot","reflect"]:
			if ev.get("damage") is int and int(ev["damage"])>=0:damage[int(side)]+=int(ev["damage"])
			if ev.get("absorbed") is int and int(ev["absorbed"])>=0:absorbed[int(target)]+=int(ev["absorbed"])
		elif ev.get("kind")=="heal" and ev.get("amount") is int and int(ev["amount"])>=0:healing[int(side)]+=int(ev["amount"])

# Final totals are the actual engine's completed result, also for compact or
# intentionally omitted event history. Only call at the terminal view.
func terminal(result:Dictionary)->void:
	var elapsed:Variant=result.get("canonical_duration")
	if (elapsed is int or elapsed is float) and is_finite(float(elapsed)) and float(elapsed)>=0.0:initiative_elapsed=float(elapsed)
	for side in [0,1]:
		var prefix:String="a" if side==0 else "b"
		var dealt:Variant=result.get(prefix+"_damage");var restored:Variant=result.get(prefix+"_healing")
		if dealt is int and int(dealt)>=0:damage[side]=int(dealt)
		if restored is int and int(restored)>=0:healing[side]=int(restored)

func dps(side:int)->String:
	if not side in [0,1] or initiative_elapsed<=0.0:return "—"
	return str(roundi(float(damage[side])/initiative_elapsed))
