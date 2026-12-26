extends SceneTree
## Bounded actual event corpus; never creates/loads Game or changes a production save.
## Combat-only fixtures can have deliberately durable HP to exercise real skills.
## This does not claim visual animation coverage or commander UI implementation.
const Combat=preload("res://scripts/combat.gd")
const Economy=preload("res://scripts/economy.gd")
const CLASSES=["warrior","assassin","mage","berserker","archer"]
const EXPECTED={
	"warrior":["Щитовой удар","Стальная стойка","Шипастый доспех"],
	"assassin":["Скрытый клинок","Шаг в тень","Хладнокровие"],
	"mage":["Огненная волна","Чародейский щит","Чародейское проникновение"],
	"berserker":["Рассекающий удар","Кровавый натиск","Ярость берсерка"],
	"archer":["Прицельный выстрел","Град стрел","Меткий глаз"]}
const STATUS_REQUIRED=["Оглушение:status","Оглушение:stun","Кровотечение:status","Кровотечение:dot","Горение:status","Горение:dot","Стальная стойка:status","Шаг в тень:status","Чародейский щит:shield","Кровавый натиск:status","Прицел:status"]
var checks:int=0
var failures:int=0
var covered:Dictionary={}
var counts:Dictionary={}
var opportunities:Dictionary={"Хладнокровие":0,"Чародейское проникновение":0,"Ярость берсерка":0,"Меткий глаз":0}
var output:FileAccess

func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:
		failures+=1
		printerr("A5 EVENT FAIL: ",label)

func rng_for(seed_value:int)->RandomNumberGenerator:
	var rng:=RandomNumberGenerator.new();rng.seed=seed_value;return rng

func fixture(id:String,cls:String,seed_value:int,stress:bool)->Dictionary:
	var actor:Dictionary={"id":id,"nick":id,"class_id":cls,"level":20}
	if not stress:return Economy.init_player(actor,"f2p",rng_for(seed_value))
	# Explicit test-only durable targets: production formulas and rolls still
	# drive all damage, skills and events; no post-start actor mutation or fake events.
	actor.merge({"equipment":{},"mode":"f2p","base_stats":{"hp":2400.0,"atk":86.0,"matk":86.0,"def":30.0,"crit":0.08,"dodge":0.12,"lifesteal":0.02}},true)
	return actor

func emit_row(row:Dictionary)->void:
	output.store_line(JSON.stringify(row));output.flush()

func audit(name:String,result:Dictionary,seed_value:int)->void:
	var prev:Dictionary={}
	for unit in result["initial_units"]:prev[int(unit["index"])]=unit
	var last_time:float=0.0
	for i in range(result["events"].size()):
		var event:Dictionary=result["events"][i]
		var actor:int=int(event["actor"]);var target:int=int(event["target"])
		var kind:String=str(event["kind"]);var skill:String=str(event["skill"])
		var amount:int=int(event["amount"]);var damage:int=int(event["damage"]);var absorbed:int=int(event["absorbed"])
		var key:String=skill+":"+kind
		counts[key]=int(counts.get(key,0))+1
		check(prev.has(actor) and prev.has(target) and float(event["time"])>=last_time,"actual stable actor/target indices and monotone event clock")
		if not prev.has(actor) or not prev.has(target):continue
		last_time=float(event["time"])
		var pre_a:Dictionary=prev[actor];var pre_t:Dictionary=prev[target]
		var post:Dictionary={}
		for unit in event["units"]:
			post[int(unit["index"])]=unit
			check(int(unit["hp"])>=0 and int(unit["hp"])<=int(unit["max_hp"]) and int(unit["shield"])>=0,"exact post-event HP/shield bounds")
		check(post.has(actor) and post.has(target),"actual event actor and target snapshots present")
		if not post.has(actor) or not post.has(target):continue
		var post_a:Dictionary=post[actor];var post_t:Dictionary=post[target]
		var hp_delta:int=int(pre_t["hp"])-int(post_t["hp"])
		if kind in ["attack","dot","reflect"]:
			check(damage==amount and hp_delta==amount and amount>=0,"actual HP damage/amount/snapshot consistent "+key)
			check(int(pre_t["shield"])-int(post_t["shield"])==absorbed and absorbed>=0,"actual shield absorption consistent "+key)
		elif kind=="heal":check(damage==0 and hp_delta==-amount,"real healing not damage")
		else:check(damage==0 and hp_delta==0,"non-damage event not shown as HP loss "+key)
		var cls:String=str(pre_a.get("class_id",""))
		if EXPECTED.has(cls) and skill in EXPECTED[cls]:
			covered[skill]=int(covered.get(skill,0))+1
			# Event provenance: actual raw event from the fully executed fixture.
			emit_row({"type":"ability_event","case":name,"seed":seed_value,"index":i,"event":event,"before_actor":pre_a,"before_target":pre_t})
		if kind in ["attack","miss"]:
			if cls=="assassin" and float(pre_t["hp"])<float(pre_t["max_hp"])*0.30:opportunities["Хладнокровие"]+=1
			if cls=="mage":opportunities["Чародейское проникновение"]+=1
			if cls=="archer":opportunities["Меткий глаз"]+=1
		if int(post_a.get("rage",0))>int(pre_a.get("rage",0)) or int(post_t.get("rage",0))>int(pre_t.get("rage",0)):
			opportunities["Ярость берсерка"]+=1
		# The four latter passives lack dedicated baseline event names; counts
		# are opportunities/observed state deltas, NOT a proven visual/proc result.
		if skill in ["Оглушение","Кровотечение","Горение","Прицел","Стойка завершена","Выход из тени","Щит рассеялся","Уязвимость прошла"]:
			emit_row({"type":"support_event","case":name,"seed":seed_value,"index":i,"event":event,"before_actor":pre_a,"before_target":pre_t})
		for indexed in post:prev[indexed]=post[indexed]

func run_case(name:String,left:Array,right:Array,seed_value:int,starting:Array=[])->void:
	var controlled:Array=[]
	for actor in left+right:controlled.append(str(actor["id"]))
	var before:PackedByteArray=var_to_bytes([left,right])
	var session:Dictionary=Combat.begin_battle(left,right,rng_for(seed_value),controlled,true,"normal",starting)
	check(bool(session.get("ok",false)),"actual valid bounded fixture")
	if not session.get("ok",false):return
	var steps:int=0
	while not session["finished"] and steps<500:
		var c:Dictionary=Combat.battle_choice(session)
		check(bool(c.get("waiting",false)) and str(c.get("actor_id","")) in controlled,"actual fixture controlled turn")
		if not c.get("waiting",false):break
		var legal:Dictionary={}
		for item in c["skills"]:legal[str(item["id"])]=item["target_indices"]
		var choice:String="basic"
		for candidate in ["utility","primary","basic"]:
			if legal.has(candidate) and not legal[candidate].is_empty():choice=candidate;break
		if not legal.has(choice) or legal[choice].is_empty():check(false,"no actual legal target");break
		# Deterministic readiness-first policy, no future RNG/result inspection.
		var target:int=int(legal[choice][0]);var step:Dictionary=Combat.battle_step(session,target,choice)
		check(bool(step.get("ok",false)),"actual legal engine step")
		if not step.get("ok",false):break
		steps+=1
	check(bool(session["finished"]),"bounded battle finished")
	check(before==var_to_bytes([left,right]),"input actor dictionaries untouched")
	if session["finished"]:
		var result:Dictionary=Combat.battle_result(session)
		emit_row({"type":"case","name":name,"seed":seed_value,"result":result,"steps":steps})
		audit(name,result,seed_value)

func _initialize()->void:
	output=FileAccess.open("user://qa-a5-ability-events.jsonl",FileAccess.WRITE)
	if output==null:printerr("Cannot write isolated real ability evidence");quit(2);return
	for cls in CLASSES:
		var skills:Array=Combat.skills(cls)
		check(skills.size()==3,"actual three advertised skills "+cls)
		if skills.size()!=3:continue
		for i in range(3):check(str(skills[i]["name"])==EXPECTED[cls][i] and str(skills[i]["type"])==("passive" if i==2 else "active"),"localized exact class skill matrix "+cls)
	for i in range(CLASSES.size()):
		var cls:String=CLASSES[i];var foe:String=CLASSES[(i+1)%CLASSES.size()]
		for stress in [false,true]:
			var a:Dictionary=fixture("left_"+cls,cls,61100+i,stress);var b:Dictionary=fixture("right_"+foe,foe,61200+i,stress)
			for k in range(2):run_case("solo_%s_%s_%s"%[cls,foe,str(stress)],[a],[b],62000+i*10+k+(100 if stress else 0))
	var left:Array=[];var right:Array=[]
	for i in range(CLASSES.size()):
		left.append(fixture("team_left_"+CLASSES[i],CLASSES[i],63000+i,true))
		right.append(fixture("team_right_"+CLASSES[i],CLASSES[i],63100+i,true))
	for k in range(2):run_case("team_5v5",left,right,63200+k)
	# Explicit low-target-health fixture uses public starting_hp test input;
	# never changes a natural actor or fabricates a damage event.
	var assassin:Dictionary=fixture("threshold_assassin","assassin",64000,true)
	var tank:Dictionary=fixture("threshold_tank","warrior",64001,true)
	run_case("low_hp_threshold",[assassin],[tank],64002,[-1,floori(float(Combat.stats(tank)["hp"])*0.24)])
	for cls in CLASSES:
		for i in range(2):check(int(covered.get(EXPECTED[cls][i],0))>0,"actual event for active ability "+EXPECTED[cls][i])
	check(int(covered.get("Шипастый доспех",0))>0,"actual reflection event")
	for key in STATUS_REQUIRED:check(int(counts.get(key,0))>0,"actual support event "+key)
	for key in opportunities:check(int(opportunities[key])>0,"real baseline passive opportunity/delta "+key)
	var summary:Dictionary={"type":"final","checks":checks,"failures":failures,"active_and_named_event_coverage":covered,"raw_event_kinds":counts,"passive_opportunities_not_visual_proof":opportunities,"visual_gate":"NOT RUN","commander_ui_gate":"NOT RUN"}
	emit_row(summary);output.close();print("QA A5 ACTUAL ABILITY EVENT PROBE ",JSON.stringify(summary));quit(0 if failures==0 else 1)
