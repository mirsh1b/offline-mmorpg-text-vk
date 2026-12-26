extends SceneTree
## Independent continuation on a protected exact synthetic V1 checkpoint only.
## New branch may migrate old schema; no claim runtime was source-identical.
## No live save, no actor/resource/NPC edits or future outcome lookahead.
const Combat=preload("res://scripts/combat.gd")
const Economy=preload("res://scripts/economy.gd")
const Guild=preload("res://scripts/guilds.gd")
const Party=preload("res://scripts/parties.gd")
const Arena=preload("res://scripts/team_arena.gd")
const Relations=preload("res://scripts/world_relations.gd")
const Scheduler=preload("res://scripts/activity_scheduler.gd")
const Worker=preload("res://scripts/activity_combat_worker.gd")
const BASELINE="2818d86f30c80dff24ff360db5aeb5658d89504f"
const ORIGINAL_SHA="53028577301ebf1b4a58394934abc9cd1799ff4da291ca41c834647b9589a784"
const CHUNK_MINUTES:int=360
const POLICY_VERSION:int=2
const POLICY="natural V2 checkpoint-restart policy, preserved real 72h save; 2h morning optionally relocated to actual approved 5v5 window; 18–23 and 23–07 sleep; at most 84 decision slots/day incl boundary; active 5v5, guild, assigned party, real companion replies; visible top5 solo foe not repeated within60m"
var game:Node
var out:FileAccess
var actor_file:FileAccess
var started_ms:int
var checks:int=0
var failures:int=0
var total_minutes:int=0
var chunk_start:int=-1
var prior_policy_sha:String=""
var prior_archive_sha:String=""
var attempts:int=0
var slots:int=0
var latest_equip_xp:int=-1
var seen_receipts:Dictionary={}
var counts:Dictionary={}
var player_ids:Array=[]
var previous_receipt_time:float=-1.0
var pending_seen:Dictionary={}
var last_fought_dungeon:Dictionary={}
var last_team_lookup:Dictionary={}
var last_guild_try:float=-1000.0
var last_party_try:float=-1000.0
var last_upgrade_try:float=-1000.0
var last_team_try:Dictionary={"2":-1000.0,"5":-1000.0}
var durable:bool=true
var forecast_count:int=0
var dialog_count:int=0
var first_full_friend:Dictionary={}
var active5_completed:int=0
var active2_completed:int=0
var passive_asset_observations:int=0
var passive_asset_ambiguous:int=0
var tick_new_active:int=0
var tick_new_passive:int=0
var baseline_total:int=0
var baseline_history_count:int=0
var new_receipts:int=0
var base_day:int=0
var planned_sessions:Dictionary={}
var daily_slots:Dictionary={}
var guild_attempted:Dictionary={}
var guild_member_ever:bool=false
var party_completed:int=0
var expected_sha:String=""
var exact_source:String=""
var base_origin:String=""

func _initialize()->void:_run.call_deferred()
func log_row(kind:String,row:Dictionary,console:bool=false)->void:
	var frame:Dictionary={"type":kind,"time_min":float(game.time_min) if game!=null else 0.0,"elapsed_ms":Time.get_ticks_msec()-started_ms,"data":row}
	out.store_line(JSON.stringify(frame));out.flush()
	if console:print("F2P ",JSON.stringify(frame))
func check(ok:bool,msg:String)->void:
	checks+=1
	if not ok:
		failures+=1;log_row("check_failed",{"detail":msg},true)
func count(key:String,n:int=1)->void:counts[key]=int(counts.get(key,0))+n
func ids()->Array:
	var result:Array=[]
	for a in game.npcs:result.append([a["id"],a["nick"],a["class_id"]])
	return result
func assets()->Dictionary:
	var p:Dictionary=game.player
	return {"level":p.get("level"),"xp":p.get("xp"),"gold":p.get("gold"),"crystals":p.get("crystals"),"budget":p.get("budget"),"donated":p.get("donated"),"keys":p.get("keys",{}).duplicate(true),"gear_score":Economy.gear_score(p),"inventory_size":p.get("inventory",[]).size(),"vip":p.get("vip"),"power":Combat.power(p)}
func stable_wallet()->Array:
	var p:Dictionary=game.player
	return [p.get("level"),p.get("xp"),p.get("gold"),p.get("crystals"),p.get("budget"),p.get("donated"),p.get("total_items"),p.get("item_seq"),p.get("total_packs")]
func check_group_forecast(rows:Array)->void:
	for row in rows:
		if not row is Dictionary:continue
		for k in row:
			check(not str(k) in ["seed","reward","result","winner","loot","digest","request","initial_units","contributions"],"calendar has no hidden results or seeds: "+str(k))
func public_forecast()->void:
	var status:Dictionary=game.activity_status();check(status.get("ok",false) and str(status.get("clock_error","")).is_empty(),"canonical activity status clock")
	var allowed:Array=["job_id","kind","category","status","start_ms","due_ms","remaining_ms","manual","deadline_ms","manual_wait_ms"]
	for lane in ["active","defense"]:
		var row:Dictionary=status.get(lane,{})
		if row.is_empty():continue
		for k in row:check(k in allowed,"no private result/seed/reward in public activity_status "+str(k))
		check(int(row.get("start_ms",-1))<=int(status.get("now_ms",-2)) and int(row.get("remaining_ms",-1))==maxi(0,int(row.get("due_ms",0))-int(status.get("now_ms",0))),"observed pending countdown chronology")
		var id:String=str(row.get("job_id",""))
		if not pending_seen.has(id):
			pending_seen[id]=true;forecast_count+=1;log_row("public_pending",{"lane":lane,"view":row})
func scan_player_receipts()->void:
	tick_new_active=0;tick_new_passive=0
	var history:Array=game.player.get("combat_stats_history",[])
	for row in history:
		var receipt:String=str(row.get("receipt",""))
		# Stats receipt identifiers are real engine evidence; use fallback key only to distinguish blank-legacy rows, which are unexpected in a fresh world.
		if receipt.is_empty():check(false,"empty real player battle receipt");receipt=Worker.digest(row)
		if seen_receipts.has(receipt):continue
		seen_receipts[receipt]=true
		check(float(row.get("time",-1))>=previous_receipt_time and float(row.get("time",-1))<=float(game.time_min)+0.00001,"monotone real player battle chronology")
		previous_receipt_time=float(row.get("time",-1))
		var k:String=str(row.get("kind",""));var lane:String="passive" if row.get("passive_defense",false) else "active"
		if k=="party_dungeon" and lane=="active":party_completed+=1
		count("receipt:"+k+":"+lane+":"+("wins" if row.get("won",false) else "losses"));count("combat_receipts");new_receipts+=1
		if lane=="passive":tick_new_passive+=1
		else:tick_new_active+=1
		log_row("player_battle_receipt",row.duplicate(true))
		if row.get("passive_defense",false):check(not str(row.get("kind","")) in ["dungeon","tower","party_dungeon","guild_raid"],"passive only actual defense modes")
func completed(o:Dictionary)->void:
	var action:Dictionary=o.get("action",{});var result:Dictionary=o.get("result",{});var kind:String=str(action.get("kind",result.get("kind","")))
	count("complete:"+kind+":"+str(bool(result.get("ok",false))))
	var row:Dictionary={"kind":kind,"category":o.get("category"),"job_id":o.get("job_id"),"durable":o.get("durable"),"ok":result.get("ok",false),"error":result.get("error",""),"assets":assets()}
	if o.get("category","")=="combat" and result.get("ok",false):
		var lane:String="passive" if "player" in result.get("passive_ids",[]) else "active"
		for k in ["canonical_job_id","start_ms","ended_ms","canonical_duration_ms","winner","won","forfeit","reward","rating_delta","opponent_rating_delta","team_arena","individual_rewards","passive_ids"]:
			if result.has(k):row[k]=result[k]
		row["lane"]=lane;row["participant_ids"]=result.get("contributions",{}).keys()
		check(str(result.get("canonical_job_id",""))==str(o.get("job_id","")),"canonical completion job matches presentation")
		check(int(result.get("ended_ms",-1))-int(result.get("start_ms",-2))==int(result.get("canonical_duration_ms",-3)),"canonical real elapsed equals duration")
		if str(result.get("kind","")) in ["team_arena_2v2","team_arena_5v5"]:
			var size:int=2 if result["kind"]=="team_arena_2v2" else 5
			if not bool(result.get("team_arena",{}).get("asynchronous",false)) and lane=="active":
				if size==2:active2_completed+=1
				else:active5_completed+=1
			check(row["participant_ids"].size()==2*size and "player" in row["participant_ids"],"actual team complete participant count")
			check(int(result.get("rating_delta",0))+int(result.get("opponent_rating_delta",0))==0,"zero-sum real team Elo")
		if kind=="dungeon":last_fought_dungeon={"dungeon_id":action.get("dungeon_id",0),"stage":action.get("stage",1),"difficulty":action.get("difficulty","normal"),"won":int(result.get("winner",1))==0}
	elif o.get("category","")=="rest":
		row["minutes"]=result.get("minutes");row["restored"]=result.get("restored");row["energy"]=result.get("energy")
	else:
		for k in ["gold","crystals","keys","cost","upgraded","rank_after","items","message","joined","relation_changed","trust_delta","target_id","reply","action"]:
			if result.has(k):row[k]=result[k]
	check(not durable or bool(o.get("durable",false)),"actual player completion is durable")
	log_row("player_action_completed",row)
func attempt(kind:String,args:Array,result:Dictionary)->bool:
	attempts+=1;var ok:bool=bool(result.get("ok",false));count("attempt:"+kind+":"+str(ok))
	log_row("player_action_attempt",{"kind":kind,"arguments":args,"ok":ok,"pending":result.get("pending",false),"job_id":result.get("job_id",""),"error":result.get("error",""),"player_energy":game.energy_of(),"assets":assets()})
	if ok and result.get("pending",false):public_forecast()
	return ok
func play_dungeon()->bool:
	var p:Dictionary=game.player;var candidate:Dictionary={};var farm:Dictionary={}
	for difficulty in Combat.available_difficulties(p):
		for d in Combat.dungeons(difficulty):
			var key:String=Combat.progress_key(difficulty,int(d["id"]));var cleared:int=int(p.get("progress",{}).get(key,0));var n:int=d.get("stages",[]).size()
			if cleared>0:farm={"difficulty":difficulty,"id":d["id"],"stage":mini(cleared,n)}
			if cleared>=n:continue
			var stage:Dictionary=Combat.stage_info(int(d["id"]),cleared+1,difficulty)
			if int(p["level"])>=maxi(int(d.get("min_level",1)),int(stage.get("min_level",1))) and candidate.is_empty():candidate={"difficulty":difficulty,"id":d["id"],"stage":cleared+1}
	if not candidate.is_empty() and not last_fought_dungeon.is_empty() and not last_fought_dungeon["won"] and int(last_fought_dungeon["dungeon_id"])==int(candidate["id"]) and int(last_fought_dungeon["stage"])==int(candidate["stage"]) and not farm.is_empty() and slots%2==0:candidate=farm
	if candidate.is_empty():candidate=farm
	if candidate.is_empty():return false
	var args:Array=[int(candidate["id"]),int(candidate["stage"]),false,str(candidate["difficulty"])]
	return attempt("dungeon",args,game.player_dungeon(args[0],args[1],args[2],args[3]))
func play_arena()->bool:
	var opponents:Array=game.arena_opponents();if opponents.is_empty():return false
	# V2 first visible top-five foe not fought in last 60 minutes.
	# Actual player's visible arena history (including passive) is used, not NPC hidden data.
	for foe in opponents.slice(0,5):
		var id:String=str(foe["id"]);var recent:bool=false
		for old in game.player.get("history",[]):
			if str(old.get("opponent_id",""))==id and float(game.time_min)-float(old.get("time_min",old.get("time",0)))<60.0:recent=true;break
		if not recent:return attempt("arena",[id],game.player_arena(id,false))
	count("solo_all_visible_recent");return false
func guild_action()->bool:
	var p:Dictionary=game.player;var guild:Dictionary=Guild.guild_of(game,p)
	if guild.is_empty():
		if game.time_min-last_guild_try<30:return false
		last_guild_try=game.time_min
		for g in game.guilds:
			for invitation in g.get("invitations",[]):
				if str(invitation.get("actor_id",""))=="player":return attempt("guild_accept_invite",[g["id"]],game.guild_accept_invite(str(g["id"])))
		# Match public UI _can_apply: recruitment target as well as hard cap,
		# existing pending application, minimum level. Do not spam repeated denials.
		for g in game.guilds:
			for request in g.get("applications",[]):
				if str(request.get("actor_id",""))=="player":return false
		for open_only in [true,false]:
			for g in game.guilds:
				var id:String=str(g["id"])
				var room:bool=g.get("members",[]).size()<mini(Guild.capacity(g),maxi(3,int(g.get("recruit_target",Guild.capacity(g)))))
				if bool(g.get("open",false))==open_only and room and int(p["level"])>=int(g.get("min_level",1)) and not guild_attempted.has(id):
					guild_attempted[id]=true;return attempt("guild_apply",[id],game.guild_apply(id))
		return false
	var forecast:Array=Guild.upcoming_activities(game,p,120.0);check_group_forecast(forecast)
	for event in forecast:
		if event.get("state","")=="planned" and event.get("can_reserve",false) and not event.get("reserved",false) and session_hour(float(event["calendar_min"])) and float(event["time_min"])>float(game.time_min):return attempt("guild_attendance",[event["id"]],game.guild_set_attendance(str(event["id"]),true))
	if slots%20==0 and int(p.get("gold",0))>500:return attempt("guild_contribute",[50],game.guild_contribute(50))
	return false
func party_action()->bool:
	var p:Dictionary=Party.party_of(game,game.player)
	if p.is_empty():
		if game.time_min-last_party_try<15:return false
		last_party_try=game.time_min
		for a in game.parties:
			for invitation in a.get("invitations",[]):
				if str(invitation.get("actor_id",""))=="player":return attempt("party_accept_invite",[a["id"]],game.party_respond_invite(str(a["id"]),true))
		var open:Array=Party.list_open(game,game.player)
		if not open.is_empty():return attempt("party_join",[open[0]["id"]],game.party_join(str(open[0]["id"])))
		return attempt("party_create",[],game.party_create("Вечерние странники",true,3))
	if p.get("pending_battle","")!="":return false
	if game.time_min-last_party_try<15:return false
	last_party_try=game.time_min
	if p.get("members",[]).size()>=2:
		# Let production validate naturally available roster; no direct NPC or formation manipulation.
		var args:Array=[int(p["dungeon_id"]),int(p["stage"]),false,str(p["difficulty"]),[]]
		if attempt("party_dungeon",args,game.party_dungeon(args[0],args[1],args[2],args[3],args[4])):return true
	# A noncaptain can start only the publicly assigned exact goal above;
	# only the leader issues invites/changes roster.
	if str(p.get("leader_id",""))!="player":return false
	if p.get("members",[]).size()<int(p.get("target_size",3)):
		var rows:Array=game.party_lfg_candidates(str(p["difficulty"]),int(p["dungeon_id"]),int(p["stage"]),10)
		for r in rows:
			var id:String=str(r["actor"]["id"]);var already:bool=false
			for inv in p.get("invitations",[]):
				if str(inv.get("actor_id",""))==id:already=true
			if not already:return attempt("party_invite",[id],game.party_invite(id))
	return false
func chat_action()->bool:
	# Talk to an existing companion where possible; use ordinary public
	# suggested replies, no friendship-score optimization/forcing or direct NPC calls.
	var contacts:Array=[];var party:Dictionary=Party.party_of(game,game.player)
	for size in ["2","5"]:
		var id:String=str(game.team_arena_data.get("membership",{}).get(size,{}).get("player",""))
		var team:Dictionary=game.team_arena_data.get("teams",{}).get(size,{}).get(id,{})
		for member in team.get("members",[]):
			if member!="player" and not member in contacts:contacts.append(member)
	for id in party.get("members",[]):
		if id!="player" and not id in contacts:contacts.append(id)
	var guild:Dictionary=Guild.guild_of(game,game.player)
	for id in guild.get("members",[]):
		if id!="player" and not id in contacts:contacts.append(id)
	contacts.append("")
	var intent:String=["greet","build","season","congrats"][dialog_count%4]
	for id in contacts:
		var options:Array=game.chat_replies("Мир",str(id),{})
		for option in options:
			if str(option.get("id",""))==intent and option.get("enabled",false):
				dialog_count+=1
				var args:Array=[option["id"],option["target_id"],option["channel"],option.get("context",{})]
				return attempt("chat_reply",args,game.chat_reply(args[0],args[1],args[2],args[3]))
	return false
func friendship_snapshot()->Dictionary:
	var p:Dictionary=game.player;var records:Array=[];var shared:int=0;var conversations:int=0;var max_mutual:float=0;var friends:int=0
	for id in p.get("relations",{}):
		var link:Dictionary=p["relations"][id];var other:Dictionary=game.get_actor(str(id));if other.is_empty():continue
		var mutual:float=Relations.friendship(p,other);var reciprocal:Dictionary=other.get("relations",{}).get("player",{})
		shared+=int(link.get("shared_wins",0))+int(link.get("shared_losses",0));conversations+=int(link.get("conversations",0));max_mutual=maxf(max_mutual,mutual)
		var friend:bool=mutual>=0.58 and str(link.get("kind",""))=="Друг" and str(reciprocal.get("kind",""))=="Друг"
		if friend:
			friends+=1
			if first_full_friend.is_empty():first_full_friend={"id":id,"nick":other.get("nick",""),"mutual":mutual,"observed_min":game.time_min,"friend_since":link.get("friend_since",-1)}
		records.append({"id":id,"kind":link.get("kind",""),"reciprocal_kind":reciprocal.get("kind",""),"mutual":mutual,"trust":link.get("trust",0),"trust_reverse":reciprocal.get("trust",0),"days":link.get("interaction_days",[]),"reverse_days":reciprocal.get("interaction_days",[]),"conversations":link.get("conversations",0),"shared_wins":link.get("shared_wins",0),"shared_losses":link.get("shared_losses",0),"friend_since":link.get("friend_since",-1),"journey":Relations.journey(p,other)})
	records.sort_custom(func(a,b):return float(a["mutual"])>float(b["mutual"]))
	return {"count":records.size(),"shared_receipts":shared,"conversations":conversations,"max_mutual_trust":max_mutual,"full_friends":friends,"first_full_friend":first_full_friend,"links":records}
func calendar_day(cal:float)->int:return floori(cal/1440.0)

func plan_day(day:int)->void:
	if planned_sessions.has(day):return
	var base:float=day*1440.0
	var start:int=480;var evidence:Dictionary={}
	# Only replace the usual two morning hours, never add to them; the 5h
	# evening block and 23–07 sleep remain. No hidden future NPC schedules.
	if day>base_day:
		var windows:Array=Arena.attendance_windows(game,"player",1440.0)
		for row in windows:
			if int(row.get("size",0))!=5:continue
			var lo:float=maxf(float(row.get("calendar_min",-1)),base+420.0)
			var hi:float=minf(float(row.get("end_calendar_min",-1)),base+1380.0)
			if hi<=lo or lo>=base+1440.0:continue
			if hi>base+1080.0 and lo<base+1380.0:evidence=row;break # existing evening overlap
			if lo<base+1080.0 and hi>base+420.0:
				start=clampi(5*floori((lo-base)/5.0),420,960);evidence=row;break
	planned_sessions[day]=start
	log_row("planned_session",{"calendar_day":day,"morning_start":start,"morning_end":start+120,"evening_start":1080,"evening_end":1380,"published_window":evidence})

func session_hour(cal:float)->bool:
	var day:int=calendar_day(cal)
	if day>=base_day:plan_day(day)
	var local:float=cal-day*1440.0;var start:int=int(planned_sessions.get(day,480))
	return (local>=start and local<start+120) or (local>=1080 and local<1380)

func team_action(size:int)->bool:
	var key:String=str(size);var view:Dictionary=game.team_arena_state(size)
	if not view.get("ok",false):return false
	var t:Dictionary=view.get("team",{});var old_view:Dictionary=last_team_lookup.get(key,{})
	last_team_lookup[key]={"reason":view.get("match_reason",""),"async_reason":view.get("async_reason",""),"team_id":t.get("id",""),"members":t.get("members",[]).size(),"schedule_approved":t.get("schedule",{}).get("approved",false),"defense_approved":t.get("defense",{}).get("approved",false),"can_match":view.get("can_match",false),"can_async":view.get("can_async",false),"suggestions":view.get("schedule_suggestions",[]).size()}
	check_group_forecast(view.get("attendance_windows",[]));check_group_forecast(view.get("upcoming",[]))
	if old_view!=last_team_lookup[key]:log_row("visible_team_readiness",{"size":size,"summary":last_team_lookup[key],"actual_windows":view.get("attendance_windows",[])})
	if t.is_empty():
		if game.time_min-float(last_team_try[key])<25:return false
		last_team_try[key]=game.time_min
		for other in view.get("teams",[]):
			if other.get("can_apply",false):return attempt("team_apply_"+key,[size,other["id"]],game.team_arena_apply(size,str(other["id"])))
		if view.get("can_create",false):return attempt("team_create_"+key,[size],game.team_arena_create(size,"Вечерний дуэт" if size==2 else "Вечерняя пятёрка"))
		return false
	if view.get("can_recruit",false):
		for row in view.get("candidates",[]):
			if row.get("eligible",false):return attempt("team_recruit_"+key,[size,row["id"]],game.team_arena_recruit(size,str(row["id"])))
	if t.get("members",[]).size()!=size:return false
	var schedule:Dictionary=t.get("schedule",{});var defense:Dictionary=t.get("defense",{});var captain:bool=str(t.get("captain_id",""))=="player"
	if view.get("can_schedule",false):
		if not schedule.is_empty() and not "player" in schedule.get("approved_by",[]):return attempt("team_schedule_"+key,[size,schedule["start_hour"],schedule["end_hour"]],game.team_arena_schedule(size,int(schedule["start_hour"]),int(schedule["end_hour"])))
		if schedule.is_empty() and captain:
			for s in view.get("schedule_suggestions",[]):
				if session_hour(float(s["start_hour"])*60.0):return attempt("team_schedule_"+key,[size,s["start_hour"],s["end_hour"]],game.team_arena_schedule(size,int(s["start_hour"]),int(s["end_hour"])))
			var suggestions:Array=view.get("schedule_suggestions",[])
			if not suggestions.is_empty():
				var s:Dictionary=suggestions[0];return attempt("team_schedule_"+key,[size,s["start_hour"],s["end_hour"]],game.team_arena_schedule(size,int(s["start_hour"]),int(s["end_hour"])))
	if view.get("can_approve_defense",false):
		if (defense.is_empty() and captain) or (not defense.is_empty() and not "player" in defense.get("approved_by",[])):
			var members:Array=defense.get("member_ids",t["members"]);var forms:Array=defense.get("formation",[])
			return attempt("team_defense_"+key,[size,members,forms],game.team_arena_approve_defense(size,members,forms))
	if view.get("can_match",false):
		# Active 2×2 / active 5×5; actual public command uses production matchmaking.
		return attempt("team_active_"+key,[size],game.team_arena_match(size,"",false,false))
	for ev in view.get("attendance_windows",[]):
		if ev.get("can_reserve",false) and not ev.get("reserved",false) and session_hour(float(ev.get("calendar_min",-1))) and float(ev.get("time_min",0))<=float(game.time_min)+120:return attempt("team_attendance_"+key,[ev["window_key"]],game.team_arena_set_attendance(str(ev["window_key"]),true))
	if size==2 and view.get("can_async",false):return attempt("team_async_attack_"+key,[size],game.team_arena_match(size,"",false,true))
	return false
func decide()->void:
	var cal:float=game.calendar_minutes();var day:int=calendar_day(cal)
	plan_day(day)
	# Plan following morning based on actually approved public windows as
	# soon as the current evening begins, not by inspecting NPC internals.
	if posmod(floori(cal),1440)>=1080:plan_day(day+1)
	if game.activity_busy("player"):return
	var p:Dictionary=game.player
	var phys:Dictionary=game.activity_physiology_view()
	var h:int=posmod(floori(float(game.calendar_minutes())/60.0),24)
	if h==23 and phys.get("mode","")!="sleep":attempt("sleep",[480],game.sleep_player(480,false));return
	if not session_hour(game.calendar_minutes()):return
	if not bool(phys.get("can_active",true)):
		attempt("sleep",[360],game.sleep_player(360,false));return
	if int(daily_slots.get(day,0))>=84:return
	daily_slots[day]=int(daily_slots.get(day,0))+1;slots+=1
	# While genuinely inside a published active 5v5 window, prioritize real readiness.
	if active5_completed==0:
		for window in Arena.attendance_windows(game,"player",180.0):
			if int(window.get("size",0))==5 and float(window.get("time_min",0))<=float(game.time_min)+0.00001:
				if team_action(5):return
				break
	if Economy.daily_available(p,game.calendar_minutes()):
		if attempt("daily",[],game.claim_daily()):return
	if Economy.available_pack_count(p,"free",game.calendar_minutes())>0:
		if attempt("open_free",[],game.open_pack("free",1)):return
	if Economy.available_pack_count(p,"normal",game.calendar_minutes())>0 and slots%4==0:
		if attempt("open_normal",[],game.open_pack("normal",1)):return
	if p.get("inventory",[]).size()>0 and int(p.get("total_items",0))!=latest_equip_xp and slots%3==0:
		latest_equip_xp=int(p.get("total_items",0));if attempt("quick_equip",[],game.quick_equip()):return
	if game.energy_of()<20:
		attempt("short_rest",[15],game.rest_player(15));return
	# Check the actual team calendar regularly, without simulation of future matches.
	if slots%4==0:
		if team_action(2):return
	if slots%4==2:
		if team_action(5):return
	if slots%5==0 and guild_action():return
	if slots%4==1 and party_action():return
	if slots%6==0 and chat_action():return
	if slots%15==0 and float(game.time_min)-last_upgrade_try>=60 and int(p.get("gold",0))>250:
		last_upgrade_try=game.time_min
		var weapon:Dictionary=p.get("equipment",{}).get("weapon",{})
		if not weapon.is_empty():
			var item_id:String=str(weapon.get("id",""));if not item_id.is_empty() and attempt("upgrade",[item_id],game.upgrade(item_id)):return
	if slots%5==1 or slots%5==3:
		if play_arena():return
	if slots%5==4 and int(p.get("tower",0))<100:
		if attempt("tower",[int(p.get("tower",0))+1],game.player_tower(int(p.get("tower",0))+1,false)):return
	play_dungeon()
func raw_actor(a:Dictionary)->Dictionary:
	var w:int=int(a.get("wins",0));var loss:int=int(a.get("losses",0));var aw:int=int(a.get("active_arena_wins",w));var al:int=int(a.get("active_arena_losses",loss))
	var total:Dictionary=a.get("combat_stats_totals",{});var active:Dictionary=a.get("active_combat_totals",{})
	var modes:Dictionary=a.get("combat_stats_kind_totals",{})
	var row:Dictionary={"id":a["id"],"nick":a["nick"],"mode":a.get("budget_mode",""),"class":a["class_id"],"level":a["level"],"xp":a["xp"],"gold":a.get("gold",0),"crystals":a.get("crystals",0),"budget":a.get("budget",0),"donated":a.get("donated",0),"vip":a.get("vip",0),"rating":a["rating"],"gs":Economy.gear_score(a),"power":Combat.power(a),"season_rating":a.get("season",{}).get("rating",1000),"solo_active_wins":aw,"solo_active_losses":al,"solo_passive_wins":w-aw,"solo_passive_losses":loss-al,"combat_total":total.get("battles",0),"combat_active":active.get("battles",0),"combat_passive":int(total.get("battles",0))-int(active.get("battles",0)),"modes":modes,"guild_id":a.get("guild_id",""),"party_id":a.get("party_id",""),"tower":a.get("tower",0),"relations":a.get("relations",{}).size(),"online":bool(a.get("online",false)) if a["id"]!="player" else null}
	row["recorded_playtime_min"]=a.get("playtime_min")
	for size in ["2","5"]:
		var career:Dictionary=game.team_arena_data.get("career",{}).get(size,{}).get(str(a["id"]),{});row["team_"+size]=career
		row["team_"+size+"_passive"]=int(career.get("matches",0))-int(career.get("attended",0))
	return row
func snapshot(label:String)->void:
	var p:Dictionary=game.player;var rows:Array=[raw_actor(p)]
	for a in game.npcs:rows.append(raw_actor(a))
	actor_file.store_line(JSON.stringify({"snapshot":label,"time_min":game.time_min,"actors":rows}));actor_file.flush()
	var guild:Dictionary=Guild.guild_of(game,p);var party:Dictionary=Party.party_of(game,p)
	if not guild.is_empty():guild_member_ever=true
	log_row("snapshot",{"label":label,"source":exact_source,"base_source":BASELINE,"policy":POLICY,"calendar_min":game.calendar_minutes(),"assets":assets(),"world":game._world_metrics(),"player":rows[0],"guild":{"id":guild.get("id",""),"members":guild.get("members",[]).size(),"rank":p.get("guild_rank","")},"party":{"id":party.get("id",""),"members":party.get("members",[]),"fights":party.get("fights",0)},"friendship":friendship_snapshot(),"gates":gates(),"team_views":last_team_lookup,"counts":counts.duplicate(true),"daily_slots":daily_slots,"checks":checks,"failures":failures},true)

func gates()->Dictionary:
	return {"new_active_2v2":active2_completed,"new_active_5v5":active5_completed,"guild_member_ever":guild_member_ever,"new_active_party_dungeon":party_completed,"full_friend_ever":not first_full_friend.is_empty()}

func policy_state(save_sha:String,end:int)->Dictionary:
	return {"version":POLICY_VERSION,"policy":POLICY,"source":exact_source,"original_sha":ORIGINAL_SHA,"save_sha":save_sha,"total_minutes":total_minutes,"added_minutes":end,"prior_archive_sha":prior_archive_sha,"state":{"checks":checks, "attempts":attempts, "slots":slots, "latest_equip_xp":latest_equip_xp, "seen_receipts":seen_receipts, "counts":counts, "player_ids":player_ids, "previous_receipt_time":previous_receipt_time, "pending_seen":pending_seen, "last_fought_dungeon":last_fought_dungeon, "last_team_lookup":last_team_lookup, "last_guild_try":last_guild_try, "last_party_try":last_party_try, "last_upgrade_try":last_upgrade_try, "last_team_try":last_team_try, "forecast_count":forecast_count, "dialog_count":dialog_count, "first_full_friend":first_full_friend, "active5_completed":active5_completed, "active2_completed":active2_completed, "passive_asset_observations":passive_asset_observations, "passive_asset_ambiguous":passive_asset_ambiguous, "baseline_total":baseline_total, "baseline_history_count":baseline_history_count, "new_receipts":new_receipts, "base_day":base_day, "planned_sessions":planned_sessions, "daily_slots":daily_slots, "guild_attempted":guild_attempted, "guild_member_ever":guild_member_ever, "party_completed":party_completed}}

func restore_policy(path:String)->bool:
	if FileAccess.get_sha256(path)!=prior_policy_sha:return false
	var file:FileAccess=FileAccess.open(path,FileAccess.READ)
	if file==null:return false
	var raw:Variant=file.get_var(false);file.close()
	if not raw is Dictionary:return false
	if raw.get("version")!=POLICY_VERSION or raw.get("policy")!=POLICY or raw.get("source")!=exact_source or raw.get("original_sha")!=ORIGINAL_SHA or raw.get("save_sha")!=expected_sha or raw.get("total_minutes")!=total_minutes or raw.get("added_minutes")!=chunk_start:return false
	if not raw.get("state") is Dictionary:return false
	var state:Dictionary=raw["state"]
	if not state.get("checks") is int:return false
	if not state.get("attempts") is int:return false
	if not state.get("slots") is int:return false
	if not state.get("latest_equip_xp") is int:return false
	if not state.get("seen_receipts") is Dictionary:return false
	if not state.get("counts") is Dictionary:return false
	if not state.get("player_ids") is Array:return false
	if not (state.get("previous_receipt_time") is float or state.get("previous_receipt_time") is int) or not is_finite(float(state["previous_receipt_time"])):return false
	if not state.get("pending_seen") is Dictionary:return false
	if not state.get("last_fought_dungeon") is Dictionary:return false
	if not state.get("last_team_lookup") is Dictionary:return false
	if not (state.get("last_guild_try") is float or state.get("last_guild_try") is int) or not is_finite(float(state["last_guild_try"])):return false
	if not (state.get("last_party_try") is float or state.get("last_party_try") is int) or not is_finite(float(state["last_party_try"])):return false
	if not (state.get("last_upgrade_try") is float or state.get("last_upgrade_try") is int) or not is_finite(float(state["last_upgrade_try"])):return false
	if not state.get("last_team_try") is Dictionary:return false
	if not state.get("forecast_count") is int:return false
	if not state.get("dialog_count") is int:return false
	if not state.get("first_full_friend") is Dictionary:return false
	if not state.get("active5_completed") is int:return false
	if not state.get("active2_completed") is int:return false
	if not state.get("passive_asset_observations") is int:return false
	if not state.get("passive_asset_ambiguous") is int:return false
	if not state.get("baseline_total") is int:return false
	if not state.get("baseline_history_count") is int:return false
	if not state.get("new_receipts") is int:return false
	if not state.get("base_day") is int:return false
	if not state.get("planned_sessions") is Dictionary:return false
	if not state.get("daily_slots") is Dictionary:return false
	if not state.get("guild_attempted") is Dictionary:return false
	if not state.get("guild_member_ever") is bool:return false
	if not state.get("party_completed") is int:return false
	if state["player_ids"].size()!=1000 or state["checks"]<0 or state["new_receipts"]<0 or state["baseline_total"]<state["baseline_history_count"]:return false
	checks+=int(state["checks"])
	attempts=state["attempts"]
	slots=state["slots"]
	latest_equip_xp=state["latest_equip_xp"]
	seen_receipts=state["seen_receipts"]
	counts=state["counts"]
	player_ids=state["player_ids"]
	previous_receipt_time=state["previous_receipt_time"]
	pending_seen=state["pending_seen"]
	last_fought_dungeon=state["last_fought_dungeon"]
	last_team_lookup=state["last_team_lookup"]
	last_guild_try=state["last_guild_try"]
	last_party_try=state["last_party_try"]
	last_upgrade_try=state["last_upgrade_try"]
	last_team_try=state["last_team_try"]
	forecast_count=state["forecast_count"]
	dialog_count=state["dialog_count"]
	first_full_friend=state["first_full_friend"]
	active5_completed=state["active5_completed"]
	active2_completed=state["active2_completed"]
	passive_asset_observations=state["passive_asset_observations"]
	passive_asset_ambiguous=state["passive_asset_ambiguous"]
	baseline_total=state["baseline_total"]
	baseline_history_count=state["baseline_history_count"]
	new_receipts=state["new_receipts"]
	base_day=state["base_day"]
	planned_sessions=state["planned_sessions"]
	daily_slots=state["daily_slots"]
	guild_attempted=state["guild_attempted"]
	guild_member_ever=state["guild_member_ever"]
	party_completed=state["party_completed"]
	return true

func write_policy(path:String,save_sha:String,end:int)->bool:
	var file:FileAccess=FileAccess.open(path,FileAccess.WRITE)
	if file==null:return false
	var state:Dictionary=policy_state(save_sha,end)
	file.store_var(state,false);file.flush();file.close()
	file=FileAccess.open(path,FileAccess.READ)
	if file==null:return false
	var readback:Variant=file.get_var(false);file.close()
	return readback==state and not FileAccess.get_sha256(path).is_empty()

func _run()->void:
	started_ms=Time.get_ticks_msec();game=root.get_node("Game");game.set_process(false);game.activity_worker_count=1
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--total-minutes="):total_minutes=int(arg.trim_prefix("--total-minutes="))
		if arg.begins_with("--chunk-start="):chunk_start=int(arg.trim_prefix("--chunk-start="))
		if arg.begins_with("--prior-policy-sha="):prior_policy_sha=arg.trim_prefix("--prior-policy-sha=")
		if arg.begins_with("--prior-archive-sha="):prior_archive_sha=arg.trim_prefix("--prior-archive-sha=")
		if arg.begins_with("--expected-sha="):expected_sha=arg.trim_prefix("--expected-sha=")
		if arg.begins_with("--source="):exact_source=arg.trim_prefix("--source=")
		if arg.begins_with("--origin="):base_origin=arg.trim_prefix("--origin=")
	if total_minutes not in [1440,2880] or chunk_start<0 or chunk_start%CHUNK_MINUTES!=0 or chunk_start+CHUNK_MINUTES>total_minutes or expected_sha.length()!=64 or exact_source.length()!=40 or base_origin.is_empty():printerr("Refusing: wrapper, exact synthetic checkpoint and explicit bounded duration required");quit(2);return
	if (chunk_start==0 and (expected_sha!=ORIGINAL_SHA or not prior_policy_sha.is_empty() or not prior_archive_sha.is_empty())) or (chunk_start>0 and (prior_policy_sha.length()!=64 or prior_archive_sha.length()!=64)):printerr("Refusing noncontiguous or unverifiable checkpoint input");quit(2);return
	game.save_enabled=true;game.save_path="user://qa-a5-continuation.save"
	out=FileAccess.open("user://qa-a5-continuation.log.jsonl",FileAccess.WRITE)
	actor_file=FileAccess.open("user://qa-a5-continuation.actors.jsonl",FileAccess.WRITE)
	if out==null or actor_file==null:printerr("Cannot write separate disk evidence");quit(2);return
	var working:String=ProjectSettings.globalize_path(game.save_path)
	check(FileAccess.get_sha256(working)==expected_sha and FileAccess.get_sha256(base_origin)==ORIGINAL_SHA,"working and independently protected original synthetic SHA match before load")
	if failures>0 or not game.load_game(false):
		log_row("load_blocked",{"error":game.save_load_error,"expected_sha":expected_sha},true);game.save_enabled=false;quit(2);return
	check(is_equal_approx(float(game.time_min),4320.0+chunk_start) and is_equal_approx(float(game.calendar_minutes()),5400.0+chunk_start),"exact contiguous checkpoint world clock, no offline advancement")
	check(game.activity_scheduler_enabled(),"canonical timing enabled")
	check(game.npcs.size()==1000,"exact 1000 real saved NPC identities")
	check(int(game.player.get("budget",-1))==0 and int(game.player.get("donated",-1))==0 and int(game.player.get("vip",-1))==0,"saved ordinary F2P wallet mode")
	check(FileAccess.get_sha256(base_origin)==ORIGINAL_SHA and FileAccess.get_sha256(working)==expected_sha,"original and work copy still exact after non-offline load")
	if failures>0:game.save_enabled=false;quit(2);return
	var start:float=float(game.time_min)
	if chunk_start==0:
		base_day=calendar_day(game.calendar_minutes())
		# V1 ended at 18:00; previous 2h morning used 24 slots.
		daily_slots[base_day]=24;planned_sessions[base_day]=480
		player_ids=ids();latest_equip_xp=int(game.player.get("total_items",0))
		baseline_total=int(game.player.get("combat_stats_totals",{}).get("battles",0))
		var old:Array=game.player.get("combat_stats_history",[])
		baseline_history_count=old.size()
		for row in old:
			var receipt:String=str(row.get("receipt",""))
			check(not receipt.is_empty() and not seen_receipts.has(receipt),"baseline recent receipt identities are real and unique")
			seen_receipts[receipt]=true;previous_receipt_time=maxf(previous_receipt_time,float(row.get("time",-1)))
		check(baseline_total>=baseline_history_count,"baseline career total includes bounded old history")
	else:
		check(restore_policy(ProjectSettings.globalize_path("user://qa-a5-prior-policy.bin")),"exact prior controller state restored, never injected into Game")
		check(player_ids==ids(),"original real NPC IDs/classes at restart")
		check(int(game.player.get("combat_stats_totals",{}).get("battles",0))-baseline_total==new_receipts,"same-world cumulative receipt delta at restart")
		for row in game.player.get("combat_stats_history",[]):check(seen_receipts.has(str(row.get("receipt",""))),"no new/unseen receipt on non-offline load")
	if failures>0:game.save_enabled=false;quit(2);return
	game.activity_completed.connect(completed)
	log_row("base_loaded",{"expected_sha":expected_sha,"source":exact_source,"baseline":BASELINE,"runtime_change_not_asserted_identical":true,"chunk_start":chunk_start,"prior_archive_sha":prior_archive_sha,"old_career_total":baseline_total,"old_recent_history":baseline_history_count},true)
	snapshot("chunk_start_"+str(chunk_start))
	var sim:int=0
	while sim<CHUNK_MINUTES and failures==0:
		if sim%5==0:decide()
		var pre_wallet:Array=stable_wallet();var pre_active:bool=Scheduler.active_busy(game,"player")
		game.advance_minutes(1,false);sim+=1
		check(is_equal_approx(float(game.time_min),start+sim),"canonical chronological clock advanced one minute")
		check(int(game.player.get("budget",-1))==0 and int(game.player.get("donated",-1))==0 and int(game.player.get("vip",-1))==0,"F2P spending invariant")
		scan_player_receipts()
		if tick_new_passive>0 and tick_new_active==0 and not pre_active:
			var post_wallet:Array=stable_wallet()
			if pre_wallet==post_wallet:passive_asset_observations+=tick_new_passive
			else:passive_asset_ambiguous+=tick_new_passive
			log_row("passive_only_interval",{"passive_receipts":tick_new_passive,"wallet_before":pre_wallet,"wallet_after":post_wallet,"wallet_unchanged":pre_wallet==post_wallet,"note":"Minute-level, other world transactions may coincide."})
		if sim%5==0:
			public_forecast()
			if not Guild.guild_of(game,game.player).is_empty():guild_member_ever=true
			if first_full_friend.is_empty():
				for id in game.player.get("relations",{}):
					if str(game.player["relations"][id].get("kind",""))=="Друг":friendship_snapshot();break
		if pre_wallet!=stable_wallet():log_row("wallet_delta",{"before":pre_wallet,"after":stable_wallet(),"active_battle_receipts":tick_new_active,"passive_battle_receipts":tick_new_passive})
		if sim%60==0:log_row("hour_checkpoint",{"added_minutes":chunk_start+sim,"player":assets(),"energy":game.energy_of(),"online":game.online_count(),"gates":gates(),"counts":counts.duplicate()},true)
		if sim==CHUNK_MINUTES:
			check(ids()==player_ids,"all original 1000 identities and classes persist")
			check(FileAccess.get_sha256(base_origin)==ORIGINAL_SHA,"protected input unchanged")
			check(game.save_game(),"actual durable continuation checkpoint")
			log_row("disk_checkpoint",{"sha256":FileAccess.get_sha256(working),"added_minutes":sim},true)
			snapshot("added_"+str(chunk_start+sim))
	check(int(game.player.get("combat_stats_totals",{}).get("battles",0))-baseline_total==new_receipts,"new receipt count equals actual career total delta, never reclassify V1")
	check(FileAccess.get_sha256(base_origin)==ORIGINAL_SHA,"protected exact input retained at final")
	for day in daily_slots:check(int(daily_slots[day])<=84,"at most 84 chosen decision slots per calendar day including V1 boundary")
	var save_sha:String=FileAccess.get_sha256(working)
	var policy_path:String=ProjectSettings.globalize_path("user://qa-a5-policy-state.bin")
	var completed_chunk:bool=sim==CHUNK_MINUTES and failures==0
	if completed_chunk:check(write_policy(policy_path,save_sha,chunk_start+sim),"exact controller state checkpoint write/readback")
	completed_chunk=sim==CHUNK_MINUTES and failures==0
	var final:Dictionary={"source":exact_source,"baseline":BASELINE,"original_sha":ORIGINAL_SHA,"input_save_sha":expected_sha,"prior_archive_sha":prior_archive_sha,"output_save_sha":save_sha,"output_policy_sha":FileAccess.get_sha256(policy_path) if completed_chunk else "","chunk_start":chunk_start,"actual_added_minutes":chunk_start+sim,"required_added_minutes":total_minutes,"chunk_minutes":sim,"attempts":attempts,"new_receipts":new_receipts,"baseline_career_total":baseline_total,"counts":counts,"gates":gates(),"daily_slots":daily_slots,"passive_asset_unchanged":passive_asset_observations,"passive_asset_ambiguous":passive_asset_ambiguous,"checks":checks,"failures":failures,"chunk_complete":completed_chunk,"complete":completed_chunk and chunk_start+sim==total_minutes,"durable_actions":true}
	log_row("final",final,true);out.close();actor_file.close();game.save_enabled=false
	quit(0 if completed_chunk else 1)
