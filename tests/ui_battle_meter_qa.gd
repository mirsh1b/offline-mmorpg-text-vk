extends SceneTree
# Actual same seeded Combat outputs; no World, Game, renderer or save
# mutations. One real 30x30, one real duel auto/manual with identical choices.
const Meter=preload("res://scripts/ui_battle_meter.gd")
const QA=preload("res://tests/battle_report_qa.gd")
const Combat=preload("res://scripts/combat.gd")
const S=preload("res://scripts/activity_scheduler.gd")
const Worker=preload("res://scripts/activity_combat_worker.gd")
var checks:int=0
var failures:int=0
func _initialize()->void:_test.call_deferred()
func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:failures+=1;printerr("FAIL: ",label)
func _rng(seed:int)->RandomNumberGenerator:
	var r:=RandomNumberGenerator.new();r.seed=seed;return r
func _actor(g,i:int)->Dictionary:return g.get_actor("player" if i==0 else "npc_%03d"%i)
func _find(rows:Array,id:String)->Dictionary:
	for a in rows:
		if a["id"]==id:return a
	return {}
func _count(tree:Tree)->int:
	var count:int=0;var item:TreeItem=tree.get_root().get_first_child() if tree.get_root()!=null else null
	while item!=null:count+=1;item=item.get_next()
	return count
func _snapshot_expected(meter,raw:Dictionary,count:int)->void:
	var data:Dictionary=meter.meter_snapshot();var rows:Array=data["rows"];var totals:Array=[]
	for i in rows.size():totals.append(0)
	for i in count:
		var e:Dictionary=raw["events"][i]
		totals[int(e["actor"])]+=int(e["damage"])
	var actual_ms:int=0 if count==0 else ceili(float(raw["events"][count-1]["time"])*1000.0)
	check(data["visible_events"]==count and data["canonical_elapsed_ms"]==actual_ms,"actual visible canonical elapsed for prefix")
	for i in rows.size():
		var a:Dictionary=rows[i]
		check(a["metrics"]["damage"]==totals[i],"only actual displayed-prefix HP damage")
		if actual_ms>0:check(is_equal_approx(float(a["dps"]),float(totals[i])*1000.0/actual_ms),"DPS = actual HP damage / canonical elapsed")
		else:check(not a.has("dps"),"no invented zero-time DPS")
		check(not a["metrics"].has("armor_prevented") and not a["metrics"].has("cc_turns"),"unrecorded prefix mitigation/control not invented")
func _test()->void:
	var game:Node=root.get_node_or_null("Game")
	if game!=null:game.save_enabled=false;game.set_process(false)
	var fixture=QA.Fixture.new(200921,60);var left:Array=[];var right:Array=[]
	for i in 30:left.append(_actor(fixture,i));right.append(_actor(fixture,i+30))
	var raw:Dictionary=Combat.team_fight(left,right,_rng(77821),true)
	check(raw.get("ok",false) and raw["initial_units"].size()==60 and not raw["events"].is_empty(),"real detailed 30x30 combat")
	var original:String=Worker.digest([fixture.actors,fixture.rng.state,raw])
	var vp:=SubViewport.new();vp.size=Vector2i(1280,720);root.add_child(vp)
	var m1=Meter.new();vp.add_child(m1);m1.position=Vector2(12,12);m1.size=Vector2(350,245)
	var m16=Meter.new();vp.add_child(m16);m16.position=Vector2(400,12);m16.size=Vector2(350,245)
	check(m1.begin(raw["initial_units"],true) and m16.begin(raw["initial_units"],true),"actual roster only")
	_snapshot_expected(m1,raw,0)
	var prefix:int=mini(48,raw["events"].size()-1)
	for i in range(1,prefix+1):check(m1.set_prefix(raw["events"],i),"incremental displayed event only")
	for i in range(16,prefix,16):check(m16.set_prefix(raw["events"],i),"batched x16 prefix only")
	check(m16.set_prefix(raw["events"],prefix),"batched reaches same visible boundary")
	check(m1.meter_snapshot()==m16.meter_snapshot(),"x1 vs x16 update chunk exact same DPS and counters")
	_snapshot_expected(m1,raw,prefix)
	var pre:Dictionary=m1.meter_snapshot()
	check(not m1.apply_authoritative_snapshot(raw,int(pre["canonical_elapsed_ms"])) and m1.meter_snapshot()==pre,"precomputed full 30x30 future result cannot leak at partial prefix")
	var truncated:Array=raw["events"].slice(0,prefix);truncated.append({"future":"deliberately invalid hidden event"})
	check(m16.begin(raw["initial_units"],true) and m16.set_prefix(truncated,prefix) and m16.meter_snapshot()==pre,"unshown later array contents not read")
	check(m1.set_prefix(raw["events"],0,true),"explicit rewind")
	_snapshot_expected(m1,raw,0)
	check(m1.set_prefix(raw["events"],raw["events"].size()) and m1.apply_authoritative_snapshot(raw,S.duration_ms(raw)),"full actual boundary permits authoritative report")
	var end:Dictionary=m1.meter_snapshot()
	for row in end["rows"]:
		var actual:Dictionary=raw["contributions"][row["id"]]
		for key in Meter.SNAPSHOT_KEYS:
			if actual.has(key):check(row["metrics"][key]==actual[key],"actual full authoritative metric "+key)
		check(is_equal_approx(float(row["dps"]),float(actual["damage"])*1000.0/S.duration_ms(raw)),"actual final DPS")
	check(m16.begin(raw["initial_units"],false) and not m16.meter_snapshot()["rows"][0]["metrics"].has("damage"),"silent absent counters not zero invented")
	var silent:Dictionary=Combat.team_fight(left.slice(0,5),right.slice(0,5),_rng(9921),false)
	check(m16.begin(silent["initial_units"],false) and not m16.apply_authoritative_snapshot(silent,0),"silent precomputed final rejected before actual visible completion")
	check(m16.apply_authoritative_snapshot(silent,S.duration_ms(silent)) and m16.meter_snapshot()["rows"][0]["metrics"].has("armor_prevented"),"actual silent authoritative metrics only at final boundary")
	check(m16.set_prefix([],0,true) and not m16.meter_snapshot()["rows"][0]["metrics"].has("damage"),"same-count rewind clears previously observed final snapshot")
	# Actual manual unfinished authoritative snapshot, then exact same
	# recommended legal actions as auto, compare real raw/dps not timings.
	var a:Dictionary=left[0];var b:Dictionary=right[0]
	var auto:Dictionary=Combat.fight(a,b,_rng(99271),true)
	var session:Dictionary=Combat.begin_battle([a],[b],_rng(99271),["player"],true)
	var live:Dictionary=Combat.battle_snapshot(session)
	check(m16.begin(live["initial_units"],true) and m16.set_prefix(live["events"],live["events"].size()) and m16.apply_authoritative_snapshot(live,S.duration_ms(live)),"actual unfinished manual snapshot adds only present counters")
	while not session["finished"]:
		var choice:Dictionary=Combat.battle_choice(session)
		check(Combat.battle_step(session,int(choice["recommended_target"]),str(choice["recommended_skill"])).get("ok",false),"actual matching legal manual choice")
	var manual:Dictionary=Combat.battle_result(session)
	check(manual==auto,"real same decisions exact raw auto/manual result")
	check(m16.begin(auto["initial_units"],true) and m16.set_prefix(auto["events"],auto["events"].size()) and m16.apply_authoritative_snapshot(auto,S.duration_ms(auto)),"actual auto meter terminal")
	var auto_meter:Dictionary=m16.meter_snapshot()
	check(m16.begin(manual["initial_units"],true) and m16.set_prefix(manual["events"],manual["events"].size()) and m16.apply_authoritative_snapshot(manual,S.duration_ms(manual)) and m16.meter_snapshot()==auto_meter,"actual manual/auto DPS same canonical denominator")
	# Real controls: collapsed top three per team, expanded 60 actual rows;
	# rendering throttled using wall-time presentation only, not DPS.
	m1.set_sort_metric("armor_prevented");m1.set_expanded(false)
	await create_timer(0.15).timeout
	check(m1._top_rows[0].get_child_count()==3 and m1._top_rows[1].get_child_count()==3 and not m1._large.visible,"compact top three actual fighters on each team")
	check(m1.size.x<380 and m1.size.y<360,"compact meter does not cover arena "+str(m1.size))
	m1.set_expanded(true);m1.size=Vector2(830,350)
	await process_frame;await process_frame
	check(m1._large.visible and _count(m1._large)==60,"expanded complete 60 real rows")
	check(Worker.digest([fixture.actors,fixture.rng.state,raw])==original,"no actor/RNG/combat-source mutations")
	print("LIVE BATTLE METER QA ","PASS" if failures==0 else "FAIL"," checks=",checks," failures=",failures," events=",raw["events"].size()," actual_ms=",S.duration_ms(raw)," compact/expanded canonical DPS proof")
	quit(0 if failures==0 else 1)
