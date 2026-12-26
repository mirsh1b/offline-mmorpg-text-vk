extends RefCounted
## Long-term overload is separate from energy and fatigue. It is caused only
## by actual online minutes and completed fight counters, recovers during
## actual absence, and never modifies Elo, combat stats or rewards.
const BOUNDARY=1440.0

static func _active_counter_valid(a:Dictionary)->bool:
	var v:Variant=a.get("active_combat_totals",{})
	return v is Dictionary and v.get("version")==1 and v.get("battles") is int and v.get("losses") is int and int(v["battles"])>=0 and int(v["losses"])>=0 and int(v["losses"])<=int(v["battles"])

static func _counters(a:Dictionary)->Vector2i:
	# Canonical lifetime counters are exclusively real active receipts, so
	# unsolicited defense cannot fatigue someone merely because they are
	# present online. Preserve genuine legacy counters when no new basis.
	if _active_counter_valid(a):
		var active:Dictionary=a["active_combat_totals"]
		return Vector2i(int(active["battles"]),int(active["losses"]))
	if a.get("burnout_counter_basis")=="active_v1":
		# Corrupt/missing active ledger after migration must not turn old
		# all-participant totals into a new overload burst.
		return Vector2i(int(a.get("burnout_seen_fights",0)),int(a.get("burnout_seen_losses",0)))
	var m:Dictionary=a.get("metrics",{})
	var pve=int(m.get("pve_attempts",0));var matches=int(m.get("pvp_matches",0))
	var losses=int(m.get("dungeon_losses",0))+maxi(0,matches-int(m.get("arena_wins",0)))+maxi(0,int(m.get("raid_attempts",0))-int(m.get("raid_wins",0)))
	# The authoritative career combat ledger also covers normal/mass guild
	# wars and every group encounter. Legacy actors may have older gameplay
	# metrics but never fabricated combat statistics, so use the larger ledger.
	var stats:Dictionary=a.get("combat_stats_totals",{})
	return Vector2i(maxi(pve+matches,int(stats.get("battles",0))),maxi(losses,int(stats.get("losses",0))))

static func ensure(a:Dictionary,now:float,calendar:float)->void:
	if str(a.get("id",""))=="player" or a.has("burnout"):return
	var p:Dictionary=a.get("profile",{});var identity:Dictionary=a.get("identity",{})
	var local=RandomNumberGenerator.new()
	local.seed=int(hash(str(a.get("id",""))+":"+str(a.get("nick",""))+":resilience"))
	var resilience=clampf(float(identity.get("stability",0.5))*0.51+float(p.get("persistence",0.5))*0.29+local.randf_range(0.06,0.28),0.18,0.98)
	var c=_counters(a)
	a["resilience"]=resilience
	a["burnout"]=0.0
	a["burnout_peak"]=0.0
	a["burnout_day"]=floori(calendar/BOUNDARY)
	a["burnout_updated_at"]=now
	a["burnout_daily_minutes"]=0.0
	a["burnout_daily_fights"]=0
	a["burnout_daily_losses"]=0
	a["burnout_seen_fights"]=c.x
	a["burnout_seen_losses"]=c.y
	if _active_counter_valid(a):a["burnout_counter_basis"]="active_v1"
	a["heavy_days"]=0
	a["heavy_streak"]=0
	a["burnout_breaks"]=0
	a["last_burnout_break"]=-100000.0
	a["burnout_reason"]="Привычный ритм игры."

static func _comfort(a:Dictionary)->float:
	return lerpf(105.0,265.0,float(a.get("resilience",0.5)))+35.0*float(a.get("profile",{}).get("activity",0.5))

static func _day_end(a:Dictionary,new_day:int)->void:
	var previous=int(a.get("burnout_day",new_day))
	if new_day<=previous:return
	var heavy=float(a.get("burnout_daily_minutes",0.0))>=_comfort(a) or int(a.get("burnout_daily_fights",0))>=roundi(lerpf(22.0,48.0,float(a.get("resilience",0.5))))
	if heavy:
		a["heavy_days"]=int(a.get("heavy_days",0))+1
		a["heavy_streak"]=int(a.get("heavy_streak",0))+1
	else:a["heavy_streak"]=0
	if new_day>previous+1:a["heavy_streak"]=0
	a["burnout_day"]=new_day
	a["burnout_daily_minutes"]=0.0;a["burnout_daily_fights"]=0;a["burnout_daily_losses"]=0

static func update(game,a:Dictionary,online:bool)->void:
	var now=float(game.time_min);var calendar=float(game.calendar_minutes())
	ensure(a,now,calendar)
	if not a.has("burnout"):return
	var before=float(a.get("burnout_updated_at",now))
	var elapsed=maxf(0.0,now-before);a["burnout_updated_at"]=now
	var r=float(a.get("resilience",0.5));var interest=float(a.get("identity",{}).get("ambition",0.5))
	var value=float(a["burnout"])
	# Split online elapsed time across actual calendar midnight. Offline days
	# finish prior heavy-day accounting without counting fictitious playtime.
	var start_calendar=calendar-elapsed
	if online and elapsed>0.0:
		var cursor=start_calendar
		while cursor<calendar-0.000001:
			var day=floori(cursor/BOUNDARY);_day_end(a,day)
			var length=minf(calendar-cursor,(day+1)*BOUNDARY-cursor)
			var old=float(a["burnout_daily_minutes"])
			var extra=maxf(0.0,old+length-_comfort(a))-maxf(0.0,old-_comfort(a))
			a["burnout_daily_minutes"]=old+length
			value+=length*lerpf(0.00053,0.00018,r)+extra*lerpf(0.00165,0.00035,r)
			cursor+=length
	else:
		value-=elapsed*lerpf(0.00015,0.00046,r)*(0.90+0.20*interest)
	_day_end(a,floori(calendar/BOUNDARY))
	# Game starts the new additive active-only lifetime counters at zero
	# before the first actual timed receipt. Switch seen basis exactly once:
	# no retrospective assumption, no loss of current daily/accumulated
	# burnout, and no discarded newly recorded genuine active actions.
	if _active_counter_valid(a) and a.get("burnout_counter_basis")!="active_v1":
		a["burnout_counter_basis"]="active_v1"
		a["burnout_seen_fights"]=0
		a["burnout_seen_losses"]=0
	var c=_counters(a)
	var fights=maxi(0,c.x-int(a.get("burnout_seen_fights",c.x)))
	var losses=maxi(0,c.y-int(a.get("burnout_seen_losses",c.y)))
	a["burnout_seen_fights"]=c.x;a["burnout_seen_losses"]=c.y
	if online:
		a["burnout_daily_fights"]=int(a["burnout_daily_fights"])+fights
		a["burnout_daily_losses"]=int(a["burnout_daily_losses"])+losses
		value+=fights*lerpf(0.0025,0.0006,r)+losses*lerpf(0.0040,0.0005,r)*(1.12-0.24*interest)
		# Losing to a real rival stings more for emotionally competitive actors.
		if losses>0 and now-float(a.get("last_loss",-10000.0))<30.0:
			var history:Array=a.get("history",[])
			for idx in range(history.size()-1,-1,-1):
				var match_row:Dictionary=history[idx]
				if bool(match_row.get("passive_defense",false)) or str(match_row.get("kind",""))!="arena" or bool(match_row.get("won",true)):continue
				# The recent real active loss, not an unrelated passive
				# history entry that arrived after it, can sting a rival.
				if float(match_row.get("time_min",match_row.get("time",-1.0)))+0.001<float(a["last_loss"]):break
				var rival=float(a.get("relations",{}).get(str(match_row.get("opponent_id","")),{}).get("rivalry",0.0))
				value+=minf(0.025,rival*0.010*float(a.get("identity",{}).get("competitive_memory",0.5))*(1.0-r))
				break
	a["burnout"]=clampf(value,0.0,1.0)
	a["burnout_peak"]=maxf(float(a.get("burnout_peak",0.0)),float(a["burnout"]))

static func should_break(game,a:Dictionary)->bool:
	var value=float(a.get("burnout",0.0));var r=float(a.get("resilience",0.5));var now=float(game.time_min)
	if now-float(a.get("last_burnout_break",-100000.0))<1440.0:return false
	var pressure=int(a.get("heavy_streak",0))>=2 or float(a.get("burnout_daily_minutes",0.0))>=_comfort(a)*1.5 or int(a.get("burnout_daily_fights",0))>=50
	if not pressure or value<lerpf(0.72,0.95,r):return false
	var minutes=game.rng.randf_range(720.0,2160.0)*lerpf(1.35,0.75,r)
	a["break_until"]=maxf(float(a.get("break_until",0.0)),now+minutes)
	a["last_burnout_break"]=now;a["burnout_breaks"]=int(a.get("burnout_breaks",0))+1
	a["burnout_reason"]="Перерыв после %d перегруженных дней; сегодня %.0f мин., %d боёв (%d поражений)."%[int(a.get("heavy_streak",0)),float(a.get("burnout_daily_minutes",0.0)),int(a.get("burnout_daily_fights",0)),int(a.get("burnout_daily_losses",0))]
	return true
