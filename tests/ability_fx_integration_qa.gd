extends SceneTree
## Actual Combat actions, no fabricated successful hits/procs/counters.
## Renderer is presentation only: exact raw event/initial row prefix, real
## manual choices, truthful labels, bounded FX, speed/skip and source custody.
const Combat=preload("res://scripts/combat.gd")
const Economy=preload("res://scripts/economy.gd")
const Worker=preload("res://scripts/activity_combat_worker.gd")
const P=preload("res://scripts/ability_event_presentation.gd")
const View=preload("res://scripts/battle_view.gd")
const FX=preload("res://scripts/ability_fx.gd")
const CLASSES=["warrior","assassin","mage","berserker","archer"]
var checks:int=0
var failures:int=0
var direct_seen:Dictionary={}
var style_seen:Dictionary={}
var passive_seen:Dictionary={}
var kind_seen:Dictionary={}
var status_seen:Dictionary={}
var block_seen:int=0
func _initialize()->void:_run.call_deferred()
func check(ok:bool,msg:String)->void:
	checks+=1
	if not ok:failures+=1;push_error("FAIL FX "+msg)
func rng(seed:int)->RandomNumberGenerator:
	var r:=RandomNumberGenerator.new();r.seed=seed;return r
func actor(id:String,cls:String,seed:int)->Dictionary:
	return Economy.init_player({"id":id,"nick":"QA "+id,"class_id":cls,"level":20,"avatar":0},"f2p",rng(seed))
func durable_foe(id:String)->Dictionary:
	# Explicit isolated target with durable actual engine stats from the
	# enemy builder, not fabricated event/damage metadata.
	return Combat._make_enemy(id,{"enemy":"QA реальный страж","class_id":"warrior","level":20,"boss":true,"hp_scale":5.5,"attack_scale":.18,"group_size":1,"traits":["bulwark","thorns","phase","withering","cinder"],"art_variant":"goblin_boss"})
func choose_real(session:Dictionary,preferred:String="")->Dictionary:
	var c:Dictionary=Combat.battle_choice(session);var choices:Array=c.get("skills",[])
	for key in [preferred,"utility","primary","basic"]:
		if key.is_empty():continue
		for skill in choices:
			if skill.get("id")==key and not skill.get("target_indices",[]).is_empty():return {"id":key,"target":skill["target_indices"][0]}
	return {}
func collect(raw:Dictionary,label:String)->void:
	check(raw.get("ok",false) and raw.get("initial_units") is Array and raw.get("events") is Array,label+" actual source")
	if not raw.get("ok",false):return
	var digest:String=Worker.digest(raw);var pre:Dictionary=P.initial_rows(raw)
	for ev in raw["events"]:
		var a:int=ev["actor"];var b:int=ev["target"];var kind:String=ev["kind"];var skill:String=ev["skill"]
		var cue:Dictionary=P.describe(ev,pre[a],pre[b])
		check(not cue.is_empty(),label+" actual event cue "+kind+" "+skill)
		if cue.is_empty():P.observe(pre,ev);continue
		check(cue["actor"]==a and cue["target"]==b and cue["damage"]==ev["damage"] and cue["absorbed"]==ev["absorbed"],"exact event identity & raw damage/absorb")
		kind_seen[kind]=true;style_seen[cue["style"]]=true
		if kind in ["attack","miss"] and P.DIRECT.has(skill) and str(pre[a].get("class_id",""))==P.DIRECT[skill][0]:
			check(cue["style"]==P.DIRECT[skill][1],"distinct class/skill style "+skill)
			direct_seen[skill]=cue["style"]
		if kind=="miss":check(cue["label"]=="ПРОМАХ" and not cue["contact"] and cue["damage"]==0,"miss cannot be visual contact/damage")
		if kind=="forfeit":check(cue["style"]=="forfeit" and cue["label"]=="СДАЧА" and not cue["contact"],"forfeit neutral, not hit")
		if kind in ["status","stun"]:status_seen[skill]=true;check(cue["damage"]==0 and not str(cue["label"]).begins_with("−"),"actual non-damaging status stays non-damaging")
		if kind=="shield":
			var after:int=-1
			for row in ev["units"]:
				if row["index"]==b:after=int(row["shield"]);break
			check(after>=0 and cue["label"]=="ЩИТ %d"%after and not cue["contact"],"actual post-shield amount, no nominal +HP")
		if int(ev["damage"])==0 and int(ev["absorbed"])>0:
			block_seen+=1;check(cue["label"]=="БЛОК %d"%ev["absorbed"] and not cue["crit"],"full absorb is actual block, not −0/crit damage")
		for passive in cue["passives"]:
			var style:String=passive["style"];passive_seen[style]=true
			if style=="cold_focus":check(kind=="attack" and pre[a]["class_id"]=="assassin" and float(pre[b]["hp"])/float(pre[b]["max_hp"])<.30,"cold focus from actual pre-event HP threshold")
			if style=="arcane_pen":check(kind=="attack" and pre[a]["class_id"]=="mage","always-on magic penetration accent only real direct mage event")
			if style=="keen_eye":check(kind in ["attack","miss"] and pre[a]["class_id"]=="archer","archer passive not invented target mark")
			if style=="rage_gain":
				var who:int=a if passive["at"]=="actor" else b;var exact_after:int=-1
				for row in ev["units"]:
					if row["index"]==who:exact_after=int(row.get("rage",-1));break
				check(pre[who]["class_id"]=="berserker" and exact_after>int(pre[who]["rage"]) and int(passive["delta"])==exact_after-int(pre[who]["rage"]),"rage cue from true before/after delta")
		P.observe(pre,ev)
	check(Worker.digest(raw)==digest,"FX descriptors never mutate raw result "+label)
func class_fixture(cls:String,i:int)->Dictionary:
	var a:Dictionary=actor(cls,cls,111+i);var b:Dictionary=durable_foe("guard_"+cls)
	var before:String=Worker.digest([a,b]);var session:Dictionary=Combat.begin_battle([a],[b],rng(72119+i),[a["id"]],true)
	var chosen:Dictionary={}
	for turn in range(24):
		var c:Dictionary=Combat.battle_choice(session)
		if not c.get("waiting",false):break
		var choice:Dictionary=choose_real(session,"primary" if not chosen.has("primary") else ("utility" if not chosen.has("utility") else ""))
		if choice.is_empty():check(false,"actual legal skill selection "+cls);break
		var step:Dictionary=Combat.battle_step(session,int(choice["target"]),str(choice["id"]))
		check(step.get("ok",false),"actual manual choice "+cls+" "+str(choice["id"]))
		chosen[choice["id"]]=true
	var result:Dictionary=Combat.battle_result(session) if session.get("finished",false) else Combat.battle_auto(session)
	check(Worker.digest([a,b])==before,"actual detached actors untouched by renderer fixture "+cls)
	check(chosen.has("basic") and chosen.has("primary") and chosen.has("utility"),"all actual legal choices reached "+cls)
	return result
func group_fixture(n:int)->Dictionary:
	var left:Array=[];var right:Array=[]
	for i in n:
		left.append(actor("A%d"%i,CLASSES[i%5],433+i))
		right.append(actor("B%d"%i,CLASSES[(i+2)%5],733+i))
	return Combat.team_fight(left,right,rng(97513+n),true)
func frames(n:int=3)->void:
	for i in n:await process_frame
func replay(raw:Dictionary,rate:float,label:String)->void:
	var view=View.new();root.add_child(view);view.size=Vector2(1920,1080)
	var boundary:Array=[0,false]
	view.visible_events_changed.connect(func(count:int,terminal:bool):boundary[0]=count;boundary[1]=terminal)
	var hash_before:String=Worker.digest(raw)
	view.set_speed(rate);view.play(raw)
	if not raw.get("team_mode",false):
		var a:Dictionary=P.initial_unit(raw,0);var b:Dictionary=P.initial_unit(raw,1)
		check(view.stage.shields==[int(a.get("shield",0)),int(b.get("shield",0))],"duel initial shields from exact initial snapshot, not zeros/final")
	var deadline:int=Time.get_ticks_msec()+10000
	while int(boundary[0])<mini(2,raw["events"].size()) and not bool(boundary[1]) and Time.get_ticks_msec()<deadline:await process_frame
	check(int(boundary[0])>0,label+" actual renderer displayed boundary")
	var owner:Variant=view.team_view if is_instance_valid(view.team_view) else view
	var layer:Variant=owner.get("_ability_layer")
	check(is_instance_valid(layer),label+" actual FX layer constructed")
	if is_instance_valid(layer):
		check(layer.clips.size()<=(12 if bool(raw.get("mass_mode",false)) else FX.MAX_CLIPS),label+" capped transient FX")
		for clip in layer.clips:
			if clip.get("phase")=="windup":continue
			var cue:Dictionary=clip["cue"];var observed:bool=false
			for ev in raw["events"].slice(0,int(boundary[0])):
				if ev["actor"]==cue["actor"] and ev["target"]==cue["target"] and ev["kind"]==cue["kind"] and ev["skill"]==cue["skill"]:observed=true;break
			check(observed,label+" impact/full cue only from displayed actual prefix")
	view.skip();await frames()
	check(bool(boundary[1]) and int(boundary[0])==raw["events"].size(),label+" skip settles exact final presentation boundary")
	if is_instance_valid(layer):check(layer.clips.is_empty(),label+" skip/finish clears all procedural clips")
	check(Worker.digest(raw)==hash_before,label+" raw source and rewards immutable")
	view.queue_free();await frames()
func manual_dedup()->void:
	var a:Dictionary=actor("manual-archer","archer",919);var b:Dictionary=durable_foe("manual-target")
	var session:Dictionary=Combat.begin_battle([a],[b],rng(6873),[a["id"]],true)
	var first:Dictionary=Combat.battle_snapshot(session);var cursor=P.new()
	check(cursor.advance(first,"canonical-job:qa")==first["events"].size(),"first manual boundary quiet")
	check(cursor.advance(first,"canonical-job:qa")==first["events"].size(),"unchanged manual prefix no FX replay")
	var view=View.new();root.add_child(view);view.size=Vector2(1280,720);view.show_snapshot(first,"canonical-job:qa")
	await frames()
	var choice:Dictionary=choose_real(session,"basic");check(not choice.is_empty(),"actual manual legal skill")
	if choice.is_empty():view.queue_free();return
	check(Combat.battle_step(session,int(choice["target"]),str(choice["id"])).get("ok",false),"actual manual step")
	var next:Dictionary=Combat.battle_snapshot(session);var start:int=cursor.advance(next,"canonical-job:qa")
	check(start==first["events"].size() and next["events"].size()>start,"only actual appended suffix eligible")
	var cues:Array=P.prefix_cues(next,start);check(cues.size()==next["events"].size()-start,"actual appended cue count")
	view.show_snapshot(next,"canonical-job:qa");await frames(1)
	check(is_instance_valid(view.team_view._ability_layer) and not view.team_view._ability_layer.clips.is_empty(),"new manual step actually displays genuine FX")
	view.show_snapshot(next,"canonical-job:qa");await frames(1)
	check(not is_instance_valid(view.team_view._ability_layer) or view.team_view._ability_layer.clips.is_empty(),"same snapshot rebuilt without duplicate attack")
	check(cursor.advance(next,"canonical-job:qa")==next["events"].size(),"same raw prefix dedup")
	var changed:Dictionary=next.duplicate(true);changed["events"][0]["text"]="test changed prefix only"
	check(cursor.advance(changed,"canonical-job:qa")==changed["events"].size(),"changed prior prefix cannot replay old attack")
	check(cursor.advance(next,"new-real-session") == next["events"].size(),"new nonce establishes fresh quiet boundary")
	view.queue_free();await frames()
	if not session.get("finished",false):collect(Combat.battle_forfeit(session),"actual manual forfeit")
func _run()->void:
	var game:Node=root.get_node("Game");game.set_process(false);game.save_enabled=false
	game.save_path="user://ability_fx_qa_%d.save"%OS.get_process_id()
	var global_rng:int=game.rng.state;var results:Array=[]
	for i in CLASSES.size():
		var raw:Dictionary=class_fixture(CLASSES[i],i);results.append(raw);collect(raw,CLASSES[i])
	# Guaranteed actual low-HP threshold fixture for assassin's silent passive.
	var assassin:Dictionary=actor("cold","assassin",411);var enemy:Dictionary=durable_foe("cold-foe")
	var low_hp:int=roundi(float(Combat.stats(enemy)["hp"])*.22)
	collect(Combat.fight(assassin,enemy,rng(91912),true,-1,low_hp),"actual low-HP assassin passive")
	for skill in P.DIRECT:
		check(direct_seen.has(skill),"actual direct coverage "+skill)
	var distinct_styles:Dictionary={}
	for style in direct_seen.values():distinct_styles[style]=true
	check(direct_seen.size()==15 and distinct_styles.size()==15,"15 actual direct skills with 15 distinct authored styles")
	for s in ["cold_focus","arcane_pen","keen_eye","rage_gain"]:check(passive_seen.has(s),"actual passive source-backed accent "+s)
	check(block_seen>0,"actual full absorbs observed")
	for s in ["Кровотечение","Горение","Оглушение","Прицел"]:check(status_seen.has(s),"actual status proc observed "+s)
	# Render short actual prefixes only, then skip exact final boundary. No
	# need to wait through 500+ events; focused speed checks complement main gate.
	await replay(results[0],1.0,"duel ×1")
	await replay(results[2],16.0,"duel ×16")
	var team:Dictionary=group_fixture(5);collect(team,"actual team 5x5");await replay(team,8.0,"team ×8")
	var mass:Dictionary=group_fixture(30);collect(mass,"actual mass 30x30");await replay(mass,16.0,"mass ×16")
	await manual_dedup()
	check(kind_seen.has("forfeit"),"actual forfeit recorded and classified")
	check(game.rng.state==global_rng,"presentation never consumes live Game RNG")
	print("ABILITY FX DIRECT ",direct_seen)
	print("ABILITY FX STATUS ",status_seen.keys()," PASSIVE ",passive_seen.keys()," FULL_BLOCKS ",block_seen," KIND ",kind_seen.keys())
	print("ABILITY FX INTEGRATION QA checks=",checks," failures=",failures)
	quit(0 if failures==0 else 1)
