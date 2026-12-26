extends RefCounted
## Presentation-only integration. Call from actual impact/snapshot boundaries,
## never from the worker or from the scheduler's precomputed future result.
const Meter=preload("res://scripts/ui_battle_meter.gd")
const Scheduler=preload("res://scripts/activity_scheduler.gd")

static func make(parent:Control,state:Dictionary,detailed:bool)->Control:
	var meter:=Meter.new()
	meter.size_flags_vertical=Control.SIZE_FILL
	meter.size_flags_horizontal=Control.SIZE_FILL
	parent.add_child(meter)
	if not meter.begin(state.get("initial_units",[]),detailed):
		parent.remove_child(meter);meter.queue_free();return null
	return meter

static func make_dock(row:Control,expanded_parent:Control,state:Dictionary,detailed:bool)->Control:
	var meter:=make(row,state,detailed)
	if not is_instance_valid(meter):return null
	# The compact meter is a sibling, never an arena overlay. The expanded
	# 60-row table is user-requested and leaves the arena/target area intact.
	meter.expanded_changed.connect(func(expanded:bool):
		var dest:=expanded_parent if expanded else row
		if is_instance_valid(meter) and is_instance_valid(dest) and meter.get_parent()!=dest:
			meter.reparent(dest,false)
	)
	return meter

static func displayed(meter:Control,state:Dictionary,count:int,terminal:bool=false)->bool:
	if not is_instance_valid(meter):return false
	var events:Array=state.get("events",[])
	if not meter.set_prefix(events,count):return false
	if terminal:
		if count!=events.size():return false
		return meter.apply_authoritative_snapshot(state,Scheduler.duration_ms(state))
	return true

static func present_snapshot(meter:Control,state:Dictionary)->bool:
	# Manual view shows the actual currently committed engine snapshot, no
	# precomputed future result. At zero elapsed, do not invent DPS.
	if not is_instance_valid(meter):return false
	var events:Array=state.get("events",[])
	if not meter.set_prefix(events,events.size()):return false
	var ms:int=0 if float(state.get("canonical_duration",0.0))==0.0 else Scheduler.duration_ms(state)
	return meter.apply_authoritative_snapshot(state,ms)
