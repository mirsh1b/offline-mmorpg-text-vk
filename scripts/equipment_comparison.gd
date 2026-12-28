extends RefCounted
## Read-only single-slot estimate shared by owned items and actual market lots.
## No equip, item transfer, RNG, wallet or mutation; no estimated win rate.
const Economy=preload("res://scripts/economy.gd")
const Combat=preload("res://scripts/combat.gd")

static func replacement(actor:Dictionary,item:Dictionary)->Dictionary:
	if actor.is_empty() or not Economy.equip_rejection(actor,item).is_empty():return {}
	var hypothetical:Dictionary=actor.duplicate(false)
	var worn:Dictionary=actor.get("equipment",{}).duplicate(false)
	var slot:String=str(item["slot"])
	worn[slot]=item;hypothetical["equipment"]=worn
	var before_stats:Dictionary=Combat.stats(actor)
	var after_stats:Dictionary=Combat.stats(hypothetical)
	var gs_before:int=Economy.gear_score(actor)
	var gs_after:int=Economy.gear_score(hypothetical)
	var power_before:int=Combat.power(actor)
	var power_after:int=Combat.power(hypothetical)
	var delta:Dictionary={}
	for key in Economy.STAT_KEYS:
		# Effective combat stats, including set bonuses and actual caps.
		var change:float=float(after_stats.get(key,0))-float(before_stats.get(key,0))
		if not is_zero_approx(change):delta[key]=change
	return {"hypothetical":hypothetical,"current":actor.get("equipment",{}).get(slot,{}),"gs_before":gs_before,"gs_after":gs_after,"gs_delta":gs_after-gs_before,"power_before":power_before,"power_after":power_after,"power_delta":power_after-power_before,"delta":delta}
