extends RefCounted
## Independent, stable real-life availability tendencies for newly created
## virtual residents. No donor budget, class, gear, VIP, or tactical skill
## input. Old saved schedules stay untouched; absent profiles are read-only
## tendencies for RSVP preference, not retroactively invented work shifts.
const VERSION:=1
const DAY_MIN:=1440.0

static func _lane(bytes:PackedByteArray,offset:int)->float:return float(bytes.decode_u16(offset))/65535.0
static func _seed(a:Dictionary,salt:String)->int:
	var digest:PackedByteArray=("rubezh/availability/v1/"+salt+"/"+str(a.get("id",""))+"|"+str(a.get("nick",a.get("name","")))).sha256_buffer()
	return int(digest.decode_u32(0))
static func _mask(a:Dictionary,count:int,salt:String)->int:
	var rng:=RandomNumberGenerator.new();rng.seed=_seed(a,salt)
	var days:Array=[0,1,2,3,4,5,6]
	for i in range(6,0,-1):
		var j:int=rng.randi_range(0,i);var d:int=int(days[i]);days[i]=days[j];days[j]=d
	var result:int=0
	for i in clampi(count,0,7):result|=1<<int(days[i])
	return result
static func build(a:Dictionary)->Dictionary:
	var digest:PackedByteArray=("rubezh/availability/v1/profile/"+str(a.get("id",""))+"|"+str(a.get("nick",a.get("name","")))).sha256_buffer()
	var work:float=_lane(digest,0);var free:float=_lane(digest,2);var flexibility:float=_lane(digest,4)
	var kind:String="day";var work_start:int=0;var work_length:int=0;var days:int=0
	if work<0.44:
		kind="day";work_start=480+roundi(_lane(digest,6)*120.0);work_length=420+roundi(_lane(digest,8)*120.0);days=5
	elif work<0.66:
		kind="evening";work_start=780+roundi(_lane(digest,6)*120.0);work_length=360+roundi(_lane(digest,8)*120.0);days=5
	elif work<0.77:
		kind="night";work_start=1260+roundi(_lane(digest,6)*90.0);work_length=360+roundi(_lane(digest,8)*120.0);days=4
	elif work<0.91:
		kind="flexible";work_start=540+roundi(_lane(digest,6)*300.0);work_length=180+roundi(_lane(digest,8)*240.0);days=4
	else:kind="none"
	# Personal time available and flexibility are independent hash lanes,
	# even when two residents have the same kind of work or same budget.
	return {"version":VERSION,"free_time":free,"flexibility":flexibility,"work_kind":kind,"work_start_min":work_start,"work_duration_min":work_length,"work_week_mask":_mask(a,days,"work-days"),"sleep_minutes":360+roundi(_lane(digest,10)*120.0)}
static func valid(value:Variant)->bool:
	if not value is Dictionary or int(value.get("version",0))!=VERSION:return false
	if not str(value.get("work_kind","")) in ["day","evening","night","flexible","none"]:return false
	for key in ["free_time","flexibility"]:
		if not value.get(key) is float and not value.get(key) is int:return false
		if not is_finite(float(value[key])) or float(value[key])<0.0 or float(value[key])>1.0:return false
	for key in ["work_start_min","work_duration_min","work_week_mask","sleep_minutes"]:
		if not value.get(key) is int:return false
	return int(value["work_start_min"])>=0 and int(value["work_start_min"])<1440 and int(value["work_duration_min"])>=0 and int(value["work_duration_min"])<=720 and int(value["work_week_mask"])>=0 and int(value["work_week_mask"])<=127 and int(value["sleep_minutes"])>=360 and int(value["sleep_minutes"])<=480
static func profile(a:Dictionary)->Dictionary:
	var stored:Variant=a.get("time_profile",{})
	if valid(stored):return stored.duplicate(true)
	var inferred:Dictionary=build(a);inferred["legacy_schedule"]=true
	return inferred
static func weekly_mask(a:Dictionary)->int:
	var p:Dictionary=profile(a)
	return _mask(a,clampi(roundi(2.4+4.5*float(p["free_time"])),2,7),"play-days")
static func segments(a:Dictionary,lo:float,hi:float)->Array:
	if not is_finite(lo) or not is_finite(hi) or hi<=lo:return []
	var stored:Variant=a.get("time_profile",{})
	# Old saves already describe their real availability through schedule;
	# never impose invented new hard shifts on that existing schedule.
	if not valid(stored) or int(stored["work_duration_min"])==0:return [[lo,hi]]
	var result:Array=[[lo,hi]];var first:int=floori(lo/DAY_MIN)-1;var last:int=floori(hi/DAY_MIN)
	for day in range(first,last+1):
		if (int(stored["work_week_mask"]) & (1<<posmod(day,7)))==0:continue
		var ws:float=float(day)*DAY_MIN+float(stored["work_start_min"]);var we:float=ws+float(stored["work_duration_min"])
		var next:Array=[]
		for segment in result:
			if we<=segment[0] or ws>=segment[1]:next.append(segment);continue
			if segment[0]<ws:next.append([segment[0],ws])
			if segment[1]>we:next.append([we,segment[1]])
		result=next
		if result.is_empty():break
	return result
static func work_conflict(a:Dictionary,lo:float,hi:float)->bool:
	if hi<=lo:return true
	var available:Array=segments(a,lo,hi)
	return available.size()!=1 or absf(float(available[0][0])-lo)>0.0000001 or absf(float(available[0][1])-hi)>0.0000001
static func ensure_schedule(a:Dictionary,schedule:Dictionary)->Dictionary:
	# Keep the selected chronotype/habits. Only if the entire weekly pattern
	# falls inside actual work, choose a real post-shift leisure window.
	var result:Dictionary=schedule.duplicate(true);var mask:int=int(result.get("week_mask",127));var viable:bool=false
	for day in 7:
		if (mask & (1<<day))==0:continue
		for w in result.get("windows",[]):
			var start:float=float(day)*DAY_MIN+float(w["start"])
			for segment in segments(a,start,start+float(w["duration"])):
				if float(segment[1])-float(segment[0])>=20.0:viable=true;break
			if viable:break
		if viable:break
	if viable:return result
	var p:Dictionary=profile(a)
	var start:float=fposmod(float(p["work_start_min"])+float(p["work_duration_min"])+(420.0 if p["work_kind"]=="night" else 45.0),DAY_MIN)
	var duration:float=60.0+120.0*float(p["free_time"])
	result["windows"]=[{"start":start,"duration":duration}];result["duration"]=duration;result["chronotype"]="После смены"
	return result
