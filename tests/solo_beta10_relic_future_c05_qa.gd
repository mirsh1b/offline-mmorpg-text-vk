extends SceneTree
## One bounded actual reward-domain/World maintenance journey in an isolated
## canonical F2P world. Equal gear, high-level progress and bag setup are
## explicit QA fixtures, not claimed natural victories or account progression.
## Reward rolls use actual boss tables, unchanged rare+ odds and independent
## identical deterministic seeds for the two real actors; no forced relics.
const E=preload("res://scripts/economy.gd")
const C=preload("res://scripts/combat.gd")
const AI=preload("res://scripts/world.gd")
const S=preload("res://scripts/activity_scheduler.gd")
var game:Node
var checks:int=0
var failures:int=0
var rolls:int=0
func _initialize()->void:_run.call_deferred()
func check(ok:bool,message:String)->bool:
	checks+=1
	if not ok:failures+=1;printerr("BETA10_ECON_FAIL ",message)
	return ok
func _finish()->void:
	game.save_enabled=false
	print("BETA10_RELIC_FUTURE ",checks-failures,"/",checks," checks paired_rolls=",rolls," failures=",failures)
	quit(failures)
func _owned(actor:Dictionary,slot:String,level:int,rarity:int,affinity:String,rng:RandomNumberGenerator)->Dictionary:
	var weights:Array=[0,0,0,0,0,0];weights[rarity]=100
	var i:Dictionary=E.generate_item(level,weights,rng,"QA controlled physical ownership",slot,affinity)
	return i if E.assign_reward_item(actor,i).get("ok",false) else {}
func _same_gear(left:Dictionary,right:Dictionary)->bool:
	var r1:=RandomNumberGenerator.new();var r2:=RandomNumberGenerator.new();r1.seed=721017;r2.seed=721017
	for slot in E.SLOTS:
		var a:Dictionary=_owned(left,slot,75,2,"warrior",r1);var b:Dictionary=_owned(right,slot,75,2,"warrior",r2)
		if a.is_empty() or b.is_empty() or not E.equip(left,a["id"]).get("ok",false) or not E.equip(right,b["id"]).get("ok",false):return false
		if a["id"]==b["id"] or a.get("owner_id")!=left["id"] or b.get("owner_id")!=right["id"] or a["stats"]!=b["stats"]:return false
	return E.gear_score(left)==E.gear_score(right) and C.stats(left)==C.stats(right) and C.power(left)==C.power(right)
func _portable_item(i:Dictionary)->Dictionary:
	var plain:Dictionary=i.duplicate(true)
	for key in ["id","owner_id","origin_owner"]:plain.erase(key)
	return plain
func _paired_relic(left:Dictionary,right:Dictionary,loot:Dictionary,gold:int,xp:int,seed_value:int)->Array:
	var r1:=RandomNumberGenerator.new();var r2:=RandomNumberGenerator.new();r1.seed=seed_value;r2.seed=seed_value
	var expected_gold1:int=roundi(float(gold)*(1.0+float(E.vip_benefits(left["vip"])["gold_bonus"])))
	var expected_gold2:int=roundi(float(gold)*(1.0+float(E.vip_benefits(right["vip"])["gold_bonus"])))
	var expected_xp1:int=roundi(float(xp)*(1.0+float(E.vip_benefits(left["vip"])["xp_bonus"])))
	var expected_xp2:int=roundi(float(xp)*(1.0+float(E.vip_benefits(right["vip"])["xp_bonus"])))
	for attempt in range(1200):
		var a:Dictionary=E.grant_rewards(left,gold,xp,loot,r1);var b:Dictionary=E.grant_rewards(right,gold,xp,loot,r2);rolls+=1
		if not a.get("ok",false) or not b.get("ok",false) or a.get("gold")!=expected_gold1 or b.get("gold")!=expected_gold2 or a.get("xp")!=expected_xp1 or b.get("xp")!=expected_xp2 or a.get("items",[]).size()!=1 or b.get("items",[]).size()!=1:
			check(false,"paired actual gold/XP and guaranteed boss drop at roll "+str(attempt));return []
		var ia:Dictionary=a["items"][0];var ib:Dictionary=b["items"][0]
		if _portable_item(ia)!=_portable_item(ib) or r1.state!=r2.state or ia["id"]==ib["id"] or ia["owner_id"]!=left["id"] or ib["owner_id"]!=right["id"] or int(ia["level"])!=int(loot["tier"]):
			check(false,"same actual rarity/affixes/stats, equal RNG and distinct ownership at roll "+str(attempt));return []
		if bool(ia.get("unique",false)):
			if not check(int(ia["rarity"])>=2 and ia["name"]==loot["unique_item"] and ia["source"]==loot["source"] and E.find_item(left,ia["id"])==ia and E.find_item(right,ib["id"])==ib,"actual named rare+ relic from source after %d paired rolls"%(attempt+1)):return []
			print("BETA10_RELIC_EARNED source=",loot["source"]," rarity=",ia["rarity"]," tier=",ia["level"]," attempt=",attempt+1," paired_gold=",expected_gold1,"/",expected_gold2)
			return [ia["id"],ib["id"]]
	check(false,"no real named result in bounded deterministic reward stream");return []
func _same_fields_snapshot(a:Dictionary)->Dictionary:
	return {"id":a["id"],"gold":a["gold"],"crystals":a["crystals"],"budget":a["budget"],"donated":a["donated"],"vip":a["vip"],"gear":a["equipment"].duplicate(true),"bag":a["inventory"].duplicate(true),"collections":a["collections"].duplicate(true)}
func _run()->void:
	game=root.get_node("Game");game.set_process(false);game.activity_worker_count=1;game.save_enabled=false
	game.save_path="user://solo_beta10_relic_future_%d.save"%OS.get_process_id()
	if not check(game.player.is_empty() and game.create_character("QA реликвии",0,"warrior","QA мир","f2p",928137).get("ok",false) and game.npcs.size()==1000,"actual isolated 1000 resident F2P world"):quit(1);return
	game.set_speed(0)
	var free:Dictionary=game.player;var donor:Dictionary={};var cleaner:Dictionary={}
	for a in game.npcs:
		if donor.is_empty() and a.get("class_id")=="warrior" and a.get("mode") in ["small","medium","whale"] and int(a.get("budget",0))>=499:donor=a
		if cleaner.is_empty() and a.get("class_id")=="archer" and a.get("mode")=="f2p":cleaner=a
		if not donor.is_empty() and not cleaner.is_empty():break
	if not check(not donor.is_empty() and not cleaner.is_empty(),"actual seeded donor and F2P archer residents"): _finish();return
	var donor_id:String=donor["id"];var cleaner_id:String=cleaner["id"]
	var old_budget:int=donor["budget"];var old_spent:int=donor["donated"];var buy:Dictionary=E.buy_crystals(donor,"standard")
	if not check(buy.get("ok",false) and buy.get("virtual_only",false) and int(donor["budget"])==old_budget-499 and int(donor["donated"])==old_spent+499 and int(donor["vip"])>0 and free["budget"]==0 and free["donated"]==0 and free["vip"]==0,"actual virtual purchase creates legitimate VIP, F2P unchanged"): _finish();return
	# Equal-level legal gear and completed prerequisites are controlled setup,
	# not claimed played battles. The production context validates each stage.
	var progress:Dictionary={}
	for difficulty in ["normal","elite","heroic"]:
		for dungeon in range(5):progress[C.progress_key(difficulty,dungeon)]=4
	for actor in [free,donor]:
		actor["level"]=100;actor["xp"]=0;actor["progress"]=progress.duplicate(true)
	if not check(_same_gear(free,donor),"equal same-class real worn item stats with distinct physical owners despite VIP"): _finish();return
	var names:Dictionary={};var pair_contexts:Array=[]
	for difficulty in ["normal","elite","heroic"]:
		for dungeon in range(5):
			var normal:Dictionary=C.dungeons("normal")[dungeon]["stages"][3]
			var stage:Dictionary=C.dungeons(difficulty)[dungeon]["stages"][3]
			var ctx1:Dictionary=game._dungeon_context(free,dungeon,4,difficulty)
			var ctx2:Dictionary=game._dungeon_context(donor,dungeon,4,difficulty)
			if not check(ctx1.get("ok",false) and ctx2.get("ok",false) and E.UNIQUE_BOSS_ITEMS.has(stage["unique_item"]) and stage["unique_item"]==normal["unique_item"] and ctx1["loot"]==ctx2["loot"] and ctx1["loot"]["unique_item"]==stage["unique_item"] and ctx1["loot"]["weights"]==stage["loot_weights"] and ctx1["loot"]["chance"]==stage["loot_chance"] and ctx1["loot"]["tier"]==stage["loot_tier"],"actual canonical relic ID and unchanged real loot context "+difficulty+" dungeon "+str(dungeon)):_finish();return
			names[stage["unique_item"]]=true
			if dungeon==0 and difficulty!="normal":pair_contexts.append(ctx1)
	if not check(names.size()==5 and names.size()==E.UNIQUE_BOSS_ITEMS.size() and is_equal_approx(E.UNIQUE_BOSS_CHANCE,0.01),"all 15 actual boss rows use five original relic identities and existing one-percent rare+ roll"):_finish();return
	var actual_relic_ids:Array=[]
	for i in pair_contexts.size():
		var ctx:Dictionary=pair_contexts[i]
		var pair:Array=_paired_relic(free,donor,ctx["loot"],ctx["gold"],ctx["xp"],70010+i)
		if pair.size()!=2:_finish();return
		actual_relic_ids.append(pair)
	if not check(actual_relic_ids.size()==2 and actual_relic_ids[0][0]!=actual_relic_ids[1][0] and actual_relic_ids[0][1]!=actual_relic_ids[1][1] and free["collections"]["unique"].size()==1 and donor["collections"]["unique"].size()==1 and free["budget"]==0 and free["donated"]==0 and free["vip"]==0 and donor["budget"]==old_budget-499 and donor["donated"]==old_spent+499,"both difficulties grant actual distinct same-line relics, one historical collection entry, no virtual budget changes from loot"):_finish();return
	# Actual early F2P actor receives deliberately controlled ordinary gear
	# from a legitimate next-level item tier; only the best per slot stays.
	cleaner["level"]=4;cleaner["gold"]=1000;cleaner["online"]=true;cleaner["energy"]=100.0;cleaner["energy_time"]=game.time_min;cleaner["session_end"]=game.time_min+120.0;cleaner["break_until"]=0.0;cleaner["next_action"]=game.time_min+60.0
	if not check(S.transition_presence(game,cleaner_id,true).get("ok",false),"actual cleaner presence available"): _finish();return
	var rng:=RandomNumberGenerator.new();rng.seed=830145
	var weapon_common:Dictionary=_owned(cleaner,"weapon",5,0,"archer",rng)
	var weapon_uncommon:Dictionary=_owned(cleaner,"weapon",5,1,"archer",rng)
	var boots:Dictionary=_owned(cleaner,"boots",5,0,"archer",rng)
	var wrong:Dictionary=_owned(cleaner,"weapon",5,0,"warrior",rng)
	var protected:Dictionary=_owned(cleaner,"ring",5,4,"archer",rng)
	if not check(not weapon_common.is_empty() and not weapon_uncommon.is_empty() and not boots.is_empty() and not wrong.is_empty() and not protected.is_empty(),"all actual fixture items registered to F2P NPC"):_finish();return
	for i in 26:
		if _owned(cleaner,"weapon",1,0,"warrior",rng).is_empty():check(false,"physical incompatible vendor stock");_finish();return
	var future:Dictionary=cleaner.duplicate(false);future["level"]=5
	var gain1:float=E.compare_items(future,weapon_common)["score_delta"]
	var gain2:float=E.compare_items(future,weapon_uncommon)["score_delta"]
	var best:Dictionary=weapon_common if gain1>gain2 else weapon_uncommon
	var redundant:Dictionary=weapon_uncommon if gain1>gain2 else weapon_common
	var old_cleaner:Dictionary=_same_fields_snapshot(cleaner)
	var keep:Dictionary=AI._future_gear_keep(cleaner)
	if not check(gain1>0.001 and gain2>0.001 and absf(gain1-gain2)>0.001 and E.compare_items(future,boots)["score_delta"]>0.001 and keep.size()==2 and keep.has(best["id"]) and keep.has(boots["id"]) and not keep.has(redundant["id"]) and not keep.has(wrong["id"]) and not E.can_equip_item(cleaner,best) and E.can_equip_item(future,best) and not E.can_equip_item(future,wrong) and _same_fields_snapshot(cleaner)==old_cleaner,"read-only bounded highest real future upgrades without weakening eligibility or protecting incompatible junk"):_finish();return
	var selected:Array=[];var expected_gold:int=0
	for item in cleaner["inventory"]:
		if int(item["rarity"])==0 and not E.npc_protected_loot(item) and not keep.has(item["id"]):selected.append(item["id"]);expected_gold+=int(item["sell_price"])
	if not check(selected.size()>=26 and selected.has(wrong["id"]) and not selected.has(best["id"]) and not selected.has(boots["id"]) and not selected.has(protected["id"]) and (int(redundant["rarity"])!=0 or selected.has(redundant["id"])),"actual canonical vendor candidates exclude useful future and protected equipment"):_finish();return
	game.save_enabled=true
	if not check(game.save_game(),"fresh isolated committed fixture before timed vendor action"):_finish();return
	if not check(AI._try_maintenance(game,cleaner),"actual NPC policy starts maintenance via canonical scheduler"):_finish();return
	var job:Dictionary=S.job(game,S.busy_job(game,cleaner_id))
	if not check(job.get("kind")=="sell_rarity" and job.get("context",{}).get("actor_id")==cleaner_id,"actual timed ordinary sale job"):_finish();return
	var ids:Array=job["context"]["args"]["item_ids"].duplicate();ids.sort();selected.sort()
	if not check(ids==selected and int(job["context"]["incoming"]["gold"])==expected_gold and _same_fields_snapshot(cleaner)==old_cleaner,"exact selected IDs, incoming gold, no premature bag or wallet mutation"):_finish();return
	if not check(game.activity_process_due_until(int(job["end_ms"])).get("ok",false),"actual canonical timed vendor completion"):_finish();return
	cleaner=game.get_actor(cleaner_id)
	var absent:bool=true
	for id in selected:absent=absent and E.find_item(cleaner,id).is_empty()
	var receipt:Array=game.activity_data["receipts"].filter(func(r):return r.get("id")==job["id"] and r.get("kind")=="sell_rarity")
	# Explicit final state: worn equipment is unchanged, actual IDs sold once,
	# correct value paid, every kept physical item remains exactly owned.
	if not check(absent and E.find_item(cleaner,best["id"]).get("owner_id")==cleaner_id and E.find_item(cleaner,boots["id"]).get("owner_id")==cleaner_id and E.find_item(cleaner,protected["id"]).get("owner_id")==cleaner_id and cleaner["equipment"]==old_cleaner["gear"] and int(cleaner["gold"])==int(old_cleaner["gold"])+expected_gold and receipt.size()==1,"real completed receipt exact gold and physical custody, no worn or future item loss"):_finish();return
	var final:Array=[_same_fields_snapshot(game.player),_same_fields_snapshot(game.get_actor(donor_id)),_same_fields_snapshot(cleaner)]
	if not check(game.save_game() and game.load_game(false),"actual isolated durable save/reload"):_finish();return
	var after:Array=[_same_fields_snapshot(game.player),_same_fields_snapshot(game.get_actor(donor_id)),_same_fields_snapshot(game.get_actor(cleaner_id))]
	var recovered:Array=game.activity_data["receipts"].filter(func(r):return r.get("id")==job["id"] and r.get("kind")=="sell_rarity")
	check(after==final and recovered==receipt and recovered.size()==1,"reload keeps actual F2P/donor relic ownership/collection, future gear and single vendor receipt")
	print("BETA10_FUTURE_VENDOR kept=",keep.size()," sold=",selected.size()," gold=",expected_gold," receipt=",job["id"])
	_finish()
