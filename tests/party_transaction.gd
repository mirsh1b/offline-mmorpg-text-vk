extends SceneTree
const GameScript=preload("res://scripts/game.gd")
const Party=preload("res://scripts/parties.gd")
const Combat=preload("res://scripts/combat.gd")
const Economy=preload("res://scripts/economy.gd")
const Relations=preload("res://scripts/world_relations.gd")
var failures:int=0
func _check(condition:bool,label:String)->void:
	if not condition:
		failures+=1;push_error(label)
func _fixture(game,a:Dictionary,level:int)->void:
	# Explicit QA helper roster fixture, not production progression.
	a["level"]=level;a["online"]=true;a["energy"]=100.0;a["energy_time"]=game.time_min;a["fatigue"]=0.0;a["session_end"]=game.time_min+120.0
	for slot in Economy.SLOTS:a["equipment"][slot]=Economy.generate_item(level,[0,70,30,0,0,0],game.rng,"QA",slot,str(a["class_id"]))
func _init()->void:
	var game=GameScript.new()
	game.save_enabled=false
	game.create_character("QA Carry",0,"mage","QA Parties","f2p",549813)
	_check(game.npcs.size()==GameScript.NPC_COUNT,"real persistent population")
	var player:Dictionary=game.player
	var friend:Dictionary=game.npcs[25]
	var ally:Dictionary=game.npcs[28]
	_fixture(game,friend,8);_fixture(game,ally,6)
	var made:Dictionary=Party.create(game,player,"QA friends",false,3)
	_check(made["ok"],"create real party")
	var p:Dictionary=made["party"]
	_check(Party.invite(game,player,str(friend["id"]))["ok"],"real invitation")
	_check(Party.respond_invite(game,friend,str(p["id"]),true)["ok"],"actual selected NPC joins")
	_check(Party.join(game,ally,str(p["id"]))["ok"],"closed party application")
	_check(Party.decide_application(game,player,str(ally["id"]),true)["ok"] and p["members"].size()==3,"accepted real application")
	_check(Party.set_goal(game,player,0,1,"normal",3,false)["ok"],"legal goal")
	var before_energy:int=game.energy_of(player)
	var before_gold:int=int(player["gold"])
	var prep:Dictionary=Party.begin_manual(game,player,0,1)
	_check(prep["ok"],"actual group manual start")
	if prep["ok"]:
		_check(game.energy_of(player)==before_energy-15 and game.energy_of(friend)==85,"each participant energy reserved")
		_check(not Party.begin_manual(game,player,0,1)["ok"],"duplicate pending battle blocked")
		_check(not Party.leave(game,friend)["ok"],"pending team cannot leave")
		var session:Dictionary=bytes_to_var(var_to_bytes(prep["session"]))
		var ctx:Dictionary=bytes_to_var(var_to_bytes(prep["context"]))
		var r:Dictionary=Combat.battle_auto(session)
		_check(r["won"] and r["team_mode"] and r["left"].size()==3 and r["right"].size()>=2,"actual team vs multiple fixed foes")
		var done:Dictionary=Party.finish_manual(game,ctx,r)
		_check(done["ok"] and player["progress"].get("0",0)==1 and friend["progress"].get("0",0)==1,"actual eligible member progress")
		_check(int(player["gold"])>before_gold and game.energy_of(player)==before_energy-15,"actual rewards, no extra energy")
		var item_ids:Dictionary={}
		for member_reward in done["individual_rewards"].values():
			for it in member_reward.get("items",[]):
				_check(not item_ids.has(it["id"]),"independent reward items")
				item_ids[it["id"]]=true
		var bytes:PackedByteArray=var_to_bytes([p,player,friend,ally])
		_check(not Party.finish_manual(game,ctx,r)["ok"] and bytes==var_to_bytes([p,player,friend,ally]),"nonce replay rejected atomically")
		_check(not Party.run_dungeon(game,player,0,1)["ok"],"cooldown prevents repeated fight")
	# Genuine co-op on multiple game days earns enough mutual trust. Not a
	# simulated relationship change; each receipt follows a real won battle.
	for day in range(1,8):
		game.time_min=float(day*1440);friend["session_end"]=game.time_min+120.0;ally["session_end"]=game.time_min+120.0
		var r:Dictionary=Party.run_dungeon(game,player,0,1)
		_check(r.get("ok",false) and r.get("won",false),"repeat legal real party fight after recovery")
		if Party.friendship(player,friend)>=0.50:break
	var trust:float=Party.friendship(player,friend)
	_check(trust>=0.45,"actual shared wins formed meaningful friendship "+str(trust))
	var detached:Dictionary=friend.duplicate(true)
	detached["relations"]={}
	var close:Dictionary=Party._score(game,player,friend,[player])
	var cold:Dictionary=Party._score(game,player,detached,[player])
	_check(float(close["score"])>float(cold["score"])+0.25,"friendship materially changes willingness")
	_check(Combat.power(friend)>Combat.power(player)*1.1,"actual stronger friend")
	_check(Party.disband(game,player)["ok"],"disband actual membership")
	game.time_min+=60.0;friend["session_end"]=game.time_min+120.0
	var offered:Dictionary={}
	for i in range(8):
		offered=Party.offer_help(game,friend,player)
		if offered.get("accepted",false):break
		game.time_min+=25.0;friend["session_end"]=game.time_min+120.0
	_check(offered.get("accepted",false),"strong actual friend can invite weaker player")
	if offered.get("accepted",false):
		_check(Party.party_of(game,player).is_empty(),"no auto-enroll without acceptance")
		var invited_group:Dictionary=Party.get_party(game,str(offered["party_id"]))
		_check(Party.respond_invite(game,player,str(invited_group["id"]),true)["ok"],"weak player accepts help")
		var energy:int=game.energy_of(player)
		var bad:Dictionary=Party.run_dungeon(game,player,4,4,"heroic")
		_check(not bad["ok"] and game.energy_of(player)==energy,"friend cannot bypass level/progression or debit energy")
		var snapshot:Dictionary=player.duplicate(true)
		game.offline_catchup_active=true
		var offline:Dictionary=Party.run_dungeon(game,friend,int(invited_group["dungeon_id"]),int(invited_group["stage"]),str(invited_group["difficulty"]))
		_check(not offline["ok"] and player==snapshot,"offline human cannot receive others' rewards")
		game.offline_catchup_active=false
	print("PARTY QA ","PASS" if failures==0 else "FAIL"," trust=",trust," friend acceptance score=",close["acceptance"]," stranger=",cold["acceptance"]," failures=",failures)
	game.free();quit(0 if failures==0 else 1)
