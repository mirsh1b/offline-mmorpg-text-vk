extends "res://tests/beta6_meter_impact_observer.gd"
## Test-only adapter for the redesigned real compact meter. The inherited
## observer still checks synchronously inside actual visible-event dispatch,
## rejects malformed suffixes and verifies stable authoritative TreeItems.
## Legacy direct two-Label rows retain the exact historical assertions.
var _bars_at_attach:Array=[]

func _parts(line:Node)->Dictionary:
	if not line is Control or line.get_child_count()!=2:return {}
	var left:Node=line.get_child(0);var right:Node=line.get_child(1)
	if left is Label and right is Label:
		return {"who":left,"value":right,"bar":null}
	if not line is VBoxContainer or not left is HBoxContainer or not right is ProgressBar or left.get_child_count()!=2:return {}
	var who:Node=left.get_child(0);var value:Node=left.get_child(1)
	if not who is Label or not value is Label:return {}
	return {"who":who,"value":value,"bar":right}

func _all_parts(meter:Control)->Array:
	var out:Array=[];var decorated:Variant=null
	var sides:Variant=meter.get("_top_rows")
	if not sides is Array or sides.size()!=2:return []
	for side in sides:
		if not side is VBoxContainer or side.get_child_count()!=3:return []
		var cells:Array=[]
		for line in side.get_children():
			var parts:Dictionary=_parts(line)
			if parts.is_empty():return []
			var has_bar:bool=parts.bar!=null
			if decorated!=null and has_bar!=decorated:return []
			decorated=has_bar;parts["line"]=line;cells.append(parts)
		out.append(cells)
	return out

func _control_ids(meter:Control)->Array:
	var rows:Array=_all_parts(meter)
	if rows.is_empty():return []
	if rows[0][0].bar==null:return super._control_ids(meter)
	var ids:Array=[]
	for side in rows:
		for row in side:
			ids.append(row.line.get_instance_id());ids.append(row.who.get_instance_id());ids.append(row.value.get_instance_id())
	return ids

func _bar_ids(meter:Control)->Array:
	var rows:Array=_all_parts(meter);var ids:Array=[]
	if rows.is_empty() or rows[0][0].bar==null:return ids
	for side in rows:
		for row in side:ids.append(row.bar.get_instance_id())
	return ids

func attach(view:Node,meter:Control,result:Dictionary)->bool:
	var ok:bool=super.attach(view,meter,result)
	if ok:_bars_at_attach=_bar_ids(meter)
	return ok

func _impact(count:int,terminal:bool)->void:
	super._impact(count,terminal)
	if not _bars_at_attach.is_empty() and _bar_ids(_meter)!=_bars_at_attach and _error.is_empty():
		_error="reallocated original compact progress controls at actual event %d"%count

func _compact_matches(meter:Control,events:Array,roster:Array,count:int)->bool:
	var cells:Array=_all_parts(meter)
	if cells.is_empty():return false
	if cells[0][0].bar==null:return super._compact_matches(meter,events,roster,count)
	# Exactly the same independent canonical data checks as the historical
	# implementation: no future totals and no relaxed metric comparison.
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
		for i in 3:
			var parts:Dictionary=cells[side][i];var line:Control=parts.line
			if line.visible!=(i<ranked.size()):return false
			if i>=ranked.size():continue
			var who:Label=parts.who;var value:Label=parts.value;var bar:ProgressBar=parts.bar
			var r:Dictionary=ranked[i];var text:String=str(r["damage"])+"  |  "+_dps_text(int(r["damage"]),elapsed)
			# Visible new rank prefix is intentional; the exact original nickname
			# is also retained in the real label tooltip, not a surrogate node.
			if not who.visible or not value.visible or who.text!="%d  %s"%[i+1,str(r["nick"])] or who.tooltip_text!=str(r["nick"]) or value.text!=text:return false
			if meter.is_visible_in_tree() and (not who.is_visible_in_tree() or not value.is_visible_in_tree()):return false
			# DPS ranking shares one canonical elapsed denominator. Progress
			# must be the independently accumulated damage / exact side leader;
			# reflect Godot Range's own declared step, not the current bar value.
			var high:int=int(ranked[0]["damage"]);var show:bool=elapsed>0 and high>0
			if bar.visible!=show or bar.show_percentage or bar.mouse_filter!=Control.MOUSE_FILTER_IGNORE or bar.min_value!=0.0 or bar.max_value!=1.0:return false
			if show and meter.is_visible_in_tree() and not bar.is_visible_in_tree():return false
			var ratio:float=clampf(float(r["damage"])/float(high),0.0,1.0) if show else 0.0
			if bar.step>0.0:ratio=snappedf(ratio,bar.step)
			if not is_equal_approx(bar.value,ratio):return false
	return true
