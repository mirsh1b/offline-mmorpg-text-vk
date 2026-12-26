extends SceneTree
# Controlled counter-basis migration and actual arena receipts. No changes
# to legacy debt, fatigue, player policy, rewards or real Combat engine.
const Burnout=preload("res://scripts/world_burnout.gd")
const World=preload("res://scripts/world.gd")
const Combat=preload("res://scripts/combat.gd")
var game:Node
var failures:int=0
var checks:int=0
func _initialize()->void:_run.call_deferred()
func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:failures+=1;printerr("FAIL: ",label)
func _active_fixture(a:Dictionary,battles:int,losses:int)->void:
	# Only for pre-Game-wiring test base. The final integration produces
	# these same counters directly from actual real receipt entries.
	if not a.has("active_combat_totals"):a["active_combat_totals"]={"version":1,"battles":battles,"losses":losses}
func _fight(a:Dictionary,b:Dictionary,seed:int)->Dictionary:
	var rng:=RandomNumberGenerator.new();rng.seed=seed
	var result:Dictionary=Combat.fight(a,b,rng,false)
	result["a_power_before"]=Combat.power(a);result["b_power_before"]=Combat.power(b)
	result["passive_defense"]=true;result["passive_ids"]=[str(b["id"])];result["reward_seed"]=seed+90
	return World.apply_arena_result(game,a,b,result)
func _run()->void:
	game=root.get_node("Game");game.set_process(false);game.save_enabled=false
	game.save_path="user://world_burnout_active_06_%d.save"%OS.get_process_id()
	game.reset_game();game.rng.seed=581991;game.clock_origin_min=0.0;game.time_min=0.0;game.world_nonce="active-burnout-qa"
	game.player=game.make_actor("Burnout active QA","warrior",0,"f2p","player")
	game.npcs.assign(World.make_npcs(game,8));game._rebuild_actor_index();game._ensure_season()
	var a:Dictionary=game.npcs[0];var b:Dictionary=game.npcs[1]
	a["online"]=true;b["online"]=true
	Burnout.ensure(a,0.0,0.0);Burnout.ensure(b,0.0,0.0)
	var control:Dictionary=b.duplicate(true);_active_fixture(control,0,0)
	# Real canonical-style passive role via actual shared Combat and World
	# settlement. Passive actor gets visible stats/Elo but zero active load.
	var passive_losses:int=0;var actual_active_losses:int=0
	for i in 12:
		game.time_min=float(i+1)
		var result:Dictionary=_fight(a,b,100990+i)
		check(result.get("ok",false),"actual active/passive combat result")
		if result["won"]:passive_losses+=1
		else:actual_active_losses+=1
		# Final production integration: actual actor counters are mandatory.
		check(a.get("active_combat_totals",{}).get("battles")==i+1 and a.get("active_combat_totals",{}).get("losses")==actual_active_losses and b.get("active_combat_totals",{}).get("battles")==0,"actual Game active/passive lifetime counters")
		Burnout.update(game,b,true);Burnout.update(game,control,true)
		check(int(b["burnout_daily_fights"])==0 and int(b["burnout_daily_losses"])==0 and is_equal_approx(float(b["burnout"]),float(control["burnout"])),"actual passive defense creates no active overload beyond equal online minutes")
	check(int(b["combat_stats_totals"]["battles"])==12 and int(b["combat_stats_totals"]["losses"])==passive_losses,"actual all-career passive combat stats retained")
	check(int(b["active_combat_totals"]["battles"])==0 and int(b["active_combat_totals"]["losses"])==0,"actual passive zero active lifetime counts")
	# Actual active reversal is a genuine new action and does count once.
	game.time_min=13.0;var result:Dictionary=_fight(b,a,990481);check(result.get("ok",false),"actual active attacker role reversal")
	check(b["active_combat_totals"]["battles"]==1 and b["active_combat_totals"]["losses"]==(0 if result["won"] else 1),"actual Game adds reversal active receipt")
	Burnout.update(game,b,true)
	check(int(b["burnout_daily_fights"])==1 and int(b["burnout_daily_losses"])==(0 if result["won"] else 1),"new actual active fight applied once")
	var old:Dictionary=b.duplicate(true);Burnout.update(game,b,true)
	check(b==old,"same active lifetime counters cannot double apply")
	# Controlled legacy basis migration: preexisting debt and daily totals
	# remain, new active counts after migration are included exactly once.
	var legacy:Dictionary=game.npcs[2].duplicate(true)
	legacy.erase("active_combat_totals");legacy.erase("burnout_counter_basis")
	legacy["burnout"]=0.37;legacy["burnout_daily_fights"]=4;legacy["burnout_daily_losses"]=2
	legacy["burnout_seen_fights"]=100;legacy["burnout_seen_losses"]=45;legacy["burnout_updated_at"]=game.time_min
	legacy["active_combat_totals"]={"version":1,"battles":2,"losses":1}
	Burnout.update(game,legacy,true)
	check(legacy["burnout_counter_basis"]=="active_v1" and int(legacy["burnout_daily_fights"])==6 and int(legacy["burnout_daily_losses"])==3 and float(legacy["burnout"])>=0.37,"legacy accumulated debt and prior actual daily load preserved; genuinely new active counters counted")
	var migrated:Dictionary=legacy.duplicate(true);Burnout.update(game,legacy,true);check(legacy==migrated,"counter basis migration is once-only")
	legacy["combat_stats_totals"]={"battles":1000,"losses":900}
	var debt:float=float(legacy["burnout"]);Burnout.update(game,legacy,true)
	check(float(legacy["burnout"])==debt and int(legacy["burnout_daily_fights"])==6,"legacy all-participant totals cannot inflate migrated active basis")
	legacy.erase("active_combat_totals");Burnout.update(game,legacy,true)
	check(float(legacy["burnout"])==debt,"missing active basis fails closed, no fallback overload")
	print("WORLD BURNOUT ACTIVE QA ", "PASS" if failures==0 else "FAIL"," checks=",checks," failures=",failures)
	game.save_enabled=false;quit(0 if failures==0 else 1)
