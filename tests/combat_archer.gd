extends SceneTree
## Fifth-class causal combat QA. Base-only tests use clearly controlled bare
## fighters; -- integrated additionally requires actual Game + Economy archer.
const Combat=preload("res://scripts/combat.gd")
const Economy=preload("res://scripts/economy.gd")
const World=preload("res://scripts/world.gd")
const Game=preload("res://scripts/game.gd")
const Guild=preload("res://scripts/guilds.gd")
const CLASSES=["warrior","assassin","mage","berserker","archer"]
const PRIMARY="Прицельный выстрел"
const VOLLEY="Град стрел"
var failures:int=0
var checks:int=0

func check(ok:bool,msg:String)->void:
	checks+=1
	if not ok:failures+=1;printerr("FAIL: ",msg)

func _rng(seed_value:int)->RandomNumberGenerator:
	var rng:=RandomNumberGenerator.new();rng.seed=seed_value;return rng

func _actor(cls:String,id:String,level:int=20,stats:Dictionary={})->Dictionary:
	return {"id":id,"nick":id,"class_id":cls,"level":level,"equipment":{},"base_stats":stats,"mode":"f2p","vip":0,"budget":0,"donated":0}

func _training_archer(id:String="archer",speed:float=320.0)->Dictionary:
	return _actor("archer",id,20,{"hp":5000,"atk":35.0,"speed":speed,"crit":0.0,"lifesteal":0.0})

func _dummy(id:String="dummy",cls:String="mage",dodge:float=0.0)->Dictionary:
	return _actor(cls,id,20,{"hp":10000,"atk":1.0,"matk":1.0,"speed":30.0,"def":0.0,"dodge":dodge,"crit":0.0,"lifesteal":0.0})

func _ready(c:Dictionary)->Dictionary:
	var result:Dictionary={}
	for s in c["skills"]:result[str(s["id"])]=s["target_indices"]
	return result

func _step(s:Dictionary,target:int,skill:String)->void:
	var c:Dictionary=Combat.battle_choice(s);var legal:Dictionary=_ready(c)
	check(bool(c["waiting"]) and legal.has(skill) and target in legal[skill],"manual chosen action genuinely legal")
	var result:Dictionary=Combat.battle_step(s,target,skill)
	check(bool(result.get("ok",false)),"actual legal engine step")

func _catalog()->void:
	check(Combat.CLASS_DATA.size()==5 and World.CLASSES==CLASSES,"actual Combat and World canonical fifth class")
	check(Combat.class_name_ru("archer")=="Лучник","actual localized class")
	var skills:Array=Combat.skills("archer")
	check(skills.size()==3 and skills[0]["name"]==PRIMARY and skills[1]["name"]==VOLLEY and skills[2]["name"]=="Меткий глаз","canonical existing skill slots")
	var st:Dictionary=Combat.base_stats("archer",1);var high:Dictionary=Combat.base_stats("archer",100)
	check(st["hp"]<Combat.base_stats("warrior",1)["hp"] and st["def"]<Combat.base_stats("assassin",1)["def"] and st["speed"]<Combat.base_stats("assassin",1)["speed"],"fragile physical ranged identity")
	check(float(high["atk"])>float(st["atk"]) and float(high["hp"])>float(st["hp"]),"actual positive class progression")
	check(World.wanted_set_family(_actor("archer","a"))=="archer","actual Archer desired late set family")
	for mode in ["elite","heroic"]:
		for d in Combat.dungeons(mode):
			var stage:Dictionary=Combat.stage_info(int(d["id"]),3,mode)
			check(stage["set_family"]=="arcanum" and stage["set_families"]==["arcanum","berserker","archer"] and World.stage_targets_set(stage,"archer"),"additive exact Archer target without changing old fallback")
	var a:Dictionary=_actor("archer","player")
	var rich:Dictionary=a.duplicate(true);rich.merge({"mode":"whale","vip":10,"donated":999999,"budget":999999},true)
	var b:Dictionary=_actor("assassin","foe")
	var r1:=_rng(119);var r2:=_rng(119)
	check(Combat.stats(a)==Combat.stats(rich) and Combat.tactical_profile(a)==Combat.tactical_profile(rich),"Archer stats/tactical profile independent donor money")
	check(Combat.fight(a,b,r1,true)==Combat.fight(rich,b,r2,true) and r1.state==r2.state,"actual identical Archer donor-flipped combat/RNG")

func _aim_gate()->void:
	var s:Dictionary=Combat.begin_battle([_training_archer()],[_dummy()],_rng(12101),["archer"],true)
	var c:Dictionary=Combat.battle_choice(s)
	check(not c["aim_active"] and int(c["aim_actions_left"])==0 and _ready(c).keys()==["basic"],"no fake initial mark, active cooldown locked")
	var before:PackedByteArray=var_to_bytes(s)
	check(not Combat.battle_step(s,1,"primary")["ok"] and var_to_bytes(s)==before,"early primary illegal atomically")
	_step(s,1,"basic")
	check(_ready(Combat.battle_choice(s)).has("primary") and not _ready(Combat.battle_choice(s)).has("utility"),"actual Archer second-attack primary readiness")
	_step(s,1,"primary")
	c=Combat.battle_choice(s);var report:Dictionary=Combat.battle_snapshot(s)["units"][0]["report"]
	check(c["aim_active"] and c["aim_target_id"]=="dummy" and c["aim_target_name"]=="dummy" and int(c["aim_actions_left"])==2 and int(report["marks_applied"])==1,"actual HP hit applies personal two-attack mark")
	check(not _ready(c).has("primary"),"real primary CD3")
	s=bytes_to_var(var_to_bytes(s))
	_step(s,1,"basic");c=Combat.battle_choice(s)
	check(not c["aim_active"] and int(s["fighters"][0]["marks_consumed"])==1,"next actual same-target hit consumes once after serialization")
	_step(s,1,"basic");c=Combat.battle_choice(s)
	check(_ready(c).has("utility") and _ready(c).has("primary") and not c.has("rage"),"fifth-attack volley and CD3 primary available, no fake resource")
	_step(s,1,"utility")
	var r:Dictionary=Combat.battle_auto(s)["scoreboard"][0]
	check(int(r["marks_consumed"])<=int(r["marks_applied"]) and int(r["shield_granted"])==0 and int(r["cc_applied"])==0,"real mark ledger, no shield/control")
	# A hit that only strikes a genuine initial bulwark does not mark HP.
	var protected:Dictionary=_dummy("shielded");protected["traits"]=["bulwark"]
	var shielded:Dictionary=Combat.begin_battle([_training_archer()],[protected],_rng(12102),["archer"],false)
	_step(shielded,1,"basic");_step(shielded,1,"basic");_step(shielded,1,"primary")
	check(int(shielded["fighters"][1]["damage_taken"])==0 and int(shielded["fighters"][1]["shield_absorbed"])>0 and int(shielded["fighters"][0]["marks_applied"])==0,"actual shield-only hit cannot fabricate mark")

func _actual_accuracy_and_mark_odds()->void:
	var hits_archer:int=0;var hits_normal:int=0;var marked_crit:int=0;var unmarked_crit:int=0
	var misses_primary:int=0;var misses_marked:int=0;var expires_after_misses:int=0
	for k in 160:
		var normal:Dictionary=_training_archer("same");normal["class_id"]="warrior"
		var archer:Dictionary=_training_archer("same");var foe:Dictionary=_dummy("dodging","mage",0.50)
		var a:Dictionary=Combat.begin_battle([archer],[foe],_rng(38210+k),["same"],false)
		var w:Dictionary=Combat.begin_battle([normal],[foe],_rng(38210+k),["same"],false)
		_step(a,1,"basic");_step(w,1,"basic")
		var archer_hit:int=int(a["fighters"][0]["hits"]);var normal_hit:int=int(w["fighters"][0]["hits"])
		check(archer_hit>=normal_hit,"same RNG accurate ranged hit never worse than ordinary physical hit")
		hits_archer+=archer_hit;hits_normal+=normal_hit
		# Every trial really applies an aim with two legal basics and a third
		# aimed HP hit. The cloned unmarked control is a test-only identical
		# pending snapshot with the conditional mark removed, not live gear.
		var marked:Dictionary=Combat.begin_battle([_training_archer()],[_dummy()],_rng(49900+k),["archer"],false)
		_step(marked,1,"basic");_step(marked,1,"basic");_step(marked,1,"primary")
		check(Combat.battle_choice(marked)["aim_active"],"genuine applied mark before controlled probability comparison")
		var unmarked:Dictionary=marked.duplicate(true);Combat._clear_aim(unmarked["fighters"][0])
		var before:int=int(marked["fighters"][0]["crits"])
		_step(marked,1,"basic");_step(unmarked,1,"basic")
		marked_crit+=int(marked["fighters"][0]["crits"])-before;unmarked_crit+=int(unmarked["fighters"][0]["crits"])-before
		check(int(marked["fighters"][0]["marks_consumed"])==1 and int(unmarked["fighters"][0]["marks_consumed"])==0 and marked["rng_state"]==unmarked["rng_state"],"mark makes actual crit chance conditional with same attack RNG budget")
		# Actual dodging target; do not inject or alter a miss outcome.
		var miss:Dictionary=Combat.begin_battle([_training_archer()],[_dummy("dodger","mage",0.50)],_rng(95000+k),["archer"],false)
		_step(miss,1,"basic");_step(miss,1,"basic");var prior_misses:int=int(miss["fighters"][0]["misses"]);_step(miss,1,"primary")
		if int(miss["fighters"][0]["misses"])>prior_misses:
			misses_primary+=1;check(not Combat.battle_choice(miss)["aim_active"],"missed aimed arrow never marks")
		else:
			var before_consumed:int=int(miss["fighters"][0]["marks_consumed"]);prior_misses=int(miss["fighters"][0]["misses"])
			_step(miss,1,"basic")
			if int(miss["fighters"][0]["misses"])>prior_misses:
				misses_marked+=1
				check(Combat.battle_choice(miss)["aim_active"] and Combat.battle_choice(miss)["aim_actions_left"]==1 and int(miss["fighters"][0]["marks_consumed"])==before_consumed,"miss retains personal aim for one remaining own attack")
				prior_misses=int(miss["fighters"][0]["misses"]);_step(miss,1,"basic")
				if int(miss["fighters"][0]["misses"])>prior_misses:
					expires_after_misses+=1
					check(not Combat.battle_choice(miss)["aim_active"] and int(miss["fighters"][0]["marks_consumed"])==before_consumed,"two actual misses expire mark without consumption")
	check(hits_archer>hits_normal and absf(float(hits_archer-hits_normal)/160.0-0.10)<0.065,"actual relative dodge reduction measured")
	check(unmarked_crit==0 and absf(float(marked_crit)/160.0-Combat.ARCHER_AIM_CRIT)<0.07,"actual conditional +14pp critical odds measured")
	check(misses_primary>0 and misses_marked>0 and expires_after_misses>0,"actual misses and expiry exercised")
	print("ARCHER_ODDS accuracy hits=",hits_archer,"/",hits_normal," of160; crit marked=",marked_crit," unmarked=",unmarked_crit," of160; misses=",misses_primary,"/",misses_marked,"/",expires_after_misses)

func _formation_and_volley()->void:
	var left:Array=[_dummy("tank","warrior"),_training_archer()];var right:Array=[_dummy("front","warrior"),_dummy("rear","mage")]
	var s:Dictionary=Combat.begin_battle(left,right,_rng(33201),["archer"],true)
	var c:Dictionary=Combat.battle_choice(s)
	check(int(s["fighters"][1]["formation_row"])==2 and int(s["fighters"][3]["formation_row"])==2,"actual protected rear in 2v2")
	check(2 in _ready(c)["basic"] and 3 not in _ready(c)["basic"],"ordinary ranged arrow cannot cross far protected row")
	var before:PackedByteArray=var_to_bytes(s);check(not Combat.battle_step(s,3,"basic")["ok"] and before==var_to_bytes(s),"illegal protected rear selection atomic")
	_step(s,2,"basic");c=Combat.battle_choice(s)
	check(3 in _ready(c)["primary"] and 3 not in _ready(c)["basic"],"true aimed shot rear target distinct from ordinary")
	_step(s,3,"primary");c=Combat.battle_choice(s)
	check(c["aim_active"] and c["aim_target_id"]=="rear" and 3 in _ready(c)["basic"],"successful aimed HP hit opens personal follow-through only")
	var expiring:Dictionary=s.duplicate(true)
	_step(s,3,"basic");c=Combat.battle_choice(s)
	check(not c["aim_active"] and int(s["fighters"][1]["marks_consumed"])==1 and 3 not in _ready(c)["basic"],"consuming the actual mark closes protected rear again")
	_step(expiring,2,"basic");c=Combat.battle_choice(expiring)
	check(c["aim_active"] and c["aim_actions_left"]==1 and int(expiring["fighters"][1]["marks_consumed"])==0,"striking other target never consumes mark")
	_step(expiring,2,"basic");c=Combat.battle_choice(expiring)
	check(not c["aim_active"] and int(expiring["fighters"][1]["marks_consumed"])==0 and 3 not in _ready(c)["basic"],"different targets consume time, not mark bonus or permanent reach")
	# Exact same actual ability with the foremost row already absent.
	var no_front:Dictionary=Combat.begin_battle(left,right,_rng(33202),["archer"],false,"normal",[-1,-1,0,-1])
	check(3 in _ready(Combat.battle_choice(no_front))["basic"],"far row becomes genuinely reachable after front falls")
	# Five real opposite fighters: front two and adjacent row's one unit,
	# protected rear two. All are actual durable combat-only fixtures.
	var opponents:Array=[]
	for i in CLASSES.size():opponents.append(_dummy("op-%d"%i,CLASSES[i]))
	var following:Dictionary=Combat.begin_battle([_training_archer()],opponents,_rng(33205),["archer"],true)
	var initial_legal:Array=_ready(Combat.battle_choice(following))["basic"]
	_step(following,int(initial_legal[0]),"basic")
	var all_targets:Array=_ready(Combat.battle_choice(following))["primary"];var far:Array=[]
	for id in all_targets:
		if int(id) not in initial_legal:far.append(int(id))
	check(far.size()==2,"actual two protected far targets available only to primary")
	_step(following,far[0],"primary")
	var follow_targets:Array=_ready(Combat.battle_choice(following))["basic"]
	check(far[0] in follow_targets and far[1] not in follow_targets and follow_targets.size()==initial_legal.size()+1,"personal aim opens exactly one rear target, never all rear")
	check(far[0] not in Combat._legal_targets(following,0,"utility"),"volley never inherits basic personal follow-through")
	_step(following,far[0],"basic")
	check(far[0] not in _ready(Combat.battle_choice(following))["basic"],"actual consuming shot closes one-target rear exception")
	var volley:Dictionary=Combat.begin_battle([_training_archer()],opponents,_rng(33203),["archer"],true)
	var legal:Array=_ready(Combat.battle_choice(volley))["basic"]
	check(legal.size()==3,"physical ordinary arrows reach exact front+adjacent, not whole opponent line")
	for i in 4:_step(volley,int(legal[0]),"basic")
	c=Combat.battle_choice(volley);var volley_targets:Array=_ready(c)["utility"]
	check(volley_targets==legal,"utility respects actual physical range")
	var event_before:int=volley["events"].size();_step(volley,int(volley_targets[0]),"utility")
	var arrows:Array=[]
	for ev in volley["events"].slice(event_before):
		if ev["actor"]==0 and ev["skill"]==VOLLEY and ev["kind"] in ["attack","miss"]:arrows.append(ev)
	check(arrows.size()==3,"one real main and exactly two extra volley arrows")
	var seen:Dictionary={};var splash_damage:int=0
	for i in arrows.size():
		var ev:Dictionary=arrows[i];check(int(ev["target"]) in volley_targets and not seen.has(ev["target"]),"no duplicate or protected row splash targets")
		seen[ev["target"]]=true
		if i>0:splash_damage+=int(ev["amount"])
	check(int(volley["fighters"][0]["volley_hits"])==2 and int(volley["fighters"][0]["volley_damage"])==splash_damage,"actual extra arrow damage ledger")
	# Two separate archers: ally's next actual arrow can't consume source mark.
	var ally:Dictionary=_training_archer("ally",310.0)
	var both:Dictionary=Combat.begin_battle([_training_archer(),ally],[_dummy("enemy")],_rng(33204),["archer","ally"],true)
	var tested:bool=false
	for i in 9:
		var choice:Dictionary=Combat.battle_choice(both);var who:int=int(choice["actor_index"])
		var marked:bool=bool(both["fighters"][0].get("aim_target_id","")=="enemy")
		var skill:String="primary" if who==0 and _ready(choice).has("primary") else "basic"
		_step(both,2,skill)
		if who==1 and marked:
			tested=true;check(str(both["fighters"][0]["aim_target_id"])=="enemy" and int(both["fighters"][0]["marks_consumed"])==0 and int(both["fighters"][1]["marks_consumed"])==0,"ally actual direct hit cannot consume source personal mark")
			break
	check(tested,"actual ally attack after mark exercised")

func _same_tactics(a:Dictionary,b:Dictionary,seed_value:int)->Dictionary:
	# Explicit paired combat-only fixture: retain distinct IDs and exactly
	# equal decision tendencies, not a production profile override.
	var session:Dictionary=Combat.begin_battle([a],[b],_rng(seed_value),[a["id"],b["id"]],false)
	var profile:Dictionary=Combat.tactical_profile(a)
	for f in session["fighters"]:f["tactics"]=profile.duplicate(true)
	return Combat.battle_auto(session)

func _bare_balance()->void:
	var total:int=0;var wins:int=0
	for level in [1,20,75]:
		for j in 4:
			var cls:String=CLASSES[j];var a:Dictionary=_actor("archer","archer-a",level);var b:Dictionary=_actor(cls,"old-b",level);var w:int=0
			for k in 48:
				var seed_value:int=61700+level*100+j*200+k
				w+=int(_same_tactics(a,b,seed_value)["winner"]==0)+int(_same_tactics(b,a,seed_value)["winner"]==1)
			total+=96;wins+=w
			print("ARCHER_BARE lv=",level," vs=",cls," wins=",w,"/96 power=",Combat.power(a),"/",Combat.power(b))
	check(wins>0 and wins<total,"bare archer not predetermined victory or defeat")
	print("ARCHER_BARE overall=",wins,"/",total)

func _parity(size:int)->void:
	var left:Array=[];var right:Array=[]
	for i in size:
		var cls:String=CLASSES[(i+4)%5]
		left.append(_actor(cls,"l%d"%i,28));right.append(_actor(CLASSES[(i+2)%5],"r%d"%i,28))
	var start:=Time.get_ticks_msec();var auto_rng:=_rng(75910+size);var full:Dictionary=Combat.team_fight(left,right,auto_rng,true)
	var auto_ms:int=Time.get_ticks_msec()-start;var compact_rng:=_rng(75910+size);var compact:Dictionary=Combat.team_fight(left,right,compact_rng,false)
	check(full["scoreboard"]==compact["scoreboard"] and full["canonical_duration"]==compact["canonical_duration"] and auto_rng.state==compact_rng.state,"detailed/compact exact scoreboard/RNG/canonical time")
	var s:Dictionary=Combat.begin_battle(left,right,_rng(75910+size),["l0"],true)
	while not s["finished"]:
		var c:Dictionary=Combat.battle_choice(s)
		var prior:PackedByteArray=var_to_bytes(s)
		check(c==Combat.battle_choice(s) and prior==var_to_bytes(s),"pure recommendation with actual Archer aim metadata")
		_step(s,int(c["recommended_target"]),str(c["recommended_skill"]))
	check(Combat.battle_result(s)==full and int(s["rng_state"])==auto_rng.state,"same legal choices exact auto/manual detailed result/time/RNG")
	var archived:Array=full["initial_units"].duplicate(true)
	for officer in full["scoreboard"]:
		if officer["class_id"]=="archer":check(int(officer["marks_consumed"])<=int(officer["marks_applied"]) and int(officer["volley_hits"])<=int(officer["hits"]) and int(officer["shield_granted"])==0,"Archer actual report invariants")
	for ev in full["events"]:
		for row in ev["units"]:archived[int(row["index"])]=row
	for row in full["units"]:
		if str(row["class_id"])=="archer":
			var last:Dictionary=archived[int(row["index"])];check(last["hp"]==row["hp"] and bool(last.get("aim_active",false))==bool(row.get("aim_active",false)),"exact archer row reconstruct from recorded deltas")
	print("ARCHER_PARITY ",size,"x",size," ms=",auto_ms," events=",full["events"].size()," winner=",full["winner"]," duration=",full["canonical_duration"])

func _geared(a:Dictionary,level:int,item_level:int,rarity:int,seed_value:int)->Dictionary:
	var actor:Dictionary=a.duplicate(true);actor["level"]=level;actor["equipment"]={}
	var rng:=_rng(seed_value);var weights:Array=[0,0,0,0,0,0];weights[rarity]=100
	for slot in Economy.SLOTS:
		var item:Dictionary=Economy.generate_item(item_level,weights,rng,"Actual generated gear QA",slot,str(a["class_id"]))
		check(Economy.can_equip_item(actor,item),"actual class equipment legal")
		actor["equipment"][slot]=item
	return actor

func _gear_balance()->void:
	for level in [1,30,75]:
		var a:Dictionary=_geared(_actor("archer","archer-a"),level,level,0 if level==1 else 2,6522+level)
		check(str(a["equipment"]["weapon"].get("weapon_type",""))=="bow","actual Archer bow item")
		for j in 4:
			var cls:String=CLASSES[j];var b:Dictionary=_geared(_actor(cls,"old-b"),level,level,0 if level==1 else 2,6522+level);var w:int=0
			for k in 48:
				var seed_value:int=17501+level*100+j*200+k
				w+=int(_same_tactics(a,b,seed_value)["winner"]==0)+int(_same_tactics(b,a,seed_value)["winner"]==1)
			print("ARCHER_GEAR lv=",level," vs=",cls," wins=",w,"/96 GS=",Economy.gear_score(a),"/",Economy.gear_score(b)," power=",Combat.power(a),"/",Combat.power(b))
	var weak:Dictionary=_geared(_actor("archer","weak"),38,28,2,8081);var strong:Dictionary={}
	for item_level in range(29,45):
		var candidate:Dictionary=_geared(_actor("archer","strong"),38,item_level,2,8081)
		var ratio:float=float(Economy.gear_score(candidate))/maxf(1.0,float(Economy.gear_score(weak)))
		if ratio>=1.20 and ratio<=1.30:strong=candidate;break
	check(not strong.is_empty(),"actual same class 20-30% gear gap")
	if not strong.is_empty():
		var stronger_wins:int=0
		for k in 48:
			var seed_value:int=19110+k
			stronger_wins+=int(_same_tactics(strong,weak,seed_value)["winner"]==0)+int(_same_tactics(weak,strong,seed_value)["winner"]==1)
		check(stronger_wins>48,"actual stronger Archer gear retains advantage")
		print("ARCHER_GEAR_GAP strong=",Economy.gear_score(strong)," weak=",Economy.gear_score(weak)," stronger wins=",stronger_wins,"/96")

func _team_same_tactics(a:Array,b:Array,seed_value:int,rule:String="normal")->Dictionary:
	var ids:Array=[]
	for f in a+b:ids.append(str(f["id"]))
	var session:Dictionary=Combat.begin_battle(a,b,_rng(seed_value),ids,false,rule)
	# One explicit neutral test profile across all distinct actual combatants;
	# this is an isolated paused combat fixture, not a production override.
	var profile:Dictionary=Combat.tactical_profile(_actor("warrior","team-control"))
	for f in session["fighters"]:f["tactics"]=profile.duplicate(true)
	return Combat.battle_auto(session)

func _mixed_team_balance()->void:
	for level in [30,75]:
		for size in [2,5]:
			for substitute in ["mage","assassin"]:
				var archetypes:Array=["warrior","archer"] if size==2 else ["warrior","berserker","assassin","mage","archer"]
				var a:Array=[];var b:Array=[]
				for i in size:
					var cls:String=archetypes[i];var old_class:String=substitute if cls=="archer" else cls
					a.append(_geared(_actor(cls,"team-a-%d"%i),level,level,2,67000+level+i*71))
					b.append(_geared(_actor(old_class,"team-b-%d"%i),level,level,2,67000+level+i*71))
				var wins:int=0;var archer_damage:int=0;var other_damage:int=0;var archer_actions:int=0;var other_actions:int=0;var archer_alive:int=0;var other_alive:int=0;var volley:int=0
				for k in 24:
					var seed_value:int=22901+level*100+size*101+k
					for swap in [false,true]:
						var r:Dictionary=_team_same_tactics(b if swap else a,a if swap else b,seed_value)
						wins+=int(int(r["winner"])==(1 if swap else 0))
						var ar:Dictionary=r["contributions"][a[-1]["id"]];var ot:Dictionary=r["contributions"][b[-1]["id"]]
						archer_damage+=int(ar["damage"]);other_damage+=int(ot["damage"]);archer_actions+=int(ar["actions"]);other_actions+=int(ot["actions"]);archer_alive+=int(ar["survived"]);other_alive+=int(ot["survived"]);volley+=int(ar["volley_hits"])
				check(archer_damage>0 and archer_actions>0,"actual protected ranged member contributes combat damage")
				print("ARCHER_MIXED lv=",level," team=",size," vs substitute=",substitute," wins=",wins,"/48 archer_dpa=",snappedf(float(archer_damage)/maxf(1.0,float(archer_actions)),0.1)," old_dpa=",snappedf(float(other_damage)/maxf(1.0,float(other_actions)),0.1)," survive=",archer_alive,"/",other_alive," actual_secondary_hits=",volley)

func _manual_focus(left:Array,right:Array,seed_value:int,all_archers:bool=false)->Dictionary:
	var controlled:Array=[str(left[-1]["id"])]
	if all_archers:
		controlled=[]
		for a in left:
			if str(a["class_id"])=="archer":controlled.append(str(a["id"]))
	var session:Dictionary=Combat.begin_battle(left,right,_rng(seed_value),controlled,false)
	var choices:int=0;var changed:int=0;var focused:int=0;var follow:int=0
	while not session["finished"]:
		var c:Dictionary=Combat.battle_choice(session);var legal:Dictionary=_ready(c)
		var skill:String="basic";var target:int=-1
		# A deterministic, explicit manual pilot reads only the visible choice
		# payload, not the RNG, tactical score or future combat outcome.
		if bool(c.get("aim_active",false)):
			for row in c["targets"]:
				if str(row["id"])==str(c["aim_target_id"]) and int(row["index"]) in legal["basic"]:
					target=int(row["index"]);follow+=1;break
		if target<0 and legal.has("primary"):
			var best:float=-INF
			for row in c["targets"]:
				if int(row["index"]) not in legal["primary"]:continue
				var score:float=2.0 if str(row["class_id"])=="mage" else 0.0
				score+=1.0-float(row["hp"])/maxf(1.0,float(row["max_hp"]))+0.12*float(row["formation_row"])
				if score>best:best=score;target=int(row["index"])
			skill="primary"
			if target not in legal["basic"]:focused+=1
		if target<0:
			if legal.has("utility") and legal["utility"].size()>1:skill="utility"
			var lowest:float=INF
			for row in c["targets"]:
				if int(row["index"]) not in legal[skill]:continue
				var pool:float=float(row["hp"])+float(row["shield"])
				if pool<lowest:lowest=pool;target=int(row["index"])
		if target<0:target=int(c["recommended_target"]);skill=str(c["recommended_skill"])
		check(legal.has(skill) and target in legal[skill],"manual strategic pilot selects only visible legal target")
		choices+=1
		if target!=int(c["recommended_target"]) or skill!=str(c["recommended_skill"]):changed+=1
		check(Combat.battle_step(session,target,skill)["ok"],"manual focus executes actual legal action")
	return {"result":Combat.battle_result(session),"choices":choices,"changed":changed,"focused":focused,"follow":follow}

func _compare_manual_focus()->void:
	var manual_wins:int=0;var auto_wins:int=0;var total:int=0;var changed:int=0;var focus:int=0;var follow:int=0;var differing:int=0
	for level in [30,75]:
		for size in [2,5]:
			var classes:Array=["warrior","archer"] if size==2 else ["warrior","berserker","assassin","mage","archer"]
			var left:Array=[];var right:Array=[]
			for i in size:
				var cls:String=classes[i];var old_class:String="mage" if cls=="archer" else cls
				left.append(_geared(_actor(cls,"focus-a-%d"%i),level,level,2,67000+level+i*71))
				right.append(_geared(_actor(old_class,"focus-b-%d"%i),level,level,2,67000+level+i*71))
			var m:int=0;var a:int=0;var delta:int=0;var f:int=0;var g:int=0
			for k in 24:
				var seed_value:int=22901+level*100+size*101+k
				var ai:Dictionary=Combat.team_fight(left,right,_rng(seed_value),false)
				var pilot:Dictionary=_manual_focus(left,right,seed_value)
				var result:Dictionary=pilot["result"]
				m+=int(result["winner"]==0);a+=int(ai["winner"]==0);total+=1;delta+=int(pilot["changed"]);f+=int(pilot["focused"]);g+=int(pilot["follow"])
				if result["winner"]!=ai["winner"]:differing+=1
			manual_wins+=m;auto_wins+=a;changed+=delta;focus+=f;follow+=g
			print("ARCHER_MANUAL_FOCUS lv=",level," team=",size," vs mage manual=",m,"/24 AI=",a,"/24 alternate=",delta," actual rear aim choices=",f," follow=",g)
	check(changed>0 and focus>0 and follow>0,"manual pilot uses genuinely different choices and actual marked follow-through")
	check(differing>0,"actual same actor/opponent/seed different decisions change some battle outcomes")
	print("ARCHER_MANUAL_FOCUS_TOTAL manual=",manual_wins," auto=",auto_wins," /",total," different winners=",differing," changed=",changed," rear=",focus," follow=",follow)

func _niche_comps()->void:
	# Fixed compositions agreed before their outcomes. This isn't replacing
	# a mage with another weaker mage: pressure through Assassin/Berserker
	# or two distinct Archers is its own actual team decision.
	var comps:Array=[{"name":"Assassin+Archer","left":["assassin","archer"],"right":["warrior","mage"]},
		{"name":"Berserker+Archer","left":["berserker","archer"],"right":["warrior","mage"]},
		{"name":"Two Archers","left":["archer","archer"],"right":["warrior","mage"]},
		{"name":"Warrior+Berserker+Archer","left":["warrior","berserker","archer"],"right":["warrior","berserker","mage"]},
		{"name":"Warrior+Assassin+Archer","left":["warrior","assassin","archer"],"right":["warrior","assassin","mage"]}]
	var total_wins:int=0;var total_follow:int=0
	for level in [30,75]:
		for j in comps.size():
			var comp:Dictionary=comps[j];var a:Array=[];var b:Array=[]
			for i in comp["left"].size():
				a.append(_geared(_actor(comp["left"][i],"niche-a-%d"%i),level,level,2,67000+level+i*71))
				b.append(_geared(_actor(comp["right"][i],"niche-b-%d"%i),level,level,2,67000+level+i*71))
			var auto:int=0;var auto_reverse:int=0;var manual:int=0;var focus:int=0;var follow:int=0;var changed:int=0
			for k in 24:
				var seed_value:int=34910+level*100+j*200+k
				auto+=int(Combat.team_fight(a,b,_rng(seed_value),false)["winner"]==0)
				auto_reverse+=int(Combat.team_fight(b,a,_rng(seed_value),false)["winner"]==1)
				# Coordinated two-Archer fixture represents two distinct cooperating
				# controllers; single-Archer cases control only the real Archer and
				# let the partner's actual NPC policy decide their own attacks.
				var pilot:Dictionary=_manual_focus(a,b,seed_value,j==2)
				manual+=int(pilot["result"]["winner"]==0);focus+=int(pilot["focused"]);follow+=int(pilot["follow"]);changed+=int(pilot["changed"])
			total_wins+=auto+auto_reverse+manual;total_follow+=follow
			print("ARCHER_NICHE lv=",level," ",comp["name"]," vs mage comp paired_AI=",auto+auto_reverse,"/48 AI_same_side=",auto,"/24 manual=",manual,"/24 focus=",focus," follow=",follow," changed=",changed)
	check(total_wins>0 and total_follow>0,"alternative archer roles perform genuine combat and marked coordination")

func _physical_and_raid_role()->void:
	# Predeclared distinct role contexts, not selected favorable fight seeds:
	# protected physical opponent without universal mage splash, and actual
	# single raid boss where a real personal mark has a persistent target.
	for level in [30,75]:
		for size in [2,3,5]:
			var classes:Array=["warrior","archer"] if size==2 else (["warrior","berserker","archer"] if size==3 else ["warrior","berserker","assassin","mage","archer"])
			var a:Array=[];var b:Array=[]
			for i in size:
				var cls:String=classes[i];var old_class:String="berserker" if cls=="archer" else cls
				a.append(_geared(_actor(cls,"physical-a-%d"%i),level,level,2,67000+level+i*71))
				b.append(_geared(_actor(old_class,"physical-b-%d"%i),level,level,2,67000+level+i*71))
			var wins:int=0;var damage:int=0;var enemy_damage:int=0
			for k in 24:
				var seed_value:int=45800+level*100+size*199+k
				for swap in [false,true]:
					var r:Dictionary=_team_same_tactics(b if swap else a,a if swap else b,seed_value)
					wins+=int(int(r["winner"])==(1 if swap else 0));damage+=int(r["contributions"][a[-1]["id"]]["damage"]);enemy_damage+=int(r["contributions"][b[-1]["id"]]["damage"])
			check(damage>0 and enemy_damage>0,"actual physical backline damage contribution")
			print("ARCHER_PHYSICAL lv=",level," team=",size," vs extra Berserker wins=",wins,"/48 archer_damage=",damage," berserker_damage=",enemy_damage)
		var raid_id:int=3 if level==30 else 5
		var boss:Dictionary=Combat.raid_boss(Guild.raid_catalog()[raid_id])
		var team_a:Array=[];var team_b:Array=[]
		for i in CLASSES.size():
			var cls:String=CLASSES[i];var substitute:String="mage" if cls=="archer" else cls
			team_a.append(_geared(_actor(cls,"raid-a-%d"%i),level,level,2,71200+level+i*31))
			team_b.append(_geared(_actor(substitute,"raid-b-%d"%i),level,level,2,71200+level+i*31))
		var archer_wins:int=0;var mage_wins:int=0;var archer_damage:int=0;var mage_damage:int=0;var marks:int=0
		for k in 24:
			var seed_value:int=90211+level*100+k
			var a:Dictionary=_team_same_tactics(team_a,[boss],seed_value,"raid")
			var b:Dictionary=_team_same_tactics(team_b,[boss],seed_value,"raid")
			archer_wins+=int(a["won"]);mage_wins+=int(b["won"])
			archer_damage+=int(a["contributions"][team_a[-1]["id"]]["damage"]);mage_damage+=int(b["contributions"][team_b[-1]["id"]]["damage"]);marks+=int(a["contributions"][team_a[-1]["id"]]["marks_consumed"])
		check(archer_damage>0 and marks>0,"actual raid Archer contributes and uses personal focus")
		print("ARCHER_RAID id=",raid_id," lv=",level," archer_group_wins=",archer_wins,"/24 extra_mage=",mage_wins,"/24 archer_damage=",archer_damage," mage_damage=",mage_damage," actual_marks_consumed=",marks)

func _worker_parity()->void:
	# Optional combined-scheduler check; the production adapter is owned by
	# 05. Load it here on main only, without introducing any second worker.
	var path:String="res://scripts/activity_combat_worker.gd"
	check(ResourceLoader.exists(path),"actual scheduler worker adapter required for worker QA")
	if not ResourceLoader.exists(path):return
	var worker:Variant=load(path);var jobs:Array=[]
	for n in [1,2,5,30]:
		var left:Array=[];var right:Array=[]
		for i in n:
			var a:Dictionary=_geared(_actor(CLASSES[(i+4)%5],"worker-l%d-%d"%[n,i]),30,30,2,3381+i)
			var b:Dictionary=_geared(_actor(CLASSES[(i+2)%5],"worker-r%d-%d"%[n,i]),30,30,2,3381+i)
			left.append(worker.project_actor(a));right.append(worker.project_actor(b))
		jobs.append({"id":"archer-worker-%d"%n,"seed":43091+n,"left":left,"right":right,"detailed":true,"rule":"normal","controlled_ids":[left[0]["id"]] if n==2 else [],"starting_hp":[]})
	var frozen:String=worker.digest(jobs);var one:Dictionary=worker.run(jobs,1);var many:Dictionary=worker.run(jobs,4)
	check(one.get("ok",false) and many.get("ok",false) and not bool(many.get("serial_fallback",true)),"actual scheduler adapter serial and parallel accepted archer jobs")
	if not bool(one.get("ok",false)) or not bool(many.get("ok",false)):return
	var digest:String=worker.digest(one["outputs"])
	check(not digest.is_empty() and digest==worker.digest(many["outputs"]) and frozen==worker.digest(jobs),"all exact Archer worker sessions/results/RNG ordered, including pending, immutable inputs")
	for output in many["outputs"]:
		if output["result"].is_empty():check(int(output["session"]["pending_actor"])>=0,"genuine pending manual Archer worker result")
		else:
			check(float(output["result"]["canonical_duration"])==float(output["session"]["time"]),"actual Archer worker canonical duration")
			var has_report:bool=false
			for row in output["result"]["scoreboard"]:
				if row["class_id"]=="archer":has_report=has_report or row.has("marks_applied") and row.has("volley_damage")
			check(has_report,"actual archer worker report")
	print("ARCHER_WORKER exact digest=",digest," jobs=",jobs.size())

func _world_progression()->void:
	check("archer" in Game.CLASSES and "archer" in Economy.WEAPON_AFFINITIES,"combined actual Game and Economy fifth class required, not fake fallback")
	if not "archer" in Game.CLASSES or not "archer" in Economy.WEAPON_AFFINITIES:return
	var game=Game.new();game.save_enabled=false
	var created:Dictionary=game.create_character("Archer QA",0,"archer","Проверка лучника","f2p",927415)
	check(bool(created.get("ok",false)) and str(game.player.get("class_id",""))=="archer","real F2P Archer creation")
	check(str(game.player["equipment"]["weapon"].get("weapon_type",""))=="bow" and Economy.can_equip_item(game.player,game.player["equipment"]["weapon"]),"actual human F2P starting bow")
	var counts:Dictionary={};var old_ids:Dictionary={}
	for a in game.npcs:
		var cls:String=str(a["class_id"]);counts[cls]=int(counts.get(cls,0))+1;old_ids[str(a["id"])]=[a["nick"],cls]
		if cls=="archer":check(str(a["equipment"]["weapon"].get("weapon_type",""))=="bow" and Economy.can_equip_item(a,a["equipment"]["weapon"]),"actual NPC starter bow")
	check(game.npcs.size()==1000 and counts.size()==5,"actual 1000 NPC five-class distribution")
	for cls in CLASSES:check(int(counts.get(cls,0))>=120 and int(counts.get(cls,0))<=280,"natural class selection not fake forced one")
	var attempts:int=0;var wins:int=0;var initial_xp:int=int(game.player["xp"])
	var initial_gold:int=int(game.player["gold"])
	for i in 12:
		if game.energy_of()<12:game.rest_player(15)
		var battle:Dictionary=game.player_dungeon(0,1,false)
		if bool(battle.get("ok",false)):
			attempts+=1;wins+=int(int(battle.get("winner",1))==0)
		if game.energy_of()<12:game.advance_minutes(20,false)
		Economy.quick_equip(game.player)
	check(attempts>=6 and wins>0 and int(game.player["level"])>1 and int(game.player["donated"])==0,"actual earned F2P level progression from legal dungeon fights")
	check(int(game.player["gold"])>=initial_gold and (int(game.player["xp"])>initial_xp or int(game.player["level"])>1),"real actual progression/rewards")
	game.advance_minutes(60,false)
	var archer_wins:int=0;var archer_losses:int=0
	for a in game.npcs:
		check(old_ids[str(a["id"])]==[a["nick"],a["class_id"]],"stable actual NPC identity")
		if a["class_id"]=="archer":archer_wins+=int(a["wins"]);archer_losses+=int(a["losses"])
	check(archer_wins>0 and archer_losses>0,"actual new NPC Archer arena participation")
	print("ARCHER_WORLD classes=",counts," human_level=",game.player["level"]," attempts=",attempts," actual_wins=",wins," archer_pvp=",archer_wins,"/",archer_losses)
	game.free()

func _initialize()->void:
	var args:=OS.get_cmdline_user_args()
	if args.has("team-only"):_mixed_team_balance()
	elif args.has("focus-only"):_compare_manual_focus()
	elif args.has("niche-only"):_niche_comps()
	elif args.has("physical-only"):_physical_and_raid_role()
	elif args.has("world-only"):_world_progression()
	elif args.has("workers"):_worker_parity()
	else:
		_catalog();_aim_gate();_actual_accuracy_and_mark_odds();_formation_and_volley();_bare_balance();_parity(2);_parity(5)
		if args.has("mass"):_parity(30)
		if args.has("gear"):_gear_balance();_mixed_team_balance();_compare_manual_focus();_niche_comps();_physical_and_raid_role()
		if args.has("integrated"):_gear_balance();_mixed_team_balance();_compare_manual_focus();_niche_comps();_physical_and_raid_role();_parity(30);_world_progression()
	print("ARCHER COMBAT QA ","PASS" if failures==0 else "FAIL"," checks=",checks," failures=",failures)
	quit(0 if failures==0 else 1)
