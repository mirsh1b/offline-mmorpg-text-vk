extends RefCounted
## Used only by the existing native replay acceptance. Observe the actual
## visible_events_changed signal AFTER the production UI/meter connection.
## No forced event or sleep/timer: check the display on the same boundary.
const Meter=preload("res://scripts/ui_battle_meter.gd")
const Scheduler=preload("res://scripts/activity_scheduler.gd")
const LIMIT=8
var _view:Node
var _meter:Control
var _events:Array=[]
var _roster:Array=[]
var _controls:Array=[]
var _last:int=0
var _checked:int=0
var _error:String=""

func attach(view:Node,meter:Control,result:Dictionary)->bool:
	if not is_instance_valid(view) or not view.has_signal("visible_events_changed") or not is_instance_valid(meter) or not meter.is_visible_in_tree() or bool(meter.get("_expanded")) or str(meter.get("_sort"))!="dps":return false
	_view=view;_meter=meter;_events=result.get("events",[]);_roster=result.get("initial_units",[])
	_controls=_control_ids(meter);_last=int(meter.meter_snapshot().get("visible_events",0))
	if _controls.size()!=18 or _events.is_empty() or _roster.size()<2:return false
	return view.connect("visible_events_changed",_impact)==OK

func _control_ids(meter:Control)->Array:
	var ids:Array=[]
	for side in meter.get("_top_rows"):
		for line in side.get_children():
			if line.get_child_count()!=2:return []
			ids.append(line.get_instance_id());ids.append(line.get_child(0).get_instance_id());ids.append(line.get_child(1).get_instance_id())
	return ids

func _expected(events:Array,roster:Array,count:int)->Dictionary:
	var rows:Array=[];var elapsed:int=0
	for row in roster:rows.append({"damage":0,"received":0,"absorbed":0,"healing":0,"nick":str(row.get("nick",row["id"])),"side":int(row["side"]),"index":int(row["index"]),"id":row["id"]})
	for i in count:
		var ev:Dictionary=events[i];var ai:int=ev["actor"];var ti:int=ev["target"]
		elapsed=ceili(float(ev["time"])*float(Scheduler.MS_PER_INITIATIVE))
		if ev["kind"] in ["attack","dot","reflect"]:
			rows[ai]["damage"]+=int(ev["damage"]);rows[ti]["received"]+=int(ev["damage"]);rows[ti]["absorbed"]+=int(ev["absorbed"])
		elif ev["kind"]=="heal":rows[ai]["healing"]+=int(ev["amount"])
	return {"rows":rows,"elapsed":elapsed}

func _order(rows:Array,elapsed:int,side:int=-1)->Array:
	var ranked:Array=[]
	for row in rows:
		if side<0 or int(row["side"])==side:ranked.append(row)
	# With the same canonical denominator, descending DPS equals descending
	# HP damage. At zero data/time all DPS ranks are unknown, tied by index.
	ranked.sort_custom(func(a,b):
		if elapsed>0 and a["damage"]!=b["damage"]:return int(a["damage"])>int(b["damage"])
		return int(a["index"])<int(b["index"])
	)
	return ranked

func _dps_text(damage:int,elapsed:int)->String:
	return ("%.1f"%(float(damage)*1000.0/float(elapsed))).replace(".",",") if elapsed>0 else "—"

func _compact_matches(meter:Control,events:Array,roster:Array,count:int)->bool:
	var expected:Dictionary=_expected(events,roster,count);var elapsed:int=expected["elapsed"]
	var actual:Dictionary=meter.meter_snapshot()
	if int(actual["visible_events"])!=count or int(actual["canonical_elapsed_ms"])!=elapsed or bool(actual["authoritative"]) or actual["rows"].size()!=roster.size():return false
	var mode:String=("%.3f с"%(float(elapsed)/1000.0)).replace(".",",")+" · события"
	if meter.get("_mode_label").text!=mode:return false
	for r in expected["rows"]:
		var row:Dictionary=actual["rows"][r["index"]];var metrics:Dictionary=row["metrics"]
		if row["id"]!=r["id"] or int(metrics["damage"])!=r["damage"] or int(metrics["damage_taken"])!=r["received"] or int(metrics["shield_absorbed"])!=r["absorbed"] or int(metrics["healing"])!=r["healing"]:return false
	for side in 2:
		var ranked:Array=_order(expected["rows"],elapsed,side)
		var lines:VBoxContainer=meter.get("_top_rows")[side]
		if lines.get_child_count()!=3:return false
		for i in 3:
			var line:Control=lines.get_child(i) as Control
			if line.visible!=(i<ranked.size()):return false
			if i>=ranked.size():continue
			var r:Dictionary=ranked[i];var text:String=str(r["damage"])+"  |  "+_dps_text(int(r["damage"]),elapsed)
			if line.get_child(0).text!=r["nick"] or line.get_child(1).text!=text:return false
	return true

func _impact(count:int,terminal:bool)->void:
	if terminal or _checked>=LIMIT or not _error.is_empty():return
	if count<=_last or count>_events.size():return
	var damaging:bool=false
	for i in range(_last,count):
		var ev:Dictionary=_events[i]
		if ev["kind"] in ["attack","dot","reflect"] and int(ev["damage"])>0:damaging=true
	_last=count
	if not damaging:return
	# Synchronous assertion, inside real signal dispatch; even one stale
	# animation frame of visible label data fails.
	if not _compact_matches(_meter,_events,_roster,count):_error="stale or inexact compact values at actual event %d"%count;return
	if _control_ids(_meter)!=_controls:_error="reallocated compact rows at actual event %d"%count;return
	_checked+=1

func finish(label:String)->bool:
	if is_instance_valid(_view) and _view.is_connected("visible_events_changed",_impact):_view.disconnect("visible_events_changed",_impact)
	var ok:bool=_checked>=2 and _error.is_empty()
	print("BETA6_METER_NATIVE mode=",label," checked_damaging_boundaries=",_checked," stable_control_ids=",_controls.size()," exact_same_boundary=",ok," error=",_error)
	return ok

# One detached display-only check with the same already-recorded real mass
# stream. The rejected malformed suffix is a deliberately invalid API input,
# never played/inserted in Game. No extra world, fight or engine invocation.
func check_transaction_and_tree(result:Dictionary)->bool:
	var events:Array=result.get("events",[]);var roster:Array=result.get("initial_units",[])
	if events.size()<8 or roster.size()!=60:return false
	var meter:Control=Meter.new();var ok:bool=meter.begin(roster,true)
	ok=ok and meter.set_prefix(events,2);var before:Dictionary=meter.meter_snapshot()
	var malformed:Array=events.slice(0,4);malformed[3]=malformed[3].duplicate();malformed[3]["damage"]=-1
	ok=ok and not meter.set_prefix(malformed,4) and meter.meter_snapshot()==before
	ok=ok and meter.set_prefix(events,4) and _compact_matches(meter,events,roster,4)
	meter.set_expanded(true)
	var tree:Tree=meter.get("_large");var identity:Dictionary={}
	var item:TreeItem=tree.get_root().get_first_child()
	while item!=null:
		identity[item.get_metadata(0)]=item.get_instance_id();item=item.get_next()
	ok=ok and identity.size()==roster.size() and meter.set_prefix(events,8)
	var expectation:Dictionary=_expected(events,roster,8);var ranked:Array=_order(expectation["rows"],int(expectation["elapsed"]))
	item=tree.get_root().get_first_child()
	for row in ranked:
		if item==null or item.get_metadata(0)!=row["id"] or item.get_instance_id()!=identity.get(row["id"],-1) or item.get_text(2)!=str(row["damage"]) or item.get_text(3)!=_dps_text(int(row["damage"]),int(expectation["elapsed"])):ok=false;break
		item=item.get_next()
	ok=ok and item==null
	meter.set_expanded(false);ok=ok and meter.set_prefix(events,2) and meter.meter_snapshot()==before and _compact_matches(meter,events,roster,2)
	meter.free()
	print("BETA6_METER_TRANSACTION_TREE passed=",ok," row_identities=",identity.size()," invalid_later_suffix_rejected=true_if_passed")
	return ok
