extends SceneTree
## Two physical, same-class held gear histories on actual seeded F2P residents.
## Level, cleared stages and one-hot fixture gear are explicit QA setup; no
## natural loot/time claim. NPC choices and canonical combat/receipts are real.
const E=preload("res://scripts/economy.gd")
const W=preload("res://scripts/world.gd")
const C=preload("res://scripts/combat.gd")
const S=preload("res://scripts/activity_scheduler.gd")
const Worker=preload("res://scripts/activity_combat_worker.gd")
var game:Node
var checks:int=0
var failures:int=0
func _initialize()->void:_run.call_deferred()
func check(ok:bool,label:String)->bool:
	checks+=1
	if not ok:failures+=1;printerr("B12_C05_FAIL ",label)
	return ok
func _fixture_piece(a:Dictionary,rng:RandomNumberGenerator,slot:String,level:int,family:String,affinity:String,rarity:int)->Dictionary:
	var weights:Array=[0,0,0,0,0,0];weights[rarity]=100
	var item:Dictionary=E.generate_item(level,weights,rng,"QA isolated physical fixture",slot,affinity,family,1.0 if not family.is_empty() else 0.0)
	return item if check(E.assign_reward_item(a,item).get("ok",false),"physical fixture custody") else {}
func _prepare(a:Dictionary,stale:bool,partial:bool=false)->void:
	a["level"]=100;a["xp"]=0;a["progress"]={};a["energy"]=100.0;a["energy_time"]=game.time_min
	a["online"]=true;a["session_end"]=game.time_min+120.0;a["next_action"]=game.time_min+120.0;a["break_until"]=0.0
	a["archetype"]="PvE-фармер";a["identity"]={"ambition":0.9,"frugality":0.3,"favorite_dungeon":-1,"favorite_slot":"weapon","preferred_activity":"Подземелья"};a["profile"]["risk"]=0.9;a["profile"]["builds"]=0.9;a["profile"]["luck"]=0.5;a["profile"]["persistence"]=0.8;a["season"]["focus"]="Подземелья"
	for mode in ["normal","elite","heroic"]:
		for d in C.dungeons(mode):a["progress"][C.progress_key(mode,int(d["id"]))]=d["stages"].size()
	if partial:
		for d in C.dungeons("heroic"):a["progress"][C.progress_key("heroic",int(d["id"]))]=3
		a["profile"]["risk"]=0.2;a["profile"]["luck"]=0.4
	var cls:String=str(a["class_id"]);var family:String=W.wanted_set_family(a)
	var rng:=RandomNumberGenerator.new();rng.seed=5911205
	for slot in E.SLOTS:
		var worn:Dictionary=_fixture_piece(a,rng,slot,80 if partial else 100,"",cls,2 if partial else 4)
		check(E.equip(a,str(worn["id"])).get("ok",false),"wear actual owned endgame baseline")
		_fixture_piece(a,rng,slot,30 if stale else 95,family,cls,2)
	check(S.transition_presence(game,str(a["id"]),true).get("ok",false),"real fixture presence")
func _verify_job(a:Dictionary,id:String,mode:String,job:Dictionary)->void:
	var ctx:Dictionary=job.get("context",{});var entry:Dictionary=C.stage_info(int(ctx.get("dungeon_id",-1)),int(ctx.get("stage",0)),str(ctx.get("difficulty","")))
	var loot:Dictionary=ctx.get("loot",{});var player_clone:Dictionary=a.duplicate(true);player_clone["id"]="player"
	var player_ctx:Dictionary=game._dungeon_context(player_clone,int(ctx.get("dungeon_id",-1)),int(ctx.get("stage",0)),str(ctx.get("difficulty","")))
	check(job.get("kind")=="dungeon" and job.get("real_ids",[])==[str(a["id"])] and job.get("status")=="reserved","actual NPC reserved solo job")
	check(not entry.is_empty() and loot.get("weights")==entry.get("loot_weights") and loot.get("chance")==entry.get("loot_chance") and loot.get("set_chance")==entry.get("set_chance") and loot.get("tier")==entry.get("loot_tier") and loot==player_ctx.get("loot"),"identical NPC/player canonical reward odds and catalog")
	print("B12_C05_RESERVE ",mode," id=",id," actor=",a["id"]," difficulty=",ctx.get("difficulty")," stage=",ctx.get("dungeon_id"),":",ctx.get("stage")," tier=",loot.get("tier")," chance=",loot.get("chance")," weights=",loot.get("weights")," set=",loot.get("set_family")," set_chance=",loot.get("set_chance"))
func _boundaries(stale:Dictionary,current:Dictionary,family:String)->void:
	check(W.target_set_min_level({"level":94})==1 and W.target_set_min_level({"level":95})==85 and W.target_set_min_level({"level":100})==90,"mature target window boundary")
	var rng:=RandomNumberGenerator.new();rng.seed=5911206
	var sample:Dictionary=stale.duplicate(true)
	var under:Dictionary=_fixture_piece(sample,rng,"ring",89,family,"archer",2)
	var eligible:Dictionary=_fixture_piece(sample,rng,"ring",90,family,"archer",2)
	_fixture_piece(sample,rng,"ring",91,family,"archer",2)
	check(E.can_equip_item(sample,under) and E.can_equip_item(sample,eligible) and W.held_target_set_slots(sample,family,90).size()==1,"level floor only affects goal, distinct existing duplicate slots count once")
	var wrong:Dictionary=_fixture_piece(sample,rng,"weapon",95,family,"berserker",2)
	check(not E.can_equip_item(sample,wrong) and not W.held_target_set_slots(sample,family,90).has("weapon"),"incorrect exclusive weapon cannot fulfill cap set")
	var bow:Dictionary=_fixture_piece(sample,rng,"weapon",100,family,"archer",2)
	sample["level"]=99
	check(not W.held_target_set_slots(sample,family,89).has("weapon"),"future-level weapon does not count")
	sample["level"]=100
	check(E.can_equip_item(sample,bow) and W.held_target_set_slots(sample,family,90).has("weapon"),"compatible real weapon counts on reaching level")
	bow["owner_id"]="other_qa_clone" # corrupt detached fixture only
	check(not W.held_target_set_slots(sample,family,90).has("weapon"),"foreign item cannot count toward owner goal")
	var drive:float=W.target_set_farm_drive(stale,family,false)
	var old_stage:Dictionary=C.stage_info(4,3,"elite");var new_stage:Dictionary=C.stage_info(4,3,"heroic")
	check(W.target_set_stage_value(old_stage,family,drive)>0.0 and W.target_set_stage_value(old_stage,family,drive,90)==0.0,"underlevel target drop cannot satisfy mature gear")
	var empty_collector:Dictionary=E.init_player({"id":"qa_discovery","class_id":"archer","level":100},"f2p",rng)
	var discover:float=W._target_set_discovery_drive(empty_collector,family)
	check(discover>0.0 and is_equal_approx(W.target_set_stage_value(old_stage,family,drive,90,discover),W.target_set_stage_value(old_stage,family,discover)),"distinct collection history can still target old dungeon")
	var target_values:Dictionary={}
	for cls in W.CLASSES:
		var wanted:String=W.wanted_set_family({"class_id":cls})
		var n:int=1 if cls=="warrior" else (2 if cls=="assassin" else 3)
		var stage:Dictionary=C.stage_info(4,n,"heroic")
		var values:Dictionary={"target":W.target_set_stage_value(stage,wanted,drive,90),"other":W.target_set_stage_value(C.stage_info(4,2 if n==1 else 1,"heroic"),wanted,drive,90),"any":W.target_set_stage_value(C.stage_info(4,4,"heroic"),wanted,drive,90)}
		check(values["target"]>values["any"] and values["any"]>0.0 and values["other"]==0.0,"exact appropriate target score "+cls)
		target_values[cls]=values
	print("B12_C05_TARGET_VALUES ",JSON.stringify(target_values)," old_value=",W.target_set_stage_value(old_stage,family,drive,90)," new_value=",W.target_set_stage_value(new_stage,family,drive,90))
func _run()->void:
	game=root.get_node("Game");game.set_process(false);game.save_enabled=false;game.activity_worker_count=1;game.save_path="user://b12_c05_intent_%d.save"%OS.get_process_id()
	var args:PackedStringArray=OS.get_cmdline_user_args();var seed_value:int=int(args[0]) if not args.is_empty() else 591205
	if not check(game.create_character("QA Endgame",0,"archer","QA ONLY F2P", "f2p",seed_value).get("ok",false) and game.activity_scheduler_enabled() and game.npcs.size()==1000,"actual isolated canonical world"):quit(1);return
	game.set_speed(0)
	var pair:Array=[]
	for actor in game.npcs:
		if str(actor.get("class_id",""))=="archer" and str(actor.get("mode",actor.get("budget_mode","")))=="f2p":pair.append(actor)
		if pair.size()==2:break
	if not check(pair.size()==2,"actual seeded same-class F2P pair"):quit(1);return
	for i in pair.size():_prepare(pair[i],i==0,args.size()>1 and args[1]=="partial")
	var stale:Dictionary=pair[0];var current:Dictionary=pair[1];var family:String=W.wanted_set_family(stale)
	check(C.power(stale)==C.power(current) and stale.get("budget")==0 and current.get("budget")==0,"same worn stats and virtual budget; historical loot only differs")
	var before_stale:String=Worker.digest(stale);var before_current:String=Worker.digest(current);var start_rng:int=game.rng.state
	var stale_drive:float=W.target_set_farm_drive(stale,family,false);var current_drive:float=W.target_set_farm_drive(current,family,false)
	print("B12_C05_INTENT seed=",seed_value," stale_held=",W.held_target_set_slots(stale,family).size()," current_held=",W.held_target_set_slots(current,family).size()," stale_drive=",stale_drive," current_drive=",current_drive)
	check(W.held_target_set_slots(stale,family).size()==7 and W.held_target_set_slots(current,family).size()==7,"old and mature seven physical distinct owned pieces still legitimate")
	check(stale_drive>0.0 and current_drive==0.0 and W.target_set_farm_drive(stale,family,true)==stale_drive,"old ownership does not falsely complete current cap gear; old collection fully discovered")
	check(Worker.digest(stale)==before_stale and Worker.digest(current)==before_current and game.rng.state==start_rng,"pure intent never changes actors/history or RNG")
	var low:Dictionary=stale.duplicate(true);low["level"]=94
	check(W.target_set_farm_drive(low,family,false)==0.0,"pre-mature target semantics preserved")
	_boundaries(stale,current,family)
	var jobs:Dictionary={};var snapshots:Dictionary={}
	for i in pair.size():
		var actor:Dictionary=pair[i];var actor_id:String=str(actor["id"]);game.rng.state=start_rng
		snapshots[actor_id]={"gold":actor["gold"],"xp":actor["xp"],"attempts":int(actor.get("metrics",{}).get("pve_attempts",0))}
		if not check(W._farm(game,actor),"actual legal NPC farm decision "+actor_id):continue
		var id:String=S.busy_job(game,actor_id);var job:Dictionary=S.job(game,id)
		if not check(not id.is_empty() and not job.is_empty(),"canonical reservation exists"):continue
		_verify_job(actor,id,"stale" if i==0 else "current",job);jobs[id]=actor_id
		check(actor["gold"]==snapshots[actor_id]["gold"] and actor["xp"]==snapshots[actor_id]["xp"],"no immediate reward")
	if not check(jobs.size()==2,"both real paired reservations"):quit(1);return
	check(game.activity_process_due_until(S.now_ms(game)).get("ok",false),"actual compute at start")
	var max_due:int=0;var expected:Dictionary={}
	for id in jobs:
		var job:Dictionary=S.job(game,id);var due:int=int(job.get("end_ms",0))
		check(job.get("status")=="timed" and due>S.now_ms(game) and Worker.digest(job.get("result",{}))==job.get("digest"),"actual timed result identity "+id)
		expected[id]={"due":due,"digest":job.get("digest"),"winner":job.get("result",{}).get("winner",-1)};max_due=maxi(max_due,due)
	check(game.activity_process_due_until(max_due).get("ok",false) and str(game.activity_status().get("clock_error","")).is_empty(),"actual due settlement")
	for id in jobs:
		var actor:Dictionary=game.get_actor(jobs[id]);var rec:Array=game.activity_data.get("receipts",[]).filter(func(r):return r.get("id")==id)
		check(rec.size()==1 and S.job(game,id).is_empty() and rec[0].get("digest")==expected[id]["digest"] and int(rec[0].get("end_ms",-1))==expected[id]["due"],"unique canonical completion "+id)
		check(int(actor.get("metrics",{}).get("pve_attempts",0))==int(snapshots[jobs[id]]["attempts"])+1 and int(actor["level"])==100,"real capped NPC fight, no level overflow")
		print("B12_C05_RECEIPT id=",id," status=",expected[id]," gold_delta=",int(actor["gold"])-int(snapshots[jobs[id]]["gold"])," xp_delta=",int(actor["xp"])-int(snapshots[jobs[id]]["xp"]))
	check(not game.save_enabled,"no live save")
	print("B12_C05_RESULT checks=",checks," failures=",failures)
	quit(failures)
