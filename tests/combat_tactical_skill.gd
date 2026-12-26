extends SceneTree
## Real deterministic combat decision evidence. Fixtures copy identical gear
## only into isolated combat dictionaries; no production reward is fabricated.
const Combat=preload("res://scripts/combat.gd")
const Economy=preload("res://scripts/economy.gd")
const Game=preload("res://scripts/game.gd")
const CLASSES=["warrior","assassin","mage","berserker"]
var checks:int=0
var failures:int=0

func check(ok:bool,msg:String)->void:
	checks+=1
	if not ok:failures+=1;printerr("FAIL: ",msg)

func _rng(seed_value:int)->RandomNumberGenerator:
	var rng:=RandomNumberGenerator.new();rng.seed=seed_value;return rng

func _identity(game,cls:String,good:bool,mode:String="",exclude:Array=[])->Dictionary:
	# Select real existing residents by the derived policy, never alter their
	# hidden skill, decision speed, combat speed, or wallet to change decisions.
	for a in game.npcs:
		if str(a["class_id"])!=cls or str(a["id"]) in exclude:continue
		if not mode.is_empty() and str(a["mode"])!=mode:continue
		var p:Dictionary=Combat.tactical_profile(a)
		if (good and float(p["skill"])>=0.84 and float(p["decision_speed"])>=0.35) or (not good and float(p["skill"])<=0.16):return a.duplicate(true)
	return {}

func _with_gear(a:Dictionary,level:int,item_level:int,rarity:int,seed_value:int)->Dictionary:
	var out:Dictionary=a.duplicate(true);out["level"]=level;out["equipment"]={};out["inventory"]=[]
	var rng:=_rng(seed_value);var weights:Array=[0,0,0,0,0,0];weights[rarity]=100
	for slot in Economy.SLOTS:
		var item:Dictionary=Economy.generate_item(item_level,weights,rng,"Tactical QA controlled gear",slot,str(a["class_id"]))
		check(Economy.can_equip_item(out,item),"controlled actual gear legal")
		out["equipment"][slot]=item
	return out

func _profile_population(game)->void:
	var counts:Dictionary={};var skills_by_mode:Dictionary={};var both:Dictionary={}
	for a in game.npcs:
		var p:Dictionary=Combat.tactical_profile(a);var m:String=str(a["mode"])
		check(float(p["skill"])>=0.0 and float(p["skill"])<=1.0 and float(p["decision_speed"])>=0.0 and float(p["decision_speed"])<=1.0,"bounded stable decision profile")
		var changed:Dictionary=a.duplicate(true);changed["mode"]="whale" if m!="whale" else "f2p";changed["vip"]=6;changed["donated"]=999999;changed["budget"]=999999;changed["level"]=99
		check(Combat.tactical_profile(changed)==p,"same identity, profile independent of donation/level")
		counts[m]=int(counts.get(m,0))+1;skills_by_mode[m]=float(skills_by_mode.get(m,0.0))+float(p["skill"])
		if not both.has(m):both[m]=[0,0,0,0]
		if float(p["skill"])<0.25:both[m][0]+=1
		if float(p["skill"])>0.75:both[m][1]+=1
		if float(p["decision_speed"])<0.25:both[m][2]+=1
		if float(p["decision_speed"])>0.75:both[m][3]+=1
	var means:Dictionary={}
	for m in counts:
		means[m]=float(skills_by_mode[m])/float(counts[m]);check(int(both[m][0])>0 and int(both[m][1])>0 and int(both[m][2])>0 and int(both[m][3])>0,"each mode includes fast/slow and good/poor real residents")
	check(game.npcs.size()==1000,"real unedited 1000 NPC world")
	print("TACTIC_PROFILES n=",counts," mean_skill=",means," low/high skill/tempo=",both)

func _choice_invariants(session:Dictionary)->Dictionary:
	var before:PackedByteArray=var_to_bytes(session);var c:Dictionary=Combat.battle_choice(session)
	check(c==Combat.battle_choice(session) and before==var_to_bytes(session),"forecast/auto recommendation is pure and repeatable")
	check(c["waiting"] and not c["recommendation_reason"].is_empty(),"actual unfinished turn with context hint")
	var forecast:Array=c["turn_order"]
	check(not forecast.is_empty() and forecast.size()<=7 and int(forecast[0]["index"])==int(c["actor_index"]) and bool(forecast[0]["current"]) and float(forecast[0]["eta"])==0.0,"actual pending actor first")
	for i in range(1,forecast.size()):
		var row:Dictionary=forecast[i];var unit:Dictionary=session["fighters"][int(row["index"])]
		check(float(row["eta"])>=float(forecast[i-1]["eta"]) and unit["hp"]>0 and is_equal_approx(float(row["eta"]),maxf(0.0,float(unit["next_time"])-float(session["time"]))),"conditional queue derived from actual initiative")
		check(bool(row["stunned"])==(int(unit["stun_turns"])>0),"forecast telegraphs existing stun, not future RNG")
	var legal:Dictionary={}
	for skill in c["skills"]:legal[str(skill["id"])]=skill["target_indices"]
	check(legal.has(str(c["recommended_skill"])) and int(c["recommended_target"]) in legal[str(c["recommended_skill"])],"recommended auto action legal")
	var fighter:Dictionary=session["fighters"][int(c["actor_index"])]
	for cd in c["cooldowns"]:
		var id:String=str(cd["id"]);var expected:int=maxi(0,int(fighter["next_"+id])-int(fighter["actions"])-1)
		check(int(cd["actions_remaining"])==expected and bool(cd["ready"])==legal.has(id),"actual action-based cooldown and resource readiness")
	check(int(c["decision_options_count"])>=1 and int(c["decision_options_count"])<=18,"bounded actual decision breadth")
	return c

func _manual(left:Array,right:Array,seed_value:int,pilot:int=0)->Dictionary:
	var session:Dictionary=Combat.begin_battle(left,right,_rng(seed_value),[left[0]["id"]],true)
	var alternatives:int=0
	while not session["finished"]:
		var c:Dictionary=_choice_invariants(session)
		var action:Dictionary={"skill":c["recommended_skill"],"target":c["recommended_target"]}
		if pilot>0:
			# An explicit deterministic pilot reacts to visible live state and
			# ability readiness. It never consults RNG/future, nor changes stats.
			# This test deliberately pilots common timing decisions rather than
			# turning the player's derived auto style into a stat bonus.
			var f:Dictionary=session["fighters"][int(c["actor_index"])]
			var available:Dictionary={}
			for sk in c["skills"]:available[sk["id"]]=sk["target_indices"]
			var ids:Array=available["basic"]
			var target:int=int(ids[0])
			var foe:Dictionary=session["fighters"][target];var cls:String=str(f["summary"]["class_id"])
			var skill:String="basic"
			# Reserve shield/stance if the target is stunned and can be finished
			# first. Use an existing control on a dangerous ready enemy, otherwise
			# existing damage-over-time/cleave. Burst only if rage is legal.
			if cls=="warrior":
				if available.has("primary") and int(foe["stun_turns"])==0:skill="primary"
				elif available.has("utility") and int(foe["stun_turns"])==0:skill="utility"
			elif cls=="mage":
				if available.has("utility") and float(f["hp"])/float(f["max_hp"])<0.52 and int(f["shield"])==0:skill="utility"
				elif available.has("primary"):skill="primary"
				elif available.has("utility") and int(f["shield"])==0:skill="utility"
			elif cls=="assassin":
				if available.has("primary") and int(foe["bleed_turns"])<=1:skill="primary"
				elif available.has("utility"):skill="utility"
				elif available.has("primary"):skill="primary"
			else:
				if available.has("utility") and (int(foe["shield"])==0 or not available.has("primary")):skill="utility"
				elif available.has("primary"):skill="primary"
				elif available.has("utility"):skill="utility"
			if pilot==2:
				# Same actor, same enemy, same seed; all actual abilities remain
				# usable, but always wait one additional own action after readiness.
				skill="basic"
				if available.has("utility") and int(f["actions"])+1>int(f["next_utility"]):skill="utility"
				elif available.has("primary") and int(f["actions"])+1>int(f["next_primary"]):skill="primary"
			if target in available[skill]:action={"skill":skill,"target":target}
			if str(action["skill"])!=str(c["recommended_skill"]) or int(action["target"])!=int(c["recommended_target"]):alternatives+=1
		check(Combat.battle_step(session,int(action["target"]),str(action["skill"])).get("ok",false),"actual manual legal action")
	var result:Dictionary=Combat.battle_result(session)
	check(float(result["canonical_duration"])==float(session["time"]) and str(result["duration_unit"])=="initiative","manual canonical time from actual final action")
	if not result["events"].is_empty():check(float(result["events"][-1]["time"])==float(result["canonical_duration"]),"last actual event timestamp agrees with canonical time")
	return {"result":result,"rng":session["rng_state"],"alternatives":alternatives,"time":session["time"]}

func _paired(game)->void:
	var all_high:int=0;var all_lows:int=0;var team_high:int=0
	var high_team:Array=[];var low_team:Array=[]
	for j in CLASSES.size():
		var cls:String=CLASSES[j];var proficient:Dictionary=_identity(game,cls,true,"f2p");var novice:Dictionary=_identity(game,cls,false)
		check(not proficient.is_empty() and not novice.is_empty(),"actual high/low identities in same class")
		if proficient.is_empty() or novice.is_empty():continue
		var high:Dictionary=_with_gear(proficient,34,32,2,1000+j)
		var low:Dictionary=novice.duplicate(true);low["level"]=high["level"];low["equipment"]=high["equipment"].duplicate(true)
		check(Combat.stats(high)==Combat.stats(low) and Combat.power(high)==Combat.power(low) and Economy.gear_score(high)==Economy.gear_score(low),"identical level/class/gear/combat speed")
		high_team.append(high);low_team.append(low)
		var wins:int=0
		for k in 64:
			var seed_value:int=7000+j*101+k
			var a:Dictionary=Combat.fight(high,low,_rng(seed_value),false)
			var b:Dictionary=Combat.fight(low,high,_rng(seed_value),false)
			wins+=int(a["winner"]==0)+int(b["winner"]==1)
			check(float(a["canonical_duration"])==float(a["duration"]) and str(a["duration_unit"])=="initiative","real duration exact alias")
		all_high+=wins;all_lows+=128-wins
		print("TACTIC_EQUAL class=",cls," high_wins=",wins,"/128 gear=",Economy.gear_score(high)," profiles=",Combat.tactical_profile(high)["skill"],"/",Combat.tactical_profile(low)["skill"])
		var changed:Dictionary=high.duplicate(true);changed["mode"]="whale";changed["vip"]=6;changed["donated"]=999999;changed["budget"]=999999
		var ra:=_rng(94312+j);var rb:=_rng(94312+j)
		var a:Dictionary=Combat.fight(high,low,ra,true);var b:Dictionary=Combat.fight(changed,low,rb,true)
		check(a==b and ra.state==rb.state,"same actor/gear under budget flip: identical complete combat and RNG")
		var auto_rng:=_rng(8390+j);var auto:Dictionary=Combat.fight(high,low,auto_rng,true)
		var manually:Dictionary=_manual([high],[low],8390+j)
		check(auto==manually["result"] and auto_rng.state==manually["rng"] and float(auto["canonical_duration"])==float(manually["time"]),"manual identical choices equal auto complete event/HP/RNG/time")
	check(all_high>all_lows,"actual same-gear high quality decisions aggregate advantage")
	if high_team.size()>=4:
		var used:Array=[]
		for a in high_team+low_team:used.append(a["id"])
		var extra_high:Dictionary=_identity(game,"warrior",true,"f2p",used)
		var extra_low:Dictionary=_identity(game,"warrior",false,"",used+[extra_high.get("id","")])
		check(not extra_high.is_empty() and not extra_low.is_empty(),"real fifth members for 5v5")
		if not extra_high.is_empty() and not extra_low.is_empty():
			extra_high=_with_gear(extra_high,34,32,2,1004);extra_low["level"]=extra_high["level"];extra_low["equipment"]=extra_high["equipment"].duplicate(true)
			high_team.append(extra_high);low_team.append(extra_low)
		for n in [2,5]:
			var left:Array=high_team.slice(0,n);var right:Array=low_team.slice(0,n)
			var wins:int=0
			for k in 40:
				var seed_value:int=14140+n*200+k
				wins+=int(Combat.team_fight(left,right,_rng(seed_value),false)["winner"]==0)+int(Combat.team_fight(right,left,_rng(seed_value),false)["winner"]==1)
			team_high+=wins
			print("TACTIC_TEAM ",n,"x",n," high_wins=",wins,"/80")
			var rr:=_rng(7639+n);var expected:Dictionary=Combat.team_fight(left,right,rr,true)
			var actual:Dictionary=_manual(left,right,7639+n)
			check(expected==actual["result"] and rr.state==actual["rng"],"team auto/manual same legal actions full result/time parity")
		check(team_high>80,"aggregate stronger decisions improve team outcomes")
	print("TACTIC_EQUAL_TOTAL high=",all_high," low=",all_lows," team_high=",team_high,"/160")

func _cross_budget(game)->void:
	# Pick the first real whale in each predeclared tactical band (no fight
	# outcomes in selection), then the opposite-band F2P in the same class.
	# Equipment is copied exactly into these combat-only fixtures.
	for rich_good in [false,true]:
		var rich:Dictionary={};var free:Dictionary={}
		for a in game.npcs:
			if str(a["mode"])!="whale":continue
			var q:float=float(Combat.tactical_profile(a)["skill"])
			if (rich_good and q<0.75) or (not rich_good and q>0.25):continue
			var counterpart:Dictionary=_identity(game,str(a["class_id"]),not rich_good,"f2p")
			if counterpart.is_empty():continue
			rich=a.duplicate(true);free=counterpart;break
		check(not rich.is_empty() and not free.is_empty(),"actual whale and F2P opposite tactical bands and same class")
		if rich.is_empty() or free.is_empty():continue
		rich=_with_gear(rich,34,32,2,83811+int(rich_good));free["level"]=rich["level"];free["equipment"]=rich["equipment"].duplicate(true)
		check(Combat.stats(rich)==Combat.stats(free),"real whale and F2P equal stats and equipment in causal comparison")
		var rich_wins:int=0
		for k in 40:
			var seed_value:int=49600+100*int(rich_good)+k
			rich_wins+=int(Combat.fight(rich,free,_rng(seed_value),false)["winner"]==0)+int(Combat.fight(free,rich,_rng(seed_value),false)["winner"]==1)
		print("TACTIC_CROSS_BUDGET class=",rich["class_id"]," whale_good=",rich_good," whale_skill=",Combat.tactical_profile(rich)["skill"]," f2p_skill=",Combat.tactical_profile(free)["skill"]," equal_gs=",Economy.gear_score(rich)," whale_wins=",rich_wins,"/80")

func _gap(game)->void:
	var manual_wins:int=0;var late_wins:int=0;var auto_wins:int=0;var changed:int=0;var trials:int=0
	for j in CLASSES.size():
		var cls:String=CLASSES[j]
		var weak:Dictionary=_identity(game,cls,false,"f2p")
		var strong:Dictionary=_identity(game,cls,false,"",[weak["id"]])
		check(not weak.is_empty() and not strong.is_empty(),"actual low-auto-style actors")
		if weak.is_empty() or strong.is_empty():continue
		weak=_with_gear(weak,38,28,2,444+j)
		var chosen:Dictionary={}
		# Fixed search of legal gear levels for an exact 20–30% GS gap;
		# no fight outcome influences this fixture selection.
		for level in range(28,45):
			var test:Dictionary=_with_gear(strong,38,level,2,444+j)
			var ratio:float=float(Economy.gear_score(test))/maxf(1.0,float(Economy.gear_score(weak)))
			if ratio>=1.20 and ratio<=1.30:chosen=test;break
		check(not chosen.is_empty(),"legal generated opponent +20–30% actual GS")
		if chosen.is_empty():continue
		strong=chosen;var m:int=0;var auto:int=0;var late:int=0
		for k in 30:
			var seed_value:int=61000+j*300+k
			var a:Dictionary=Combat.fight(weak,strong,_rng(seed_value),false)
			var b:Dictionary=_manual([weak],[strong],seed_value,1)
			var c:Dictionary=_manual([weak],[strong],seed_value,2)
			m+=int(b["result"]["winner"]==0);late+=int(c["result"]["winner"]==0);auto+=int(a["winner"]==0);changed+=int(b["alternatives"]);trials+=1
		manual_wins+=m;late_wins+=late;auto_wins+=auto
		print("TACTIC_GS_GAP ",cls," gs=",Economy.gear_score(weak),"/",Economy.gear_score(strong)," manual=",m,"/30 auto=",auto,"/30 mistimed=",late,"/30")
	check(trials>0 and manual_wins>0 and changed>0,"legitimate manual wins sometimes despite meaningful GS gap and actual different decisions")
	check(manual_wins>late_wins,"actual conscious timing beats deliberately late but legal pilot with the same actor/enemy/seed")
	print("TACTIC_GS_GAP_TOTAL manual=",manual_wins," auto=",auto_wins," mistimed=",late_wins," /",trials," alternate_actions=",changed)

func _legacy(game)->void:
	var a:Dictionary=_with_gear(_identity(game,"mage",true),30,30,2,913)
	var b:Dictionary=_with_gear(_identity(game,"warrior",false),30,30,2,914)
	var session:Dictionary=Combat.begin_battle([a],[b],_rng(11334),[a["id"]],true)
	# A pre-v1 pending journal has none of these additive decision fields.
	# Missing version must follow the actual pre-change automatic heuristic.
	session.erase("tactics_version")
	for f in session["fighters"]:f.erase("tactics")
	var persisted:Dictionary=bytes_to_var(var_to_bytes(session))
	var auto:Dictionary=Combat.battle_auto(persisted)
	while not session["finished"]:
		var c:Dictionary=_choice_invariants(session)
		var old:Dictionary=Combat._legacy_action(session,int(c["actor_index"]))
		check(c["recommended_skill"]==old["skill"] and c["recommended_target"]==old["target"],"old journal exact legacy heuristic")
		check(Combat.battle_step(session,int(c["recommended_target"]),str(c["recommended_skill"]))["ok"],"old journal valid real turn")
	check(auto==Combat.battle_result(session) and session["rng_state"]==persisted["rng_state"],"legacy serialized manual/auto complete parity")

func _initialize()->void:
	var game=Game.new();game.save_enabled=false;game.create_character("Tactics QA",0,"warrior","Tactical QA","f2p",4930182)
	_profile_population(game);_paired(game);_cross_budget(game);_gap(game);_legacy(game)
	game.free()
	print("TACTICAL SKILL QA ","PASS" if failures==0 else "FAIL"," checks=",checks," failures=",failures)
	quit(0 if failures==0 else 1)
