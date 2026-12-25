extends SceneTree
const Guild=preload("res://scripts/guilds.gd")
var failures:=0
func _initialize()->void:call_deferred("_run")
func check(condition:bool,label:String)->void:
	if condition:print("PASS ",label)
	else:push_error("FAIL "+label);failures+=1
func _free(game:Node,excluded:Array)->Dictionary:
	for a in game.npcs:
		if str(a.get("guild_id","" )).is_empty() and not str(a["id"]) in excluded:return a
	return {}
func _run()->void:
	var game:Node=root.get_node("Game")
	game.set_process(false)
	game.save_path="user://mass_war_transaction.save"
	for suffix in ["",".manual"]:
		if FileAccess.file_exists(game.save_path+suffix):DirAccess.remove_absolute(ProjectSettings.globalize_path(game.save_path+suffix))
	game.reset_game()
	check(game.create_character("Полководец",0,"warrior","Тест 30×30","f2p",99173).get("ok",false),"new world")
	check(game.guild_create("Стражи",true).get("ok",false),"actual guild foundation")
	var chief:Dictionary=_free(game,[])
	check(Guild.create(game,chief,"Легион",true).get("ok",false),"actual opponent guild foundation")
	var own_id:=str(game.player["guild_id"]);var enemy_id:=str(chief["guild_id"])
	game.time_min=135.0
	check(not game.guild_mass_war(enemy_id,[],false).get("ok",false),"early mass-war gate")
	# Explicit endgame-only QA fixture: use the same persistent actors and
	# shared guild membership operations; set preconditions without spending
	# hours leveling 60 actors. Actual engine, rewards, Elo and save are real.
	var own:Dictionary=Guild.get_guild(game,own_id);var enemy:Dictionary=Guild.get_guild(game,enemy_id)
	own["level"]=9;enemy["level"]=9
	check(game.guild_set_recruit_policy(32,"mass",true,1).get("ok",false),"real endgame roster policy")
	check(Guild.set_recruit_policy(game,chief,32,"mass",true,1).get("ok",false),"real enemy roster policy")
	var left:Array=["player"];var right:Array=[str(chief["id"])]
	for _i in range(29):
		var a:Dictionary=_free(game,left+right)
		if a.is_empty() or not Guild.apply(game,a,own_id).get("ok",false):break
		left.append(str(a["id"]))
	for _i in range(29):
		var a:Dictionary=_free(game,left+right)
		if a.is_empty() or not Guild.apply(game,a,enemy_id).get("ok",false):break
		right.append(str(a["id"]))
	check(left.size()==30 and right.size()==30,"60 distinct existing real NPC/player IDs in actual guilds")
	if left.size()!=30 or right.size()!=30:quit(1);return
	game.time_min=135.0
	for id in left+right:
		var a:Dictionary=game.get_actor(id)
		a["level"]=20;a["online"]=true;a["energy"]=100.0;a["energy_time"]=game.time_min
	# Ensure the selected manual hero can survive a second decision in a
	# large actual battle; the other 59 remain level20 test fixtures.
	game.player["level"]=100
	var absent:Dictionary=game.get_actor(right[29]);absent["online"]=false
	check(not game.guild_mass_war(enemy_id,left,true).get("ok",false),"reject real 29 ready enemies, no clones")
	absent["online"]=true
	var before:=int(own.get("mass_rating",1000))+int(enemy.get("mass_rating",1000))
	var started_at:=Time.get_ticks_msec()
	var started:Dictionary=game.guild_mass_war(enemy_id,left,true)
	check(started.get("ok",false) and not game.manual_pending.is_empty(),"actual manual 30×30 starts")
	if game.manual_pending.is_empty():print("MASS START ",started);quit(1);return
	var ctx:Dictionary=game.manual_pending["context"].duplicate(true)
	check(ctx["kind"]=="guild_mass_war" and ctx["left_ids"].size()==30 and ctx["right_ids"].size()==30,"exact roster and transaction mode")
	check(game.manual_state().get("units",[]).size()==60,"real 60 unit snapshot")
	for id in left+right:
		if game.energy_of(game.get_actor(id))!=75:failures+=1;push_error("energy not reserved exactly for "+str(id))
	check(game.actor_in_manual_battle(str(left[1])) and game.actor_in_manual_battle(str(right[1])),"both rosters reserved")
	check(not game.do_dungeon(game.get_actor(left[1]),0,1).get("ok",false),"reserved participant cannot run separate fight")
	var choice:Dictionary=game.manual_state()["choice"]
	if choice.get("waiting",false):game.manual_step(int(choice["recommended_target"]),str(choice["recommended_skill"]))
	if not game.manual_pending.is_empty():
		var exact:Dictionary=game.manual_pending.duplicate(true)
		var journal:=FileAccess.open(game.save_path+".manual",FileAccess.READ)
		print("MASS journal bytes=",journal.get_length() if journal!=null else -1," start+step ms=",Time.get_ticks_msec()-started_at)
		journal=null
		check(game.load_game(false) and game.manual_pending==exact,"full mass session + compact journal exact recovery")
	var result:Dictionary=game.manual_auto() if not game.manual_pending.is_empty() else game.last_battle
	check(result.get("ok",false) and game.manual_pending.is_empty(),"actual group mass result")
	check(result.get("initial_units",[]).size()==60 and result.get("contributions",{}).size()==60,"real report for every participant")
	own=Guild.get_guild(game,own_id);enemy=Guild.get_guild(game,enemy_id)
	check(int(own.get("mass_rating",1000))+int(enemy.get("mass_rating",1000))==before,"zero sum separate guild mass Elo")
	check(not Guild.finish_manual(game,ctx,result).get("ok",false),"mass reward cannot settle duplicate")
	check(game.save_game() and game.load_game(false),"mass result actual save")
	check(game.player.get("combat_stats_totals",{}).get("battles",0)==1,"one real stats record per actor")
	game.save_enabled=false
	print("MASS WAR GAME TRANSACTION failures=",failures," total ms=",Time.get_ticks_msec()-started_at)
	quit(0 if failures==0 else 1)
