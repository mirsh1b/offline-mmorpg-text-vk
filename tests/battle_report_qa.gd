extends SceneTree
# Controlled fixtures use ACTUAL Economy, Combat worker and Scheduler receipt.
# No production Game adapter wiring, world-day tick, or live save.
const Report=preload("res://scripts/battle_report.gd")
const Scheduler=preload("res://scripts/activity_scheduler.gd")
const Combat=preload("res://scripts/combat.gd")
const Economy=preload("res://scripts/economy.gd")
const Worker=preload("res://scripts/activity_combat_worker.gd")
const CLASSES=["warrior","assassin","mage","berserker","archer"]
class Fixture extends RefCounted:
	var time_min:float=0.0
	var time_scale:int=1
	var activity_data:Dictionary={}
	var rng=RandomNumberGenerator.new()
	var actors:Dictionary={}
	var archive:Dictionary=Report.new_archive()
	var captured:Dictionary={}
	var raw:Dictionary={}
	var observed_pre:bool=false
	var checked_bad_packet:bool=false
	var keep_timeline:bool=true
	var inspect_guards:bool=false
	var pure:bool=false
	func _init(seed:int,n:int):
		rng.seed=seed
		for i in n:
			var id:String="player" if i==0 else "npc_%03d"%i
			var a:Dictionary=Economy.init_player({"id":id,"nick":id,"class_id":CLASSES[i%5],"level":25,"energy":100.0,"energy_time":0.0,"online":true,"combat_formation":"auto"},"f2p",rng)
			# Actual generated, owned and equipped item in this controlled
			# equal-level fixture, no awarded progression from report.
			var item:Dictionary=Economy.generate_item(25,[0,30,55,15,0,0],rng,"QA report fixture","weapon",str(a["class_id"]))
			Economy.assign_reward_item(a,item)
			Economy.equip(a,str(item["id"]))
			actors[id]=a
	func get_actor(id:String)->Dictionary:return actors.get(id,{})
	func _energy_value(a:Dictionary)->float:return minf(100.0,float(a.get("energy",100))+maxf(0.0,time_min-float(a.get("energy_time",time_min)))*2.0)
	func energy_of(a:Dictionary)->int:return floori(_energy_value(a)+0.00001)
	func stamp(ms:int)->void:time_min=Scheduler.to_minutes(ms)
	func settle(packet:Dictionary)->Dictionary:
		# This callback is actually called while Scheduler owns settling.
		# Report cannot cause reward/actor/queue mutation or premature archive.
		var before:String=Worker.digest([actors,packet,archive,rng.state])
		captured=Report.capture_pending(self,packet,keep_timeline)
		if inspect_guards:
			var altered:Dictionary=packet.duplicate()
			altered["passive_ids"]=["ghost"]
			var fake_roles:bool=not Report.capture_pending(self,altered).get("ok",false)
			altered=packet.duplicate();altered["result"]=packet["result"].duplicate()
			altered["result"]["winner"]=1-int(packet["result"]["winner"])
			var fake_result:bool=not Report.capture_pending(self,altered).get("ok",false)
			var fake_time:Dictionary=packet.duplicate();fake_time["ended_ms"]+=1
			checked_bad_packet=fake_roles and fake_result and not Report.capture_pending(self,fake_time).get("ok",false)
		observed_pre=not Report.append_completed(self,archive,captured).get("ok",false)
		pure=before==Worker.digest([actors,packet,archive,rng.state])
		raw=packet["result"]
		# A no-reward test completion; actual Scheduler commits the receipt.
		# If optional report fails, it must not prevent this completion.
		return {"ok":true}
var checks:int=0
var failures:int=0
func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:failures+=1;printerr("FAIL: ",label)
func _team(g:Fixture,start:int,n:int)->Array:
	var out:Array=[]
	for i in range(start,start+n):out.append(g.get_actor("player" if i==0 else "npc_%03d"%i))
	return out
func _fight(g:Fixture,size:int,detail:bool=true,manual:bool=false,passive:bool=false,forfeit:bool=false,synthetic:bool=false)->Dictionary:
	var left:Array=_team(g,0,size);var right:Array=_team(g,size,size)
	if synthetic:right=[Combat.enemy(0,1,"normal")]
	var kind:String="dungeon" if synthetic else ("arena" if size==1 else ("team_arena_5v5" if size==5 else "guild_mass_war"))
	var costs:Dictionary={};var passives:Array=[]
	for a in left:costs[a["id"]]=10
	for a in right:
		if synthetic:continue
		if passive:passives.append(str(a["id"]))
		else:costs[a["id"]]=10
	var ctx:Dictionary={"kind":kind,"actor_id":"player"}
	if passive:ctx["passive_defense"]=true
	var started:Dictionary=Scheduler.reserve_combat(g,kind,ctx,left,right,costs,{"controlled_ids":["player"] if manual else [],"passive_ids":passives,"detailed":detail})
	check(started.get("ok",false),"actual reserve "+kind+" "+str(started.get("error","")))
	if not started.get("ok",false):return {}
	var id:String=started["job_id"];var resolved:Dictionary=Scheduler.resolve_batch(g,[id],1)
	check(resolved.get("ok",false),"actual worker resolves "+kind)
	if not resolved.get("ok",false):return {}
	for i in 200:
		var j:Dictionary=Scheduler.job(g,id)
		if j.get("status")=="timed":
			g.stamp(int(j["end_ms"])-1)
			check(not Scheduler.complete(g,id,g.settle).get("ok",false),"not before canonical due")
			g.stamp(int(j["end_ms"]))
			var complete:Dictionary=Scheduler.complete(g,id,g.settle)
			check(complete.get("ok",false),"actual completion "+kind+" "+str(complete.get("error","")))
			if not complete.get("ok",false):return {}
			check(g.pure and g.observed_pre,"capture no resources/RNG/archive changes and pre-receipt append rejected")
			check(g.captured.get("ok",false),"actual capture "+str(g.captured.get("error","")))
			if not g.captured.get("ok",false):return {}
			var before:String=Worker.digest([g.actors,g.activity_data,g.archive,g.rng.state])
			var appended:Dictionary=Report.append_completed(g,g.archive,g.captured)
			check(appended.get("ok",false) and Worker.digest([g.actors,g.activity_data,g.archive,g.rng.state])==before,"archive functional and receipt-confirmed "+str(appended.get("error","")))
			if not appended.get("ok",false):return {}
			g.archive=appended["archive"]
			var remembered:Dictionary=Report.report_for_receipt(g.archive,id)
			check(remembered.get("ok",false),"actual archive read")
			var copy:Dictionary=remembered.get("report",{})
			check(not Report.append_completed(g,g.archive,g.captured).get("ok",false),"duplicate actual receipt rejected")
			check(not Report.capture_pending(g,{"job_id":id,"receipt":id}).get("ok",false),"completed receipt cannot fabricate pending capture")
			return copy
		elif j.get("status")=="manual_turn":
			g.stamp(int(j["due_ms"]))
			var choice:Dictionary=Scheduler.activate_manual_turn(g,id)
			check(choice.get("ok",false),"actual manual initiative boundary")
			if not choice.get("ok",false):return {}
			if forfeit:
				check(Scheduler.manual_forfeit(g,id).get("ok",false),"actual manual forfeit")
			else:
				var chosen:Dictionary=choice["choice"]
				check(Scheduler.manual_step(g,id,int(chosen["recommended_target"]),str(chosen["recommended_skill"])).get("ok",false),"same actual legal recommendation")
		else:check(false,"unexpected job state "+str(j.get("status")));return {}
	check(false,"manual loop did not finish")
	return {}

func _compare_actual(g:Fixture,report:Dictionary,expected_size:int)->void:
	if report.is_empty():return
	var raw:Dictionary=g.raw;var a:Dictionary=report["aggregate"];var units:Array=a["actors"];var timeline:Dictionary=report["timeline"]
	check(units.size()==expected_size and a["rounds"]==raw["rounds"] and a["winner"]==raw["winner"] and a["initiative_duration"]==raw["canonical_duration"],"exact actual roster/turns/result/time projection")
	for unit in units:
		var ref:Dictionary=raw["contributions"][unit["id"]]
		for key in Report.METRICS:check(unit["metrics"].has(key)==ref.has(key) and (not ref.has(key) or unit["metrics"][key]==ref[key]),"exact actual counter "+key)
		var i:int=unit["index"]
		check(unit["initial"]==Report._state(raw["initial_units"][i]) and unit["final"]==Report._state(raw["units"][i]),"exact initial/final observed snapshot")
	for team in a["teams"]:
		var side:int=team["side"]
		check(int(team["metrics"]["damage"])==raw["a_damage" if side==0 else "b_damage"] and int(team["metrics"]["healing"])==raw["a_healing" if side==0 else "b_healing"],"actual summed team counters")
	check(timeline["event_count"]==raw["events"].size(),"exact source event count")
	if timeline["status"]=="recorded":
		var n:int=timeline["frames"].size()
		check(n>0,"real detailed timeline")
		for index in [0,mini(1,n-1),n/2,n-1]:
			var event_index:int=int(index)
			var frame:Dictionary=Report.replay_frame(report,event_index)
			check(frame.get("ok",false),"deterministically reconstruct exact observed frame")
			if not frame.get("ok",false):continue
			var source:Dictionary=raw["events"][event_index]
			for key in ["round","time","actor","target","kind","skill","amount","damage","absorbed","crit","text","a_hp","b_hp","a_shield","b_shield","a_alive","b_alive","a_effects","b_effects"]:
				check(frame["event"][key]==source[key],"actual recorded event "+key)
			var seen:Array=[]
			for row in source["units"]:
				var j:int=row["index"];seen.append(j)
				check(frame["state"][j]==Report._state(row) and frame["last_observed_event"][j]==event_index,"exact actually observed snapshot")
			seen.sort();var actual:Array=frame["observed"].duplicate();actual.sort()
			check(seen==actual,"no unseen mass rows marked current")
			for j in expected_size:
				if not j in actual:check(int(frame["last_observed_event"][j])<event_index,"mass unobserved row explicitly stale")
		var initial:Dictionary=Report.replay_frame(report,-1);var final:Dictionary=Report.replay_frame(report,n)
		check(initial["observed"].size()==expected_size and final["authoritative_final"] and final["observed"].size()==expected_size,"actual initial/final authoritative snapshots")
		for i in expected_size:check(initial["state"][i]==units[i]["initial"] and final["state"][i]==units[i]["final"],"no inference from final stale snapshots")
	else:check(not Report.replay_frame(report,0).get("ok",false),"unavailable replay explicitly rejected")
	print("REPORT ",expected_size," units events=",timeline["event_count"]," status=",timeline["status"]," raw_bytes=",var_to_bytes(raw).size()," report_bytes=",var_to_bytes(report).size())

func _init()->void:
	var start:int=Time.get_ticks_msec()
	var auto:=Fixture.new(89123,2);auto.inspect_guards=true
	var r:Dictionary=_fight(auto,1,true,false,true)
	if r.is_empty():quit(1);return
	_compare_actual(auto,r,2);check(auto.checked_bad_packet,"actual live packet role/result/time tampering rejected")
	check(Report.history(auto.archive,"player")["active"].size()==1 and Report.history(auto.archive,"npc_001")["passive"].size()==1,"actual active/passive history partition")
	var original:String=Worker.digest(auto.archive);var f:Dictionary=r.duplicate(true);f["aggregate"]["actors"][0]["metrics"]["damage"]+=1
	check(not Report.append_completed(auto,Report.new_archive(),{"ok":true,"report":f}).get("ok",false),"tampered projected report rejected")
	var ghost:Dictionary=r.duplicate(true);ghost["receipt"]="activity_job:999999";ghost["seq"]=999999;Report._seal(ghost)
	check(not Report.append_completed(auto,Report.new_archive(),{"ok":true,"report":ghost}).get("ok",false),"even self-sealed invented completed receipt rejected")
	var invalid_frame:Dictionary=r.duplicate(true);invalid_frame["timeline"]["frames"][0]["changes"]=[[999,{}]];Report._seal(invalid_frame)
	check(not Report.replay_frame(invalid_frame,0).get("ok",false),"structurally invalid self-sealed replay rejected safely")
	var invalid_metric:Dictionary=r.duplicate(true);invalid_metric["aggregate"]["actors"][0]["metrics"]["damage"]=-1;Report._seal(invalid_metric)
	check(not Report.append_completed(auto,Report.new_archive(),{"ok":true,"report":invalid_metric}).get("ok",false),"structurally invalid self-sealed metric rejected")
	check(Worker.digest(auto.archive)==original,"read-only reports/invalid append unchanged archive")
	# A missing field is a structural omission test only, never committed
	# as a real report. Its team aggregate must not pretend an absent zero.
	var absent:Dictionary=auto.raw.duplicate(true);absent["contributions"]["player"].erase("armor_prevented")
	var projected:Dictionary=Report._aggregate(absent,["player","npc_001"],["npc_001"])
	check(projected.get("ok",false) and not projected["actors"][0]["metrics"].has("armor_prevented") and not projected["teams"][0]["metrics"].has("armor_prevented"),"unavailable aggregate field omitted, not invented")
	var manual:=Fixture.new(89123,2);var m:Dictionary=_fight(manual,1,true,true,true)
	if m.is_empty():quit(1);return
	check(auto.raw==manual.raw and r["aggregate"]==m["aggregate"] and r["timeline"]==m["timeline"] and r["duration_ms"]==m["duration_ms"] and m["manual_wait_ms"]==0 and m["manual"],"same actual manual/auto choice streams and canonical duration exact")
	var silent:=Fixture.new(89123,2);var si:Dictionary=_fight(silent,1,false,false,true)
	if si.is_empty():quit(1);return
	check(si["timeline"]["status"]=="silent" and not si["timeline"].has("frames") and si["aggregate"]==r["aggregate"],"actual silent battle aggregate-only, same actual counters")
	var forfeited:=Fixture.new(89123,2);var ff:Dictionary=_fight(forfeited,1,true,true,true,true)
	if ff.is_empty():quit(1);return
	check(ff["aggregate"]["forfeit"] and ff["timeline"]["frames"][-1]["kind"]=="forfeit","actual surrender event, no invented victory")
	var synthetic:=Fixture.new(8921,2);var pve:Dictionary=_fight(synthetic,1,true,false,false,false,true)
	if pve.is_empty():quit(1);return
	check(pve["aggregate"]["actors"][1]["role"]=="encounter","actual synthetic foe not player career")
	var foe_id:String=pve["aggregate"]["actors"][1]["id"]
	check(Report.history(synthetic.archive,foe_id)["active"].is_empty() and Report.history(synthetic.archive,foe_id)["passive"].is_empty(),"no fabricated NPC participant history")
	var five:=Fixture.new(91113,10);var r5:Dictionary=_fight(five,5)
	if r5.is_empty():quit(1);return
	_compare_actual(five,r5,10)
	var thirty:=Fixture.new(77519,60);var r30:Dictionary=_fight(thirty,30)
	if r30.is_empty():quit(1);return
	_compare_actual(thirty,r30,60)
	check(r30["timeline"]["status"]=="recorded","actual 30x30 fixture retains real replay within budget")
	# Bounded retention from actual unique receipt stream only. 25 small
	# actual jobs, no fake archive rows, no world tick or game rewards.
	var first_capture:Dictionary=auto.captured.duplicate(true)
	auto.inspect_guards=false
	for i in 25:
		auto.time_min+=60.0 # fixture availability, no free progress/reward
		var next_report:Dictionary=_fight(auto,1,i<5,false,true)
		if next_report.is_empty():quit(1);return
		if i==4:
			var retained:int=0;var omitted:int=0
			for report in auto.archive["reports"]:
				if report["timeline"]["status"]=="recorded":retained+=1
				if report["timeline"]["status"]=="archive_retention":omitted+=1
			check(retained==Report.MAX_REPLAYS and omitted==2,"six actual detailed receipts retain newest four and explicit older omission")
	check(auto.archive["reports"].size()==Report.MAX_REPORTS and int(auto.archive["evicted_reports"])==2 and Report.validate_archive(auto.archive),"actual bounded summary retention")
	var replays:int=0;var retention:int=0
	for report in auto.archive["reports"]:
		if report["timeline"]["status"]=="recorded":replays+=1
		if report["timeline"]["status"]=="archive_retention":retention+=1
	check(replays==Report.MAX_REPLAYS and retention==0,"older omission markers themselves correctly evicted with oldest summaries")
	check(not Report.append_completed(auto,auto.archive,first_capture).get("ok",false),"evicted older receipt still cannot replay")
	var bytes:PackedByteArray=var_to_bytes(auto.archive);var restored:Variant=bytes_to_var(bytes)
	check(Report.validate_archive(restored) and restored==auto.archive and Worker.digest(restored)==Worker.digest(auto.archive),"safe plain Variant roundtrip exact")
	check(bytes.size()<=Report.MAX_ARCHIVE_BYTES,"actual archive byte bound")
	print("BATTLE REPORT QA ","PASS" if failures==0 else "FAIL"," checks=",checks," failures=",failures," archive_bytes=",bytes.size()," wall_ms=",Time.get_ticks_msec()-start)
	quit(0 if failures==0 else 1)
