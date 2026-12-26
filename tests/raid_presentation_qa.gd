extends SceneTree
# Pure presentation audit from actual Combat output; no world or reward mutation.
const Combat=preload("res://scripts/combat.gd")
const Guild=preload("res://scripts/guilds.gd")
const Economy=preload("res://scripts/economy.gd")
const P=preload("res://scripts/raid_presentation.gd")
const Worker=preload("res://scripts/activity_combat_worker.gd")
var checks:=0
var failures:=0
func check(ok:bool,msg:String)->void:
	checks+=1
	if not ok:failures+=1;push_error("FAIL "+msg)
func _initialize()->void:_run.call_deferred()
func _run()->void:
	var catalog:=Guild.raid_catalog()
	check(catalog.size()==7,"same seven raid IDs")
	for i in catalog.size():check(catalog[i]["id"]==i,"unchanged raid ID "+str(i))
	var config:Dictionary=catalog[1] # Actual boss has phase trait.
	var rng:=RandomNumberGenerator.new();rng.seed=653120
	var team:Array=[]
	for i in 5:
		var cls:String=["warrior","assassin","mage","berserker","archer"][i]
		var a:Dictionary={"id":"qa%d"%i,"nick":"QA %d"%i,"class_id":cls,"level":18,"equipment":{}}
		for slot in Economy.SLOTS:a["equipment"][slot]=Economy.generate_item(18,[0,20,60,20,0,0],rng,"QA",slot,cls)
		team.append(a)
	var boss:=Combat.raid_boss(config)
	rng.seed=41735
	var battle:=Combat.raid_fight(team,boss,rng,true)
	var before:String=Worker.digest(battle)
	var zero:=P.project(1,battle,0)
	check(zero.get("ok",false) and zero.get("stages",[]).is_empty() and zero.get("replay_cues",[]).is_empty() and zero.get("winner",-1)==-1 and not zero.get("actual_second_phase",false),"not-yet-played events hidden")
	var phase_count:=0;var attack_count:=0
	for i in battle["events"].size():
		var ev:Dictionary=battle["events"][i]
		var unit_a:Dictionary=battle["initial_units"][ev["actor"]]
		var unit_b:Dictionary=battle["initial_units"][ev["target"]]
		if unit_a["id"]==boss["id"] and unit_b["id"]==boss["id"] and ev["kind"]=="shield" and ev["skill"]=="Вторая фаза":phase_count+=1
		if unit_a["id"]==boss["id"] and unit_a["id"]!=unit_b["id"] and ev["kind"] in ["attack","miss"]:
			attack_count+=1
			var cue:=P.replay_cue(1,battle,i)
			check(cue.get("source_id")==boss["id"] and cue.get("target_id")==unit_b["id"] and cue.get("skill")==ev["skill"],"exact recorded boss attack cue actual source/target/skill")
	var full:=P.project(1,battle)
	check(phase_count==1 and attack_count>0,"actual boss phase event and attacks in fixture")
	check(full.get("ok",false) and full.get("actual_second_phase")==bool(phase_count) and full["replay_cues"].size()==attack_count and full["hp"]==battle["boss_hp"] and full["max_hp"]==battle["boss_max_hp"] and full["winner"]==battle["winner"],"presentation exact actual phase, final HP and winner")
	check(Worker.digest(battle)==before,"read-only presentation cannot alter original combat")
	check(not P.project(0,battle).get("ok",false),"different raid ID not invented")
	rng.seed=41735
	var compact:=Combat.raid_fight(team,boss,rng,false)
	var projection:=P.project(1,compact)
	check(compact["events"].is_empty() and projection.get("ok",false) and projection["hp"]==compact["boss_hp"] and projection["winner"]==compact["winner"] and projection["stages"].is_empty() and projection["replay_cues"].is_empty() and not projection["phase_evidence_available"],"compact actual result no fabricated phase or telegraph history")
	print("RAID PHASE PRESENTATION QA checks=",checks," failures=",failures)
	quit(failures)
