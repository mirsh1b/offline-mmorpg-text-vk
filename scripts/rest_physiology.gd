extends RefCounted
## Shared, canonical physiology for real player/NPC identities. This is a
## lazy mathematical projection, NOT a per-frame NPC process, character stat
## bonus, VIP effect, game-wall-clock timer, or alternate combat engine.
const VERSION=1
const MS_PER_MINUTE=60000
const DAY_MS=1440*MS_PER_MINUTE
const AWAKE_LIMIT_MS=16*60*MS_PER_MINUTE
const LONG_REST_MS=6*60*MS_PER_MINUTE
const MAX_LOAD_HALF=AWAKE_LIMIT_MS*2 # Exact integer half-millisecond units.
const MODES=["awake","off_duty","rest","sleep"]
const INT_FIELDS=["version","at_ms","load_half_ms","continuous_rest_ms","long_idle_ms","last_long_rest_ms","long_rest_count","sleep_completions","total_awake_ms","total_rest_ms","total_sleep_ms","day","awake_today_ms","rest_today_ms","sleep_today_ms"]

static func _day(at_ms:int,origin_ms:int)->int:return floori(float(at_ms+origin_ms)/float(DAY_MS))
static func initial(at_ms:int,origin_ms:int,mode:String)->Dictionary:
	if at_ms<0 or origin_ms<0 or not mode in MODES:return {}
	return {"version":VERSION,"at_ms":at_ms,"mode":mode,"load_half_ms":0,"continuous_rest_ms":0,"long_idle_ms":0,"last_long_rest_ms":-1,"long_rest_count":0,"sleep_completions":0,"total_awake_ms":0,"total_rest_ms":0,"total_sleep_ms":0,"day":_day(at_ms,origin_ms),"awake_today_ms":0,"rest_today_ms":0,"sleep_today_ms":0}
static func valid(record:Variant,clock_ms:int=-1)->bool:
	if not record is Dictionary:return false
	for key in INT_FIELDS:
		if not record.get(key) is int:return false
	if record["version"]!=VERSION or not record.get("mode") is String or not record["mode"] in MODES:return false
	if int(record["at_ms"])<0 or (clock_ms>=0 and int(record["at_ms"])>clock_ms):return false
	if int(record["load_half_ms"])<0 or int(record["load_half_ms"])>MAX_LOAD_HALF:return false
	for key in ["continuous_rest_ms","long_idle_ms","long_rest_count","sleep_completions","total_awake_ms","total_rest_ms","total_sleep_ms","day","awake_today_ms","rest_today_ms","sleep_today_ms"]:
		if int(record[key])<0:return false
	if int(record["last_long_rest_ms"])< -1 or int(record["last_long_rest_ms"])>int(record["at_ms"]):return false
	if int(record["long_idle_ms"])>int(record["continuous_rest_ms"]) or int(record["continuous_rest_ms"])>int(record["total_rest_ms"]):return false
	if int(record["total_sleep_ms"])>int(record["total_rest_ms"]) or int(record["sleep_today_ms"])>int(record["rest_today_ms"]):return false
	if int(record["awake_today_ms"])+int(record["rest_today_ms"])>DAY_MS:return false
	if int(record["awake_today_ms"])>int(record["total_awake_ms"]) or int(record["rest_today_ms"])>int(record["total_rest_ms"]) or int(record["sleep_today_ms"])>int(record["total_sleep_ms"]):return false
	if int(record["total_awake_ms"])+int(record["total_rest_ms"])>int(record["at_ms"]):return false
	if int(record["sleep_completions"])>int(record["total_sleep_ms"])/LONG_REST_MS:return false
	if (int(record["long_rest_count"])==0)!=(int(record["last_long_rest_ms"])==-1):return false
	if record["mode"]=="awake" and (int(record["continuous_rest_ms"])!=0 or int(record["long_idle_ms"])!=0):return false
	if record["mode"]=="rest" and int(record["long_idle_ms"])!=0:return false
	return true
static func _reduce(r:Dictionary,half_ms:int)->void:r["load_half_ms"]=maxi(0,int(r["load_half_ms"])-half_ms)
static func project(record:Dictionary,at_ms:int,origin_ms:int,initial_mode:String="off_duty")->Dictionary:
	# Old absent record begins from this actual canonical moment. No retroactive
	# debt, rewards, forced sleep, or rewritten identity/schedule when upgrading.
	if at_ms<0 or origin_ms<0:return {}
	if record.is_empty():return initial(at_ms,origin_ms,initial_mode)
	if not valid(record,at_ms):return {}
	var r=record.duplicate(true);var before:int=int(r["at_ms"]);var delta:int=at_ms-before
	if delta==0:return r
	var mode:String=r["mode"]
	var day=_day(at_ms,origin_ms);var todays:int=delta
	if day!=int(r["day"]):
		# Only the current calendar-day display bucket rolls; fatigue debt and
		# uninterrupted long rest cross midnight without reset or exploitation.
		todays=mini(delta,at_ms+origin_ms-day*DAY_MS);r["day"]=day
		r["awake_today_ms"]=0;r["rest_today_ms"]=0;r["sleep_today_ms"]=0
	if mode=="awake":
		r["total_awake_ms"]=int(r["total_awake_ms"])+delta;r["awake_today_ms"]=int(r["awake_today_ms"])+todays
		r["load_half_ms"]=mini(MAX_LOAD_HALF,int(r["load_half_ms"])+2*delta)
		r["continuous_rest_ms"]=0;r["long_idle_ms"]=0
	else:
		r["total_rest_ms"]=int(r["total_rest_ms"])+delta;r["rest_today_ms"]=int(r["rest_today_ms"])+todays
		r["continuous_rest_ms"]=int(r["continuous_rest_ms"])+delta
		if mode=="sleep":
			r["total_sleep_ms"]=int(r["total_sleep_ms"])+delta;r["sleep_today_ms"]=int(r["sleep_today_ms"])+todays
		if mode=="rest":
			# Short rest restores ordinary energy in Game and only 0.5x awake
			# load. Chaining tiny rests cannot earn a long-sleep credit.
			_reduce(r,delta);r["long_idle_ms"]=0
		else:
			# An actual continuous sleep/off-duty interval earns 2.5x recovery
			# only at the genuine six-hour threshold. Prior to that it is 0.5x;
			# at threshold, credit the remaining elapsed recovery (never future
			# time). Integer math makes one long slice identical to tiny slices.
			var streak:int=int(r["long_idle_ms"])
			var first:int=mini(delta,maxi(0,LONG_REST_MS-streak))
			_reduce(r,first)
			if streak<LONG_REST_MS and streak+first>=LONG_REST_MS:
				_reduce(r,4*LONG_REST_MS)
				r["last_long_rest_ms"]=before+first;r["long_rest_count"]=int(r["long_rest_count"])+1
			_reduce(r,5*(delta-first));r["long_idle_ms"]=streak+delta
	r["at_ms"]=at_ms
	return r if valid(r,at_ms) else {}
static func transition(record:Dictionary,at_ms:int,origin_ms:int,new_mode:String,initial_mode:String="off_duty")->Dictionary:
	if not new_mode in MODES:return {}
	var r=project(record,at_ms,origin_ms,initial_mode)
	if r.is_empty():return {}
	if r["mode"]==new_mode:return r
	r["mode"]=new_mode
	if new_mode=="awake":r["continuous_rest_ms"]=0;r["long_idle_ms"]=0
	elif new_mode=="rest":r["long_idle_ms"]=0
	# Sleep and genuine off-duty can share uninterrupted long rest; switching
	# to awake or a short active rest interval ends that long-idle streak.
	return r if valid(r,at_ms) else {}
static func finish_sleep(record:Dictionary,at_ms:int,origin_ms:int,full_duration:bool)->Dictionary:
	var r=project(record,at_ms,origin_ms,"sleep")
	if r.is_empty() or r["mode"]!="sleep":return {}
	# A completion counter is factual UI history; the debt recovery has
	# already happened only from elapsed time, not this event/counter.
	if full_duration:r["sleep_completions"]=int(r["sleep_completions"])+1
	return r if valid(r,at_ms) else {}
static func view(record:Dictionary,at_ms:int,origin_ms:int,initial_mode:String="off_duty")->Dictionary:
	var r=project(record,at_ms,origin_ms,initial_mode)
	if r.is_empty():return {"ok":false,"error":"Некорректное состояние отдыха."}
	r["ok"]=true;r["error"]="";r["awake_load_ms"]=float(r["load_half_ms"])/2.0;r["awake_limit_ms"]=AWAKE_LIMIT_MS
	r["awake_remaining_ms"]=float(MAX_LOAD_HALF-int(r["load_half_ms"]))/2.0;r["fatigue_percent"]=100.0*float(r["load_half_ms"])/float(MAX_LOAD_HALF)
	r["can_active"]=int(r["load_half_ms"])<MAX_LOAD_HALF;r["long_rest_remaining_ms"]=maxi(0,LONG_REST_MS-int(r["long_idle_ms"]))
	return r
static func validate_loaded(value:Variant,actor_ids:Dictionary,clock_ms:int=-1)->bool:
	if not value is Dictionary:return false
	for id in value:
		if not id is String or not actor_ids.has(id) or not valid(value[id],clock_ms):return false
	return true
