extends SceneTree
const GameScript = preload("res://scripts/game.gd")
const Guild = preload("res://scripts/guilds.gd")
const Combat = preload("res://scripts/combat.gd")
const Economy = preload("res://scripts/economy.gd")
var failures: int=0

func _check(condition: bool,label:String)->void:
	if not condition:
		failures+=1
		push_error(label)

func _test_actor(game,a:Dictionary,level:int)->void:
	# Explicit QA fixture only, never production simulation: generate real gear
	# of the chosen benchmark level and assign a ready combat roster.
	a["level"]=level
	a["online"]=true
	a["energy"]=100.0
	a["energy_time"]=game.time_min
	for slot in Economy.SLOTS:
		a["equipment"][slot]=Economy.generate_item(level,[0,70,30,0,0,0],game.rng,"QA",slot,str(a["class_id"]))

func _join_available(game,guild:Dictionary,count:int)->Array:
	var result:Array=[]
	for a in game.npcs:
		if result.size()>=count:break
		if not Guild.guild_of(game,a).is_empty():continue
		_test_actor(game,a,8)
		if bool(Guild.apply(game,a,str(guild["id"])).get("ok",false)):
			result.append(a)
	return result

func _init()->void:
	var game=GameScript.new()
	game.save_enabled=false
	game.create_character("QA Leader",0,"mage","QA Guild","f2p",73241)
	_check(game.npcs.size()==GameScript.NPC_COUNT,"1000 world NPC")
	_check(game.guilds.size()>=20,"real NPC guilds at 1000")
	var player:Dictionary=game.player
	_test_actor(game,player,8)
	player["gold"]=500
	var created:Dictionary=Guild.create(game,player,"QA Order",true)
	_check(created["ok"],"guild creation")
	var guild:Dictionary=created["guild"]
	_check(Guild.capacity(guild)==8 and guild["members"].size()==1,"small start capacity")
	_check(Guild.set_recruit_policy(game,player,8,"mass")["ok"],"player policy")
	_check(not Guild.set_recruit_policy(game,player,9,"mass")["ok"],"capacity hard bound")
	var recruits:Array=_join_available(game,guild,4)
	_check(recruits.size()==4 and guild["members"].size()==5,"actual guild roster")
	_check(not Guild.grant_treasury(game,recruits[0],player["id"],1)["ok"],"rank permissions")
	var old_xp:int=int(guild["xp"])
	var old_gold:int=int(player["gold"])
	var old_treasury:int=int(guild["treasury"])
	Guild.contribute(game,player,45)
	Guild.grant_treasury(game,player,str(player["id"]),45)
	_check(guild["xp"]==old_xp and player["gold"]==old_gold and guild["treasury"]==old_treasury,"reversible treasury deposit not fake XP")
	var investment:Dictionary=Guild.invest(game,player,100)
	_check(investment["ok"] and guild["treasury"]==old_treasury-100 and guild["xp"]>old_xp,"irreversible real treasury investment")
	_check(not Guild.invest(game,recruits[0],100)["ok"],"only leader may invest")
	game.time_min=15.0
	var forged:Dictionary={}
	for candidate in game.npcs:
		if Guild.guild_of(game,candidate).is_empty():
			forged=candidate
			break
	_test_actor(game,forged,8)
	forged["guild_id"]=guild["id"]
	var unreserved:int=game.energy_of(player)
	_check(not Guild.begin_manual_raid(game,player,0,[str(recruits[0]["id"]),str(forged["id"])])["ok"] and game.energy_of(player)==unreserved,"forged member rejected before energy")
	forged["guild_id"]=""
	var energy_before:int=game.energy_of(player)
	var prep:Dictionary=Guild.begin_manual_raid(game,player,0)
	_check(prep["ok"],"manual raid preparation: "+str(prep.get("error","")))
	if prep["ok"]:
		_check(game.energy_of(player)==energy_before-20,"energy reserved once before manual turn")
		_check(not Guild.begin_manual_raid(game,player,0)["ok"],"duplicate pending raid refused")
		_check(not Guild.leave(game,player)["ok"],"pending battle roster cannot leave")
		_check(not Guild.kick(game,player,str(recruits[0]["id"]))["ok"],"pending battle roster cannot be kicked")
		var before_xp:int=int(player["xp"])
		var before_lv:int=int(player["level"])
		var sess:Dictionary=bytes_to_var(var_to_bytes(prep["session"]))
		var ctx:Dictionary=bytes_to_var(var_to_bytes(prep["context"]))
		var result:Dictionary=Combat.battle_auto(sess)
		_check(result["team_mode"] and result["left"].size()==5 and result["right"].size()==1,"actual team raid scene")
		_check(result["won"],"QA geared raid victory")
		var forged_result:Dictionary=result.duplicate(true)
		forged_result["initial_units"][0]["id"]="fake"
		_check(not Guild.finish_manual(game,ctx,forged_result)["ok"],"wrong actual roster result rejected")
		var finished:Dictionary=Guild.finish_manual(game,ctx,result)
		_check(finished["ok"] and guild["raid_count"]==1 and guild["raid_wins"]==1,"one real raid finalized")
		_check(game.energy_of(player)==energy_before-20,"no second energy debit")
		_check(int(player["xp"])!=before_xp or int(player["level"])>before_lv,"real raid reward")
		_check(guild["bank"].size()==2,"shared real loot, no per-member duplicate")
		_check(player["cosmetic_achievements"]["raid_receipts"].has(ctx["nonce"]), "actual won raid cosmetic receipt")
		_check(not Economy.record_raid_achievement(player,0,str(ctx["nonce"])), "cosmetic raid receipt cannot be repeated")
		var state:PackedByteArray=var_to_bytes([player,guild])
		_check(not Guild.finish_manual(game,ctx,result)["ok"] and state==var_to_bytes([player,guild]),"replay raid receipt rejected atomically")
		var item:Dictionary=guild["bank"][0]
		var item_id:String=item["id"]
		_check(Guild.allocate_loot(game,player,item_id,str(player["id"]))["ok"],"leader moves bank item")
		_check(guild["bank"].size()==1 and int(player["items_transferred_in"])>=1,"bank transfer real record")
		_check(not Guild.allocate_loot(game,player,item_id,str(player["id"]))["ok"],"no duplicate item allocation")
	# An actual opposing NPC guild has an online roster, with ordinary permission.
	var rival:Dictionary={}
	for g in game.guilds:
		if g["id"]!=guild["id"]:
			rival=g
			break
	rival["open"]=true
	rival["recruit_target"]=Guild.capacity(rival)
	var chief:Dictionary=game.get_actor(str(rival["leader_id"]))
	_test_actor(game,chief,8)
	_join_available(game,rival,4)
	game.time_min=maxf(float(guild["next_war_at"]),float(rival["next_war_at"]))+1.0
	var sum:int=int(guild["rating"])+int(rival["rating"])
	var war_prep:Dictionary=Guild.begin_manual_war(game,player,str(rival["id"]))
	_check(war_prep.get("ok",false),"manual war prep: "+str(war_prep.get("error","")))
	if war_prep.get("ok",false):
		var player_gold:int=int(player["gold"])
		var player_xp:int=int(player["xp"])
		var war_result:Dictionary=Combat.battle_forfeit(war_prep["session"])
		var finalized:Dictionary=Guild.finish_manual(game,war_prep["context"],war_result)
		_check(finalized["ok"] and finalized["winner"]==1,"genuine manual group surrender")
		_check(guild["losses"]==1 and rival["wins"]==1 and int(guild["rating"])+int(rival["rating"])==sum,"zero-sum actual guild Elo")
		_check(int(player["gold"])==player_gold and int(player["xp"])==player_xp,"forfeiting side no reward")
		_check(not Guild.finish_manual(game,war_prep["context"],war_result)["ok"],"war completion receipt idempotent")
	_check(not Guild.kick(game,recruits[0],str(player["id"]))["ok"],"recruit cannot remove leader")
	var size_before:int=guild["members"].size()
	_check(Guild.kick(game,player,str(recruits[0]["id"]))["ok"] and guild["members"].size()==size_before-1 and Guild.guild_of(game,recruits[0]).is_empty(),"canonical membership removed")
	print("GUILD TEAM QA ","PASS" if failures==0 else "FAIL"," failures=",failures," guilds=",game.guilds.size())
	game.free()
	quit(0 if failures==0 else 1)
