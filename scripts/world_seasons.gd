extends RefCounted
## Career state never resets. Season tables are a second Elo ledger driven by the
## same completed matches, plus actual accumulated personal actions.
const Economy=preload("res://scripts/economy.gd")
const Burnout=preload("res://scripts/world_burnout.gd")
const Availability=preload("res://scripts/world_availability.gd")
const SEASON_HISTORY_LIMIT=24
const ACTOR_HISTORY_LIMIT=16
const FOCUSES=["Подземелья","Арена","Башня","Коллекция","Экономика","Гильдия"]
const METRICS=["pve_attempts","dungeon_wins","dungeon_losses","elite_wins","heroic_wins","heroic_full_clear","set_drops","collections_completed","pack_opened","mythic_drops","legendary_drops","recharges","gold_earned","xp_earned","raid_bouts","raid_wins","sessions","long_returns","income_received","burnout_breaks"]

static func _actors(game)->Array:
	var actors:Array=[]
	if not game.player.is_empty():actors.append(game.player)
	actors.append_array(game.npcs)
	return actors

static func _length(game)->float:
	return float(clampi(int(game.season_days),1,90))*1440.0

static func _fresh(a:Dictionary,index:int)->Dictionary:
	var identity:Dictionary=a.get("identity",{})
	var s={"index":index,"rating":1000,"wins":0,"losses":0,"spent_start":int(a.get("donated",0)),"playtime_start":float(a.get("playtime_min",0.0)),"level_start":int(a.get("level",1)),"career_start_rating":int(a.get("rating",1000)),"activity_mult":1.0,"donation_mult":0.0 if int(a.get("initial_budget",0))==0 and str(a.get("id",""))!="player" else 1.0,"focus":str(identity.get("preferred_activity","Подземелья")),"note":"Первый сезон: знакомится с миром."}
	for key in METRICS:s[key]=0
	return s

static func ensure(game)->void:
	if game.player.is_empty():return
	if game.season_state.is_empty():
		var length=_length(game)
		var index=floori(float(game.time_min)/length)
		game.season_state={"index":index,"start":index*length,"end":(index+1)*length,"days":int(game.season_days),"calendar_epoch":"season30" if int(game.season_days)==30 else "custom","history":[],"leader_event_at":-10000.0,"leader_event_rating":1000,"leader_event_id":""}
	elif game.season_state.get("calendar_epoch")!="legacy7" and int(game.season_state.get("index",0))==0 and float(game.time_min)<0.001 and int(game.season_state.get("days",7))!=int(game.season_days):
		game.season_state["days"]=int(game.season_days)
		game.season_state["end"]=_length(game)
		game.season_state["calendar_epoch"]="season30" if int(game.season_days)==30 else "custom"
	var idx=int(game.season_state.get("index",0))
	for actor in _actors(game):
		if not actor.has("season") or actor["season"].is_empty():actor["season"]=_fresh(actor,idx)
		if not actor.has("season_history"):actor["season_history"]=[]

static func roll_to(game,at:float)->bool:
	if game.player.is_empty():return false
	if game.season_state.is_empty():ensure(game)
	if at+0.000001<float(game.season_state.get("end",INF)):return false
	var changed=false
	var before=float(game.time_min)
	while at+0.000001>=float(game.season_state["end"]):
		var boundary=float(game.season_state["end"])
		game.time_min=boundary
		_rollover(game,boundary)
		changed=true
	game.time_min=before
	return changed

static func _snapshot(a:Dictionary)->Dictionary:
	var s:Dictionary=a.get("season",{})
	var result:Dictionary={"id":str(a.get("id","")),"nick":str(a.get("nick","")),"index":int(s.get("index",0)),"rating":int(s.get("rating",1000)),"wins":int(s.get("wins",0)),"losses":int(s.get("losses",0)),"pve_attempts":int(s.get("pve_attempts",0)),"pack_opened":int(s.get("pack_opened",0)),"mythic_drops":int(s.get("mythic_drops",0)),"recharges":int(s.get("recharges",0)),"spent":maxi(0,int(a.get("donated",0))-int(s.get("spent_start",0))),"level_gain":maxi(0,int(a.get("level",1))-int(s.get("level_start",1))),"level":int(a.get("level",1)),"playtime":maxf(0.0,float(a.get("playtime_min",0.0))-float(s.get("playtime_start",0.0))),"sessions":int(s.get("sessions",0)),"long_returns":int(s.get("long_returns",0)),"active_days":int(a.get("schedule",{}).get("active_days",7)),"focus":str(s.get("focus","")),"activity_mult":float(s.get("activity_mult",1.0)),"donation_mult":float(s.get("donation_mult",1.0)),"note":str(s.get("note","")),"burnout":float(a.get("burnout",0.0)),"burnout_breaks":int(s.get("burnout_breaks",0)),"income_received":int(s.get("income_received",0))}
	if s.has("active_arena_wins"):
		result["active_arena_wins"]=int(s["active_arena_wins"])
		result["active_arena_losses"]=int(s.get("active_arena_losses",0))
	return result

static func _rollover(game,boundary:float)->void:
	var state:Dictionary=game.season_state
	var old_index=int(state["index"])
	var new_index=old_index+1
	var length=_length(game)
	var previous_days=maxf(1.0,(boundary-float(state.get("start",0.0)))/1440.0)
	var standings:Array=[]
	var total_spent=0
	var total_wins=0
	var total_pve=0
	var total_mythic=0
	for actor in _actors(game):
		if str(actor.get("id",""))!="player":Burnout.update(game,actor,bool(actor.get("online",false)))
		if bool(actor.get("online",false)):
			var elapsed=maxf(0.0,boundary-float(actor.get("last_online_update",boundary)))
			actor["playtime_min"]=float(actor.get("playtime_min",0.0))+elapsed
			actor["fatigue"]=clampf(float(actor.get("fatigue",0.0))+elapsed/maxf(1.0,float(actor.get("schedule",{}).get("max_session",90.0))),0.0,1.0)
			actor["last_online_update"]=boundary
		if not actor.has("season"):actor["season"]=_fresh(actor,old_index)
		var old=_snapshot(actor)
		standings.append(old)
		total_spent+=int(old["spent"])
		total_wins+=int(old["wins"])
		total_pve+=int(old["pve_attempts"])
		total_mythic+=int(old["mythic_drops"])
		if not actor.has("season_history"):actor["season_history"]=[]
		actor["season_history"].append(old.duplicate(true))
		while actor["season_history"].size()>ACTOR_HISTORY_LIMIT:actor["season_history"].pop_front()
		actor["season"]=_fresh(actor,new_index)
		if str(actor["id"])!="player":_new_rhythm(game,actor,old,previous_days,boundary)
	standings.sort_custom(func(a,b):
		if int(a["rating"])!=int(b["rating"]):return int(a["rating"])>int(b["rating"])
		if int(a["wins"])!=int(b["wins"]):return int(a["wins"])>int(b["wins"])
		return str(a["id"])<str(b["id"]))
	for i in standings.size():
		standings[i]["rank"]=i+1
		var actor:Dictionary=game.get_actor(str(standings[i]["id"]))
		if not actor.is_empty() and not actor.get("season_history",[]).is_empty():
			actor["season_history"][-1]["rank"]=i+1
			var economy_module:Variant=Economy
			if economy_module.has_method("record_season_achievement"):
				economy_module.record_season_achievement(actor,old_index,i+1,int(standings[i].get("active_arena_wins",standings[i]["wins"])))
			if str(actor.get("id",""))!="player" and economy_module.has_method("auto_cosmetics") and not (game.has_method("activity_scheduler_enabled") and game.activity_scheduler_enabled()):
				economy_module.auto_cosmetics(actor)
	var leaders=standings.slice(0,mini(20,standings.size()))
	var summary={"calendar_epoch":str(state.get("calendar_epoch","legacy7")),"index":old_index,"start":float(state["start"]),"end":boundary,"leaders":leaders,"matches":total_wins,"pve_attempts":total_pve,"spent":total_spent,"mythic_drops":total_mythic}
	state["history"].append(summary)
	while state["history"].size()>SEASON_HISTORY_LIMIT:state["history"].pop_front()
	state["index"]=new_index
	state["start"]=boundary
	state["end"]=boundary+length
	state["days"]=int(game.season_days)
	state["calendar_epoch"]="season30" if int(game.season_days)==30 else "custom"
	state["leader_event_at"]=-10000.0
	state["leader_event_rating"]=1000
	state["leader_event_id"]=""
	var champion="Без проведённых боёв" if total_wins==0 else "%s (%d Elo)" % [leaders[0]["nick"],leaders[0]["rating"]]
	game.add_event("Сезон","Завершён сезон %d: лидер %s; %d реальных боёв арены. Начался сезон %d. Карьерный рейтинг и экипировка сохранены." % [old_index+1,champion,total_wins,new_index+1],{"important":true,"context":"season"})

static func _new_rhythm(game,a:Dictionary,old:Dictionary,days:float,boundary:float)->void:
	var s:Dictionary=a["season"]
	var identity:Dictionary=a.get("identity",{})
	var profile:Dictionary=a.get("profile",{})
	var stability=float(identity.get("stability",0.5))
	var change=1.0-stability
	var ambition=float(identity.get("ambition",0.5))
	var novelty=float(identity.get("novelty",0.5))
	var active_losses:int=int(old.get("active_arena_losses",old["losses"]))
	var attempted=float(old.get("active_arena_wins",old["wins"]))+float(active_losses)
	var loss_rate=float(active_losses)/maxf(1.0,attempted)
	var played_daily=float(old["playtime"])/days
	var normal_daily=lerpf(75.0,260.0,float(profile.get("activity",0.5)))
	var activity=1.0+game.rng.randf_range(-0.45,0.50)*change
	var donation=1.0+game.rng.randf_range(-0.55,0.55)*change
	var note="Сохраняет привычный режим."
	var voluntary_break=false
	if float(a.get("burnout",0.0))>0.55:
		activity-=float(a["burnout"])*(0.16+0.15*change)
		note="Снижает нагрузку: накопленное выгорание %.0f%% после реальных сессий."%(float(a["burnout"])*100.0)
	elif played_daily>normal_daily*1.22 and game.rng.randf()<0.45+change*0.35:
		activity-=0.28*change
		note="Снижает нагрузку после %d мин. активной игры за сезон." % int(old["playtime"])
		if played_daily>normal_daily*1.35 and change>0.42 and game.rng.randf()<0.26*change:
			voluntary_break=true
			var break_days=game.rng.randf_range(1.0,2.7)
			a["break_until"]=maxf(float(a.get("break_until",0.0)),boundary+break_days*1440.0)
			note+=" Решил отдохнуть %.1f суток."%break_days
	elif attempted>=8 and loss_rate>0.62 and game.rng.randf()<0.60*change+0.16:
		if float(profile.get("persistence",0.5))>0.55:
			activity+=0.24*change
			donation+=0.16*change
			note="Хочет отыграться после %d поражений в сезоне." % active_losses
		else:
			activity-=0.25*change
			note="Меняет подход после %d поражений в сезоне." % active_losses
	elif played_daily<normal_daily*0.45 and game.rng.randf()<0.55*ambition*change:
		activity+=0.35*change
		note="Возвращается к более активной игре после тихого сезона."
		if float(a.get("break_until",0.0))<boundary:a["break_until"]=boundary
	elif activity>1.12:
		note="Планирует играть больше в новом сезоне."
	elif activity<0.88:
		note="Запланировал более короткие игровые сессии."
	s["activity_mult"]=clampf(activity,0.52,1.52)
	s["donation_mult"]=0.0 if int(a.get("initial_budget",0))==0 else clampf(donation,0.45,1.55)
	s["focus"]=str(old.get("focus",identity.get("preferred_activity","Подземелья")))
	if game.rng.randf()<0.5*change*novelty:
		s["focus"]=FOCUSES[game.rng.randi_range(0,FOCUSES.size()-1)]
		note+=" Новый приоритет: %s." % str(s["focus"])
	s["note"]=note
	if not voluntary_break and float(a.get("break_until",0.0))<boundary:a["break_until"]=0.0
	if not a.has("base_schedule"):a["base_schedule"]=a.get("schedule",{}).duplicate(true)
	var base:Dictionary=a.get("base_schedule",{})
	if not base.is_empty():
		var schedule:Dictionary=base.duplicate(true)
		var shift=game.rng.randf_range(-60.0,60.0)*change
		for w in schedule.get("windows",[]):
			w["start"]=fposmod(float(w["start"])+shift,1440.0)
			w["duration"]=clampf(float(w["duration"])*float(s["activity_mult"]),20.0,420.0)
		# Real weekly availability may expand/shrink for volatile personalities,
		# but stable residents keep their usual days. The base pattern never changes.
		var mask=int(base.get("week_mask",127))
		var count=0
		for day in 7:
			if (mask & (1<<day))!=0:count+=1
		var wanted=clampi(roundi(float(count)*float(s["activity_mult"])),2,7)
		if change>0.30:
			var day_choices:Array=[]
			for day in 7:
				if (wanted>count and (mask&(1<<day))==0) or (wanted<count and (mask&(1<<day))!=0):day_choices.append(day)
			while count!=wanted and not day_choices.is_empty():
				var day=int(day_choices.pop_at(game.rng.randi_range(0,day_choices.size()-1)))
				if wanted>count:mask|=1<<day;count+=1
				else:mask &= ~(1<<day);count-=1
		schedule["week_mask"]=mask
		schedule["active_days"]=count
		schedule["max_session"]=clampf(float(base.get("max_session",90.0))*float(s["activity_mult"]),25.0,200.0)
		schedule["rest"]=clampf(float(base.get("rest",30.0))/float(s["activity_mult"]),8.0,90.0)
		a["schedule"]=Availability.ensure_schedule(a,schedule) if Availability.valid(a.get("time_profile",{})) else schedule
		# Offline actors reevaluate availability shortly after the change, never
		# earn items/levels by the passage of time, and can still be offline.
		if not bool(a.get("online",false)):
			a["next_action"]=minf(float(a.get("next_action",boundary+5)),boundary+game.rng.randf_range(3.0,15.0))
	if not a.has("memory"):a["memory"]=[]
	a["memory"].append({"time":boundary,"time_min":boundary,"category":"Сезон","text":note})
	while a["memory"].size()>60:a["memory"].pop_front()

static func metric(a:Dictionary,key:String,delta:int=1)->void:
	if a.has("season") and key in METRICS:
		a["season"][key]=int(a["season"].get(key,0))+delta

static func apply_match(game,a:Dictionary,b:Dictionary,a_won:bool,passive_defense:bool=false)->int:
	if not a.has("season") or not b.has("season"):
		ensure(game)
	var sa:Dictionary=a["season"]
	var sb:Dictionary=b["season"]
	var ar=int(sa["rating"])
	var br=int(sb["rating"])
	var expected=1.0/(1.0+pow(10.0,float(br-ar)/400.0))
	var delta=clampi(roundi(36.0*((1.0 if a_won else 0.0)-expected)),-ar,br)
	sa["rating"]=ar+delta
	sb["rating"]=br-delta
	var key_a="wins" if a_won else "losses"
	var key_b="losses" if a_won else "wins"
	if passive_defense or sa.has("active_arena_wins") or sb.has("active_arena_wins"):
		for season in [sa,sb]:
			if not season.has("active_arena_wins"):
				season["active_arena_wins"]=int(season["wins"])
				season["active_arena_losses"]=int(season["losses"])
		sa["active_arena_"+key_a]+=1
		if not passive_defense:sb["active_arena_"+key_b]+=1
	sa[key_a]=int(sa[key_a])+1
	sb[key_b]=int(sb[key_b])+1
	return delta
