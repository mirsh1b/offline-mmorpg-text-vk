extends SceneTree
## End-to-end Game API test for the fourth class, actual equipment and persistence.
## This test never uses production save_path or any user's saved world.
const GameScript=preload("res://scripts/game.gd")
const World=preload("res://scripts/world.gd")
const Combat=preload("res://scripts/combat.gd")
const Economy=preload("res://scripts/economy.gd")
const Party=preload("res://scripts/parties.gd")
const CLASSES=["warrior","assassin","mage","berserker","archer"]
var failures:int=0

func _initialize()->void:
	call_deferred("_run")

func check(ok:bool,label:String)->void:
	if ok:print("PASS ",label)
	else:failures+=1;push_error("FAIL "+label)

func _population(game:Node)->Dictionary:
	var ids:Dictionary={}
	var counts:Dictionary={}
	var correct_weapons:int=0
	for a:Dictionary in game.npcs:
		var id:String=str(a.get("id",""))
		var cls:String=str(a.get("class_id",""))
		if id.is_empty() or ids.has(id):return {}
		ids[id]=[a["nick"],cls,a["avatar"]]
		counts[cls]=int(counts.get(cls,0))+1
		if cls=="berserker" and str(a.get("equipment",{}).get("weapon",{}).get("affinity",""))=="berserker":correct_weapons+=1
	return {"ids":ids,"counts":counts,"berserker_weapons":correct_weapons}

func _run()->void:
	var game:Node=root.get_node("Game")
	game.set_process(false)
	game.save_enabled=false
	check(GameScript.CLASSES.size()==5 and World.CLASSES.size()==5 and Combat.CLASS_DATA.size()==5,"canonical five classes are registered in Game world and combat")
	for cls in CLASSES:
		check(cls in GameScript.CLASSES and cls in World.CLASSES and Combat.CLASS_DATA.has(cls),"canonical ID "+cls)
	if failures>0:
		quit(1);return
	for cls in CLASSES:
		var p:Dictionary=game.make_actor("QA "+cls,cls,0,"f2p","probe_"+cls)
		check(p["class_id"]==cls and p["level"]==1 and p["equipment"].size()==7,"normal starter actor "+cls)
		check(str(p["equipment"]["weapon"].get("affinity",""))==cls,"actual starter weapon "+cls)
		check(Economy.gear_visual_tier(p)==0,"starter appearance "+cls)
		check(not Combat.skills(cls).is_empty() and Combat.power(p)>0,"real class skills/stat registration "+cls)
	check(Party.role({"class_id":"berserker"})!=Party.role({"class_id":"mage"}),"berserker party role not mage fallback")
	check(Party.role({"class_id":"archer"})=="Дальний физический урон" and Party.role({"class_id":"archer"})!=Party.role({"class_id":"mage"}),"archer physical ranged party role")
	# Explicit gate fixture; ordinary stage catalog and Game resolver stay real.
	# Party uses this same per-member context for individual reward settlement.
	for cls in CLASSES:
		var probe:Dictionary=game.make_actor("QA set "+cls,cls,0,"f2p","probe_set_"+cls)
		probe["level"]=75
		for i in range(5):
			probe["progress"][str(i)]=4
		probe["progress"]["elite_0"]=2
		var context:Dictionary=game._dungeon_context(probe,0,3,"elite")
		var expected_family:String=cls if cls in ["berserker","archer"] else "arcanum"
		check(context.get("ok",false) and context.get("loot",{}).get("set_family","")==expected_family,"existing targeted set source plus actual new ranged/melee class family "+cls)
	check(not game.create_character("Неверный",0,"invalid","QA","f2p",1917).get("ok",false),"invalid class rejected before creating world")
	# Unique disposable save, never reset/remove an existing file.
	game.save_path="user://prestige_fresh_%d.save"%OS.get_process_id()
	game.save_enabled=true
	check(game.create_character("Берсерк QA",0,"berserker","Пять классов QA","f2p",887159).get("saved",false),"real new world with human berserker saved")
	if game.player.is_empty():
		game.save_enabled=false;quit(1);return
	game.set_speed(0)
	var pop:=_population(game)
	check(not pop.is_empty() and pop["ids"].size()==1000,"new world contains 1000 distinct persistent NPCs")
	if pop.is_empty():
		game.save_enabled=false;quit(1);return
	for cls in CLASSES:
		check(int(pop["counts"].get(cls,0))>0,"new world genuinely contains "+cls)
	check(int(pop["counts"].get("berserker",0))==int(pop["berserker_weapons"]),"every new NPC berserker started with a legitimate two-handed weapon")
	print("POPULATION ",pop["counts"])
	check(game.player["class_id"]=="berserker","no fallback to warrior for creation")
	check(game.claim_daily().get("ok",false),"ordinary daily reward available")
	var buy:Dictionary=game.buy_gear("weapon")
	check(buy.get("ok",false) and buy.get("item",{}).get("affinity","")=="berserker","genuine shop purchase supplies compatible weapon")
	if buy.get("ok",false):
		check(game.equip(str(buy["item"]["id"])).get("ok",false),"actual two-handed weapon can be equipped")
	# Explicit owned-loot fixture: a berserker can own/trade other weapon types
	# but cannot wield them or have quick-equip silently bypass the rule.
	var incompatible:=Economy.generate_item(1,[0,0,0,0,0,100],game.rng,"QA", "weapon", "warrior")
	check(Economy.assign_reward_item(game.player,incompatible,"qa-real-owned-incompatible").get("ok",false),"distinct foreign-affinity weapon is ownable")
	var before_equip:Dictionary=game.player.duplicate(true)
	check(not game.equip(str(incompatible["id"])).get("ok",false) and game.player==before_equip,"incompatible direct equip rejected atomically")
	check(game.quick_equip().get("ok",false) and game.player["equipment"]["weapon"].get("affinity","")=="berserker","quick equip preserves two-handed weapon")
	check(not Economy.find_item(game.player,str(incompatible["id"])).is_empty(),"incompatible item remains owned")
	var win:bool=false
	for attempt in range(4):
		var fight:Dictionary=game.player_dungeon(0,1)
		check(fight.get("ok",false) and fight.get("a",{}).get("class_id","")=="berserker","real solo fight routed through fourth-class combat")
		if fight.get("won",false) or int(fight.get("winner",1))==0:
			win=true;check(not fight.get("reward",{}).is_empty(),"won battle settles real loot/XP");break
	check(win and int(game.player.get("progress",{}).get("0",0))>=1,"starter berserker can clear first dungeon")
	var combat_totals:Dictionary=game.player.get("combat_stats_totals",{})
	check(combat_totals.has("rage_gained") and combat_totals.has("rage_spent") and combat_totals.has("cleave_hits") and combat_totals.has("cleave_damage"),"real class-specific combat statistics are recorded durably")
	check(int(combat_totals.get("rage_spent",0))<=int(combat_totals.get("rage_gained",0)) and int(combat_totals.get("cleave_damage",0))<=int(combat_totals.get("damage",0)),"rage and cleave statistics are actual subcounts")
	var rival:Dictionary={}
	for npc in game.npcs:
		if str(npc["class_id"])=="warrior":rival=npc;break
	check(not rival.is_empty(),"real PVP opponent from persistent population")
	if rival.is_empty():
		game.save_enabled=false;quit(1);return
	var rival_id:String=str(rival["id"])
	var rating_sum:int=int(game.player["rating"])+int(rival["rating"])
	var begin:Dictionary=game.player_arena(rival_id,true)
	check(begin.get("ok",false) and not game.manual_pending.is_empty(),"berserker enters real manual PvP")
	if not game.manual_pending.is_empty():
		var state:Dictionary=game.manual_state()
		var choice:Dictionary=state.get("choice",{})
		check(state.get("units",[]).size()==2 and choice.get("waiting",false),"real two-actor snapshot and actionable manual turn")
		var step:Dictionary=game.manual_step(int(choice["recommended_target"]),str(choice["recommended_skill"]))
		check(step.get("ok",false),"manual berserker turn accepted")
		if not game.manual_pending.is_empty():
			var pending:Dictionary=game.manual_pending.duplicate(true)
			check(game.load_game(false) and game.manual_pending==pending,"new class combat session and journal remain serializable")
			var completed:Dictionary=game.manual_auto()
			check(completed.get("ok",false) and completed.get("kind","")=="arena" and game.manual_pending.is_empty(),"berserker actual arena settlement")
		check(int(game.player["rating"])+int(game.get_actor(rival_id)["rating"])==rating_sum,"existing conserved arena rating transaction")
		check(not game.manual_auto().get("ok",false),"manual award cannot replay")
	game.advance_minutes(30,false)
	check(game.npcs.size()==1000 and _population(game)["ids"]==pop["ids"],"new five-class world continues living without class/ID rewrites")
	var starter_or_earned:int=Economy.gear_visual_tier(game.player)
	var actual:Dictionary=game.player.duplicate(true)
	check(game.save_game(),"new class full-world save")
	var npcs:Array=game.npcs.duplicate(true)
	var rng_state:int=game.rng.state
	check(game.load_game(false) and game.player==actual and game.npcs==npcs and game.rng.state==rng_state,"new class save round-trip exact")
	check(Economy.gear_visual_tier(game.player)==starter_or_earned,"gear appearance remains derived after load")
	game.save_enabled=false
	print("PRESTIGE GAME INTEGRATION failures=",failures)
	quit(0 if failures==0 else 1)
