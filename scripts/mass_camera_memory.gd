extends RefCounted
## Pure UI-only camera continuity, never saved to Game. Explicit live job/nonce
## is mandatory to carry a camera between rebuilt views. Verify exact initial
## actor roster/context and actual event prefix as additional invariants.
const Worker=preload("res://scripts/activity_combat_worker.gd")
var _token:String=""
var _initial:String=""
var _context:String=""
var _prefix:String=""
var _count:int=-1
var _camera:Dictionary={}

func reset()->void:
	_token="";_initial="";_context="";_prefix="";_count=-1;_camera={}

func advance(snapshot:Dictionary,session_token:String)->Dictionary:
	if session_token.is_empty() or not snapshot.get("ok",false) or not snapshot.get("initial_units") is Array or not snapshot.get("events") is Array:
		reset();return {}
	var initial:Array=snapshot["initial_units"]
	var counts:Array[int]=[0,0]
	for row in initial:
		if not row is Dictionary or row.get("side") not in [0,1]:
			reset();return {}
		counts[int(row["side"])]+=1
	if maxi(counts[0],counts[1])<=10:
		reset();return {}
	var signature=Worker.digest(initial)
	var context=Worker.digest(snapshot.get("context",{}))
	var events:Array=snapshot["events"]
	var digest=Worker.digest(events)
	if signature.is_empty() or context.is_empty() or digest.is_empty():
		reset();return {}
	var same=session_token==_token and signature==_initial and context==_context and _count>=0 and events.size()>=_count
	if same:
		# Compare the entire previous prefix (not just count, last event or HP).
		same=Worker.digest(events.slice(0,_count))==_prefix
	if not same:_camera={}
	_token=session_token;_initial=signature;_context=context;_prefix=digest;_count=events.size()
	return _camera.duplicate(true)

func remember(camera:Dictionary)->void:
	if _token.is_empty():return
	if not camera.get("zoom") is float or not camera.get("focus") is Vector2:return
	var z:float=camera["zoom"];var f:Vector2=camera["focus"]
	if not is_finite(z) or not f.is_finite() or z<1.0 or z>2.6:return
	_camera={"zoom":z,"focus":f}
