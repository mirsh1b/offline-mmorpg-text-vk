extends RefCounted
## Same disposable current-world proof, after preceding durable checks.
## Mature levels and starting gear are an explicitly controlled QA fixture,
## not a natural levelcap/drop claim. Actual item custody, legal farm
## reservation, chronological settlement and exact receipt are real.
const Economy=preload("res://scripts/economy.gd")
const Combat=preload("res://scripts/combat.gd")
const World=preload("res://scripts/world.gd")
const Scheduler=preload("res://scripts/activity_scheduler.gd")
const Worker=preload("res://scripts/activity_combat_worker.gd")

static func _piece(a:Dictionary,rng:RandomNumberGenerator,slot:String,family:String,level:int,affinity:String,label:String)->Dictionary:
	var item:Dictionary=Economy.generate_item(level,[0,0,0,0,100,0],rng,"QA · целевой комплект",slot,affinity,family,1.0 if not family.is_empty() else 0.0)
	var assigned:Dictionary=Economy.assign_reward_item(a,item,"qa:beta7-set:%s:%s"%[a.id,label])
	return item if assigned.get("ok",false) else {}

static func _catalog_ok()->bool:
	var classes:Array=["warrior","assassin","mage","berserker","archer"]
	for cls in classes:
		var family:String=str(World.CLASS_SET_FAMILIES[cls])
		var target:int=1 if cls=="warrior" else (2 if cls=="assassin" else 3)
		var stage:Dictionary=Combat.stage_info(4,target,"heroic")
		var wrong:Dictionary=Combat.stage_info(4,2 if target==1 else 1,"heroic")
		var any_stage:Dictionary=Combat.stage_info(4,4,"heroic")
		if World.target_set_stage_value(stage,family,1.0)<=0.0 or World.target_set_stage_value(wrong,family,1.0)!=0.0:return false
		var rare:float=0.0;var total:float=0.0
		for i in any_stage.loot_weights.size():
			var weight:float=float(any_stage.loot_weights[i]);total+=weight
			if i>=2:rare+=weight
		var exact:float=2500.0*float(any_stage.set_chance)*rare/maxf(1.0,total)/float(Economy.SET_IDS.size())
		if not is_equal_approx(World.target_set_stage_value(any_stage,family,1.0),exact):return false
	return true

static func verify(game:Node)->bool:
	if game.save_enabled or not game.activity_scheduler_enabled() or game.npcs.size()!=1000 or not _catalog_ok():return false
	var a:Dictionary={}
	for resident in game.npcs:
		if str(resident.get("mode",resident.get("budget_mode","")))!="f2p" or str(resident.get("class_id",""))!="warrior":continue
		if Scheduler.is_busy(game,str(resident.id)) or game.reserved_group_energy(resident)>0:continue
		a=resident;break
	if a.is_empty():return false
	var family:String=World.wanted_set_family(a)
	var rng:=RandomNumberGenerator.new();rng.seed=70673175
	# Explicit mature fixture. Actual assignment records each genuine slot in
	# the lasting collection. No item/rarity is granted by the new decision.
	a["level"]=100;a["xp"]=0
	for mode in ["normal","elite","heroic"]:
		var catalog:Array=Combat.dungeons(mode)
		for ix in catalog.size():a["progress"][Combat.progress_key(mode,ix)]=catalog[ix]["stages"].size()
	a["energy"]=100.0;a["energy_time"]=game.time_min
	var sold_id:String=""
	for slot in Economy.SLOTS:
		var item:Dictionary=_piece(a,rng,slot,family,95,"warrior",slot)
		if item.is_empty():return false
		if slot=="weapon":sold_id=str(item.id)
		elif not Economy.equip(a,str(item.id)).get("ok",false):return false
	if World.held_target_set_slots(a,family).size()!=Economy.SLOTS.size() or World.target_set_farm_drive(a,family,false)!=0.0:return false
	var sold:Dictionary=Economy.sell(a,sold_id)
	if not sold.get("ok",false) or int(sold.get("gold",0))<=0:return false
	if not Economy.find_item(a,sold_id).is_empty():return false
	var alternate:Dictionary=_piece(a,rng,"weapon","",95,"warrior","actual-off-set-weapon")
	if alternate.is_empty() or not Economy.equip(a,str(alternate.id)).get("ok",false):return false
	var duplicate:Dictionary=_piece(a,rng,"ring",family,95,"warrior","duplicate-ring")
	var wrong:Dictionary=_piece(a,rng,"weapon",family,95,"archer","incompatible-bow")
	if duplicate.is_empty() or wrong.is_empty() or Economy.can_equip_item(a,wrong):return false
	var history:int=a.get("collections",{}).get("sets",{}).get(family,{}).size()
	var held:Dictionary=World.held_target_set_slots(a,family)
	if history!=Economy.SLOTS.size() or held.size()!=Economy.SLOTS.size()-1 or held.has("weapon"):return false
	var before_pure:String=Worker.digest(a)
	var drive:float=World.target_set_farm_drive(a,family,false)
	if drive<=0.0 or drive>1.35 or not is_equal_approx(drive,World.target_set_farm_drive(a,family,true)):return false
	# Deliberate cloned negative cases, no mutation or foreign custody in
	# the actual world. A real owned future-level item cannot be worn yet.
	var future:Dictionary=a.duplicate(true);future["level"]=95
	var future_piece:Dictionary=_piece(future,rng,"weapon",family,100,"warrior","future-level")
	if future_piece.is_empty() or Economy.can_equip_item(future,future_piece) or World.held_target_set_slots(future,family).has("weapon"):return false
	var other:Dictionary={}
	for resident in game.npcs:
		if str(resident.id)!=str(a.id):other=resident.duplicate(true);break
	if other.is_empty():return false
	other["level"]=100
	var foreign_piece:Dictionary=_piece(other,rng,"weapon",family,95,"warrior","foreign-owner")
	if foreign_piece.is_empty():return false
	var foreign:Dictionary=a.duplicate(true);foreign["inventory"].append(foreign_piece)
	if World.held_target_set_slots(foreign,family).has("weapon") or Worker.digest(a)!=before_pure:return false
	# Real NPC decision path chooses its stage with the unchanged game RNG.
	# Keep this controlled resident from making another new decision before
	# the captured reservation settles, without changing any existing job.
	a["next_action"]=game.time_min+120.0
	var attempts:int=int(a.get("metrics",{}).get("pve_attempts",0))
	var generation:int=int(game.get("_save_generation"))
	if not World._farm(game,a):return false
	var id:String=str(game.activity_data.get("busy",{}).get(a.id,""))
	var job:Dictionary=Scheduler.job(game,id)
	var context:Dictionary=job.get("context",{})
	if id.is_empty() or job.get("kind")!="dungeon" or job.get("real_ids",[])!=[str(a.id)] or context.get("actor_id")!=a.id:return false
	var difficulty:String=str(context.get("difficulty",""))
	var dungeon:int=int(context.get("dungeon_id",-1));var stage_id:int=int(context.get("stage",0))
	var stage:Dictionary=Combat.stage_info(dungeon,stage_id,difficulty)
	if stage.is_empty() or not Combat.mode_unlocked(a,difficulty) or int(context.get("loot",{}).get("tier",0))!=int(stage.get("loot_tier",-1)):return false
	# Existing chosen source and loot context must agree exactly; choice
	# remains voluntary and may prefer the boss or gold over set pursuit.
	if str(context.get("loot",{}).get("set_family",""))!=str(stage.get("set_family","")):return false
	var due:int=int(job.get("due_ms",-1));var now:int=Scheduler.now_ms(game)
	if due<now:return false
	if due>now:game._advance_world(Scheduler.to_minutes(due-now),false)
	else:game.activity_process_due_until(now)
	var receipts:Array=game.activity_data.get("receipts",[]).filter(func(r):return str(r.get("id",""))==id)
	if receipts.size()!=1 or not Scheduler.job(game,id).is_empty() or Scheduler.now_ms(game)!=due or not str(game.activity_status().get("clock_error","")).is_empty():return false
	var receipt:Dictionary=receipts[0]
	if int(receipt.get("seq",-1))!=int(job.get("seq",-2)) or receipt.get("kind")!="dungeon" or int(receipt.get("end_ms",-1))!=due or str(receipt.get("digest","")).is_empty():return false
	if int(a.get("metrics",{}).get("pve_attempts",0))!=attempts+1 or game.save_enabled or int(game.get("_save_generation"))!=generation:return false
	print("BETA7_SET_INTENT passed=true actor=",a.id," actual_discovered=",history," actual_held=",held.size()," missing_weapon=true drive=",drive," exact_catalog_all_five=true random_any_share=0.2 job=",id," mode=",difficulty," stage=",dungeon,":",stage_id," exact_receipt=",receipt.digest)
	return true
