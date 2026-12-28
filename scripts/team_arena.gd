extends RefCounted
## Ranked 2v2 and 5v5. Teams are durable consent records of canonical actor IDs;
## no NPCs, equipment or outcomes are fabricated. Game owns persistence and UI.
const Combat=preload("res://scripts/combat.gd")
const Economy=preload("res://scripts/economy.gd")
const Relations=preload("res://scripts/world_relations.gd")
const Career=preload("res://scripts/guild_career.gd")
const Party=preload("res://scripts/parties.gd")
const World=preload("res://scripts/world.gd")
const Availability=preload("res://scripts/world_availability.gd")
const Guild=preload("res://scripts/guilds.gd")
const Scheduler=preload("res://scripts/activity_scheduler.gd")
const Locks=preload("res://scripts/group_activity_lock.gd")
const Worker=preload("res://scripts/activity_combat_worker.gd")
const VERSION=1
const MODES=[2,5]
const ENERGY=10
const HISTORY_LIMIT=80
const LOG_LIMIT=36
const TICK_MIN=5.0
const MAX_RECORDS=1000
static var _slot_cache:Dictionary={}
static var _common_cache:Dictionary={}

static func _bad(message:String)->Dictionary:
	return {"ok":false,"error":message}
static func _ok(data:Dictionary={})->Dictionary:
	data["ok"]=true;data["error"]="";return data
static func _mode(size:int)->String:return str(size) if size in MODES else ""
static func kind(size:int)->String:return "team_arena_2v2" if size==2 else ("team_arena_5v5" if size==5 else "")
static func _nick(a:Dictionary)->String:return str(a.get("nick",a.get("id","Герой")))
static func _actor_id(a:Dictionary)->String:return str(a.get("id",""))
static func _canonical(game,a:Dictionary)->bool:
	return not a.is_empty() and not _actor_id(a).is_empty() and is_same(game.get_actor(_actor_id(a)),a)
static func _now(game)->float:return float(game.time_min)
static func _calendar(game)->float:return float(game.calendar_minutes())
static func _day(game)->int:return floori(_calendar(game)/1440.0)

static func new_state(seed:int)->Dictionary:
	var rng=RandomNumberGenerator.new()
	rng.seed=seed ^ 0x3461A9
	return {"version":VERSION,"team_seq":0,"match_seq":0,"rng_seed":rng.seed,"rng_state":rng.state,
		"teams":{"2":{},"5":{}},"membership":{"2":{},"5":{}},"career":{"2":{},"5":{}},
		"cooldowns":{"2":{},"5":{}},"pairs":{"2":{},"5":{}},"pending":{},"actor_next":{},"next_tick":0.0,"recruit_cursor":{"2":0,"5":0}}

static func ensure_data(game)->Dictionary:
	var data:Variant=game.get("team_arena_data")
	if data is Dictionary and not data.is_empty():return data
	var fresh=new_state(int(game.rng.seed))
	game.set("team_arena_data",fresh)
	return fresh
static func _rng(data:Dictionary)->RandomNumberGenerator:
	var rng=RandomNumberGenerator.new()
	rng.seed=int(data["rng_seed"]);rng.state=int(data["rng_state"])
	return rng
static func _save_rng(data:Dictionary,rng:RandomNumberGenerator)->void:data["rng_state"]=rng.state
static func _teams(data:Dictionary,size:int)->Dictionary:return data["teams"][_mode(size)]
static func _member_map(data:Dictionary,size:int)->Dictionary:return data["membership"][_mode(size)]
static func _team(data:Dictionary,size:int,team_id:String)->Dictionary:
	if not size in MODES:return {}
	var team:Dictionary=_teams(data,size).get(team_id,{})
	return team if bool(team.get("active",false)) else {}
static func _team_of(data:Dictionary,size:int,id:String)->Dictionary:
	return _team(data,size,str(_member_map(data,size).get(id,""))) if size in MODES else {}
static func _same_roster(a:Array,b:Array)->bool:
	if a.size()!=b.size() or a.is_empty():return false
	var seen:Dictionary={}
	for id in a:
		if seen.has(id) or not id in b or str(id).is_empty():return false
		seen[id]=true
	return true
static func _full(t:Dictionary)->bool:return bool(t.get("active",false)) and t.get("members",[]).size()==int(t.get("size",0))
static func _leader(t:Dictionary,a:Dictionary)->bool:return not t.is_empty() and str(t["captain_id"])==_actor_id(a)
static func _locked(t:Dictionary)->bool:return not str(t.get("pending_match","")).is_empty()
static func _timed(game)->bool:
	return game.has_method("activity_scheduler_enabled") and bool(game.activity_scheduler_enabled())
static func _busy(game,id:String)->bool:
	if game.has_method("activity_busy") and bool(game.activity_busy(id)):return true
	return game.has_method("actor_in_manual_battle") and bool(game.actor_in_manual_battle(id))
static func _online(game,a:Dictionary,jid:String="")->bool:
	if not _canonical(game,a):return false
	if Locks.participant_authorized(game,_actor_id(a),jid):return true
	if _busy(game,_actor_id(a)):return false
	if _actor_id(a)=="player":return not bool(game.offline_catchup_active) and not bool(game.player_resting) and game.manual_pending.is_empty()
	return bool(a.get("online",false)) and float(a.get("break_until",0))<=_now(game)
static func _ready_reason(game,data:Dictionary,a:Dictionary)->String:
	if not _online(game,a):return "Не в сети или занят."
	var energy:int=game.energy_of(a)
	if energy<ENERGY:return "Нужно 10 энергии."
	if energy<ENERGY+_guild_reserved_energy(game,a):return "Энергия сохранена для подтверждённого гильдейского события."
	if float(data["actor_next"].get(_actor_id(a),0))>_now(game):return "Отдыхает после командного боя."
	return ""
static func _roster(game,t:Dictionary)->Array:
	var out:Array=[]
	for id in t.get("members",[]):
		var a:Dictionary=game.get_actor(str(id))
		if not _canonical(game,a):return []
		out.append(a)
	return out
static func _record(data:Dictionary,size:int,id:String)->Dictionary:
	var book:Dictionary=data["career"][_mode(size)]
	if not book.has(id):book[id]={"matches":0,"wins":0,"losses":0,"attended":0,"missed":0,"departures":0}
	return book[id]
static func _stats_for(now:float)->Dictionary:
	return {"joined_at":now,"matches":0,"wins":0,"losses":0,"attended":0,"missed":0,"frustration":0.0,"last_trust":-1.0,"trust_drops":0,"last_trust_event":-10000.0,"loot_count_seen":0,"loot_grievance_seen":0.0}
static func _log(game,t:Dictionary,text:String,public_event:bool=false)->void:
	t["log"].append({"time":_now(game),"text":text})
	while t["log"].size()>LOG_LIMIT:t["log"].pop_front()
	if public_event and game.has_method("add_event"):game.add_event("Командная арена",text)

# Schedule is based on actual weekly NPC windows, not the current rating or
# simulated forced logins. Half-hour intersections accommodate wrapped windows.
# The same hard work profile used by World._next_window must participate in
# both the slot calculation and its cache identity. Old v4 actors without a
# stored time_profile keep their real historic schedule; inferred preferences
# never become retroactive work shifts.
static func _availability_key(a:Dictionary)->String:
	var schedule:Dictionary=a.get("schedule",{})
	var mask:int=int(schedule["week_mask"]) if schedule.has("week_mask") else World._weekly_mask(a)
	if mask==0:mask=127
	var stored:Variant=a.get("time_profile",{})
	var work:Array=[]
	if Availability.valid(stored):work=[int(stored["work_start_min"]),int(stored["work_duration_min"]),int(stored["work_week_mask"])]
	return _actor_id(a)+":"+str(hash([mask,schedule.get("windows",[]),work]))

static func _availability(a:Dictionary)->PackedByteArray:
	var slots=PackedByteArray();slots.resize(336);slots.fill(0)
	if _actor_id(a)=="player":slots.fill(1);return slots
	var schedule:Dictionary=a.get("schedule",{})
	var mask:int=int(schedule["week_mask"]) if schedule.has("week_mask") else World._weekly_mask(a)
	if mask==0:mask=127
	var key:String=_availability_key(a)
	if _slot_cache.has(key):return _slot_cache[key]
	var stored:Variant=a.get("time_profile",{})
	var hard:bool=Availability.valid(stored) and int(stored.get("work_duration_min",0))>0
	for day in range(7):
		if (mask & (1<<day))==0:continue
		for w in schedule.get("windows",[]):
			if not w is Dictionary:continue
			var start:float=float(day*1440)+float(w.get("start",0))
			var end:float=start+clampf(float(w.get("duration",0)),0,1440)
			for segment in Availability.segments(a,start,end):
				var lo:float=float(segment[0]);var hi:float=float(segment[1])
				for n in range(floori(lo/30),ceili(hi/30)):
					# Preserve midpoint leisure boundaries, but never promise
					# a slot with actual work anywhere in it, including wrap.
					var midpoint:float=30.0*n+15.0
					if midpoint<lo or midpoint>=hi:continue
					if hard and (float(n*30)<lo or float((n+1)*30)>hi) and Availability.work_conflict(a,float(n*30),float((n+1)*30)):continue
					slots[posmod(n,336)]=1
	if _slot_cache.size()>3500:_slot_cache.clear()
	_slot_cache[key]=slots
	return slots
static func _common(game,ids:Array)->PackedByteArray:
	var common=PackedByteArray();common.resize(336);common.fill(1)
	var actors:Array=[];var keys:PackedStringArray=[]
	for id in ids:
		var actor:Dictionary=game.get_actor(str(id))
		if actor.is_empty():common.fill(0);return common
		actors.append(actor);keys.append("player" if _actor_id(actor)=="player" else _availability_key(actor))
	var key:String="|".join(keys)
	if _common_cache.has(key):return _common_cache[key]
	for actor in actors:
		var availability=_availability(actor)
		for n in range(336):
			if availability[n]==0:common[n]=0
	if _common_cache.size()>3500:_common_cache.clear()
	_common_cache[key]=common
	return common
static func _any_slots(slots:PackedByteArray)->bool:
	for value in slots:
		if value>0:return true
	return false
static func _hour_ok(start:int,end:int)->bool:
	return start>=0 and start<=23 and end>=0 and end<=23 and posmod(end-start,24)>=1 and posmod(end-start,24)<=6
static func _hour_in(hour:int,start:int,end:int)->bool:return posmod(hour-start,24)<posmod(end-start,24)
static func _window(common:PackedByteArray,start:int,end:int)->Dictionary:
	if not _hour_ok(start,end):return {}
	var slots:Array=[];var mask:int=0
	for n in range(336):
		if common[n]>0 and _hour_in((n%48)/2,start,end):
			slots.append(n);mask|=1<<(n/48)
	if slots.is_empty():return {}
	return {"start_hour":start,"end_hour":end,"days_mask":mask,"slots":slots,"approved_by":[],"approved":false}
# A persisted older proposal may contain slots that were never feasible
# against stored work. Keep the consented intersection only; do not extend
# a plan, change members, invent consent or silently move an RSVP.
static func _effective_schedule(game,t:Dictionary)->Dictionary:
	var proposal:Dictionary=t.get("schedule",{})
	if proposal.is_empty():return {}
	var common:PackedByteArray=_common(game,t.get("members",[]))
	var retained:Array=[];var mask:int=0
	for n in proposal.get("slots",[]):
		if common[int(n)]>0:retained.append(n);mask|=1<<(int(n)/48)
	if retained.is_empty():return {}
	if retained==proposal["slots"]:return proposal
	var valid:Dictionary=proposal.duplicate(true)
	valid["slots"]=retained;valid["days_mask"]=mask
	return valid

static func _valid_rsvp_span(t:Dictionary,entry:Dictionary,slots:Array)->bool:
	if entry.is_empty() or slots.is_empty():return false
	var first:int=int(entry.get("start_slot",0));var last:int=int(entry.get("end_slot",0))
	if last<=first or last-first>12 or str(entry.get("window_key",""))!=_window_key(t,first,last):return false
	if posmod(first-1,336) in slots or posmod(last,336) in slots:return false
	for n in range(first,last):
		if not posmod(n,336) in slots:return false
	return true

static func _cancel_rsvp(game,t:Dictionary,id:String)->void:
	var entry:Dictionary=t.get("rsvp",{}).get(id,{})
	if entry.is_empty():return
	var member:Dictionary=game.get_actor(id)
	if not member.is_empty():World.clear_attendance_override(member,str(entry["window_key"]))
	_clear_rsvp_evidence(t,id)
	t["rsvp"].erase(id)

static func _clear_team_rsvps(game,t:Dictionary)->void:
	for id in t.get("rsvp",{}).keys():_cancel_rsvp(game,t,str(id))

static func _refresh_schedule(game,t:Dictionary)->void:
	var old:Dictionary=t.get("schedule",{})
	if old.is_empty():return
	var valid:Dictionary=_effective_schedule(game,t)
	if valid==old:return
	# Existing exact whole-window promises survive unchanged; partially
	# invalid old spans are canceled, not moved or counted as missed.
	for id in t.get("rsvp",{}).keys():
		if not _valid_rsvp_span(t,t["rsvp"][id],valid.get("slots",[])):_cancel_rsvp(game,t,str(id))
	t["schedule"]=valid
	if valid.is_empty():t["session"]={}
	_log(game,t,"Расписание уточнено по фактическим игровым окнам и рабочим сменам; недоступные отметки сняты без штрафа.")

static func _suggestions(game,ids:Array,guild_rows:Array=[])->Array:
	if ids.is_empty():return []
	var common=_common(game,ids)
	var choices:Array=[]
	for h in range(24):
		var data=_window(common,h,posmod(h+2,24))
		if not data.is_empty():
			var conflicts:int=0
			for row in guild_rows:
				if bool(row.get("reserved",false)) and posmod(floori(float(row.get("calendar_min",-1e9))/30.0),336) in data["slots"]:conflicts+=1
			data["guild_conflicts"]=conflicts;choices.append(data)
	choices.sort_custom(func(a,b):
		if int(a["guild_conflicts"])!=int(b["guild_conflicts"]):return int(a["guild_conflicts"])<int(b["guild_conflicts"])
		if a["slots"].size()!=b["slots"].size():return a["slots"].size()>b["slots"].size()
		return int(a["start_hour"])<int(b["start_hour"]))
	return choices.slice(0,mini(6,choices.size()))
static func _approved(p:Dictionary,members:Array)->bool:
	return not p.is_empty() and bool(p.get("approved",false)) and _same_roster(p.get("approved_by",[]),members)
static func _approve_npcs(game,t:Dictionary,p:Dictionary)->void:
	if p.is_empty():return
	for id in t["members"]:
		if str(id)=="player" or id in p["approved_by"]:continue
		var a:Dictionary=game.get_actor(str(id))
		if _online(game,a):p["approved_by"].append(id)
	p["approved"]=_same_roster(p["approved_by"],t["members"])
static func _schedule_now(game,t:Dictionary)->bool:
	if int(t["size"])==2:return true
	var proposal:Dictionary=_effective_schedule(game,t)
	return _approved(proposal,t["members"]) and posmod(floori(_calendar(game)/30.0),336) in proposal.get("slots",[])
static func _invalidate(game,t:Dictionary)->void:
	t["revision"]=int(t["revision"])+1
	_clear_team_rsvps(game,t)
	t["schedule"]={};t["defense"]={};t["session"]={};t["rsvp"]={}
	for member in t["member_stats"].values():
		# Averages over different rosters cannot prove trust rose or fell.
		# Preserve directional disputes and earned participation/history.
		member["last_trust"]=-1.0;member["trust_drops"]=0
		var seen:Dictionary=member.get("dispute_seen",{})
		for key in seen.keys():
			if not str(key).get_slice("|",0) in t["members"]:seen.erase(key)

# Genuine recruitment: interpersonal trust, actual history, gear strength,
# schedule intersection and role coverage; VIP is never a recruitment input.
static func _merit(game,_data:Dictionary,_size:int,a:Dictionary,cache:Dictionary={})->float:
	# Only recent actual actively played receipts count as proof of skill.
	# Passive defenses and repeated weak opponents cannot substitute for
	# contribution, activity and reliability (nor can VIP or donation).
	var key:String="merit:"+_actor_id(a)
	if cache.has(key):return float(cache[key])
	var evidence:Dictionary=Career.evidence(a,_now(game))
	var value:float=clampf(0.44*float(evidence["skill"])+0.26*float(evidence["reliability"])+0.30*float(evidence["team"]),0.0,1.0)
	# Default empty argument is intentionally never populated. Only a caller
	# providing the active recruitment pass cache (already holding powers)
	# may reuse evidence; no cross-tick or cross-world stale merit.
	if not cache.is_empty():cache[key]=value
	return value
static func _reliability(data:Dictionary,size:int,a:Dictionary)->float:
	var book:Dictionary=data["career"][_mode(size)].get(_actor_id(a),{})
	var attended:int=int(book.get("attended",0));var missed:int=int(book.get("missed",0))
	return clampf((float(attended)+3.0)/(float(attended+missed)+5.0),0.0,1.0)
# A recruitment pass reads a frozen roster. Cache only within that pass,
# never across world ticks or battles, so current gear/levels remain authoritative.
static func _power_cached(a:Dictionary,cache:Dictionary)->int:
	var id=_actor_id(a)
	if not cache.has(id):cache[id]=Combat.power(a)
	return int(cache[id])
static func _score_context(game,t:Dictionary,cache:Dictionary)->Dictionary:
	var roster=_roster(game,t);var avg:float=0.0;var roles:Dictionary={}
	for member in roster:
		avg+=float(_power_cached(member,cache));roles[Party.role(member)]=true
	return {"leader":game.get_actor(str(t["captain_id"])),"roster":roster,"avg":maxf(1.0,avg/maxi(1,roster.size())),"roles":roles,"overlap":_common(game,t["members"]),"cache":cache}
static func _score(game,data:Dictionary,t:Dictionary,a:Dictionary,prepared:Dictionary={})->Dictionary:
	var context=_score_context(game,t,{}) if prepared.is_empty() else prepared
	var leader:Dictionary=context["leader"];var roster:Array=context["roster"]
	var trust:float=0.0;var closest:float=0.0;var grievance:float=0.0
	for member in roster:
		var bond:float=Relations.friendship(member,a)
		trust+=bond;closest=maxf(closest,bond)
		grievance=maxf(grievance,float(Relations.repeated_grievance(a,member)["severity"]))
		grievance=maxf(grievance,float(Relations.repeated_grievance(member,a)["severity"]))
	trust/=maxi(1,roster.size())
	var duplicate_role:bool=context["roles"].has(Party.role(a))
	var strength:float=maxf(1.0,float(_power_cached(a,context["cache"])))/float(context["avg"])
	var fit:float=exp(-0.65*absf(log(strength)))
	var merit:float=_merit(game,data,int(t["size"]),a,context["cache"]);var reliability:float=_reliability(data,int(t["size"]),a)
	var availability=_availability(a);var common:PackedByteArray=context["overlap"]
	var overlap:bool=false
	for n in range(336):
		if common[n]>0 and availability[n]>0:overlap=true;break
	var leader_trust:float=Relations.friendship(leader,a)
	var value:float=0.29+0.21*fit+0.22*merit+0.14*reliability+0.13*trust+0.08*leader_trust+0.10*closest+(0.055 if not duplicate_role else 0.0)+(0.075 if overlap else 0.0)-0.25*grievance
	var threshold:float=(0.60 if int(t["size"])==2 else 0.64)+clampf(float(int(t["rating"])-1050)/1200.0,0.0,0.24)
	return {"score":value,"threshold":threshold,"merit":merit,"reliability":reliability,"friendship":trust,"closest_friendship":closest,"power_ratio":strength,"overlap":overlap,"loot_grievance":grievance,"guild_grievance":grievance}
static func _recruit_reason(game,data:Dictionary,t:Dictionary,a:Dictionary,score:Dictionary={},jid:String="") ->String:
	var size:int=int(t["size"]);var id=_actor_id(a)
	if not _canonical(game,a) or id in t["members"]:return "Участник не найден или уже в составе."
	if _full(t) or _locked(t) or Locks.occupied(game,Locks.team_key(str(t.get("id",""))),jid):return "Состав заполнен или заблокирован боем."
	if not _team_of(data,size,id).is_empty():return "Герой уже в другой пачке этого формата."
	if float(data["cooldowns"][_mode(size)].get(id,0))>_now(game):return "Период отдыха после ухода из команды."
	if not _online(game,a,jid):return "Герой не в сети или занят."
	var s=score if not score.is_empty() else _score(game,data,t,a)
	if size==5 and not bool(s["overlap"]):return "Участники не имеют общего игрового окна."
	if float(s.get("guild_grievance",0))>=.60:return "Не улажены повторяющиеся реальные споры о добыче или казне между участниками."
	if float(s["score"])<float(s["threshold"]):return "Команда требует более убедительных результатов, совместимости и доверия."
	if int(t["rating"])>=1250 and float(s["power_ratio"])<0.42:
		# A weaker but genuinely useful friend may be given a chance without
		# assuming the entire existing five-man roster already knows them.
		# Real active merit and reliability remain mandatory; no bypass of
		# online, schedule, energy, membership or actual combat rules.
		if float(s["merit"])<0.60 or float(s["reliability"])<0.50 or float(s["closest_friendship"])<0.45:
			return "Для сильной пачки нужны доказанный вклад, надёжность и подходящая сила или доверие."
	return ""
static func _free_reason(game,data:Dictionary,a:Dictionary,size:int,jid:String="")->String:
	if not _canonical(game,a) or not _online(game,a,jid):return "Герой не в сети или занят."
	if not _team_of(data,size,_actor_id(a)).is_empty():return "Вы уже в команде этого формата."
	if float(data["cooldowns"][_mode(size)].get(_actor_id(a),0))>_now(game):return "Действует период отдыха после ухода."
	return ""

static func create(game,actor:Dictionary,size:int,name:String,jid:String="")->Dictionary:
	if jid.is_empty() and Locks.enabled(game):return Locks.request(game,actor,"team_create",{"size":size,"name":name})
	if not jid.is_empty() and not Locks.authorized_action(game,_actor_id(actor),jid,"team_create",{"size":size,"name":name}):return _bad("Действие команды не подтверждено.")
	if not size in MODES:return _bad("Доступно только 2×2 и 5×5.")
	var d=ensure_data(game);var reason=_free_reason(game,d,actor,size,jid)
	if not reason.is_empty():return _bad(reason)
	var book=_teams(d,size)
	if book.size()>=MAX_RECORDS:return _bad("Архив команд заполнен.")
	var active=0
	for team in book.values():
		if bool(team.get("active",false)):active+=1
	if active>=(200 if size==2 else 120):return _bad("Слишком много активных команд.")
	var clean=name.strip_edges().left(32)
	if clean.is_empty():return _bad("Укажите название команды.")
	d["team_seq"]=int(d["team_seq"])+1
	var id="arena_%d_%d" % [size,d["team_seq"]];var aid=_actor_id(actor);var now=_now(game)
	var team={"id":id,"name":clean,"size":size,"captain_id":aid,"members":[aid],"active":true,"created_at":now,"revision":0,
		"rating":1000,"wins":0,"losses":0,"matches":0,"history":[],"log":[],"applications":[],"schedule":{},"defense":{},"rsvp":{},
		"pending_match":"","next_match_at":now,"cohesion":0.0,"conflict":0.0,"missed_sessions":0,"loss_streak":0,"last_conflict_at":-10000.0,
		"last_departure_at":-10000.0,"last_departure_day":-1,"last_match_at":-1.0,"session":{},"member_stats":{aid:_stats_for(now)}}
	book[id]=team;_member_map(d,size)[aid]=id;_record(d,size,aid)
	var cleared_player_request:bool=_clear_requests(d,size,aid)
	_log(game,team,"«%s» создана реальным героем %s." % [clean,_nick(actor)])
	return _ok({"team_id":id,"team":team.duplicate(true),"player_group_changed":cleared_player_request})
static func _clear_requests(data:Dictionary,size:int,id:String)->bool:
	var player_changed:bool=false
	for t in _teams(data,size).values():
		var requests:Array=t.get("applications",[])
		for i in range(requests.size()-1,-1,-1):
			if str(requests[i].get("actor_id",""))==id:
				player_changed=player_changed or id=="player" or "player" in t["members"]
				requests.remove_at(i)
	return player_changed
static func _player_has_request(t:Dictionary)->bool:
	for row in t.get("applications",[]):
		if row.get("actor_id")=="player":return true
	return false
static func _add(game,d:Dictionary,t:Dictionary,a:Dictionary)->Dictionary:
	var size:int=int(t["size"]);var id=_actor_id(a)
	t["members"].append(id);_member_map(d,size)[id]=str(t["id"])
	t["member_stats"][id]=_stats_for(_now(game));_record(d,size,id)
	var cleared_player_request:bool=_clear_requests(d,size,id);_invalidate(game,t)
	_log(game,t,"%s принят в «%s»." % [_nick(a),t["name"]])
	return _ok({"team_id":t["id"],"member_id":id,"player_group_changed":cleared_player_request or "player" in t["members"]})
static func recruit(game,actor:Dictionary,size:int,target_id:String,jid:String="")->Dictionary:
	if jid.is_empty() and Locks.enabled(game):return Locks.request(game,actor,"team_recruit",{"size":size,"target_id":target_id})
	if not jid.is_empty() and not Locks.authorized_action(game,_actor_id(actor),jid,"team_recruit",{"size":size,"target_id":target_id}):return _bad("Действие команды не подтверждено.")
	if not size in MODES:return _bad("Неверный формат.")
	var d=ensure_data(game);var t=_team_of(d,size,_actor_id(actor))
	if not t.is_empty() and Locks.occupied(game,Locks.team_key(str(t["id"])),jid):return _bad("Другая операция команды ещё выполняется.")
	if not _leader(t,actor) or not _online(game,actor,jid):return _bad("Набором занимается капитан.")
	if target_id=="player":return _bad("Игрок сам подтверждает заявку на вступление.")
	var target:Dictionary=game.get_actor(target_id)
	var reason=_recruit_reason(game,d,t,target,{},jid)
	if not reason.is_empty():return _bad(reason)
	return _add(game,d,t,target)
static func apply(game,actor:Dictionary,size:int,target_team_id:String,jid:String="")->Dictionary:
	if jid.is_empty() and Locks.enabled(game):return Locks.request(game,actor,"team_apply",{"size":size,"target_team_id":target_team_id})
	if not jid.is_empty() and not Locks.authorized_action(game,_actor_id(actor),jid,"team_apply",{"size":size,"target_team_id":target_team_id}):return _bad("Действие команды не подтверждено.")
	if not size in MODES:return _bad("Неверный формат.")
	var d=ensure_data(game);var free=_free_reason(game,d,actor,size,jid)
	if not free.is_empty():return _bad(free)
	var t=_team(d,size,target_team_id)
	if not t.is_empty() and Locks.occupied(game,Locks.team_key(str(t["id"])),jid):return _bad("Другая операция команды ещё выполняется.")
	if t.is_empty():return _bad("Команда не найдена.")
	var reason=_recruit_reason(game,d,t,actor,{},jid)
	if not reason.is_empty():return _bad(reason)
	var captain:Dictionary=game.get_actor(str(t["captain_id"]))
	if not Locks.enabled(game) and jid.is_empty() and _actor_id(captain)!="player" and _online(game,captain):return _add(game,d,t,actor)
	for request in t["applications"]:
		if str(request.get("actor_id",""))==_actor_id(actor):return _bad("Заявка уже отправлена.")
	if t["applications"].size()>=20:return _bad("Очередь заявок заполнена.")
	t["applications"].append({"actor_id":_actor_id(actor),"nick":_nick(actor),"time":_now(game)})
	return _ok({"team_id":t["id"],"pending":true,"player_group_changed":"player" in t["members"]})
static func decide_application(game,actor:Dictionary,size:int,target_id:String,accept:bool,jid:String="")->Dictionary:
	if jid.is_empty() and Locks.enabled(game):return Locks.request(game,actor,"team_decide_application",{"size":size,"target_id":target_id,"accept":accept})
	if not jid.is_empty() and not Locks.authorized_action(game,_actor_id(actor),jid,"team_decide_application",{"size":size,"target_id":target_id,"accept":accept}):return _bad("Действие команды не подтверждено.")
	if not size in MODES:return _bad("Неверный формат.")
	var d=ensure_data(game);var t=_team_of(d,size,_actor_id(actor))
	if not t.is_empty() and Locks.occupied(game,Locks.team_key(str(t["id"])),jid):return _bad("Другая операция команды ещё выполняется.")
	if not _leader(t,actor) or not _online(game,actor,jid) or _locked(t):return _bad("Решение доступно капитану вне боя.")
	for i in range(t["applications"].size()):
		if str(t["applications"][i].get("actor_id",""))!=target_id:continue
		if not accept:t["applications"].remove_at(i);return _ok({"player_group_changed":target_id=="player" or "player" in t["members"]})
		var a:Dictionary=game.get_actor(target_id)
		var reason=_recruit_reason(game,d,t,a,{},jid)
		if not reason.is_empty():return _bad(reason)
		return _add(game,d,t,a)
	return _bad("Заявка не найдена.")
static func _archive(game,d:Dictionary,t:Dictionary)->void:
	var size:int=int(t["size"])
	t["former_members"]=t["members"].duplicate()
	for id in t["members"]:
		_member_map(d,size).erase(id);d["cooldowns"][_mode(size)][id]=_now(game)+(15.0 if size==2 else 240.0)
	t["members"]=[];t["member_stats"]={};t["captain_id"]="";t["active"]=false;t["applications"]=[];t["disbanded_at"]=_now(game)
	_invalidate(game,t);_log(game,t,"Команда закрыта; её реальные матчи сохранены.")
static func _depart(game,d:Dictionary,t:Dictionary,id:String,voluntary:bool)->Dictionary:
	if _locked(t) or not id in t["members"]:return _bad("Состав заблокирован или участник не найден.")
	var size:int=int(t["size"]);var player_changed:bool="player" in t["members"] or (t["members"].size()==1 and _player_has_request(t))
	t["members"].erase(id);t["member_stats"].erase(id);_member_map(d,size).erase(id)
	d["cooldowns"][_mode(size)][id]=_now(game)+(15.0 if size==2 else 240.0)
	var stats=_record(d,size,id);stats["departures"]=int(stats["departures"])+1
	t["last_departure_at"]=_now(game);_invalidate(game,t)
	_log(game,t,"%s покинул «%s»%s." % [_nick(game.get_actor(id)),t["name"],"" if voluntary else " после повторяющихся разногласий"])
	if t["members"].is_empty():_archive(game,d,t)
	elif str(t["captain_id"])==id:
		t["captain_id"]=t["members"][0]
		for member_id in t["members"]:
			if str(member_id)!="player":t["captain_id"]=member_id;break
	return _ok({"team_id":t["id"],"player_group_changed":player_changed})
static func leave(game,actor:Dictionary,size:int,jid:String="")->Dictionary:
	if jid.is_empty() and Locks.enabled(game):return Locks.request(game,actor,"team_leave",{"size":size})
	if not jid.is_empty() and not Locks.authorized_action(game,_actor_id(actor),jid,"team_leave",{"size":size}):return _bad("Действие команды не подтверждено.")
	if not size in MODES:return _bad("Неверный формат.")
	var d=ensure_data(game);var t=_team_of(d,size,_actor_id(actor))
	if not t.is_empty() and Locks.occupied(game,Locks.team_key(str(t["id"])),jid):return _bad("Другая операция команды ещё выполняется.")
	if t.is_empty() or not _online(game,actor,jid):return _bad("Нет доступной команды.")
	var dispute:Dictionary=_loot_evidence(game,t,_actor_id(actor))
	var member:Dictionary=t["member_stats"].get(_actor_id(actor),{})
	var conflict:bool=_actor_id(actor)!="player" and float(dispute["grievance"])>=0.60 and float(member.get("frustration",0.0))>=0.50
	return _depart(game,d,t,_actor_id(actor),not conflict)
static func disband(game,actor:Dictionary,size:int,jid:String="")->Dictionary:
	if jid.is_empty() and Locks.enabled(game):return Locks.request(game,actor,"team_disband",{"size":size})
	if not jid.is_empty() and not Locks.authorized_action(game,_actor_id(actor),jid,"team_disband",{"size":size}):return _bad("Действие команды не подтверждено.")
	if not size in MODES:return _bad("Неверный формат.")
	var d=ensure_data(game);var t=_team_of(d,size,_actor_id(actor))
	if not t.is_empty() and Locks.occupied(game,Locks.team_key(str(t["id"])),jid):return _bad("Другая операция команды ещё выполняется.")
	if not _leader(t,actor) or not _online(game,actor,jid) or _locked(t):return _bad("Закрыть команду может капитан вне боя.")
	var player_changed:bool="player" in t["members"] or _player_has_request(t)
	_archive(game,d,t);return _ok({"player_group_changed":player_changed})

# Exact read-only draft for the UI; no consent, session, reservation or
# schedule mutation. A captain can propose a new actual intersection.
static func schedule_preview(game,actor:Dictionary,size:int,start_hour:int,end_hour:int)->Dictionary:
	var out:Dictionary={"ok":false,"reason":"","proposal":{}}
	if not size in MODES or not _hour_ok(start_hour,end_hour):
		out["reason"]="Укажите окно 1–6 часов; часы от 0 до 23.";return out
	var data:Variant=game.get("team_arena_data")
	if not data is Dictionary or data.is_empty():
		out["reason"]="Нет доступной команды.";return out
	var t:Dictionary=_team_of(data,size,_actor_id(actor))
	if t.is_empty() or _locked(t) or Locks.occupied(game,Locks.team_key(str(t.get("id","")))) or not _online(game,actor):
		out["reason"]="Согласование доступно участникам вне боя.";return out
	var old:Dictionary=_effective_schedule(game,t)
	var same:bool=not old.is_empty() and int(old["start_hour"])==start_hour and int(old["end_hour"])==end_hour
	if not same and not _leader(t,actor):
		out["reason"]="Капитан предлагает новое время; участники подтверждают его.";return out
	var proposal:Dictionary=old if same else _window(_common(game,t["members"]),start_hour,end_hour)
	if proposal.is_empty():
		out["reason"]="В этом интервале нет общего игрового окна.";return out
	out["ok"]=true;out["proposal"]=proposal.duplicate(true)
	return out

static func schedule(game,actor:Dictionary,size:int,start_hour:int,end_hour:int,jid:String="")->Dictionary:
	if jid.is_empty() and Locks.enabled(game):return Locks.request(game,actor,"team_schedule",{"size":size,"start_hour":start_hour,"end_hour":end_hour})
	if not jid.is_empty() and not Locks.authorized_action(game,_actor_id(actor),jid,"team_schedule",{"size":size,"start_hour":start_hour,"end_hour":end_hour}):return _bad("Действие команды не подтверждено.")
	if not size in MODES or not _hour_ok(start_hour,end_hour):return _bad("Укажите окно 1–6 часов; часы от 0 до 23.")
	var d=ensure_data(game);var t=_team_of(d,size,_actor_id(actor))
	if not t.is_empty() and Locks.occupied(game,Locks.team_key(str(t["id"])),jid):return _bad("Другая операция команды ещё выполняется.")
	if t.is_empty() or _locked(t) or not _online(game,actor,jid):return _bad("Согласование доступно участникам вне боя.")
	_refresh_schedule(game,t)
	var old:Dictionary=t["schedule"]
	var same=not old.is_empty() and int(old["start_hour"])==start_hour and int(old["end_hour"])==end_hour
	if not same:
		if not _leader(t,actor):return _bad("Капитан предлагает новое время; участники подтверждают его.")
		var proposal=_window(_common(game,t["members"]),start_hour,end_hour)
		if proposal.is_empty():return _bad("В этом интервале нет общего игрового окна.")
		_clear_team_rsvps(game,t)
		t["schedule"]=proposal;t["session"]={};t["rsvp"]={}
		_log(game,t,"Предложено игровое окно %02d:00–%02d:00." % [start_hour,end_hour])
	var p:Dictionary=t["schedule"]
	var changed:bool=not same or not _actor_id(actor) in p["approved_by"]
	if not _actor_id(actor) in p["approved_by"]:p["approved_by"].append(_actor_id(actor))
	if jid.is_empty() and not Locks.enabled(game):_approve_npcs(game,t,p)
	else:p["approved"]=_same_roster(p["approved_by"],t["members"])
	return _ok({"schedule":p.duplicate(true),"player_group_changed":changed and "player" in t["members"]})
static func approve_defense(game,actor:Dictionary,size:int,member_ids:Array,formation:Array=[],jid:String="")->Dictionary:
	if jid.is_empty() and Locks.enabled(game):return Locks.request(game,actor,"team_defense",{"size":size,"member_ids":member_ids,"formation":formation})
	if not jid.is_empty() and not Locks.authorized_action(game,_actor_id(actor),jid,"team_defense",{"size":size,"member_ids":member_ids,"formation":formation}):return _bad("Действие команды не подтверждено.")
	if not size in MODES:return _bad("Неверный формат.")
	var d=ensure_data(game);var t=_team_of(d,size,_actor_id(actor))
	if not t.is_empty() and Locks.occupied(game,Locks.team_key(str(t["id"])),jid):return _bad("Другая операция команды ещё выполняется.")
	if t.is_empty() or not _full(t) or _locked(t) or not _online(game,actor,jid):return _bad("Нужен полный состав вне боя.")
	if not _same_roster(member_ids,t["members"]):return _bad("Защита должна состоять ровно из текущих участников без повторов.")
	var preferences:Array=formation.duplicate()
	if preferences.is_empty():
		for id in member_ids:preferences.append(str(game.get_actor(str(id)).get("combat_formation","auto")))
	if preferences.size()!=size:return _bad("Укажите расположение каждого участника.")
	for position in preferences:
		if not position in ["auto","front","back"]:return _bad("Неизвестный ряд защиты.")
	var old:Dictionary=t["defense"]
	var same=not old.is_empty() and old.get("member_ids",[])==member_ids and old.get("formation",[])==preferences
	if not same:
		if not _leader(t,actor):return _bad("Капитан предлагает защиту; участник подтверждает именно этот состав.")
		t["defense"]={"member_ids":member_ids.duplicate(),"formation":preferences,"approved_by":[],"approved":false}
		_log(game,t,"Предложена новая утверждаемая расстановка защиты.")
	var p:Dictionary=t["defense"]
	var changed:bool=not same or not _actor_id(actor) in p["approved_by"]
	if not _actor_id(actor) in p["approved_by"]:p["approved_by"].append(_actor_id(actor))
	if jid.is_empty() and not Locks.enabled(game):_approve_npcs(game,t,p)
	else:p["approved"]=_same_roster(p["approved_by"],t["members"])
	return _ok({"defense":p.duplicate(true),"player_group_changed":changed and "player" in t["members"]})

static func _pair_key(a:String,b:String)->String:return a+"|"+b if a<b else b+"|"+a
static func _pair_reason(game,d:Dictionary,size:int,a:Dictionary,b:Dictionary)->String:
	var entry:Dictionary=d["pairs"][_mode(size)].get(_pair_key(str(a["id"]),str(b["id"])),{})
	var gap:float=3.0 if size==2 else 30.0
	if _now(game)-float(entry.get("time",-1e9))<gap:return "Соперники отдыхают после недавнего матча."
	if int(entry.get("day",-1))==_day(game) and int(entry.get("count",0))>=(4 if size==2 else 2):return "Дневной лимит повторных матчей с этим составом."
	if absi(int(a["rating"])-int(b["rating"]))>650:return "Слишком большая разница командного рейтинга."
	return ""
static func _attack_reason(game,d:Dictionary,t:Dictionary)->String:
	if not _full(t):return "Соберите полный состав."
	if _locked(t):return "Команда уже в бою."
	if Locks.occupied(game,Locks.team_key(str(t["id"]))):return "Команда согласует состав или расписание."
	if float(t["next_match_at"])>_now(game):return "Команда отдыхает."
	if not _schedule_now(game,t):return "Ожидайте согласованного активного игрового окна."
	var roster=_roster(game,t)
	if roster.size()!=int(t["size"]):return "Участник команды не найден."
	for a in roster:
		var reason=_ready_reason(game,d,a)
		if not reason.is_empty():return _nick(a)+": "+reason
		if game.energy_of(a)<ENERGY+_guild_reserved_energy(game,a)+reserved_energy(game,a,str(t["id"])):return _nick(a)+": Энергия сохранена для другой добровольной командной записи."
		var member:Dictionary=t["member_stats"].get(_actor_id(a),{})
		if _actor_id(a)!="player" and float(member.get("frustration",0))>=.25 and _now(game)-float(member.get("last_trust_event",-10000))<45.0:
			var loot=_loot_evidence(game,t,_actor_id(a))
			if int(loot["count"])>=3 and float(loot["grievance"])>=.60:return _nick(a)+": пауза после подтверждённого спора о добыче."
	return ""
static func _target_reason(game,d:Dictionary,left:Dictionary,right:Dictionary,asynchronous:bool)->String:
	if right.is_empty() or str(left["id"])==str(right["id"]) or int(left["size"])!=int(right["size"]):return "Неверная команда соперников."
	if not _full(right) or _locked(right):return "Соперник не собран либо уже в бою."
	if Locks.occupied(game,Locks.team_key(str(right["id"]))):return "Соперник согласует состав."
	if float(right["next_match_at"])>_now(game):return "Соперник отдыхает после матча."
	var reason=_pair_reason(game,d,int(left["size"]),left,right)
	if not reason.is_empty():return reason
	for id in right["members"]:
		if id in left["members"] or not _canonical(game,game.get_actor(str(id))):return "Неверный или повторяющийся участник."
		if asynchronous and _timed(game):
			# A saved approved defense can be simulated while the real owner
			# sleeps/rests. It cannot coexist with an actual active fight or
			# another simultaneous passive defense.
			if not Scheduler.can_passive_defend(game,str(id)):return "Защитник занят несовместимым боем или другой защитой."
			if game.has_method("actor_in_manual_battle") and game.actor_in_manual_battle(str(id)) and not Scheduler.active_busy(game,str(id)):return "Соперник участвует в незавершённом ручном бою."
		elif _busy(game,str(id)):return "Соперник участвует в другом бою."
	if asynchronous:
		if not _approved(right["defense"],right["members"]):return "Защита соперника не утверждена всеми участниками."
		return ""
	return _attack_reason(game,d,right)
static func _strength(game,t:Dictionary)->int:
	var total:int=0
	for a in _roster(game,t):total+=Combat.power(a)
	return total
static func _find_target(game,d:Dictionary,left:Dictionary,asynchronous:bool,allow_player:bool)->Dictionary:
	var size:int=int(left["size"]);var best:Dictionary={};var best_score:float=INF
	var lp:float=maxf(1.0,float(_strength(game,left)))
	for right in _teams(d,size).values():
		if not bool(right.get("active",false)):continue
		if not allow_player and "player" in right["members"] and not asynchronous:continue
		if not _target_reason(game,d,left,right,asynchronous).is_empty():continue
		var cost:float=absf(float(int(left["rating"])-int(right["rating"])))/400.0+absf(log(maxf(1.0,float(_strength(game,right)))/lp))*.65
		if cost<best_score:best_score=cost;best=right
	return best

# Combat receives only current canonical actors copied to avoid altering their
# global preferences. Approved defender order and front/back preference are
# frozen for this battle; actual stats and items are read at reservation time.
static func _lineup(game,t:Dictionary)->Array:
	var defense:Dictionary=t["defense"]
	var approved=_approved(defense,t["members"])
	var ids:Array=defense["member_ids"] if approved else t["members"]
	var out:Array=[]
	for i in range(ids.size()):
		var actual:Dictionary=game.get_actor(str(ids[i]))
		if not _canonical(game,actual):return []
		var copy=actual.duplicate(false) # Combat snapshots stats, visuals and identity synchronously; only the top-level preference is changed.
		if approved:copy["combat_formation"]=defense["formation"][i]
		out.append(copy)
	return out
static func _ids(line:Array)->Array:
	var out:Array=[]
	for a in line:out.append(_actor_id(a))
	return out
static func _initial_ids(units:Array,side:int)->Array:
	var out:Array=[]
	for a in units:
		if int(a.get("side",-1))==side:out.append(str(a.get("id","")))
	return out
static func _plan(game,actor:Dictionary,size:int,target_id:String,asynchronous:bool,manual:bool)->Dictionary:
	if not size in MODES or not _canonical(game,actor):return _bad("Неверный формат или участник.")
	var d=ensure_data(game);var left=_team_of(d,size,_actor_id(actor))
	if left.is_empty():return _bad("Сначала соберите команду.")
	var reason=_attack_reason(game,d,left)
	if not reason.is_empty():return _bad(reason)
	if _actor_id(actor)!="player" and "player" in left["members"]:return _bad("Ожидается решение игрока.")
	if manual and _actor_id(actor)!="player":return _bad("Ручной режим доступен только реальному игроку.")
	var right=_find_target(game,d,left,asynchronous,_actor_id(actor)=="player") if target_id.is_empty() else _team(d,size,target_id)
	if right.is_empty() and target_id.is_empty():return _bad("Нет доступных соперников: дождитесь готового состава или утверждённой защиты.")
	reason=_target_reason(game,d,left,right,asynchronous)
	if not reason.is_empty():return _bad(reason)
	if not asynchronous and _actor_id(actor)!="player" and "player" in right["members"]:return _bad("Игрок должен сам согласовать активный матч.")
	var left_line=_lineup(game,left);var right_line=_lineup(game,right)
	if left_line.size()!=size or right_line.size()!=size:return _bad("Неполный реальный состав.")
	var left_ids=_ids(left_line);var right_ids=_ids(right_line)
	var charged:Array=left_ids.duplicate()
	if not asynchronous:charged.append_array(right_ids)
	for id in charged:
		if game.energy_of(game.get_actor(str(id)))<ENERGY:return _bad("Участник не готов по энергии.")
	var nonce="team_arena:%d:%d" % [size,int(d["match_seq"])+1]
	var ctx={"kind":kind(size),"size":size,"nonce":nonce,"left_team_id":left["id"],"right_team_id":right["id"],"left_ids":left_ids,"right_ids":right_ids,
		"left_revision":left["revision"],"right_revision":right["revision"],"rating_before":[left["rating"],right["rating"]],"actor_id":_actor_id(actor),
		"asynchronous":asynchronous,"charged_ids":charged,"started_at":_now(game),
		"title":"Арена %d×%d · %s — %s" % [size,size,left["name"],right["name"]]}
	return _ok({"context":ctx,"left":left_line,"right":right_line,"charged_ids":charged})

static func _prepare(game,actor:Dictionary,size:int,target_id:String,asynchronous:bool,manual:bool)->Dictionary:
	var plan=_plan(game,actor,size,target_id,asynchronous,manual)
	if not plan["ok"]:return plan
	var d=ensure_data(game);var ctx:Dictionary=plan["context"]
	var left=_team(d,size,str(ctx["left_team_id"]));var right=_team(d,size,str(ctx["right_team_id"]))
	var charged:Array=plan["charged_ids"]
	var rng=_rng(d);var battle_rng=RandomNumberGenerator.new();battle_rng.seed=rng.randi()
	var session=Combat.begin_battle(plan["left"],plan["right"],battle_rng,[_actor_id(actor)] if manual else [],_actor_id(actor)=="player")
	if not bool(session.get("ok",false)):return _bad("Движок отклонил реальный состав.")
	# Legacy immediate compatibility only; timed production uses Scheduler's
	# atomic reserve, never this second charge or inline combat computation.
	var before:Dictionary={}
	for id in charged:
		var a:Dictionary=game.get_actor(str(id))
		before[id]={"energy":a.get("energy",100),"energy_time":a.get("energy_time",0),"had_energy":a.has("energy"),"had_time":a.has("energy_time")}
		if not game._consume_energy(a,"arena"):
			for old_id in before:
				var prior:Dictionary=before[old_id];var old:Dictionary=game.get_actor(str(old_id))
				if prior["had_energy"]:old["energy"]=prior["energy"]
				else:old.erase("energy")
				if prior["had_time"]:old["energy_time"]=prior["energy_time"]
				else:old.erase("energy_time")
			return _bad("Не удалось зарезервировать энергию всех активных участников.")
	_save_rng(d,rng);d["match_seq"]=int(d["match_seq"])+1
	ctx["seed"]=battle_rng.seed;ctx["initial_units"]=session["initial_units"].duplicate(true)
	var nonce:String=ctx["nonce"]
	left["pending_match"]=nonce;right["pending_match"]=nonce;d["pending"][nonce]=ctx.duplicate(true)
	return _ok({"context":ctx,"session":session})

static func prepare_scheduled(game,actor:Dictionary,size:int,target_id:String="",asynchronous:bool=false,manual:bool=false)->Dictionary:
	# Read-only eligibility and exact real lineup. No energy, RNG, rating,
	# receipt or own pending-lock is touched until the canonical scheduler
	# accepts all actual participants together.
	var plan=_plan(game,actor,size,target_id,asynchronous,manual)
	if not plan["ok"]:return plan
	var costs:Dictionary={}
	for id in plan["charged_ids"]:costs[id]=ENERGY
	plan["left"]=plan["left"].map(func(a):return Worker.project_actor(a));plan["right"]=plan["right"].map(func(a):return Worker.project_actor(a))
	plan["costs"]=costs;plan["options"]={"controlled_ids":[_actor_id(actor)] if manual else [],"detailed":_actor_id(actor)=="player","rule":"normal","starting_hp":[],"passive_ids":plan["context"]["right_ids"].duplicate() if asynchronous else []}
	return plan
static func start_scheduled(game,actor:Dictionary,size:int,target_id:String="",asynchronous:bool=false,manual:bool=false)->Dictionary:
	var plan=prepare_scheduled(game,actor,size,target_id,asynchronous,manual)
	if not plan["ok"]:return plan
	var ctx:Dictionary=plan["context"];var d=ensure_data(game)
	var reserved=Scheduler.reserve_combat(game,kind(size),ctx,plan["left"],plan["right"],plan["costs"],plan["options"])
	if not reserved["ok"]:return reserved
	# Same synchronous start transaction as the canonical reservation. All
	# mode-specific locks are published only after energy/busy is confirmed.
	var left=_team(d,size,str(ctx["left_team_id"]));var right=_team(d,size,str(ctx["right_team_id"]))
	if left.is_empty() or right.is_empty() or _locked(left) or _locked(right) or [left["rating"],right["rating"]]!=ctx["rating_before"] or int(left["revision"])!=int(ctx["left_revision"]) or int(right["revision"])!=int(ctx["right_revision"]):
		Scheduler.rollback_start(game,str(reserved["job_id"]));return _bad("Состав изменился до начала боя.")
	var nonce:String=ctx["nonce"];d["match_seq"]=int(d["match_seq"])+1
	left["pending_match"]=nonce;right["pending_match"]=nonce
	d["pending"][nonce]={"scheduled":true,"job_id":reserved["job_id"],"context":ctx.duplicate(true)}
	reserved["scheduled"]=true;reserved["title"]=ctx["title"];return reserved
static func rollback_scheduled_start(game,job_id:String)->bool:
	# Only the same unpublished start transaction can be rolled back on a
	# failed durable Game save. Scheduler restores energy/seed/occupation;
	# the mode owns its nonce and two roster locks.
	var j=Scheduler.job(game,job_id)
	if j.is_empty() or j["status"]!="reserved" or str(j["kind"]) not in [kind(2),kind(5)] or bool(j.get("legacy",false)):return false
	var ctx:Dictionary=j["context"];var size:int=int(ctx["size"]);var nonce:String=ctx["nonce"];var d=ensure_data(game)
	var pending:Dictionary=d["pending"].get(nonce,{})
	if not bool(pending.get("scheduled",false)) or pending.get("job_id")!=job_id or pending.get("context")!=ctx or int(nonce.get_slice(":",2))!=int(d["match_seq"]):return false
	var left=_team(d,size,str(ctx["left_team_id"]));var right=_team(d,size,str(ctx["right_team_id"]))
	if left.is_empty() or right.is_empty() or left["pending_match"]!=nonce or right["pending_match"]!=nonce:return false
	if not Scheduler.rollback_start(game,job_id):return false
	d["pending"].erase(nonce);d["match_seq"]=int(d["match_seq"])-1;left["pending_match"]="";right["pending_match"]=""
	return true
static func run_match(game,actor:Dictionary,size:int,target_id:String="",asynchronous:bool=false)->Dictionary:
	if _timed(game):return start_scheduled(game,actor,size,target_id,asynchronous,false)
	var prepared=_prepare(game,actor,size,target_id,asynchronous,false)
	if not prepared["ok"]:return prepared
	return _settle(game,prepared["context"],prepared["session"])
static func begin_manual(game,actor:Dictionary,size:int,target_id:String="",asynchronous:bool=false)->Dictionary:
	if _timed(game):return start_scheduled(game,actor,size,target_id,asynchronous,true)
	return _prepare(game,actor,size,target_id,asynchronous,true)
static func finish_manual(game,context:Dictionary,result:Dictionary)->Dictionary:
	var pending:Dictionary=game.manual_pending
	if pending.is_empty() or pending.get("context",{})!=context:return _bad("Нет соответствующего реального ручного боя.")
	var session:Dictionary=pending.get("session",{})
	var actual=Combat.battle_result(session)
	if actual.is_empty() or actual!=result:return _bad("Результат не соответствует завершённому бою движка.")
	return _settle(game,context,session)

static func _reward(game,a:Dictionary,won:bool,nonce:String,reward_seed:int=-1)->Dictionary:
	var level:int=int(a.get("level",1))
	var rng=RandomNumberGenerator.new();rng.seed=hash(nonce+":"+_actor_id(a)) if reward_seed<0 else hash(str(reward_seed)+":"+_actor_id(a))
	var reward:Dictionary=Economy.grant_rewards(a,(24+level*5) if won else (5+level),(18+level*3) if won else (4+level),{},rng)
	if won and game.has_method("_new_activity_receipt"):
		var bonus=Economy.grant_activity_crystals(a,_calendar(game),"arena",str(game._new_activity_receipt(a,"arena")))
		if bool(bonus.get("ok",false)):reward["crystals"]=int(bonus.get("crystals",0));reward["activity_crystals"]=int(bonus.get("crystals",0))
	if game.has_method("notify_reward"):game.notify_reward(a,reward)
	return reward
static func _team_outcome(game,d:Dictionary,t:Dictionary,other:Dictionary,ctx:Dictionary,won:bool,delta:int,side:int,forfeit:bool)->void:
	var rating_before:int=int(t["rating"])
	t["rating"]=rating_before+delta;t["matches"]=int(t["matches"])+1
	var key="wins" if won else "losses";t[key]=int(t[key])+1
	var ids:Array=ctx["left_ids"] if side==0 else ctx["right_ids"]
	var opp:Array=ctx["right_ids"] if side==0 else ctx["left_ids"]
	var active:bool=side==0 or not bool(ctx["asynchronous"])
	var row={"receipt":ctx["nonce"],"time":_now(game),"opponent_id":other["id"],"opponent_name":other["name"],"won":won,"rating_before":rating_before,"rating_after":t["rating"],"delta":delta,
		"asynchronous":ctx["asynchronous"],"attacking":side==0,"members":ids.duplicate(),"opponents":opp.duplicate(),"forfeit":forfeit}
	t["history"].append(row)
	while t["history"].size()>HISTORY_LIMIT:t["history"].pop_front()
	t["last_match_at"]=_now(game);t["pending_match"]="";t["next_match_at"]=_now(game)+(3.0 if int(t["size"])==2 else 12.0)
	if active and not forfeit and not t["session"].is_empty():t["session"]["played"]=true
	if active and t.has("rsvp"):
		for id in ids:
			if _rsvp_covers(game,t,str(id),float(ctx["started_at"])):_cancel_rsvp(game,t,str(id))
	# A single loss never damages team confidence; repeated losses with a
	# cooldown cause a specific tactical disagreement rather than random churn.
	if active and not forfeit:
		if won:t["cohesion"]=clampf(float(t["cohesion"])+.045,0,1);t["conflict"]=maxf(0,float(t["conflict"])-.04);t["loss_streak"]=0
		else:
			t["loss_streak"]=int(t["loss_streak"])+1
			if int(t["loss_streak"])>=3 and _now(game)-float(t["last_conflict_at"])>=(60.0 if int(t["size"])==2 else 360.0):
				t["last_conflict_at"]=_now(game);t["conflict"]=clampf(float(t["conflict"])+.14,0,1);t["cohesion"]=maxf(0,float(t["cohesion"])-.025)
				_log(game,t,"После серии реальных поражений команда обсуждает тактику.")
	elif active:
		if not won:t["loss_streak"]=int(t["loss_streak"])+1
	for id in ids:
		var career=_record(d,int(t["size"]),str(id));var member:Dictionary=t["member_stats"][id]
		# Total results (including a real forfeit) are kept separately from 1v1.
		for target in [career,member]:
			target["matches"]=int(target["matches"])+1;target[key]=int(target[key])+1
			if active:target["attended"]=int(target["attended"])+1
		if active:d["actor_next"][id]=_now(game)+(3.0 if int(t["size"])==2 else 12.0)
		if active and not forfeit:
			member["frustration"]=clampf(float(member["frustration"])+(.05 if not won and int(t["loss_streak"])>=3 else (-.06 if won else 0.0)),0,1)
static func _record_shared_journey(game,ctx:Dictionary,result:Dictionary,won:bool)->void:
	if bool(result.get("forfeit",false)):return
	var relation_module:Variant=Relations
	var new_journey_api:bool=relation_module.has_method("initial_levels")
	var starting_levels:Dictionary={}
	if new_journey_api:starting_levels=relation_module.initial_levels(result)
	for side in [0,1]:
		if side==1 and bool(ctx["asynchronous"]):continue # offline defense isn't co-play
		var ids:Array=ctx["left_ids"] if side==0 else ctx["right_ids"]
		var actors:Array=[]
		for id in ids:actors.append(game.get_actor(str(id)))
		var receipt=str(ctx["nonce"])+":"+str(side)
		# Rewards were applied first, so genuine level milestones on this
		# exact combat receipt use real pre-combat levels and post-battle XP.
		if new_journey_api:relation_module.record_party(game,actors,won if side==0 else not won,kind(int(ctx["size"])),receipt,starting_levels)
		else:Relations.record_party(game,actors,won if side==0 else not won,kind(int(ctx["size"])),receipt)
static func _settle(game,context:Dictionary,session:Dictionary)->Dictionary:
	return _settle_result(game,context,Combat.battle_result(session))
static func settle_scheduled(game,packet:Dictionary)->Dictionary:
	# This entry is valid ONLY during the scheduler's exact canonical main
	# settlement callback. Never reconstruct a session from client data.
	var id=str(packet.get("job_id",""));var j=Scheduler.job(game,id)
	if j.is_empty() or j["status"]!="settling" or j["context"]!=packet.get("context",{}) or j["digest"]!=Worker.digest(packet.get("result",{})) or j["reward_seed"]!=packet.get("reward_seed") or j["end_ms"]!=Scheduler.now_ms(game):return _bad("Нет подтверждённого завершения арены.")
	var ctx:Dictionary=j["context"];var size:int=int(ctx.get("size",0))
	if not size in MODES or str(j["kind"])!=kind(size) or j["real_ids"]!=ctx.get("left_ids",[])+ctx.get("right_ids",[]):return _bad("Состав резерва не совпадает с ареной.")
	for aid in j["real_ids"]:
		if int(j["costs"].get(aid,-1))!=(ENERGY if aid in ctx["charged_ids"] else 0):return _bad("Недопустимый резерв энергии арены.")
	if j.has("passive_ids") and not bool(j.get("legacy",false)) and j["passive_ids"]!=(ctx["right_ids"] if bool(ctx["asynchronous"]) else []):return _bad("Неверный пассивный состав защиты.")
	if bool(j.get("legacy",false)):
		# Old manual journal charged energy and reserved its own nonce before
		# migration. It uses exact existing initial_units and ordinary pending.
		return _settle_result(game,ctx,packet["result"].duplicate(true),"",int(j["reward_seed"]))
	return _settle_result(game,ctx,packet["result"].duplicate(true),id,int(j["reward_seed"]))
static func _settle_result(game,context:Dictionary,result:Dictionary,job_id:String="",reward_seed:int=-1)->Dictionary:
	var d=ensure_data(game);var nonce=str(context.get("nonce",""));var size=int(context.get("size",0))
	if not size in MODES or nonce.is_empty():return _bad("Матч уже учтён или отсутствует.")
	var pending:Dictionary=d["pending"].get(nonce,{})
	if job_id.is_empty():
		if pending!=context:return _bad("Матч уже учтён или отсутствует.")
	else:
		if not bool(pending.get("scheduled",false)) or pending.get("job_id")!=job_id or pending.get("context")!=context:return _bad("Нет соответствующего канонического резерва арены.")
	if not bool(result.get("ok",false)) or int(result.get("winner",-1)) not in [0,1]:return _bad("Бой движка ещё не завершён.")
	var left=_team(d,size,str(context["left_team_id"]));var right=_team(d,size,str(context["right_team_id"]))
	if left.is_empty() or right.is_empty() or left["pending_match"]!=nonce or right["pending_match"]!=nonce:return _bad("Блокировка команд нарушена.")
	if int(left["revision"])!=int(context["left_revision"]) or int(right["revision"])!=int(context["right_revision"]):return _bad("Состав команды изменён.")
	if [left["rating"],right["rating"]]!=context["rating_before"]:return _bad("Рейтинг изменён до завершения матча.")
	if not _same_roster(left["members"],context["left_ids"]) or not _same_roster(right["members"],context["right_ids"]):return _bad("Состав матча не совпадает.")
	if (job_id.is_empty() and result["initial_units"]!=context.get("initial_units",[])) or _initial_ids(result["initial_units"],0)!=context["left_ids"] or _initial_ids(result["initial_units"],1)!=context["right_ids"]:return _bad("Исходные реальные бойцы не совпадают.")
	var both:Array=context["left_ids"]+context["right_ids"];var seen:Dictionary={}
	if both.size()!=size*2 or result.get("contributions",{}).size()!=size*2:return _bad("Неполные показатели матча.")
	for i in range(both.size()):
		var id=str(both[i]);var report:Dictionary=result["contributions"].get(id,{})
		if seen.has(id) or not _canonical(game,game.get_actor(id)) or str(report.get("id",""))!=id or int(report.get("index",-1))!=i or int(report.get("side",-1))!=(0 if i<size else 1):return _bad("Неверные реальные участники или статистика.")
		seen[id]=true
	var won:bool=int(result["winner"])==0;var ar:int=int(left["rating"]);var br:int=int(right["rating"])
	var expected:float=1.0/(1.0+pow(10.0,clampf(float(br-ar)/400.0,-16,16)))
	var delta:int=clampi(roundi(32.0*((1.0 if won else 0.0)-expected)),-ar,br)
	var forfeit:bool=bool(result.get("forfeit",false))
	# Commit validation complete: one zero-sum settlement, then actual rewards
	# and ledger entries. No path below accepts external result fields.
	_team_outcome(game,d,left,right,context,won,delta,0,forfeit)
	_team_outcome(game,d,right,left,context,not won,-delta,1,forfeit)
	d["pending"].erase(nonce)
	var key=_pair_key(str(left["id"]),str(right["id"]));var pair:Dictionary=d["pairs"][_mode(size)].get(key,{})
	d["pairs"][_mode(size)][key]={"time":_now(game),"day":_day(game),"count":int(pair.get("count",0))+1 if int(pair.get("day",-1))==_day(game) else 1}
	var rewards:Dictionary={}
	for id in context["charged_ids"]:
		var actor:Dictionary=game.get_actor(str(id))
		rewards[id]=_reward(game,actor,(id in context["left_ids"])==won,nonce,reward_seed) if not forfeit else {"gold":0,"xp":0,"items":[]}
	_record_shared_journey(game,context,result,won)
	result["kind"]=kind(size);result["title"]=context["title"];result["receipt"]=nonce
	result["passive_ids"]=context["right_ids"].duplicate() if bool(context["asynchronous"]) else []
	result["rating_delta"]=delta;result["opponent_rating_delta"]=-delta
	result["rating_before"]=ar;result["rating_after"]=int(left["rating"])
	result["team_arena"]={"size":size,"left_id":left["id"],"right_id":right["id"],"left_name":left["name"],"right_name":right["name"],"asynchronous":context["asynchronous"],
		"left_rating_before":ar,"right_rating_before":br,"left_rating_after":left["rating"],"right_rating_after":right["rating"],"left_delta":delta,"right_delta":-delta}
	result["individual_rewards"]=rewards;result["reward"]=rewards.get(str(context["actor_id"]),{"gold":0,"xp":0,"items":[]})
	result["summary"]="%s: %s (%+d Elo), %s (%+d Elo)." % [context["title"],left["name"],delta,right["name"],-delta]
	if game.has_method("record_battle_stats"):game.record_battle_stats(result,kind(size),nonce)
	if "player" in both and game.has_method("add_event"):game.add_event("Командная арена",result["summary"])
	return result

# Optional shared calendar: real approved windows, not homework or forced
# participation. Candidate view includes conflicts with already reserved guild
# events if the integrated Guild module can expose them.
static func _guild_reserved_energy(game,actor:Dictionary)->int:
	if str(actor.get("guild_id","")).is_empty():return 0
	var guild_module:Variant=Guild
	if guild_module.has_method("reserved_energy"):return maxi(0,int(guild_module.reserved_energy(game,actor)))
	return 0
static func _guild_calendar(game,actor:Dictionary)->Array:
	if str(actor.get("guild_id","")).is_empty():return []
	var guild_module:Variant=Guild
	if guild_module.has_method("upcoming_activities"):
		var rows:Variant=guild_module.upcoming_activities(game,actor,10080)
		if rows is Array:return rows
	return []
static func _team_guild_reservations(game,t:Dictionary,viewer_id:String="",viewer_rows:Array=[])->Array:
	var out:Array=[];var seen:Dictionary={}
	for member in _roster(game,t):
		var id=_actor_id(member);var rows=viewer_rows if id==viewer_id else _guild_calendar(game,member)
		for row in rows:
			if str(row.get("state",""))!="planned":continue
			# Expected NPCs may preserve energy for a near-term plan, while
			# the human's own active reservation remains explicitly voluntary.
			if not bool(row.get("reserved",false)) and (id=="player" or _guild_reserved_energy(game,member)==0):continue
			var key=str(member.get("guild_id",""))+":"+str(row.get("id",""))+":"+str(row.get("time_min",0))
			if seen.has(key):continue
			seen[key]=true;var copy:Dictionary=row.duplicate();copy["reserved"]=true;out.append(copy)
	return out
static func _calendar_rows(game,t:Dictionary,guild_rows:Array)->Array:
	var out:Array=[]
	if t.is_empty():return out
	var proposal:Dictionary=_effective_schedule(game,t)
	if not _approved(proposal,t["members"]):return out
	var current:float=_calendar(game);var base:int=floori(current/30.0)
	var by_day:Dictionary={}
	for n in range(base,base+336):
		if not posmod(n,336) in proposal["slots"]:continue
		var appointment:float=maxf(current,float(n*30))
		var day=floori(appointment/1440.0)
		var conflict:bool=false;var relative:float=_now(game)+appointment-current
		for row in guild_rows:
			if bool(row.get("reserved",false)) and absf(float(row.get("time_min",-1e9))-relative)<15.0:conflict=true;break
		# Prefer an alternative half-hour within the agreed window, without
		# changing consent or treating an optional guild plan as a penalty.
		if by_day.has(day) and (not bool(by_day[day]["conflict"]) or conflict):continue
		by_day[day]={"kind":kind(int(t["size"])),"title":"Совместное игровое окно · "+str(t["name"]),"team_id":t["id"],"time_min":relative,"calendar_min":appointment,"state":"planned","optional":true,"reserved":false,"conflict":conflict}
	var days=by_day.keys();days.sort()
	for day in days:
		out.append(by_day[day])
		if out.size()>=7:break
	return out
# RSVP is a voluntary promise to an actual contiguous approved window, not
# a generated battle, forced login, reserve for every recurring week, or a
# guaranteed result. The absolute calendar slot key survives save/reload.
static func _window_key(t:Dictionary,start_slot:int,end_slot:int)->String:return "%s:window:%d:%d"%[t["id"],start_slot,end_slot]
static func _rsvp_window_rows(game,t:Dictionary,actor_id:String,horizon:float)->Array:
	var out:Array=[]
	if not _full(t) or not actor_id in t["members"]:return out
	var proposal:Dictionary=_effective_schedule(game,t)
	if not _approved(proposal,t["members"]):return out
	var calendar=_calendar(game);var now=_now(game);var current=floori(calendar/30.0)
	var limit=ceili((calendar+clampf(horizon,0.0,1440.0))/30.0)
	var slots:Array=proposal["slots"];var n:int=current-12
	while n<=limit:
		if not posmod(n,336) in slots:n+=1;continue
		# Find entire contiguous actual approved interval, even if it started
		# before now or wraps midnight/week. A proposal is at most six hours.
		if posmod(n-1,336) in slots:n+=1;continue
		var end_slot:int=n+1
		while end_slot<n+12 and posmod(end_slot,336) in slots:end_slot+=1
		var start_calendar:float=float(n*30);var end_calendar:float=float(end_slot*30)
		if end_calendar>calendar and start_calendar<=calendar+clampf(horizon,0.0,1440.0):
			var key=_window_key(t,n,end_slot);var selected:Dictionary=t.get("rsvp",{}).get(actor_id,{})
			var already:bool=str(selected.get("window_key",""))==key
			var row={"id":key,"window_key":key,"kind":kind(int(t["size"])),"team_id":t["id"],"size":t["size"],"title":"Совместное игровое окно · "+str(t["name"]),"time_min":now+maxf(0.0,start_calendar-calendar),"calendar_min":maxf(calendar,start_calendar),"window_start_min":now+start_calendar-calendar,"end_time_min":now+end_calendar-calendar,"end_calendar_min":end_calendar,"start_slot":n,"end_slot":end_slot,"energy_required":ENERGY,"state":"planned","optional":true,"reserved":already,"available":not _locked(t)}
			out.append(row)
		n=end_slot
	return out
static func attendance_windows(game,actor_id:String,horizon_minutes:float=180.0)->Array:
	# Cheap read-only source for World actor decisions. Do not query all
	# guild rosters or score the entire ladder just to inspect own events.
	var data:Variant=game.get("team_arena_data")
	if not data is Dictionary or data.is_empty():return []
	var actor:Dictionary=game.get_actor(actor_id)
	if not _canonical(game,actor):return []
	var rows:Array=[]
	for size in MODES:
		var t=_team_of(data,size,actor_id)
		if not t.is_empty():rows.append_array(_rsvp_window_rows(game,t,actor_id,horizon_minutes))
	rows.sort_custom(func(a,b):
		if float(a["time_min"])!=float(b["time_min"]):return float(a["time_min"])<float(b["time_min"])
		return int(a["size"])<int(b["size"]))
	return rows
static func _rsvp_interval(game,entry:Dictionary)->Array:
	return [_now(game)+float(int(entry["start_slot"])*30)-_calendar(game),_now(game)+float(int(entry["end_slot"])*30)-_calendar(game)]
static func attendance_conflict(game,actor_id:String,start_min:float,end_min:float,except_team_id:String="")->bool:
	var data:Variant=game.get("team_arena_data")
	if not data is Dictionary or data.is_empty() or end_min<=start_min:return false
	for size in MODES:
		var t=_team_of(data,size,actor_id)
		if t.is_empty() or str(t["id"])==except_team_id:continue
		var entry:Dictionary=t.get("rsvp",{}).get(actor_id,{})
		if entry.is_empty() or not _valid_rsvp_span(t,entry,_effective_schedule(game,t).get("slots",[])):continue
		var span=_rsvp_interval(game,entry)
		if float(span[1])<=_now(game):continue
		if maxf(start_min,float(span[0]))<minf(end_min,float(span[1])):return true
	return false
# Shared authoritative RSVP reason for preview, enqueue and settlement.
# Passing pre-read guild rows from view avoids recomputing a full calendar per displayed row.
static func _attendance_reason(game,actor:Dictionary,t:Dictionary,row:Dictionary,guild_rows:Variant=null)->String:
	var id:String=_actor_id(actor)
	if not bool(row.get("available",false)) or _locked(t) or Locks.occupied(game,Locks.team_key(str(t.get("id","")))):return "Команда занята боем или согласованием."
	if bool(row.get("reserved",false)):return ""
	if attendance_conflict(game,id,float(row["window_start_min"]),float(row["end_time_min"]),str(t["id"])):return "Пересекается с добровольной записью другой команды. Сначала снимите прежнюю запись."
	var actual:Array=_guild_calendar(game,actor) if not guild_rows is Array else guild_rows
	for other in actual:
		if str(other.get("state",""))!="planned" or not bool(other.get("reserved",false)):continue
		var at:float=float(other.get("time_min",-1e9))
		if at>=float(row["window_start_min"])-15.0 and at<float(row["end_time_min"])+15.0:return "Уже отмечено пересекающееся событие гильдии: "+str(other.get("title","Гильдия"))
	return ""

static func _attendance_bad(reason:String)->Dictionary:
	return {"ok":false,"error":reason,"reason":reason,"window":{}}

static func attendance_status(game,actor:Dictionary,window_key:String,attend:bool,settling_job_id:String="")->Dictionary:
	if not _canonical(game,actor):return _attendance_bad("Герой не найден.")
	var id:String=_actor_id(actor)
	if not settling_job_id.is_empty():
		var job:Dictionary=Scheduler.job(game,settling_job_id)
		var context:Dictionary={"actor_id":id,"window_key":window_key,"attend":attend}
		if job.get("status")!="settling" or job.get("kind")!="team_attendance" or job.get("real_ids")!=[id] or job.get("context")!=context:return _attendance_bad("Нет подтверждённого завершения отметки участия.")
	elif not _online(game,actor):return _attendance_bad("Герой не в сети или занят; отметка добровольная.")
	var d:Variant=game.get("team_arena_data")
	if not d is Dictionary or d.is_empty():return _attendance_bad("Нет доступной команды.")
	if not attend:
		for size in MODES:
			var team:Dictionary=_team_of(d,size,id)
			if not team.is_empty() and team.get("rsvp",{}).get(id,{}).get("window_key")==window_key:
				return {"ok":true,"error":"","reason":"","window":{"size":size,"team_id":team["id"],"window_key":window_key}}
		return _attendance_bad("Активная запись не найдена.")
	for row in attendance_windows(game,id,1440.0):
		if row["window_key"]!=window_key:continue
		var team:Dictionary=_team(d,int(row["size"]),str(row["team_id"]))
		var reason:String=_attendance_reason(game,actor,team,row)
		if not reason.is_empty():return _attendance_bad(reason)
		return {"ok":true,"error":"","reason":"","window":row}
	return _attendance_bad("Это согласованное окно больше недоступно.")

static func set_attendance(game,actor:Dictionary,window_key:String,attend:bool,settling_job_id:String="")->Dictionary:
	if settling_job_id.is_empty() and Locks.enabled(game):return Locks.request(game,actor,"team_attendance",{"window_key":window_key,"attend":attend})
	var status:Dictionary=attendance_status(game,actor,window_key,attend,settling_job_id)
	if not status["ok"]:return _bad(str(status["reason"]))
	var chosen:Dictionary=status["window"]
	var id:String=_actor_id(actor);var d:Dictionary=ensure_data(game)
	var team:Dictionary=_team(d,int(chosen["size"]),str(chosen["team_id"]))
	if not attend:
		_cancel_rsvp(game,team,id)
		_log(game,team,"%s снял добровольную запись на матч без штрафа."%_nick(actor))
		return _ok({"message":"Запись снята без штрафа.","player_group_changed":"player" in team["members"]})
	if bool(chosen["reserved"]):return _ok({"message":"Участие уже записано.","window":chosen})
	# One exact voluntarily selected window per format; replacing before it
	# starts clears old attendance evidence and only its temporary override.
	if not team.has("rsvp"):team["rsvp"]={}
	_cancel_rsvp(game,team,id)
	team["rsvp"][id]={"window_key":window_key,"start_slot":int(chosen["start_slot"]),"end_slot":int(chosen["end_slot"]),"reserved_at":_now(game)}
	_log(game,team,"%s добровольно отметил участие в согласованном игровом окне."%_nick(actor))
	chosen["reserved"]=true
	return _ok({"message":"Добровольное участие записано.","window":chosen,"player_group_changed":"player" in team["members"]})
static func reserved_energy(game,actor:Dictionary,except_team_id:String="")->int:
	var data:Variant=game.get("team_arena_data")
	if not data is Dictionary or data.is_empty() or not _canonical(game,actor):return 0
	var id=_actor_id(actor);var held:int=0;var now=_now(game)
	for size in MODES:
		var t=_team_of(data,size,id)
		if t.is_empty() or str(t["id"])==except_team_id:continue
		var entry:Dictionary=t.get("rsvp",{}).get(id,{})
		if entry.is_empty() or not _valid_rsvp_span(t,entry,_effective_schedule(game,t).get("slots",[])):continue
		var span=_rsvp_interval(game,entry)
		if float(span[1])>now and float(span[0])-now<=15.0:held+=ENERGY
	return held
static func _clear_rsvp_evidence(t:Dictionary,id:String)->void:
	var session:Dictionary=t.get("session",{})
	if session.has("possible_absences"):session["possible_absences"].erase(id)
	if session.has("rsvp_evidence"):session["rsvp_evidence"].erase(id)
static func _rsvp_covers(game,t:Dictionary,id:String,at:float) ->bool:
	var entry:Dictionary=t.get("rsvp",{}).get(id,{})
	if entry.is_empty() or not _valid_rsvp_span(t,entry,_effective_schedule(game,t).get("slots",[])):return false
	var span=_rsvp_interval(game,entry)
	return float(span[0])<=at and at<float(span[1])
static func _prune_rsvp(game,t:Dictionary)->void:
	if _locked(t) or not t.has("rsvp"):return
	for id in t["rsvp"].keys():
		var entry:Dictionary=t["rsvp"][id];var span=_rsvp_interval(game,entry)
		if not id in t["members"] or float(span[1])<=_now(game):_cancel_rsvp(game,t,str(id))
static func _member_row(game,d:Dictionary,size:int,t:Dictionary,a:Dictionary)->Dictionary:
	var id=_actor_id(a);var reason=_ready_reason(game,d,a);var s:Dictionary=t.get("member_stats",{}).get(id,{})
	return {"id":id,"nick":_nick(a),"class_id":str(a.get("class_id","")),"role":Party.role(a),"level":int(a.get("level",1)),"gear_score":Economy.gear_score(a),"power":Combat.power(a),
		"online":_online(game,a),"energy":game.energy_of(a),"ready":reason.is_empty(),"reason":reason,"joined_at":s.get("joined_at",0),"attended":s.get("attended",0),"missed":s.get("missed",0),
		"merit":_merit(game,d,size,a),"reliability":_reliability(d,size,a)}
static func view(game,actor:Dictionary,size:int)->Dictionary:
	if not size in MODES or not _canonical(game,actor):return _bad("Неверный формат или герой.")
	var d=ensure_data(game);var t=_team_of(d,size,_actor_id(actor));var members:Array=[];var candidates:Array=[];var teams:Array=[]
	var guild_rows=_guild_calendar(game,actor)
	var reservations=_team_guild_reservations(game,t,_actor_id(actor),guild_rows)
	var attendance=_rsvp_window_rows(game,t,_actor_id(actor),1440.0) if not t.is_empty() else []
	for row in attendance:
		var reason:String="Герой не в сети или занят; отметка добровольная." if not _online(game,actor) else _attendance_reason(game,actor,t,row,guild_rows)
		row["available"]=reason.is_empty()
		row["can_reserve"]=reason.is_empty()
		row["can_cancel"]=bool(row.get("reserved",false)) and _online(game,actor)
		row["reason"]=reason
	for a in _roster(game,t):members.append(_member_row(game,d,size,t,a))
	if _leader(t,actor) and not _full(t) and not _locked(t):
		var score_context=_score_context(game,t,{})
		for a in game.npcs:
			if not _team_of(d,size,_actor_id(a)).is_empty() or not _online(game,a):continue
			var score=_score(game,d,t,a,score_context);var reason=_recruit_reason(game,d,t,a,score)
			var row=_member_row(game,d,size,t,a);row.merge(score,true)
			row["eligible"]=reason.is_empty();row["reason"]=reason;candidates.append(row)
		candidates.sort_custom(func(a,b):
			if a["eligible"]!=b["eligible"]:return bool(a["eligible"])
			if not is_equal_approx(float(a["score"]),float(b["score"])):return float(a["score"])>float(b["score"])
			return str(a["id"])<str(b["id"]))
		candidates=candidates.slice(0,mini(25,candidates.size()))
	for other in _teams(d,size).values():
		if not bool(other.get("active",false)):continue
		var ready_count=0
		for a in _roster(game,other):
			if _ready_reason(game,d,a).is_empty():ready_count+=1
		var active_reason="Сначала соберите команду." if t.is_empty() else _target_reason(game,d,t,other,false)
		var async_reason="Сначала соберите команду." if t.is_empty() else _target_reason(game,d,t,other,true)
		var apply_reason="Вы уже в команде." if not t.is_empty() else _free_reason(game,d,actor,size)
		if apply_reason.is_empty():apply_reason=_recruit_reason(game,d,other,actor)
		teams.append({"id":other["id"],"name":other["name"],"size":size,"captain_id":other["captain_id"],"rating":other["rating"],"wins":other["wins"],"losses":other["losses"],
			"members_count":other["members"].size(),"members":other["members"].duplicate(),"active":true,"defense_approved":_approved(other["defense"],other["members"]),
			"schedule_approved":_approved(_effective_schedule(game,other),other["members"]),"ready_count":ready_count,"attackable":async_reason.is_empty(),"matchable":active_reason.is_empty(),
			"active_reason":active_reason,"async_reason":async_reason,"can_apply":apply_reason.is_empty(),"apply_reason":apply_reason})
	teams.sort_custom(func(a,b):
		if int(a["rating"])!=int(b["rating"]):return int(a["rating"])>int(b["rating"])
		if int(a["wins"])!=int(b["wins"]):return int(a["wins"])>int(b["wins"])
		return str(a["id"])<str(b["id"]))
	var standings=teams.duplicate(true)
	var match_reason="Сначала соберите команду." if t.is_empty() else _attack_reason(game,d,t)
	var async_reason=match_reason
	var alternatives=teams.any(func(a):return bool(a["matchable"]))
	var defenses=teams.any(func(a):return bool(a["attackable"]))
	if match_reason.is_empty() and not alternatives:match_reason="Нет собравшихся соперников."
	if async_reason.is_empty() and not defenses:async_reason="Нет доступной утверждённой защиты."
	var editable=not t.is_empty() and not _locked(t) and _online(game,actor)
	var captain=editable and _leader(t,actor)
	# Preview the same real preference passed to Combat, not an independent
	# guess about actual rows (which also depend on composition and stats).
	var personal_formation=str(actor.get("combat_formation","auto"))
	var effective_formation=personal_formation
	var agreed_formation=not t.is_empty() and _approved(t["defense"],t["members"])
	if agreed_formation:
		for member in _lineup(game,t):
			if _actor_id(member)==_actor_id(actor):effective_formation=str(member.get("combat_formation","auto"));break
	var team_view:Dictionary=t.duplicate(true)
	if not team_view.is_empty():
		team_view["schedule"]=_effective_schedule(game,t).duplicate(true)
		for id in team_view.get("rsvp",{}).keys():
			if not _valid_rsvp_span(t,team_view["rsvp"][id],team_view["schedule"].get("slots",[])):team_view["rsvp"].erase(id)
	return _ok({"size":size,"formation_preference":{"personal":personal_formation,"effective":effective_formation,"agreed":agreed_formation},"team":team_view,"members":members,"candidates":candidates,"teams":teams,"rivals":teams.duplicate(true),"standings":standings,
		"history":t.get("history",[]).duplicate(true),"attendance_windows":attendance,"schedule_suggestions":_suggestions(game,t.get("members",[]),reservations),"upcoming":_calendar_rows(game,t,reservations),"guild_upcoming":guild_rows,
		"can_create":_free_reason(game,d,actor,size).is_empty(),"can_recruit":captain and not _full(t),"can_leave":editable,"can_disband":captain,"can_schedule":editable,
		"can_approve_defense":editable and _full(t),"can_match":match_reason.is_empty(),"can_async":async_reason.is_empty(),"match_reason":match_reason,"async_reason":async_reason,
		"cooldown_until":d["cooldowns"][_mode(size)].get(_actor_id(actor),0),"energy_cost":ENERGY})

# Autonomous life of real NPC teams. Each tick is bounded and uses a separate
# persisted RNG so adding this feature never reseeds the historical world RNG.
static func _npc_pool(game,d:Dictionary,size:int)->Array:
	var list:Array=[]
	var membership=_member_map(d,size);var cool:Dictionary=d["cooldowns"][_mode(size)]
	for a in game.npcs:
		var id=_actor_id(a)
		if id.is_empty() or membership.has(id) or float(cool.get(id,0))>_now(game) or not bool(a.get("online",false)):continue
		if _online(game,a):list.append(a)
	return list
static func _sample(game,d:Dictionary,t:Dictionary,pool:Array,rng:RandomNumberGenerator,cache:Dictionary)->Dictionary:
	if pool.is_empty():return {}
	var ids:Dictionary={};var candidates:Array=[]
	var captain:Dictionary=game.get_actor(str(t["captain_id"]))
	# Existing friends and collaborators get a fair opportunity before an
	# unbiased sample; a newcomer can qualify without knowing anyone.
	var known:Dictionary=captain.get("relations",{})
	var count:int=0
	for a in pool:
		if known.has(_actor_id(a)):
			ids[_actor_id(a)]=true;candidates.append(a);count+=1
			if count>=12:break
	for i in range(mini(30,pool.size())):
		var a:Dictionary=pool[rng.randi_range(0,pool.size()-1)]
		if not ids.has(_actor_id(a)):ids[_actor_id(a)]=true;candidates.append(a)
	var best:Dictionary={};var high:float=-INF;var context=_score_context(game,t,cache)
	for a in candidates:
		if _actor_id(a) in t["members"]:continue
		var score=_score(game,d,t,a,context)
		if not _recruit_reason(game,d,t,a,score).is_empty():continue
		if float(score["score"])>high:best=a;high=float(score["score"])
	return best
static func _auto_propose(game,d:Dictionary,t:Dictionary)->void:
	if not _full(t) or _locked(t) or Locks.occupied(game,Locks.team_key(str(t["id"]))):return
	var captain:Dictionary=game.get_actor(str(t["captain_id"]))
	if Locks.enabled(game):
		var size:int=t["size"]
		if _actor_id(captain)!="player" and _online(game,captain):
			if t["schedule"].is_empty():
				var suggested=_suggestions(game,t["members"],_team_guild_reservations(game,t))
				if not suggested.is_empty():
					schedule(game,captain,size,int(suggested[0]["start_hour"]),int(suggested[0]["end_hour"]));return
			if t["defense"].is_empty():
				approve_defense(game,captain,size,t["members"].duplicate(),[]);return
		for id in t["members"]:
			if str(id)=="player":continue
			var a:Dictionary=game.get_actor(str(id))
			if not _online(game,a):continue
			var p:Dictionary=t["schedule"]
			if not p.is_empty() and not id in p["approved_by"]:
				schedule(game,a,size,int(p["start_hour"]),int(p["end_hour"]));return
			p=t["defense"]
			if not p.is_empty() and not id in p["approved_by"]:
				approve_defense(game,a,size,p["member_ids"].duplicate(),p["formation"].duplicate());return
		return
	if _actor_id(captain)!="player" and _online(game,captain):
		if t["schedule"].is_empty():
			var suggested=_suggestions(game,t["members"],_team_guild_reservations(game,t))
			if not suggested.is_empty():
				var p:Dictionary=suggested[0]
				p["approved_by"]=[_actor_id(captain)];t["schedule"]=p
				_log(game,t,"NPC-капитан предложил общий необязательный сеанс %02d:00–%02d:00." % [p["start_hour"],p["end_hour"]])
		if t["defense"].is_empty():
			var formation:Array=[]
			for id in t["members"]:
				var a:Dictionary=game.get_actor(str(id))
				var f=str(a.get("combat_formation","auto"))
				formation.append(f if f in ["auto","front","back"] else "auto")
			t["defense"]={"member_ids":t["members"].duplicate(),"formation":formation,"approved_by":[_actor_id(captain)],"approved":false}
			_log(game,t,"NPC-капитан предложил реальный состав защиты.")
	_approve_npcs(game,t,t["schedule"]);_approve_npcs(game,t,t["defense"])
static func _review_requests(game,d:Dictionary,t:Dictionary)->void:
	var captain:Dictionary=game.get_actor(str(t["captain_id"]))
	if _actor_id(captain)=="player" or not _online(game,captain) or _full(t) or _locked(t) or Locks.occupied(game,Locks.team_key(str(t["id"]))):return
	for i in range(t["applications"].size()-1,-1,-1):
		var entry:Dictionary=t["applications"][i]
		var a:Dictionary=game.get_actor(str(entry["actor_id"]))
		if a.is_empty() or _now(game)-float(entry["time"])>2880 or not _team_of(d,int(t["size"]),str(entry["actor_id"])).is_empty():
			t["applications"].remove_at(i);continue
		if not _online(game,a):continue
		var accept=_recruit_reason(game,d,t,a).is_empty()
		if Locks.enabled(game):decide_application(game,captain,int(t["size"]),_actor_id(a),accept);return
		if accept:_add(game,d,t,a);return
		t["applications"].remove_at(i)
		_log(game,t,"Капитан отклонил заявку %s по текущим требованиям состава." % _nick(a))
static func _average_trust(game,t:Dictionary,id:String)->float:
	var a:Dictionary=game.get_actor(id);var total:float=0;var count:int=0
	for other_id in t["members"]:
		if str(other_id)==id:continue
		var b:Dictionary=game.get_actor(str(other_id))
		if b.is_empty():continue
		total+=Relations.friendship(a,b);count+=1
	return total/maxi(1,count)

# Absence is an observation of an optional scheduled window, not a daily
# chore. We do not penalize a human for being offline, catching up, resting
# or missing one window. NPC serious repeated absences only count if their
# actual schedule supported the slot and the majority actually assembled.
static func _finish_window(game,d:Dictionary,t:Dictionary)->void:
	var event:Dictionary=t.get("session",{})
	if event.is_empty():return
	if not bool(event.get("played",false)) and float(event.get("quorum_minutes",0))>=15.0:
		var repeat=false;var actual_miss=false
		for id in event.get("possible_absences",{}):
			if str(id)=="player" or event.get("seen",{}).has(id) or not id in t["members"]:continue
			if int(event["possible_absences"][id])<3:continue
			var actual:Dictionary=t.get("rsvp",{}).get(id,{})
			if actual.is_empty() or event.get("rsvp_evidence",{}).get(id)!=actual.get("window_key"):continue
			var member:Dictionary=t["member_stats"][id];var career=_record(d,int(t["size"]),str(id))
			member["missed"]=int(member["missed"])+1;career["missed"]=int(career["missed"])+1;actual_miss=true
			if int(member["missed"])>=3:
				repeat=true;member["frustration"]=clampf(float(member["frustration"])+.07,0,1)
		if actual_miss:
			t["missed_sessions"]=int(t["missed_sessions"])+1
			_log(game,t,"Участник пропустил один добровольно отмеченный сеанс после сбора большинства.")
		if repeat and _now(game)-float(t["last_conflict_at"])>=360.0:
			t["conflict"]=clampf(float(t["conflict"])+.10,0,1);t["last_conflict_at"]=_now(game)
			_log(game,t,"Повторяющиеся реальные пропуски вызвали обсуждение расписания.")
	t["session"]={}
static func _attendance(game,d:Dictionary,t:Dictionary)->void:
	if int(t["size"])!=5 or not _full(t) or not _approved(t["schedule"],t["members"]):return
	# Let the canonical match finish before deciding whether the window was
	# played. Never mark real present fighters absent because their job has
	# not yet settled; expired RSVP energy is already ignored by its span.
	if _locked(t):return
	if not _schedule_now(game,t):_finish_window(game,d,t);return
	var start:int=int(t["schedule"]["start_hour"])
	var key=floori((_calendar(game)-float(start*60))/1440.0)
	var e:Dictionary=t["session"]
	if e.is_empty() or int(e.get("key",-1))!=key:
		_finish_window(game,d,t)
		t["session"]={"key":key,"quorum_minutes":0.0,"seen":{},"possible_absences":{},"rsvp_evidence":{},"played":false};e=t["session"]
	if _locked(t):return
	if "player" in t["members"] and not _online(game,game.player):return
	var present:int=0
	for id in t["members"]:
		var a:Dictionary=game.get_actor(str(id))
		if _online(game,a):e["seen"][id]=true;present+=1
	if present<int(t["size"])-1:return
	e["quorum_minutes"]=float(e["quorum_minutes"])+TICK_MIN
	for id in t["members"]:
		if str(id)=="player" or e["seen"].has(id) or not _rsvp_covers(game,t,str(id),_now(game)):continue
		var a:Dictionary=game.get_actor(str(id))
		if a.is_empty() or _busy(game,str(id)) or float(a.get("break_until",0))>_now(game):continue
		if _availability(a)[posmod(floori(_calendar(game)/30.0),336)]>0:
			if not e.has("rsvp_evidence"):e["rsvp_evidence"]={}
			var actual_key:String=t["rsvp"][id]["window_key"]
			if e["rsvp_evidence"].get(id)!=actual_key:
				e["possible_absences"][id]=0;e["rsvp_evidence"][id]=actual_key
			e["possible_absences"][id]=int(e["possible_absences"].get(id,0))+1

# Reflect already-existing relationship facts, including guild loot conflicts.
# We never manufacture personal trust or rivalries in a parallel system.
static func _loot_evidence(game,t:Dictionary,id:String)->Dictionary:
	var a:Dictionary=game.get_actor(id)
	var best:Dictionary={"count":0,"grievance":0.0,"kind":"","against":""}
	for other in t["members"]:
		if str(other)==id:continue
		var peer:Dictionary=game.get_actor(str(other))
		var evidence:Dictionary=Relations.repeated_grievance(a,peer)
		if float(evidence["severity"])>float(best["grievance"]):
			best={"count":evidence["count"],"grievance":evidence["severity"],"kind":evidence["kind"],"against":str(other)}
	return best
static func _relationship_willingness(game,t:Dictionary)->void:
	if t["members"].size()<2 or _locked(t):return
	for id in t["members"]:
		var member:Dictionary=t["member_stats"][id]
		var evidence=_loot_evidence(game,t,str(id))
		var count:int=int(evidence["count"]);var grievance:float=float(evidence["grievance"])
		var legacy_count:int=int(member.get("loot_count_seen",0));var legacy_grievance:float=float(member.get("loot_grievance_seen",0.0))
		if not member.has("dispute_seen"):
			member["dispute_seen"]={}
			# Old v4 aggregated observations cannot be re-attributed precisely.
			# Conservatively seed the currently strongest real ledger, not a
			# fresh manufactured dispute for previously observed consequences.
			if not str(evidence["against"]).is_empty() and legacy_count>0:
				member["dispute_seen"][str(evidence["against"])+"|"+str(evidence["kind"])]={"count":legacy_count,"severity":legacy_grievance}
		var seen:Dictionary=member["dispute_seen"]
		var key:String=str(evidence["against"])+"|"+str(evidence["kind"])
		if not str(evidence["against"]).is_empty():
			var prior:Dictionary=seen.get(key,{"count":0,"severity":0.0})
			if count>int(prior["count"]) and count>=3 and grievance>=.60 and _now(game)-float(member.get("last_trust_event",-10000))>=360.0:
				seen[key]={"count":count,"severity":grievance};member["last_trust_event"]=_now(game)
				member["frustration"]=clampf(float(member["frustration"])+.25,0,1)
				if _now(game)-float(t["last_conflict_at"])>=360.0:
					t["conflict"]=clampf(float(t["conflict"])+.24,0,1);t["last_conflict_at"]=_now(game)
					_log(game,t,"Повторяющийся подтверждённый спор о казне повлиял на готовность играть вместе." if evidence["kind"]=="treasury" else "Повторяющийся подтверждённый конфликт о добыче повлиял на готовность играть вместе.")
		# Recovery is credited once per observed directional dispute, even
		# when another manager's unresolved ledger is now the strongest.
		for recorded_key in seen.keys():
			var other_id:String=str(recorded_key).get_slice("|",0);var category:String=str(recorded_key).get_slice("|",1)
			var ab:Dictionary=game.get_actor(str(id)).get("relations",{}).get(other_id,{})
			var actual:float=clampf(float(ab.get(category+"_grievance",0.0)),0.0,1.0)
			# An evicted and newly recreated acquaintance is not a recorded
			# reconciliation. Require the same directional accumulated ledger.
			if ab.has(category+"_grievance") and int(ab.get(category+"_unfair_count",0))>=int(seen[recorded_key]["count"]) and actual<float(seen[recorded_key]["severity"])-.15:
				seen[recorded_key]["severity"]=actual;member["frustration"]=maxf(0,float(member["frustration"])-.15)
				t["conflict"]=maxf(0,float(t["conflict"])-.08)
				_log(game,t,"Тяжесть подтверждённого спора в составе уменьшилась.")
		var current=_average_trust(game,t,str(id));var previous:float=float(member.get("last_trust",-1.0))
		if previous<0.0:member["last_trust"]=current;continue
		if current<previous-.12 and _now(game)-float(member.get("last_trust_event",-10000))>=360.0:
			member["last_trust"]=current;member["last_trust_event"]=_now(game);member["trust_drops"]=int(member.get("trust_drops",0))+1
			if int(member["trust_drops"])>=2:
				member["frustration"]=clampf(float(member["frustration"])+.15,0,1)
				if _now(game)-float(t["last_conflict_at"])>=360.0:
					t["conflict"]=clampf(float(t["conflict"])+.12,0,1);t["last_conflict_at"]=_now(game)
					_log(game,t,"Повторяющееся падение доверия между реальными участниками осложнило совместную игру.")
		elif current>previous+.08:
			member["last_trust"]=current;member["frustration"]=maxf(0,float(member["frustration"])-.10)
			t["conflict"]=maxf(0,float(t["conflict"])-.04)
			_log(game,t,"Участники восстановили доверие после реальных совместных событий.")
		# Preserve a high-water observation so several small real declines can
		# accumulate into a later meaningful change.
static func _rare_exit(game,d:Dictionary,t:Dictionary,rng:RandomNumberGenerator)->void:
	if _locked(t) or t["members"].size()<2 or Locks.occupied(game,Locks.team_key(str(t["id"]))):return
	if float(t["conflict"])<.65 or _day(game)==int(t["last_departure_day"]):return
	t["last_departure_day"]=_day(game)
	if _now(game)-float(t["last_departure_at"])<1440.0:return
	for id in t["members"].duplicate():
		if str(id)=="player":continue # human decides whether to leave
		if str(id)==str(t["captain_id"]) and t["members"].size()==2 and "player" in t["members"]:continue
		if Locks.enabled(game) and not _online(game,game.get_actor(str(id))):continue
		var member:Dictionary=t["member_stats"][id]
		if _now(game)-float(member["joined_at"])<4320.0:continue
		var loot=_loot_evidence(game,t,str(id))
		var loot_conflict:bool=int(loot["count"])>=3 and float(loot["grievance"])>=.60
		var evidence=loot_conflict or int(member.get("trust_drops",0))>=2 or int(member.get("missed",0))>=3 or int(t["loss_streak"])>=5
		if not evidence or float(member["frustration"])<.5 or (not loot_conflict and _average_trust(game,t,str(id))>=.35):continue
		if rng.randf()<.12:
			if Locks.enabled(game):leave(game,game.get_actor(str(id)),int(t["size"]))
			else:_depart(game,d,t,str(id),false)
			return

static func tick(game,_minutes:float)->void:
	if game.player.is_empty():return
	var d=ensure_data(game)
	if _now(game)+.001<float(d.get("next_tick",0)):return
	d["next_tick"]=_now(game)+TICK_MIN
	var rng=_rng(d)
	for size in MODES:
		var pool=_npc_pool(game,d,size);var power_cache:Dictionary={}
		var book=_teams(d,size);var active=0;var incomplete:Array=[]
		for t in book.values():
			if not bool(t["active"]):continue
			active+=1
			if Locks.occupied(game,Locks.team_key(str(t["id"]))):continue
			if not _locked(t):_refresh_schedule(game,t)
			_attendance(game,d,t)
			_prune_rsvp(game,t)
			_relationship_willingness(game,t)
			_rare_exit(game,d,t,rng)
			if not bool(t["active"]):continue
			_review_requests(game,d,t)
			if not _full(t) and not _locked(t) and not Locks.occupied(game,Locks.team_key(str(t["id"]))) and str(t["captain_id"])!="player" and _online(game,game.get_actor(str(t["captain_id"]))):
				incomplete.append(t)
			_auto_propose(game,d,t)
		# Limit recruitment work and match rates. Teams persist across sessions;
		# no world-minute regeneration of opponents or forced human groups.
		if not incomplete.is_empty():
			var cursor:int=int(d["recruit_cursor"][_mode(size)])%incomplete.size()
			for i in range(mini(3,incomplete.size())):
				var team:Dictionary=incomplete[(cursor+i)%incomplete.size()]
				var a=_sample(game,d,team,pool,rng,power_cache)
				if not a.is_empty():
					if Locks.enabled(game):
						var captain:Dictionary=game.get_actor(str(team["captain_id"]))
						if recruit(game,captain,size,_actor_id(a)).get("ok",false):pool.erase(a)
					else:_add(game,d,team,a);pool.erase(a);_auto_propose(game,d,team)
			d["recruit_cursor"][_mode(size)]=cursor+3
		# Create only from currently available, otherwise-uncommitted real NPCs.
		# Preferring a recruitable partial team avoids endless empty captaincies.
		var cap:int=200 if size==2 else 120
		var create_limit:int=2 if size==2 else 1
		if incomplete.size()<18:
			for i in range(create_limit):
				if active>=cap or pool.size()<size:break
				var captain:Dictionary=pool[rng.randi_range(0,pool.size()-1)]
				var proposed={"size":size,"members":[_actor_id(captain)],"captain_id":_actor_id(captain),"rating":1000,"active":true,"pending_match":""}
				var recruit=_sample(game,d,proposed,pool,rng,power_cache)
				if recruit.is_empty():continue
				var made=create(game,captain,size,("Дуэт " if size==2 else "Пачка ")+_nick(captain))
				if not made["ok"]:continue
				if bool(made.get("scheduled",false)):
					pool.erase(captain);active+=1;continue
				var team=_team(d,size,str(made["team_id"]));pool.erase(captain);pool.erase(recruit)
				_add(game,d,team,recruit);active+=1
				for j in range(2,size):
					var next=_sample(game,d,team,pool,rng,power_cache)
					if next.is_empty():break
					_add(game,d,team,next);pool.erase(next)
				_auto_propose(game,d,team)
		# Commit roster decision RNG before combat (the prepared match reserves
		# its independent seed from the same persistent stream).
		_save_rng(d,rng)
		var eligible:Array=[]
		for t in book.values():
			if bool(t["active"]) and not "player" in t["members"] and _attack_reason(game,d,t).is_empty():eligible.append(t)
		var budget:int=3 if size==2 else 1
		for i in range(mini(budget,eligible.size())):
			if eligible.is_empty():break
			var index=rng.randi_range(0,eligible.size()-1);var left:Dictionary=eligible.pop_at(index)
			if not _attack_reason(game,d,left).is_empty():continue
			var opponent=_find_target(game,d,left,false,false)
			var async_mode=opponent.is_empty()
			if async_mode:
				# Occasional offline defense challenges are legitimate only
				# against an explicitly approved lineup of real heroes.
				if rng.randf()>.35:continue
				opponent=_find_target(game,d,left,true,false)
			if opponent.is_empty():continue
			_save_rng(d,rng)
			run_match(game,game.get_actor(str(left["captain_id"])),size,str(opponent["id"]),async_mode)
			rng=_rng(d)
		# Pair bookkeeping can expire safely once repeat limits are no longer
		# applicable; completed history remains on both teams.
		var pairs:Dictionary=d["pairs"][_mode(size)]
		for key in pairs.keys():
			if _now(game)-float(pairs[key].get("time",0))>2880:pairs.erase(key)
	_save_rng(d,rng)

# Additive v4 validation is read-only and happens before loading any actors.
# Unmodified old saves have no team-arena field; they remain byte-for-byte actor
# identities and RNG. A waiting team encounter requires the exact persisted
# receipt, canonical member order and real engine state.
static func _subset(a:Array,b:Array)->bool:
	var seen:Dictionary={}
	for id in a:
		if seen.has(id) or not id in b:return false
		seen[id]=true
	return true
static func _finite_number(value:Variant)->bool:
	return (value is int or value is float) and is_finite(float(value))
static func _valid_member_stats(value:Variant,members:Array=[],member_id:String="")->bool:
	if not value is Dictionary:return false
	for field in ["matches","wins","losses","attended","missed","trust_drops"]:
		if not value.get(field) is int or int(value[field])<0:return false
	if int(value["wins"])+int(value["losses"])!=int(value["matches"]) or int(value["attended"])>int(value["matches"]):return false
	for field in ["joined_at","frustration","last_trust","last_trust_event"]:
		if not _finite_number(value.get(field)):return false
	if float(value["joined_at"])<0 or float(value["frustration"])<0 or float(value["frustration"])>1:return false
	if value.has("loot_count_seen") and (not value["loot_count_seen"] is int or int(value["loot_count_seen"])<0):return false
	if value.has("loot_grievance_seen") and (not _finite_number(value["loot_grievance_seen"]) or float(value["loot_grievance_seen"])<0 or float(value["loot_grievance_seen"])>1):return false
	if value.has("dispute_seen"):
		var observed:Variant=value["dispute_seen"]
		if not observed is Dictionary or observed.size()>maxi(0,members.size()-1)*2:return false
		for key in observed:
			if not key is String or str(key).get_slice_count("|")!=2 or not str(key).get_slice("|",0) in members or str(key).get_slice("|",0)==member_id or not str(key).get_slice("|",1) in ["loot","treasury"]:return false
			var row:Variant=observed[key]
			if not row is Dictionary or row.size()!=2 or not row.get("count") is int or int(row["count"])<0 or not _finite_number(row.get("severity")) or float(row["severity"])<0 or float(row["severity"])>1:return false
	return true
static func _validate_proposal(p:Variant,members:Array,defense:bool)->bool:
	if not p is Dictionary:return false
	if p.is_empty():return true
	if not p.get("approved_by") is Array or not _subset(p["approved_by"],members):return false
	if not p.get("approved") is bool or bool(p["approved"])!=_same_roster(p["approved_by"],members):return false
	if defense:
		if not p.get("member_ids") is Array or not _same_roster(p["member_ids"],members) or not p.get("formation") is Array or p["formation"].size()!=members.size():return false
		for position in p["formation"]:
			if not position in ["auto","front","back"]:return false
	else:
		if not p.get("start_hour") is int or not p.get("end_hour") is int or not p.get("days_mask") is int:return false
		if not _hour_ok(int(p["start_hour"]),int(p["end_hour"])) or not p.get("slots") is Array or p["slots"].is_empty() or p["slots"].size()>336:return false
		var mask=0;var seen:Dictionary={}
		for n in p["slots"]:
			if not n is int or int(n)<0 or int(n)>=336 or seen.has(n) or not _hour_in((int(n)%48)/2,int(p["start_hour"]),int(p["end_hour"])):return false
			seen[n]=true;mask|=1<<(int(n)/48)
		if mask!=int(p.get("days_mask",0)):return false
	return true
static func _pending_context_valid(d:Dictionary,ctx:Variant,nonce:String,locked:Dictionary,legacy:bool)->bool:
	if not ctx is Dictionary or not ctx.get("size") is int or not ctx.get("nonce") is String or ctx["nonce"]!=nonce:return false
	var size:int=int(ctx["size"]);var parts=nonce.split(":")
	if not size in MODES or str(ctx.get("kind",""))!=kind(size) or parts.size()!=3 or parts[0]!="team_arena" or parts[1]!=str(size) or not parts[2].is_valid_int() or int(parts[2])<1 or int(parts[2])>int(d["match_seq"]):return false
	var left=_team(d,size,str(ctx.get("left_team_id","")));var right=_team(d,size,str(ctx.get("right_team_id","")))
	if left.is_empty() or right.is_empty() or left["id"]==right["id"] or locked.get(left["id"],"")!=nonce or locked.get(right["id"],"")!=nonce:return false
	if not ctx.get("left_ids") is Array or not ctx.get("right_ids") is Array or not _same_roster(left["members"],ctx["left_ids"]) or not _same_roster(right["members"],ctx["right_ids"]):return false
	if ctx["left_ids"].size()!=size or ctx["right_ids"].size()!=size or not ctx.get("actor_id") is String or not ctx["actor_id"] in ctx["left_ids"] or not ctx.get("asynchronous") is bool or not ctx.get("charged_ids") is Array:return false
	for id in ctx["left_ids"]:
		if id in ctx["right_ids"]:return false
	var charged:Array=ctx["left_ids"].duplicate()
	if not bool(ctx["asynchronous"]):charged.append_array(ctx["right_ids"])
	if charged!=ctx["charged_ids"] or not ctx.get("left_revision") is int or not ctx.get("right_revision") is int or left["revision"]!=ctx["left_revision"] or right["revision"]!=ctx["right_revision"] or [left["rating"],right["rating"]]!=ctx.get("rating_before",[]):return false
	if legacy:
		if ctx["actor_id"]!="player" or not ctx.get("seed") is int or not ctx.get("initial_units") is Array or ctx["initial_units"].size()!=size*2:return false
		for unit in ctx["initial_units"]:
			if not unit is Dictionary or not unit.get("id") is String or not unit.get("side") is int:return false
		if _initial_ids(ctx["initial_units"],0)!=ctx["left_ids"] or _initial_ids(ctx["initial_units"],1)!=ctx["right_ids"]:return false
	return true
static func _scheduler_matches_context(j:Variant,ctx:Dictionary,legacy:bool)->bool:
	if not j is Dictionary or bool(j.get("legacy",false))!=legacy or j.get("kind")!=ctx["kind"] or j.get("context")!=ctx or j.get("real_ids")!=ctx["left_ids"]+ctx["right_ids"] or not j.get("costs") is Dictionary:return false
	for id in j["real_ids"]:
		if j["costs"].get(id)!=(ENERGY if id in ctx["charged_ids"] else 0):return false
	if legacy and j.get("combat_seed")!=ctx["seed"]:return false
	if j.has("passive_ids") and not legacy and j["passive_ids"]!=(ctx["right_ids"] if bool(ctx["asynchronous"]) else []):return false
	return true
# Old saves deliberately omit RSVP. New records must correspond to exact
# approved contiguous calendar slots of the current immutable roster, never a
# fabricated event or overlapping commitment in another format.
static func _validate_rsvp(t:Dictionary,spans:Dictionary)->bool:
	if not t.has("rsvp"):return true
	var records:Variant=t["rsvp"]
	if not records is Dictionary:return false
	if records.is_empty():return true
	if not _full(t) or not _approved(t["schedule"],t["members"]) or records.size()>t["members"].size():return false
	var slots:Array=t["schedule"]["slots"]
	for id in records:
		if not id is String or not id in t["members"]:return false
		var entry:Variant=records[id]
		if not entry is Dictionary or not entry.get("window_key") is String or not entry.get("start_slot") is int or not entry.get("end_slot") is int or not _finite_number(entry.get("reserved_at")) or float(entry["reserved_at"])<0:return false
		var start_slot:int=entry["start_slot"];var end_slot:int=entry["end_slot"]
		if absi(start_slot)>1000000000000 or absi(end_slot)>1000000000000 or end_slot<=start_slot or end_slot-start_slot>12 or entry["window_key"]!=_window_key(t,start_slot,end_slot):return false
		if posmod(start_slot-1,336) in slots or posmod(end_slot,336) in slots:return false
		for n in range(start_slot,end_slot):
			if not posmod(n,336) in slots:return false
		if spans.has(id):
			var prior:Array=spans[id]
			if maxi(start_slot,int(prior[0]))<mini(end_slot,int(prior[1])):return false
		spans[id]=[start_slot,end_slot]
	return true
static func validate_loaded(value:Variant,actor_ids:Dictionary,manual:Dictionary,activity_data:Dictionary={})->bool:
	if not activity_data.get("jobs",{}) is Dictionary:return false
	var manual_context:Dictionary=manual.get("context",{}) if manual.get("context",{}) is Dictionary else {}
	var manual_kind=str(manual_context.get("kind",""))
	var is_team_manual=manual_kind in [kind(2),kind(5)]
	if not value is Dictionary:return false
	if value.is_empty():
		for j in activity_data.get("jobs",{}).values():
			if j.get("kind","") in [kind(2),kind(5)]:return false
		return not is_team_manual
	var d:Dictionary=value
	if not d.get("version") is int or int(d["version"])!=VERSION:return false
	for key in ["team_seq","match_seq","rng_seed","rng_state"]:
		if not d.get(key) is int:return false
	if int(d["team_seq"])<0 or int(d["match_seq"])<0:return false
	for key in ["teams","membership","career","cooldowns","pairs","pending","actor_next","recruit_cursor"]:
		if not d.get(key) is Dictionary:return false
	if not _finite_number(d.get("next_tick")) or float(d["next_tick"])<0:return false
	for key in ["teams","membership","career","cooldowns","pairs","recruit_cursor"]:
		if d[key].size()!=2 or not d[key].has("2") or not d[key].has("5"):return false
	var team_ids:Dictionary={};var locked:Dictionary={};var rsvp_spans:Dictionary={}
	for size in MODES:
		var key=_mode(size)
		for field in ["teams","membership","career","cooldowns","pairs"]:
			if not d[field][key] is Dictionary:return false
		if not d["recruit_cursor"][key] is int or int(d["recruit_cursor"][key])<0:return false
		var derived:Dictionary={};var mode_rating:int=0;var history_receipts:Dictionary={}
		if d["teams"][key].size()>MAX_RECORDS:return false
		for team_id in d["teams"][key]:
			var team:Variant=d["teams"][key][team_id]
			if not team is Dictionary or not team_id is String or team.get("id")!=team_id or team_ids.has(team_id) or not team.get("size") is int or int(team["size"])!=size:return false
			if not str(team_id).begins_with("arena_%d_"%size) or not str(team_id).get_slice("_",2).is_valid_int() or int(str(team_id).get_slice("_",2))<1 or int(str(team_id).get_slice("_",2))>int(d["team_seq"]):return false
			team_ids[team_id]=true
			for field in ["rating","wins","losses","matches","revision","missed_sessions","loss_streak"]:
				if not team.get(field) is int or int(team[field])<0:return false
			if int(team["wins"])+int(team["losses"])!=int(team["matches"]):return false
			mode_rating+=int(team["rating"])
			for field in ["members","history","log","applications"]:
				if not team.get(field) is Array:return false
			if team["history"].size()!=mini(HISTORY_LIMIT,int(team["matches"])) or team["log"].size()>LOG_LIMIT or team["applications"].size()>20:return false
			if not team.get("member_stats") is Dictionary or not team.get("session") is Dictionary or not team.get("active") is bool or not team.get("pending_match") is String or not team.get("name") is String:return false
			for field in ["created_at","next_match_at","cohesion","conflict","last_conflict_at","last_departure_at","last_match_at"]:
				if not _finite_number(team.get(field)):return false
			if float(team["cohesion"])<0 or float(team["cohesion"])>1 or float(team["conflict"])<0 or float(team["conflict"])>1:return false
			var members:Array=team["members"]
			if bool(team.get("active",false)):
				if members.is_empty() or members.size()>size or not team.get("captain_id","") in members:return false
				for id in members:
					if not id is String or not actor_ids.has(id) or derived.has(id) or not _valid_member_stats(team["member_stats"].get(id),members,id):return false
					derived[id]=team_id
				if team["member_stats"].size()!=members.size():return false
				if not _validate_proposal(team.get("schedule"),members,false) or not _validate_proposal(team.get("defense"),members,true):return false
				if not team["defense"].is_empty() and members.size()!=size:return false
				var window:Dictionary=team["session"]
				if not window.is_empty():
					if not window.get("key") is int or not _finite_number(window.get("quorum_minutes")) or float(window["quorum_minutes"])<0 or not window.get("seen") is Dictionary or not window.get("possible_absences") is Dictionary or not window.get("played") is bool:return false
					for id in window["seen"]:
						if not id in members or not window["seen"][id] is bool:return false
					for id in window["possible_absences"]:
						if not id in members or not window["possible_absences"][id] is int or int(window["possible_absences"][id])<0:return false
					if window.has("rsvp_evidence"):
						if not window["rsvp_evidence"] is Dictionary:return false
						for id in window["rsvp_evidence"]:
							if not id in members or not window["possible_absences"].has(id) or not window["rsvp_evidence"][id] is String:return false
			elif not members.is_empty() or not team["member_stats"].is_empty() or not str(team.get("pending_match","")).is_empty():return false
			if not _validate_rsvp(team,rsvp_spans):return false
			var nonce=str(team.get("pending_match",""))
			if not nonce.is_empty():locked[team_id]=nonce
			var last_rating:int=1000 if int(team["matches"])<=HISTORY_LIMIT else -1
			var seen_receipts:Dictionary={}
			for row in team["history"]:
				if not row is Dictionary or str(row.get("receipt","")).is_empty() or not row.get("members") is Array or not row.get("opponents") is Array:return false
				var receipt:String=str(row["receipt"]);var other_id:String=str(row.get("opponent_id",""))
				if not receipt.begins_with("team_arena:%d:"%size) or not receipt.get_slice(":",2).is_valid_int() or int(receipt.get_slice(":",2))<=0 or int(receipt.get_slice(":",2))>int(d["match_seq"]):return false
				if seen_receipts.has(receipt) or other_id==str(team_id) or not d["teams"][key].has(other_id) or not row.get("won") is bool:return false
				seen_receipts[receipt]=true
				for field in ["rating_before","rating_after","delta"]:
					if not row.get(field) is int:return false
				if int(row["rating_before"])<0 or int(row["rating_after"])<0 or int(row["rating_before"])+int(row["delta"])!=int(row["rating_after"]) or absi(int(row["delta"]))>32:return false
				if (bool(row["won"]) and int(row["delta"])<0) or (not bool(row["won"]) and int(row["delta"])>0):return false
				if last_rating>=0 and last_rating!=int(row["rating_before"]):return false
				last_rating=int(row["rating_after"])
				if history_receipts.has(receipt):
					var other:Dictionary=history_receipts[receipt]
					if other["mirrored"] or other["team_id"]!=other_id or other["opponent_id"]!=str(team_id) or other["won"]==row["won"] or int(other["delta"])!=-int(row["delta"]) or other["members"]!=row["opponents"] or other["opponents"]!=row["members"]:return false
					other["mirrored"]=true
				else:history_receipts[receipt]={"team_id":str(team_id),"opponent_id":other_id,"won":row["won"],"delta":row["delta"],"members":row["members"],"opponents":row["opponents"],"mirrored":false}
				var all:Array=row["members"]+row["opponents"];var unique:Dictionary={}
				if row["members"].size()!=size or row["opponents"].size()!=size or not _finite_number(row.get("time")) or not row.get("asynchronous") is bool or not row.get("attacking") is bool or not row.get("forfeit") is bool:return false
				for id in all:
					if not id is String or not actor_ids.has(id) or unique.has(id):return false
					unique[id]=true
			if last_rating!=int(team["rating"]):return false
			for req in team["applications"]:
				if not req is Dictionary or not req.get("actor_id") is String or not actor_ids.has(req["actor_id"]) or not _finite_number(req.get("time")) or not req.get("nick") is String:return false
		if mode_rating!=1000*d["teams"][key].size() or derived!=d["membership"][key]:return false
		for id in d["career"][key]:
			if not actor_ids.has(str(id)) or not d["career"][key][id] is Dictionary:return false
			var career:Dictionary=d["career"][key][id]
			for field in ["matches","wins","losses","attended","missed","departures"]:
				if not career.get(field) is int or int(career[field])<0:return false
			if int(career["wins"])+int(career["losses"])!=int(career["matches"]) or int(career["attended"])>int(career["matches"]):return false
		for id in d["cooldowns"][key]:
			if not actor_ids.has(str(id)) or not _finite_number(d["cooldowns"][key][id]):return false
		for pair_key in d["pairs"][key]:
			var pair:Variant=d["pairs"][key][pair_key];var parts=str(pair_key).split("|")
			if parts.size()!=2 or parts[0]>=parts[1] or not d["teams"][key].has(parts[0]) or not d["teams"][key].has(parts[1]) or not pair is Dictionary:return false
			if not _finite_number(pair.get("time")) or not pair.get("day") is int or not pair.get("count") is int or int(pair["count"])<1 or int(pair["count"])>(4 if size==2 else 2):return false
	for id in d["actor_next"]:
		if not actor_ids.has(str(id)) or not _finite_number(d["actor_next"][id]):return false
	# Each scheduled team battle owns two mode locks plus one canonical
	# ActivityScheduler job, including concurrent offline defenses. Old v4
	# immediate manual pending remains valid only against its exact journal
	# (or against that exact journal adopted by a legacy scheduler job).
	if locked.size()!=d["pending"].size()*2:return false
	var scheduled_jobs:Dictionary=activity_data.get("jobs",{});var matched:Dictionary={};var legacy_manual_seen:bool=false
	for nonce in d["pending"]:
		var entry:Variant=d["pending"][nonce]
		if not entry is Dictionary:return false
		if bool(entry.get("scheduled",false)):
			var ctx:Variant=entry.get("context");var jid:String=str(entry.get("job_id",""));var j:Variant=scheduled_jobs.get(jid)
			if jid.is_empty() or matched.has(jid) or not _pending_context_valid(d,ctx,str(nonce),locked,false) or not _scheduler_matches_context(j,ctx,false):return false
			matched[jid]=true
		else:
			if not _pending_context_valid(d,entry,str(nonce),locked,true):return false
			var adopted:String=""
			for jid in scheduled_jobs:
				if _scheduler_matches_context(scheduled_jobs[jid],entry,true):
					if not adopted.is_empty() or matched.has(jid):return false
					adopted=str(jid)
			if not adopted.is_empty():matched[adopted]=true;legacy_manual_seen=true
			else:
				if not is_team_manual or legacy_manual_seen or manual_context!=entry:return false
				var session:Variant=manual.get("session",{})
				if not session is Dictionary or session.get("rng_seed")!=entry["seed"] or session.get("left_size")!=entry["size"] or session.get("right_size")!=entry["size"] or session.get("initial_units",[])!=entry["initial_units"]:return false
				legacy_manual_seen=true
	for jid in scheduled_jobs:
		var j:Variant=scheduled_jobs[jid]
		if j is Dictionary and str(j.get("kind","")) in [kind(2),kind(5)] and not matched.has(jid):return false
	if is_team_manual and not legacy_manual_seen:
		var manual_job:String=str(manual.get("activity_job_id",""))
		if manual_job.is_empty() or not matched.has(manual_job) or not bool(scheduled_jobs[manual_job].get("manual",false)):return false
	return true
