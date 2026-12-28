extends SceneTree
# Isolated test of actual generated kit, fixed bosses and shared resolver.
const Combat=preload("res://scripts/combat.gd")
const Economy=preload("res://scripts/economy.gd")
const Worker=preload("res://scripts/activity_combat_worker.gd")
const Scheduler=preload("res://scripts/activity_scheduler.gd")
const CLASSES=["warrior","assassin","mage","berserker","archer"]
var checks:int=0
var failures:int=0
func _ck(ok:bool,msg:String)->void:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL BETA12 C02 ",msg)
func _rng(s:int)->RandomNumberGenerator:
	var r:=RandomNumberGenerator.new()
	r.seed=s
	return r
func _kit(cls:String,id:String,lv:int,rarity:int,seed_value:int)->Dictionary:
	var a:Dictionary={"id":id,"nick":id,"class_id":cls,"level":lv,"equipment":{}}
	var weights:Array=[0,0,0,0,0,0]
	weights[rarity]=100
	var random:=_rng(seed_value)
	for slot in Economy.SLOTS:
		var item:Dictionary=Economy.generate_item(lv,weights,random,"C02 QA",slot,cls)
		_ck(Economy.can_equip_item(a,item),"real generated wearable")
		a["equipment"][slot]=item
	return a
func _sample_duels(version:int,full:bool)->void:
	for rarity in ([3,4,5] if full else [4]):
		for i in range(CLASSES.size()):
			var row:Array=[]
			for j in range(CLASSES.size()):
				if j==i:
					row.append("-")
					continue
				var wins:int=0
				for n in range(24 if full else 8):
					var gs:int=20269100+n
					var a:Dictionary=_kit(CLASSES[i],"L"+str(n),100,rarity,gs)
					var b:Dictionary=_kit(CLASSES[j],"R"+str(n),100,rarity,gs)
					var seed_value:int=30269100+n
					var x:Dictionary=Combat.fight(a,b,_rng(seed_value),false,-1,-1,version)
					var y:Dictionary=Combat.fight(b,a,_rng(seed_value),false,-1,-1,version)
					wins+=int(x["winner"]==0)+int(y["winner"]==1)
				row.append(wins)
			print("DUEL r=",rarity," class=",CLASSES[i]," wins(out",48 if full else 16,")=",row)
func _sample_bosses(version:int,full:bool)->void:
	for rarity in ([3,4,5] if full else [4]):
		for cls in CLASSES:
			for spec in ([["elite",4,4,70],["heroic",0,4,79],["heroic",4,4,100]] if full else [["heroic",4,4,100]]):
				var wins:int=0;var knockouts:int=0;var decision_wins:int=0
				var boss:Dictionary=Combat.enemy(spec[1],spec[2],spec[0])
				for n in range(20 if full else 8):
					var actor:Dictionary=_kit(cls,"L"+str(n),spec[3],rarity,4100+n)
					var result:Dictionary=Combat.fight(actor,boss,_rng(71000+n),false,-1,-1,version)
					wins+=int(result["won"])
					knockouts+=int(result["won"] and result["b_hp"]==0)
					decision_wins+=int(result["won"] and result["b_hp"]>0)
				_ck(decision_wins==0,"sampled fixed boss victory actually kills enemy")
				if rarity>=4:_ck(knockouts>0,"all five classes can defeat endgame boss with real high-tier gear")
				print("BOSS ",spec[0],"/",spec[1]," class=",cls," rarity=",rarity," wins=",wins," kills=",knockouts," decisionWins=",decision_wins)
func _sample_donors(version:int,full:bool)->void:
	for cls in CLASSES:
		var wins:int=0;var basic_wins:int=0;var min_ratio:float=1.0;var max_ratio:float=0.0;var differing:int=0
		for n in range(32 if full else 8):
			var a:Dictionary=_kit(cls,"L"+str(n),100,3,6420+n)
			var b:Dictionary=_kit(cls,"R"+str(n),100,4,6420+n)
			a["mode"]="f2p";b["mode"]="medium"
			var ratio:float=float(Economy.gear_score(a))/float(Economy.gear_score(b))
			min_ratio=minf(min_ratio,ratio);max_ratio=maxf(max_ratio,ratio)
			var s:int=63010+n
			var manual:Dictionary=Combat.begin_battle([a],[b],_rng(s),[a["id"]],false,"normal",[],{},version)
			var basic:Dictionary=Combat.begin_battle([a],[b],_rng(s),[a["id"]],false,"normal",[],{},version)
			while not manual["finished"]:
				var c:Dictionary=Combat.battle_choice(manual)
				_ck(Combat.battle_step(manual,c["recommended_target"],c["recommended_skill"])["ok"],"legal recommended manual action")
			while not basic["finished"]:
				var c:Dictionary=Combat.battle_choice(basic)
				_ck(Combat.battle_step(basic,c["recommended_target"],"basic")["ok"],"legal basic-only manual action")
			var chosen:Dictionary=Combat.battle_result(manual)
			var auto:Dictionary=Combat.fight(a,b,_rng(s),false,-1,-1,version)
			var donor_tagged:Dictionary=a.duplicate(true);donor_tagged["mode"]="whale";donor_tagged["budget"]=300000
			var compare:Dictionary=Combat.fight(donor_tagged,b,_rng(s),false,-1,-1,version)
			_ck(Worker.digest(compare)==Worker.digest(auto),"spending mode/budget does not alter canonical combat")
			_ck(Worker.digest(chosen)==Worker.digest(auto),"same actual manual/auto choices rules and digest")
			var plain:Dictionary=Combat.battle_result(basic)
			wins+=int(chosen["won"]);basic_wins+=int(plain["won"]);differing+=int(chosen["won"]!=plain["won"])
		print("DONOR ",cls," lowerGS ratio=",min_ratio,"..",max_ratio," recommended=",wins,"/",32 if full else 8," basic=",basic_wins,"/",32 if full else 8," differing=",differing)
# Both teams contain actual unique fighters. Replay exactly the automatic
# recommendation as legal manual steps through the public API, not a forged
# result or status. Detached worker and manual output must be byte-identical.
func _team_parity()->void:
	var activity_count:int=0
	var roles:Dictionary={"warrior":0,"assassin":0,"mage":0,"berserker":0,"archer":0}
	for size in [2,5]:
		for sample in range(3):
			var teams:Array=[[],[]]
			for i in range(size):
				var cls:String=CLASSES[(sample+i)%CLASSES.size()]
				var other:String=CLASSES[(sample+i+2)%CLASSES.size()]
				teams[0].append(Worker.project_actor(_kit(cls,"left_%d"%i,100,4,5000+i+sample*10)))
				teams[1].append(Worker.project_actor(_kit(other,"right_%d"%i,100,4,5000+i+sample*10)))
			var request:Dictionary={"id":"c02-%d-%d"%[size,sample],"seed":6712+sample,"left":teams[0],"right":teams[1],"controlled_ids":[],"detailed":true,"rule":"normal","starting_hp":[],"tactic_plan":{},"combat_ruleset":3}
			var automatic:Dictionary=Worker.solve(request)
			_ck(automatic.get("ok",false),"actual detached combat worker "+request["id"])
			if not automatic.get("ok",false):continue
			var ids:Array=teams[0].map(func(a):return a["id"])
			var manual:Dictionary=Combat.begin_battle(teams[0],teams[1],_rng(request["seed"]),ids,true,"normal",[],{},3)
			var steps:int=0
			while not manual["finished"]:
				var before:PackedByteArray=var_to_bytes(manual)
				var choice:Dictionary=Combat.battle_choice(manual)
				_ck(var_to_bytes(manual)==before and choice==Combat.battle_choice(manual),"recommendation does not mutate canonical state")
				var moved:Dictionary=Combat.battle_step(manual,choice["recommended_target"],choice["recommended_skill"])
				_ck(moved.get("ok",false),"actual legal manual decision")
				if not moved.get("ok",false):break
				steps+=1
			var result:Dictionary=Combat.battle_result(manual)
			_ck(not result.is_empty() and Worker.digest(result)==Worker.digest(automatic["result"]) and manual["rng_state"]==automatic["session"]["rng_state"],"worker/manual same choices exact canonical result and RNG")
			activity_count+=steps
			for r in automatic["result"]["scoreboard"]:
				match str(r["class_id"]):
					"warrior":roles["warrior"]+=int(r["cc_applied"])
					"assassin":roles["assassin"]+=int(r["bleeds"])
					"mage":roles["mage"]+=int(r["burns"])+int(r["shield_granted"])
					"berserker":roles["berserker"]+=int(r.get("cleave_hits",0))+int(r.get("rage_spent",0))
					"archer":roles["archer"]+=int(r.get("marks_applied",0))+int(r.get("volley_hits",0))
	for cls in CLASSES:_ck(int(roles[cls])>0,"actual class action "+cls)
	print("TEAM_PARITY 2x2/5x5 manual_steps=",activity_count," class_actions=",roles)
# Production entry point. Controlled late-stage fixture is not claimed to
# be natural progression: grant real uniquely owned gear and unlock flags,
# then run actual scheduler/reservation/combat/reward through Game.
func _game_entry()->void:
	var game:Node=root.get_node("Game")
	game.set_process(false);game.save_enabled=false;game.activity_worker_count=1
	game.save_path="user://beta12_combat_endgame_c02_only.save"
	_ck(game.create_character("Дозорный QA",0,"archer","C02 QA","f2p",38391671).get("ok",false),"actual isolated world created")
	_ck(game.npcs.size()==1000,"actual 1000 NPC world")
	game.set_speed(0)
	var energy_before:int=game.energy_of()
	_ck(not game.player_dungeon(4,4,false,"heroic").get("ok",false) and game.energy_of()==energy_before,"level and mode gate before charging")
	game.player["level"]=100
	game.player["xp"]=0
	for d in range(5):
		game.player["progress"][Combat.progress_key("normal",d)]=4
		game.player["progress"][Combat.progress_key("elite",d)]=4
		game.player["progress"][Combat.progress_key("heroic",d)]=4 if d!=4 else 3
	var generated:Dictionary=_kit("archer","fixture-owned",100,4,4100)
	for slot in Economy.SLOTS:
		var item:Dictionary=generated["equipment"][slot]
		_ck(Economy.assign_reward_item(game.player,item,"c02_fixture_"+slot).get("ok",false),"real item custody "+slot)
		_ck(Economy.equip(game.player,item["id"]).get("ok",false),"real item equipped "+slot)
	var start:int=Scheduler.now_ms(game)
	var gold:int=game.player["gold"]
	var ticket:Dictionary=game.player_dungeon(4,4,false,"heroic")
	var id:String=str(ticket.get("job_id",""))
	_ck(ticket.get("ok",false) and not id.is_empty(),"actual heroic final boss reserved")
	if id.is_empty():return
	_ck(game.player["progress"]["heroic_4"]==3 and game.player["gold"]==gold,"no early clear or loot")
	_ck(game.activity_process_due_until(start).get("ok",false),"canonical reservation compute")
	var job:Dictionary=Scheduler.job(game,id)
	_ck(job.get("status","")=="timed" and int(job.get("end_ms",0))>start,"real battle duration")
	if job.get("status","")!="timed":return
	_ck(game.activity_process_due_until(job["end_ms"]).get("ok",false),"canonical completion")
	var result:Dictionary=game.last_battle
	_ck(Scheduler.job(game,id).is_empty() and not game.activity_busy("player"),"real reservation released on settlement")
	_ck(result.get("canonical_job_id")==id and bool(result.get("won",false)) and int(result.get("b_hp",-1))==0,"actual player defeated final boss")
	_ck(int(game.player["progress"]["heroic_4"])==4 and not result.get("reward",{}).is_empty(),"actual heroic clear and reward")
	var receipts:Array=Scheduler.ensure_data(game).get("receipts",[]).filter(func(r):return r.get("id")==id)
	_ck(receipts.size()==1,"one canonical settlement receipt")
	print("GAME_ENTRY class=archer difficulty=heroic boss_hp=",result.get("b_hp")," rounds=",result.get("rounds")," progress=",game.player["progress"]["heroic_4"]," receipt_count=",receipts.size())
func _run()->void:
	var full:bool="full" in OS.get_cmdline_user_args()
	var version:int=3
	_sample_duels(version,full)
	_sample_bosses(version,full)
	_sample_donors(version,full)
	_team_parity()
	_game_entry()
	print("BETA12 C02 checks=",checks," failures=",failures)
	quit(0 if failures==0 else 1)
func _initialize()->void:_run.call_deferred()
