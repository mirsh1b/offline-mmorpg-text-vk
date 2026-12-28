extends RefCounted
## Called from the existing isolated native hero/gear journey, not a new suite.
## The input is an actual legally equipped fixture NPC; all hypothetical and
## invalid cases use disposable copies, never the active world or its RNG.
const Economy=preload("res://scripts/economy.gd")
const Visual=preload("res://scripts/weapon_upgrade_visual.gd")
const Combat=preload("res://scripts/combat.gd")
const Worker=preload("res://scripts/activity_combat_worker.gd")

static func verify(actor:Dictionary)->bool:
	var before:Dictionary=actor.duplicate(true)
	var rank:int=Visual.level(actor)
	var projection:Dictionary=Worker.project_actor(actor)
	var summary:Dictionary=Combat._summary(projection,Combat.stats(projection),true)
	if int(summary.get("weapon_upgrade",-1))!=rank or int(summary.get("gear_visual_tier",-1))!=Economy.gear_visual_tier(actor) or summary.get("cosmetic_visuals",{})!=Economy.cosmetic_visuals(actor):return false
	var candidate:Dictionary={}
	for held in actor.get("inventory",[]):
		if held is Dictionary and str(held.get("slot",""))=="weapon" and Economy.can_equip_item(actor,held):
			candidate=held;break
	if candidate.is_empty():return false
	var preview:Dictionary=Visual.replacement_preview(actor,candidate)
	var copied:Dictionary=actor.duplicate(true)
	if preview.is_empty() or not Economy.equip(copied,str(candidate["id"])).get("ok",false):return false
	var after:int=Visual.level(copied)
	if preview!={"rank_before":rank,"rank_after":after,"caption_before":Visual.caption(rank),"caption_after":Visual.caption(after)}:return false
	if rank>0:
		for variant in ["owner","class","level"]:
			var invalid:Dictionary=actor.duplicate(true)
			invalid["weapon_upgrade"]=rank
			var weapon:Dictionary=invalid["equipment"]["weapon"]
			match variant:
				"owner":weapon["owner_id"]="qa_foreign"
				"class":weapon["affinity"]="berserker" if str(actor["class_id"])=="archer" else "archer"
				"level":weapon["level"]=int(actor["level"])+1
			if Visual.level(invalid)!=0:return false
	if not Visual.replacement_preview(actor,actor["equipment"]["weapon"]).is_empty():return false
	if Visual.level({"weapon_upgrade":rank})!=rank or Visual.level({"class_id":actor["class_id"]})!=0:return false
	if actor!=before:return false
	print("BETA6_WEAPON_VISUAL_AUTHORITY actor=",actor["id"]," before=",rank," replacement=",after," exact_projection=true pure=true")
	return true
