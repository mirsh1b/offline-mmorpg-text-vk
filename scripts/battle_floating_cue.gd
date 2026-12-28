extends RefCounted
## Placement only for 1x1 / small-team real committed combat labels. Keep
## digits adjacent to their target, not in front of HP/nameplates; avoid the
## summary and footer throughout the short upward motion. No event filtering.
const RISE:float=24.0
const SAFE:=Rect2(8,68,944,347)

static func place(at:Vector2,extent:Vector2,facing:float,obstacles:Array[Rect2])->Dictionary:
	# Prefer the recipient's outward shoulder. Alternative lanes follow the
	# same target body, so even a crowded 5x5 stays locally attributable.
	var distance:float=extent.x*.5+30.0
	var centers:Array[Vector2]=[
		at+Vector2(distance*facing,6),at+Vector2(distance*facing,27),
		at+Vector2(distance*-facing,6),at+Vector2(distance*-facing,27),
		at+Vector2(0,34),at+Vector2(distance*facing*1.35,-18),
		at+Vector2(distance*-facing*1.35,-18),at+Vector2(0,-9)]
	var best:=Vector2.ZERO;var minimum:float=INF;var best_rise:float=RISE
	for rise:float in [RISE,12.0,0.0]:
		for center:Vector2 in centers:
			var p:Vector2=(center-extent*.5).clamp(SAFE.position+Vector2(0,rise),SAFE.end-extent)
			var swept:=Rect2(p-Vector2(0,rise),extent+Vector2(0,rise))
			var score:float=0.0
			for obstacle:Rect2 in obstacles:
				if swept.intersects(obstacle):score+=swept.intersection(obstacle).get_area()
			if score<=.01:return {"position":p,"rise":rise}
			if score<minimum:minimum=score;best=p;best_rise=rise
	# Don't erase a genuine event in a rare crowded lane. Prefer the least
	# overlap instead of clipping it or replacing the committed value.
	return {"position":best,"rise":best_rise}
