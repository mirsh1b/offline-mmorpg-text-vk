extends "res://tests/beta12_manual_layout_c04_qa.gd"
## Actual release Main journey (not synthetic rows). Baseline intentionally
## fails on original overlap. Native frame acceptance lives in Q06's runner.
const QC=preload("res://tests/combat_visual_overlap_q03.gd")
var observed_overlap:Dictionary={}

func verify_surface(id:String)->bool:
	if not super.verify_surface(id):return false
	var f:TeamBattleView=ui.manual_ui.visual.team_view
	var key:String="%d units"%f.rows.size()
	if not observed_overlap.has(key):
		var result:Dictionary=QC.inspect(f,"baseline real Main "+key)
		observed_overlap[key]=result
		# Deliberately fail the gate, but finish the real scripted journey
		# so both formats' geometry and canonical actions are evaluated.
		ck(result.get("ok",false),"Q03 independent real geometry "+key)
	return true

func stop()->void:
	ck(observed_overlap.has("2 units") and observed_overlap.has("10 units"),"Q03 actual solo and 5v5 measured")
	super.stop()
