extends SceneTree
## Actual renderer impact/prefix integration, not synthetic clock or event
## construction. Tests duel, team, mass, skip and current manual snapshot.
const Combat=preload("res://scripts/combat.gd")
const Worker=preload("res://scripts/activity_combat_worker.gd")
const Scheduler=preload("res://scripts/activity_scheduler.gd")
const Bridge=preload("res://scripts/ui_battle_metrics_bridge.gd")
var checks:=0
var failures:=0
func _initialize()->void:_run.call_deferred()
func check(ok:bool,msg:String)->void:
	checks+=1
	if not ok:failures+=1;push_error("FAIL "+msg)
func rng(seed:int)->RandomNumberGenerator:
	var r:=RandomNumberGenerator.new();r.seed=seed;return r
func replay(raw:Dictionary,label:String,skip_early:bool)->void:
	var container:=VBoxContainer.new();container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);root.add_child(container)
	var row:=HBoxContainer.new();container.add_child(row);row.size_flags_vertical=Control.SIZE_EXPAND_FILL
	var view:=BattleView.new();view.custom_minimum_size.y=480;view.size_flags_horizontal=Control.SIZE_EXPAND_FILL;row.add_child(view)
	var meter:=Bridge.make_dock(row,container,raw,true)
	check(is_instance_valid(meter),label+" actual meter roster")
	if not is_instance_valid(meter):container.queue_free();return
	var boundary:Array=[0,false,0]
	var digest:String=Worker.digest(raw)
	view.visible_events_changed.connect(func(count:int,terminal:bool):
		check(count>=int(boundary[0]) and count<=raw["events"].size(),label+" monotonic actual displayed prefix")
		check(Bridge.displayed(meter,raw,count,terminal),label+" actual displayed boundary accepted")
		var state:Dictionary=meter.meter_snapshot()
		check(int(state["visible_events"])==count,label+" exact observed event count")
		if not terminal:check(not state["authoritative"],label+" no precomputed final counters at partial replay")
		boundary[0]=count;boundary[1]=terminal;boundary[2]=int(boundary[2])+1
	)
	view.set_speed(16.0 if not skip_early else 1.0);view.play(raw)
	check(meter.meter_snapshot()["visible_events"]==0 and not meter.meter_snapshot()["authoritative"],label+" real start before any visible event")
	meter.set_expanded(true);check(meter.get_parent()==container,label+" expanded meter outside arena")
	meter.set_expanded(false);check(meter.get_parent()==row,label+" compact meter sibling")
	var deadline:=Time.get_ticks_msec()+30000
	if skip_early:
		while int(boundary[0])==0 and not bool(boundary[1]) and Time.get_ticks_msec()<deadline:await process_frame
		check(int(boundary[0])>0 and not bool(boundary[1]),label+" actual prefix shown before user skip")
		view.skip()
	while not bool(boundary[1]) and Time.get_ticks_msec()<deadline:await process_frame
	check(bool(boundary[1]) and int(boundary[0])==raw["events"].size(),label+" final actual displayed boundary")
	var terminal:Dictionary=meter.meter_snapshot()
	check(terminal["authoritative"] and int(terminal["canonical_elapsed_ms"])==Scheduler.duration_ms(raw),label+" canonical duration independent of presentation")
	for r in terminal["rows"]:
		var actual:Dictionary=raw["contributions"][r["id"]]
		check(r["metrics"]["damage"]==actual["damage"] and r["metrics"]["damage_taken"]==actual["damage_taken"],label+" actual final damage "+str(r["id"]))
		check(is_equal_approx(float(r["dps"]),float(actual["damage"])*1000.0/Scheduler.duration_ms(raw)),label+" actual DPS "+str(r["id"]))
	check(Worker.digest(raw)==digest,label+" renderer cannot change raw result")
	root.remove_child(container);container.queue_free();await process_frame
func _run()->void:
	var game:Node=root.get_node("Game");game.set_process(false);game.save_enabled=false
	root.size=Vector2i(1920,1080)
	game.rng.seed=401122
	var left:Array=[];var right:Array=[]
	for i in 30:
		left.append(game.make_actor("QA A%d"%i,["warrior","assassin","mage","berserker","archer"][i%5],0,"f2p","qa_a%d"%i))
		right.append(game.make_actor("QA B%d"%i,["mage","warrior","archer","berserker","assassin"][i%5],0,"f2p","qa_b%d"%i))
	var raw_rng:int=game.rng.state;var raw_actor_digest:String=Worker.digest([left,right])
	root.size=Vector2i(1280,720)
	await replay(Combat.fight(left[0],right[0],rng(649121),true),"duel 720",false)
	root.size=Vector2i(1920,1080)
	await replay(Combat.team_fight(left.slice(0,5),right.slice(0,5),rng(649122),true),"team skip 1080",true)
	root.size=Vector2i(2560,1440)
	await replay(Combat.team_fight(left,right,rng(649123),true),"mass 1440",false)
	var session:Dictionary=Combat.begin_battle([left[0]],[right[0]],rng(649124),[str(left[0]["id"])],true)
	var snapshot:Dictionary=Combat.battle_snapshot(session)
	var panel:=VBoxContainer.new();root.add_child(panel)
	var meter:=Bridge.make(panel,snapshot,true)
	check(Bridge.present_snapshot(meter,snapshot),"actual current unfinished manual snapshot")
	check(int(meter.meter_snapshot()["visible_events"])==snapshot["events"].size(),"manual meter exactly current source prefix")
	check(game.rng.state==raw_rng and Worker.digest([left,right])==raw_actor_digest,"no combat replay or meter changes Game RNG/actors")
	panel.queue_free()
	print("UI LIVE METER INTEGRATION checks=",checks," failures=",failures)
	quit(0 if failures==0 else 1)
