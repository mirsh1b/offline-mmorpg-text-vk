extends SceneTree
const GameScript=preload("res://scripts/game.gd")
const Guild=preload("res://scripts/guilds.gd")
const Combat=preload("res://scripts/combat.gd")
const Economy=preload("res://scripts/economy.gd")
var failures:int=0
func _check(condition:bool,label:String)->void:
	if not condition:failures+=1;push_error(label)
func _ready_fixture(game,a:Dictionary)->void:
	# Explicit benchmark setup, not gameplay: real persistent IDs, eligible levels,
	# genuine gear generation, actual group APIs afterwards.
	a["level"]=20;a["online"]=true;a["energy"]=100.0;a["energy_time"]=game.time_min
	for slot in Economy.SLOTS:a["equipment"][slot]=Economy.generate_item(20,[0,30,60,10,0,0],game.rng,"QA",slot,str(a["class_id"]))
func _fill(game,g:Dictionary,target:int)->void:
	for a in game.npcs:
		if g["members"].size()>=target:break
		if not Guild.guild_of(game,a).is_empty():continue
		_ready_fixture(game,a)
		Guild.apply(game,a,str(g["id"]))
func _init()->void:
	var game=GameScript.new();game.save_enabled=false
	game.create_character("QA Mass",0,"warrior","QA War","f2p",57265)
	var player:Dictionary=game.player;player["gold"]=500;_ready_fixture(game,player)
	var mine:Dictionary=Guild.create(game,player,"QA Mass Guild",true)["guild"]
	var enemy:Dictionary={}
	for g in game.guilds:
		if g["id"]!=mine["id"]:enemy=g;break
	var chief:Dictionary=game.get_actor(str(enemy["leader_id"]));_ready_fixture(game,chief)
	for g in [mine,enemy]:
		g["level"]=9;g["open"]=true;g["recruit_target"]=32;g["next_mass_war_at"]=0.0
	_fill(game,mine,29);_fill(game,enemy,30)
	_check(mine["members"].size()==29 and enemy["members"].size()==30,"real 29/30 roster")
	_check(not Guild.mass_war(game,player,str(enemy["id"]))["ok"] and game.energy_of(player)==100,"no filler if short one")
	_fill(game,mine,30)
	_check(Guild.mass_ready(game,str(mine["id"]))["ready"] and Guild.mass_ready(game,str(enemy["id"]),false)["ready"],"exact online 30 eligibility")
	var normal_before:int=int(mine["rating"])+int(enemy["rating"])
	var mass_before:int=int(mine["mass_rating"])+int(enemy["mass_rating"])
	var prep:Dictionary=Guild.begin_manual_mass_war(game,player,str(enemy["id"]))
	_check(prep["ok"],"actual 30x30 manual formation")
	if prep["ok"]:
		var ctx:Dictionary=prep["context"]
		var session:Dictionary=prep["session"]
		var all_ids:Dictionary={}
		for id in ctx["left_ids"]+ctx["right_ids"]:
			all_ids[id]=true
			_check(game.energy_of(game.get_actor(id))==75,"each of sixty reserved exactly 25 energy")
		_check(all_ids.size()==60 and not Guild.begin_manual_mass_war(game,player,str(enemy["id"]))["ok"],"no duplicate pending")
		var before:int=Time.get_ticks_msec()
		var result:Dictionary=Combat.battle_auto(session)
		var finalized:Dictionary=Guild.finish_manual(game,ctx,result)
		_check(finalized["ok"] and finalized["mass_mode"] and finalized["scoreboard"].size()==60,"real result and all 60 participant stats")
		_check(int(mine["mass_rating"])+int(enemy["mass_rating"])==mass_before and int(mine["rating"])+int(enemy["rating"])==normal_before,"separate zero sum mass rating")
		_check(int(mine["mass_wins"])+int(enemy["mass_wins"])==1 and int(mine["mass_losses"])+int(enemy["mass_losses"])==1,"actual win/loss")
		_check(float(mine["next_mass_war_at"])>=game.time_min+360.0,"separate cooldown")
		_check(not Guild.finish_manual(game,ctx,result)["ok"],"mass receipt replay rejected")
		for id in ctx["left_ids"]+ctx["right_ids"]:_check(game.energy_of(game.get_actor(id))==75,"no second energy debit")
		print("GUILD MASS real roster 60, result=",finalized["winner"]," scoreboard=",finalized["scoreboard"].size()," ms=",Time.get_ticks_msec()-before)
	print("GUILD MASS QA ","PASS" if failures==0 else "FAIL"," failures=",failures)
	game.free();quit(0 if failures==0 else 1)
