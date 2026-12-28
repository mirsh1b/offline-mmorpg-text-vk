extends RefCounted
## Temporary/persistent parties of actual player IDs; no phantom recruits.
const Combat=preload("res://scripts/combat.gd")
const Economy=preload("res://scripts/economy.gd")
const Seasons=preload("res://scripts/world_seasons.gd")
const Relations=preload("res://scripts/world_relations.gd")
const Career=preload("res://scripts/guild_career.gd")
const Guild=preload("res://scripts/guilds.gd")
const Scheduler=preload("res://scripts/activity_scheduler.gd")
const Locks=preload("res://scripts/group_activity_lock.gd")
const Worker=preload("res://scripts/activity_combat_worker.gd")
const ENERGY:int=15
const COOLDOWN:float=8.0
const MAX_PARTIES:int=150
const FRIEND_THRESHOLD:float=0.45

static func _bad(message:String)->Dictionary:
	return {"ok":false,"error":message}
static func _ok(data:Dictionary={})->Dictionary:
	data["ok"]=true;data["error"]=""
	return data
static func _nick(a:Dictionary)->String:
	return str(a.get("nick",a.get("name","Герой")))
static func _actor(game,id:String)->Dictionary:
	return game.get_actor(id)
static func _human_active(game,jid:String="")->bool:
	if Locks.participant_authorized(game,"player",jid):return true
	return not game.player.is_empty() and not game.offline_catchup_active and not game.player_resting and game.manual_pending.is_empty()
static func _timed(game)->bool:
	return game.has_method("activity_scheduler_enabled") and bool(game.activity_scheduler_enabled())
static func _busy(game,a:Dictionary)->bool:
	var id:String=str(a.get("id",""))
	if game.has_method("activity_busy") and bool(game.activity_busy(id)):return true
	if game.has_method("actor_in_manual_battle"):return bool(game.actor_in_manual_battle(id))
	if game.manual_pending.is_empty():return false
	var context:Dictionary=game.manual_pending.get("context",{})
	if id in context.get("left_ids",[]) or id in context.get("right_ids",[]) or id==str(context.get("npc_id","")):
		return true
	return false
static func _online(game,a:Dictionary,jid:String="")->bool:
	if a.is_empty():return false
	if Locks.participant_authorized(game,str(a.get("id","")),jid):return true
	return not _busy(game,a) and (_human_active(game) if str(a.get("id",""))=="player" else bool(a.get("online",false)))
static func role(a:Dictionary)->String:
	match str(a.get("class_id","warrior")):
		"warrior":return "Защитник"
		"assassin":return "Ближний бой"
		"berserker":return "Мощный ближний бой"
		"archer":return "Дальний физический урон"
		_:return "Магический урон"
static func get_party(game,id:String)->Dictionary:
	if id.is_empty():return {}
	for p in game.parties:
		if str(p.get("id",""))==id:return p
	return {}
static func party_of(game,a:Dictionary)->Dictionary:
	var p:Dictionary=get_party(game,str(a.get("party_id","")))
	return p if not p.is_empty() and str(a.get("id","")) in p["members"] else {}
static func members(game,id:String)->Array:
	var result:Array=[]
	var p:Dictionary=get_party(game,id)
	if p.is_empty():return result
	for aid in p["members"]:
		var a:Dictionary=_actor(game,str(aid))
		if not a.is_empty() and str(a.get("party_id",""))==id:result.append(a)
	return result
static func friendship(a:Dictionary,b:Dictionary)->float:
	return Relations.friendship(a,b)
static func _log(game,p:Dictionary,category:String,text:String,public_event:bool=false)->void:
	p["log"].append({"time":float(game.time_min),"category":category,"text":text})
	while p["log"].size()>45:p["log"].pop_front()
	if public_event:game.add_event("Пати",text)
static func _find(records:Array,id:String)->int:
	for i in range(records.size()):
		if str(records[i].get("actor_id",""))==id:return i
	return -1
static func _clear_requests(game,actor_id:String)->bool:
	var player_changed:bool=false
	for p in game.parties:
		for key in ["applications","invitations"]:
			for i in range(p[key].size()-1,-1,-1):
				if str(p[key][i].get("actor_id",""))==actor_id:
					player_changed=player_changed or actor_id=="player" or "player" in p["members"]
					p[key].remove_at(i)
	return player_changed
static func _player_has_request(p:Dictionary)->bool:
	return _find(p.get("applications",[]),"player")>=0 or _find(p.get("invitations",[]),"player")>=0
static func _gate(a:Dictionary,difficulty:String,dungeon_id:int,stage:int)->String:
	if a.is_empty():return "Герой не найден."
	if not Combat.mode_unlocked(a,difficulty):return Combat.mode_restriction(a,difficulty)
	var st:Dictionary=Combat.stage_info(dungeon_id,stage,difficulty)
	if st.is_empty():return "Неизвестный этап."
	if int(a.get("level",1))<int(st["min_level"]):return "Требуется %d уровень." % st["min_level"]
	if stage>int(a.get("progress",{}).get(Combat.progress_key(difficulty,dungeon_id),0))+1:return "Не пройден предыдущий этап."
	return ""
static func _available(game,a:Dictionary,difficulty:String,dungeon_id:int,stage:int,jid:String="")->String:
	if not _online(game,a,jid):return "Не в сети или занят."
	var gate:String=_gate(a,difficulty,dungeon_id,stage)
	if not gate.is_empty():return gate
	if game.energy_of(a)<ENERGY:return "Мало энергии."
	if _timed(game):
		var reserved:int=int(game.reserved_group_energy(a)) if game.has_method("reserved_group_energy") else Guild.reserved_energy(game,a)
		if game.energy_of(a)<ENERGY+maxi(0,reserved):return "Энергия сохранена для подтверждённого командного или гильдейского события."
	if float(a.get("party_next_at",0.0))>float(game.time_min):return "Отдыхает после группового боя."
	return ""
# Current real roster, not just its leader: old loot/treasury conflicts are
# directional, and a single actual friend still matters in a larger party.
static func _roster_grievance(a:Dictionary,roster:Array)->Dictionary:
	var result:Dictionary={"count":0,"severity":0.0,"kind":"","against":""}
	for other in roster:
		if a.get("id")==other.get("id"):continue
		var evidence:Dictionary=Relations.repeated_grievance(a,other)
		if float(evidence["severity"])>float(result["severity"]):
			result=evidence;result["against"]=str(other.get("id",""))
	return result

static func _roster_conflict(a:Dictionary,roster:Array)->float:
	var severity:float=0.0
	for other in roster:
		if a.get("id")==other.get("id"):continue
		severity=maxf(severity,float(Relations.repeated_grievance(a,other)["severity"]))
		severity=maxf(severity,float(Relations.repeated_grievance(other,a)["severity"]))
	return severity

static func _score(game,leader:Dictionary,a:Dictionary,roster:Array=[])->Dictionary:
	var trust:float=friendship(leader,a)
	var lp:float=maxf(1.0,float(Combat.power(leader)));var ap:float=maxf(1.0,float(Combat.power(a)))
	var ratio:float=ap/lp
	var gap:float=absf(log(ratio))
	var profile:Dictionary=a.get("profile",{})
	var social:float=float(profile.get("sociability",0.52))
	var risk:float=float(profile.get("risk",0.5))
	var activity:float=float(profile.get("activity",0.5))
	var evidence:Dictionary=Career.evidence(a,float(game.time_min))
	var rep:float=0.45*float(evidence["skill"])+0.30*float(evidence["reliability"])+0.25*float(evidence["team"])
	var peers:Array=roster.duplicate()
	if not leader in peers:peers.append(leader)
	var conflict:float=_roster_conflict(a,peers)
	var grievance:float=maxf(maxf(Relations.guild_grievance(a,leader),Relations.guild_grievance(leader,a)),conflict)
	var closest:float=trust
	for other in peers:closest=maxf(closest,friendship(other,a))
	var ranks:float=absf(float(a.get("rating",1000))-float(leader.get("rating",1000)))/800.0
	var same_guild:bool=not str(a.get("guild_id","")).is_empty() and str(a.get("guild_id",""))==str(leader.get("guild_id",""))
	var has_role:bool=role(leader)==role(a)
	for member in roster:
		if role(member)==role(a):has_role=true
	var gap_weight:float=lerpf(0.28,0.055,closest)
	var score:float=0.55 + trust*0.75 + social*0.22+activity*0.06+rep*0.10+risk*0.06 - gap*gap_weight-ranks*lerpf(0.10,0.02,trust)
	score+=0.12 if same_guild else 0.0
	score+=0.11 if not has_role else 0.0
	score+=maxf(0.0,closest-trust)*0.20
	score-=grievance*0.38
	return {"actor":a,"score":score,"friendship":trust,"power_ratio":ratio,"role":role(a),"acceptance":0.0 if conflict>=0.60 else clampf(score-0.18,0.06,0.92),"real_merit":rep,"closest_friendship":closest}
static func lfg_candidates(game,actor:Dictionary,difficulty:String="normal",dungeon_id:int=0,stage:int=1,count:int=10)->Array:
	var rows:Array=[]
	var roster:Array=members(game,str(actor.get("party_id","")))
	for a in game.npcs:
		if str(a["id"])==str(actor["id"]) or not _online(game,a) or not party_of(game,a).is_empty():continue
		var reason:String=_available(game,a,difficulty,dungeon_id,stage)
		if not reason.is_empty():continue
		var row:Dictionary=_score(game,actor,a,roster)
		row["reason"]="Не улажены повторные споры в составе." if float(row["acceptance"])<=0.0 else ""
		row["eligible"]=str(row["reason"]).is_empty()
		if row["eligible"]:rows.append(row)
	rows.sort_custom(func(x,y):return float(x["score"])>float(y["score"]))
	return rows.slice(0,mini(count,rows.size()))
static func list_open(game,actor:Dictionary)->Array:
	var result:Array=[]
	for p in game.parties:
		if p["members"].size()>=int(p["target_size"]) or not str(p.get("pending_battle","")).is_empty() or Locks.occupied(game,Locks.party_key(str(p["id"]))):continue
		if _available(game,actor,str(p["difficulty"]),int(p["dungeon_id"]),int(p["stage"])).is_empty():result.append(p)
	return result
static func _leader(p:Dictionary,a:Dictionary)->bool:
	return not p.is_empty() and str(p["leader_id"])==str(a.get("id",""))
static func _free_member(game,a:Dictionary,jid:String="")->bool:
	return _online(game,a,jid) and party_of(game,a).is_empty()
static func _goal(game,actor:Dictionary,helper:Dictionary={})->Dictionary:
	var best:Dictionary={"difficulty":"normal","dungeon_id":0,"stage":1}
	var score:float=-INF
	for difficulty in Combat.available_difficulties(actor):
		for d in Combat.dungeons(difficulty):
			var cleared:int=int(actor.get("progress",{}).get(Combat.progress_key(difficulty,d["id"]),0))
			var stage:int=mini(4,cleared+1)
			while stage>1 and not _gate(actor,difficulty,int(d["id"]),stage).is_empty():stage-=1
			if not _gate(actor,difficulty,int(d["id"]),stage).is_empty():continue
			if not helper.is_empty() and not _gate(helper,difficulty,int(d["id"]),stage).is_empty():continue
			var st:Dictionary=Combat.stage_info(d["id"],stage,difficulty)
			var value:float=float(st["xp"])*(1.3 if stage>cleared else 1.0)
			if value>score:
				score=value;best={"difficulty":difficulty,"dungeon_id":d["id"],"stage":stage}
	return best
static func create(game,actor:Dictionary,name:String,open_party:bool=true,target_size:int=3,jid:String="")->Dictionary:
	if jid.is_empty() and Locks.enabled(game):return Locks.request(game,actor,"party_create",{"name":name,"open_party":open_party,"target_size":target_size})
	if not jid.is_empty() and not Locks.authorized_action(game,str(actor.get("id","")),jid,"party_create",{"name":name,"open_party":open_party,"target_size":target_size}):return _bad("Действие группы не подтверждено.")
	if not _free_member(game,actor,jid):return _bad("Герой уже в пати или недоступен.")
	if game.parties.size()>=MAX_PARTIES:return _bad("Слишком много активных групп.")
	var clean:String=name.strip_edges().left(32)
	if clean.is_empty():clean="Пати "+_nick(actor)
	var id:String="party_%08x%08x" % [game.rng.randi(),game.rng.randi()]
	var goal:Dictionary=_goal(game,actor)
	var p:Dictionary={"id":id,"name":clean,"leader_id":str(actor["id"]),"members":[str(actor["id"])],"open":open_party,"target_size":clampi(target_size,2,5),
		"difficulty":goal["difficulty"],"dungeon_id":goal["dungeon_id"],"stage":goal["stage"],"applications":[],"invitations":[],"pending_battle":"",
		"next_action":float(game.time_min)+game.rng.randf_range(1.5,4.0),"next_dungeon_at":float(game.time_min),"last_result":{},"log":[],"created_min":float(game.time_min),"last_active":float(game.time_min),"fights":0,"wins":0,"member_since":{str(actor["id"]):float(game.time_min)}}
	game.parties.append(p);actor["party_id"]=id
	var cleared_player_request:bool=_clear_requests(game,str(actor["id"]))
	_log(game,p,"Состав","%s создал группу «%s»." % [_nick(actor),p["name"]])
	return _ok({"party":p,"message":"Группа создана.","player_group_changed":cleared_player_request})
static func set_goal(game,actor:Dictionary,dungeon_id:int,stage:int,difficulty:String="normal",target_size:int=3,open_party:bool=true,jid:String="")->Dictionary:
	if jid.is_empty() and Locks.enabled(game):return Locks.request(game,actor,"party_set_goal",{"dungeon_id":dungeon_id,"stage":stage,"difficulty":difficulty,"target_size":target_size,"open_party":open_party})
	if not jid.is_empty() and not Locks.authorized_action(game,str(actor.get("id","")),jid,"party_set_goal",{"dungeon_id":dungeon_id,"stage":stage,"difficulty":difficulty,"target_size":target_size,"open_party":open_party}):return _bad("Действие группы не подтверждено.")
	var p:Dictionary=party_of(game,actor)
	if not p.is_empty() and Locks.occupied(game,Locks.party_key(str(p["id"])),jid):return _bad("Другая групповая операция ещё выполняется.")
	if not _leader(p,actor):return _bad("Цель назначает лидер пати.")
	if not str(p["pending_battle"]).is_empty():return _bad("Бой уже идёт.")
	var reason:String=_gate(actor,difficulty,dungeon_id,stage)
	if not reason.is_empty():return _bad(reason)
	var changed:bool=p["difficulty"]!=difficulty or p["dungeon_id"]!=dungeon_id or p["stage"]!=stage or p["target_size"]!=clampi(target_size,2,5) or p["open"]!=open_party
	p["difficulty"]=difficulty;p["dungeon_id"]=dungeon_id;p["stage"]=stage;p["target_size"]=clampi(target_size,2,5);p["open"]=open_party
	p["last_active"]=float(game.time_min)
	if changed:_log(game,p,"Цель","%s обновил цель: %s, этап %d."%[_nick(actor),str(Combat.stage_info(dungeon_id,stage,difficulty).get("name","Подземелье")),stage])
	return _ok({"message":"Цель группы обновлена.","player_group_changed":changed and "player" in p["members"]})
static func _member_since(game,p:Dictionary)->Dictionary:
	if not p.has("member_since"):
		var since:Dictionary={}
		# Previous v4 records did not remember exact join times. Start the new
		# retention observation now rather than assigning imagined old tenure.
		for id in p["members"]:since[id]=float(game.time_min)
		p["member_since"]=since
	return p["member_since"]

static func _group_goal(game,p:Dictionary,leader:Dictionary)->Dictionary:
	var roster:Array=members(game,str(p["id"]))
	var best:Dictionary={};var high:float=-INF;var widest:int=0
	# Keeping the current successful stage is also a legitimate choice while
	# the weaker regular members catch up; don't compare only harder goals.
	var candidates:Array=[{"difficulty":p["difficulty"],"dungeon_id":p["dungeon_id"],"stage":p["stage"]}]
	for helper in roster:
		if helper["id"]==leader["id"]:continue
		var candidate:Dictionary=_goal(game,leader,helper)
		if not candidate in candidates:candidates.append(candidate)
	for goal in candidates:
		var coverage:int=0
		for member in roster:
			if _gate(member,str(goal["difficulty"]),int(goal["dungeon_id"]),int(goal["stage"])).is_empty():coverage+=1
		if coverage<2 or not _gate(leader,str(goal["difficulty"]),int(goal["dungeon_id"]),int(goal["stage"])).is_empty():continue
		var info:Dictionary=Combat.stage_info(int(goal["dungeon_id"]),int(goal["stage"]),str(goal["difficulty"]))
		var value:float=float(info.get("xp",0))*float(coverage)
		if coverage>widest or (coverage==widest and value>high):best=goal;high=value;widest=coverage
	return best

static func _join(game,a:Dictionary,p:Dictionary,jid:String="")->Dictionary:
	if not _free_member(game,a,jid) or p["members"].size()>=int(p["target_size"]) or not str(p["pending_battle"]).is_empty():return _bad("Группа недоступна.")
	var reason:String=_gate(a,str(p["difficulty"]),int(p["dungeon_id"]),int(p["stage"]))
	if not reason.is_empty():return _bad(reason)
	var since:Dictionary=_member_since(game,p)
	p["members"].append(str(a["id"]));since[str(a["id"])]=float(game.time_min);a["party_id"]=str(p["id"]);p["last_active"]=float(game.time_min)
	var cleared_player_request:bool=_clear_requests(game,str(a["id"]))
	_log(game,p,"Состав","%s вступил в группу." % _nick(a))
	return _ok({"party":p,"joined":true,"message":"Участник вступил в группу.","player_group_changed":cleared_player_request or "player" in p["members"]})
static func join(game,actor:Dictionary,party_id:String,jid:String="")->Dictionary:
	if jid.is_empty() and Locks.enabled(game):return Locks.request(game,actor,"party_join",{"party_id":party_id})
	if not jid.is_empty() and not Locks.authorized_action(game,str(actor.get("id","")),jid,"party_join",{"party_id":party_id}):return _bad("Действие группы не подтверждено.")
	var p:Dictionary=get_party(game,party_id)
	if not p.is_empty() and Locks.occupied(game,Locks.party_key(str(p["id"])),jid):return _bad("Другая групповая операция ещё выполняется.")
	if p.is_empty() or not _free_member(game,actor,jid) or p["members"].size()>=int(p["target_size"]):return _bad("Группа недоступна.")
	if bool(p["open"]):return _join(game,actor,p,jid)
	if _find(p["applications"],str(actor["id"]))>=0:return _bad("Заявка уже отправлена.")
	var reason:String=_gate(actor,str(p["difficulty"]),int(p["dungeon_id"]),int(p["stage"]))
	if not reason.is_empty():return _bad(reason)
	p["applications"].append({"actor_id":str(actor["id"]),"time":float(game.time_min)})
	return _ok({"pending":true,"message":"Заявка отправлена.","player_group_changed":"player" in p["members"]})
static func invite(game,actor:Dictionary,target_id:String,jid:String="")->Dictionary:
	if jid.is_empty() and Locks.enabled(game):return Locks.request(game,actor,"party_invite",{"target_id":target_id})
	if not jid.is_empty() and not Locks.authorized_action(game,str(actor.get("id","")),jid,"party_invite",{"target_id":target_id}):return _bad("Действие группы не подтверждено.")
	var p:Dictionary=party_of(game,actor);var target:Dictionary=_actor(game,target_id)
	if not p.is_empty() and Locks.occupied(game,Locks.party_key(str(p["id"])),jid):return _bad("Другая групповая операция ещё выполняется.")
	if not _leader(p,actor):return _bad("Приглашает лидер пати.")
	if not _free_member(game,target,jid) or p["members"].size()>=int(p["target_size"]) or not str(p["pending_battle"]).is_empty():return _bad("Герой недоступен.")
	var reason:String=_gate(target,str(p["difficulty"]),int(p["dungeon_id"]),int(p["stage"]))
	if not reason.is_empty():return _bad(reason)
	if _find(p["invitations"],target_id)>=0:return _bad("Приглашение уже отправлено.")
	p["invitations"].append({"actor_id":target_id,"by":str(actor["id"]),"time":float(game.time_min)})
	_log(game,p,"Приглашения","%s пригласил %s." % [_nick(actor),_nick(target)])
	if target_id=="player":
		game.add_event("Пати","%s предлагает пати «%s»%s." % [_nick(actor),p["name"]," и готов помочь" if friendship(actor,target)>=FRIEND_THRESHOLD else ""])
	return _ok({"pending":true,"message":"Приглашение отправлено. Решение принимает герой.","player_group_changed":target_id=="player" or "player" in p["members"]})
static func respond_invite(game,actor:Dictionary,party_id:String,accept:bool,jid:String="")->Dictionary:
	if jid.is_empty() and Locks.enabled(game):return Locks.request(game,actor,"party_respond_invite",{"party_id":party_id,"accept":accept})
	if not jid.is_empty() and not Locks.authorized_action(game,str(actor.get("id","")),jid,"party_respond_invite",{"party_id":party_id,"accept":accept}):return _bad("Действие группы не подтверждено.")
	var p:Dictionary=get_party(game,party_id)
	if not p.is_empty() and Locks.occupied(game,Locks.party_key(str(p["id"])),jid):return _bad("Другая групповая операция ещё выполняется.")
	if p.is_empty():return _bad("Группа больше не существует.")
	var i:int=_find(p["invitations"],str(actor["id"]))
	if i<0:return _bad("Приглашение не найдено.")
	if accept:return _join(game,actor,p,jid)
	p["invitations"].remove_at(i)
	_log(game,p,"Приглашения","%s отклонил приглашение." % _nick(actor))
	return _ok({"message":"Приглашение отклонено.","player_group_changed":"player" in p["members"]})
static func decide_application(game,actor:Dictionary,applicant_id:String,accept:bool,jid:String="")->Dictionary:
	if jid.is_empty() and Locks.enabled(game):return Locks.request(game,actor,"party_decide_application",{"applicant_id":applicant_id,"accept":accept})
	if not jid.is_empty() and not Locks.authorized_action(game,str(actor.get("id","")),jid,"party_decide_application",{"applicant_id":applicant_id,"accept":accept}):return _bad("Действие группы не подтверждено.")
	var p:Dictionary=party_of(game,actor)
	if not p.is_empty() and Locks.occupied(game,Locks.party_key(str(p["id"])),jid):return _bad("Другая групповая операция ещё выполняется.")
	if not _leader(p,actor):return _bad("Заявки рассматривает лидер.")
	var i:int=_find(p["applications"],applicant_id)
	if i<0:return _bad("Заявка не найдена.")
	var a:Dictionary=_actor(game,applicant_id)
	if accept and not a.is_empty():return _join(game,a,p,jid)
	p["applications"].remove_at(i)
	return _ok({"message":"Заявка отклонена.","player_group_changed":applicant_id=="player" or "player" in p["members"]})
static func _dissolve(game,p:Dictionary)->void:
	for a in members(game,str(p["id"])):a["party_id"]=""
	game.parties.erase(p)
static func disband(game,actor:Dictionary,jid:String="")->Dictionary:
	if jid.is_empty() and Locks.enabled(game):return Locks.request(game,actor,"party_disband",{})
	if not jid.is_empty() and not Locks.authorized_action(game,str(actor.get("id","")),jid,"party_disband",{}):return _bad("Действие группы не подтверждено.")
	var p:Dictionary=party_of(game,actor)
	if not p.is_empty() and Locks.occupied(game,Locks.party_key(str(p["id"])),jid):return _bad("Другая групповая операция ещё выполняется.")
	if not _leader(p,actor):return _bad("Распускает лидер.")
	if not str(p["pending_battle"]).is_empty():return _bad("Групповой бой ещё идёт.")
	var player_changed:bool="player" in p["members"] or _player_has_request(p)
	_dissolve(game,p)
	return _ok({"message":"Группа распущена.","player_group_changed":player_changed})
static func leave(game,actor:Dictionary,jid:String="")->Dictionary:
	if jid.is_empty() and Locks.enabled(game):return Locks.request(game,actor,"party_leave",{})
	if not jid.is_empty() and not Locks.authorized_action(game,str(actor.get("id","")),jid,"party_leave",{}):return _bad("Действие группы не подтверждено.")
	var p:Dictionary=party_of(game,actor)
	if not p.is_empty() and Locks.occupied(game,Locks.party_key(str(p["id"])),jid):return _bad("Другая групповая операция ещё выполняется.")
	if p.is_empty():return _bad("Вы не в группе.")
	if not str(p["pending_battle"]).is_empty():return _bad("Групповой бой ещё идёт.")
	var player_changed:bool="player" in p["members"] or (p["members"].size()==1 and _player_has_request(p))
	var disagreement:Dictionary=_roster_grievance(actor,members(game,str(p["id"])))
	_member_since(game,p).erase(str(actor["id"]))
	p["members"].erase(str(actor["id"]));actor["party_id"]="";p["last_active"]=float(game.time_min)
	var reason:String="; остаётся неулаженный спор о казне" if disagreement["kind"]=="treasury" else "; остаётся неулаженный спор о добыче"
	_log(game,p,"Состав","%s покинул группу%s."%[_nick(actor),reason if float(disagreement["severity"])>=0.60 else ""])
	if p["members"].is_empty():game.parties.erase(p)
	elif _leader(p,actor):
		p["leader_id"]=str(p["members"][0])
		for id in p["members"]:
			if str(id)!="player":p["leader_id"]=str(id);break
		_log(game,p,"Состав","%s продолжает вести реальный оставшийся состав."%_nick(_actor(game,str(p["leader_id"]))))
	return _ok({"message":"Вы вышли из группы.","player_group_changed":player_changed})
static func kick(game,actor:Dictionary,target_id:String,jid:String="")->Dictionary:
	if jid.is_empty() and Locks.enabled(game):return Locks.request(game,actor,"party_kick",{"target_id":target_id})
	if not jid.is_empty() and not Locks.authorized_action(game,str(actor.get("id","")),jid,"party_kick",{"target_id":target_id}):return _bad("Действие группы не подтверждено.")
	var p:Dictionary=party_of(game,actor)
	if not p.is_empty() and Locks.occupied(game,Locks.party_key(str(p["id"])),jid):return _bad("Другая групповая операция ещё выполняется.")
	if not _leader(p,actor) or target_id==str(actor["id"]) or not target_id in p["members"]:return _bad("Нельзя исключить этого героя.")
	if not str(p["pending_battle"]).is_empty():return _bad("Групповой бой ещё идёт.")
	var player_changed:bool="player" in p["members"]
	var target:Dictionary=_actor(game,target_id)
	_member_since(game,p).erase(target_id)
	p["members"].erase(target_id);p["last_active"]=float(game.time_min)
	if not target.is_empty():target["party_id"]=""
	_log(game,p,"Состав","%s исключил %s из группы."%[_nick(actor),_nick(target)])
	return _ok({"message":"Участник исключён.","player_group_changed":player_changed})

static func _plan(game,actor:Dictionary,dungeon_id:int,stage:int,difficulty:String,preferred:Array)->Dictionary:
	var p:Dictionary=party_of(game,actor)
	if p.is_empty():return _bad("Сначала создайте или вступите в пати.")
	if Locks.occupied(game,Locks.party_key(str(p["id"]))):return _bad("Группа согласует состав или цель.")
	if not str(p["pending_battle"]).is_empty():return _bad("Группа уже сражается.")
	if float(game.time_min)<float(p["next_dungeon_at"]):return _bad("Группа отдыхает.")
	if not _leader(p,actor) and (dungeon_id!=int(p["dungeon_id"]) or stage!=int(p["stage"]) or difficulty!=str(p["difficulty"])):
		return _bad("Выберите назначенную лидером цель.")
	var human:bool=str(actor["id"])=="player"
	if not human and "player" in p["members"]:return _bad("Ожидаем решения игрока.")
	var roster:Array=members(game,str(p["id"]))
	var team:Array=[actor]
	var ids:Dictionary={str(actor["id"]):true}
	if not preferred.is_empty():
		for aid in preferred:
			var id:String=str(aid)
			if ids.has(id):continue
			var a:Dictionary=_actor(game,id)
			if a.is_empty() or party_of(game,a)!=p:return _bad("В составе нет такого участника.")
			ids[id]=true;team.append(a)
	else:
		for a in roster:
			if ids.has(str(a["id"])) or not _available(game,a,difficulty,dungeon_id,stage).is_empty():continue
			ids[str(a["id"])]=true;team.append(a)
			if team.size()>=mini(5,int(p["target_size"])):break
	if team.size()<2 or team.size()>5:return _bad("Нужны 2–5 реальных готовых героев.")
	var contexts:Dictionary={}
	for a in team:
		var reason:String=_available(game,a,difficulty,dungeon_id,stage)
		if not reason.is_empty():return _bad("%s: %s" % [_nick(a),reason])
		var ctx:Dictionary=game._dungeon_context(a,dungeon_id,stage,difficulty)
		if not bool(ctx.get("ok",false)):return _bad("%s: условия этапа не выполнены." % _nick(a))
		ctx["skip_battle_stats"]=true
		contexts[str(a["id"])]=ctx
	var foes:Array=Combat.party_encounter(dungeon_id,stage,difficulty)
	if foes.is_empty():return _bad("Групповое подземелье не найдено.")
	var nonce:String="%s:scheduled:%d"%[p["id"],int(p["fights"])+1]
	var left_ids:Array=[];var right_ids:Array=[]
	for a in team:left_ids.append(str(a["id"]))
	for e in foes:right_ids.append(str(e["id"]))
	var ctx:Dictionary={"kind":"party_dungeon","nonce":nonce,"party_id":p["id"],"actor_id":actor["id"],"difficulty":difficulty,"dungeon_id":dungeon_id,"stage":stage,
		"title":"Пати · "+str(contexts[str(actor["id"])]["title"]),"left_ids":left_ids,"right_ids":right_ids,"participants":left_ids,"reserved_energy":ENERGY,"started_at":float(game.time_min),"member_contexts":contexts}
	return _ok({"context":ctx,"left":team,"right":foes})

static func _prepare(game,actor:Dictionary,dungeon_id:int,stage:int,difficulty:String,preferred:Array)->Dictionary:
	var plan=_plan(game,actor,dungeon_id,stage,difficulty,preferred)
	if not bool(plan["ok"]):return plan
	var ctx:Dictionary=plan["context"];var p=get_party(game,str(ctx["party_id"]))
	# Immediate compatibility path only. Canonical timed Game must reserve
	# all energy and participants atomically through start_scheduled below.
	var before:Dictionary={}
	for a in plan["left"]:
		var id:String=str(a["id"])
		before[id]={"energy":a.get("energy",100.0),"energy_time":a.get("energy_time",0.0),"had_energy":a.has("energy"),"had_time":a.has("energy_time")}
		if not game._consume_energy(a,"party_dungeon"):
			for aid in before:
				var old:Dictionary=_actor(game,aid);var entry:Dictionary=before[aid]
				if entry["had_energy"]:old["energy"]=entry["energy"]
				else:old.erase("energy")
				if entry["had_time"]:old["energy_time"]=entry["energy_time"]
				else:old.erase("energy_time")
			return _bad("Не хватило энергии.")
	for a in plan["left"]:
		var id:String=str(a["id"]);a["party_next_at"]=float(game.time_min)+COOLDOWN
		if game.has_method("_new_activity_receipt"):ctx["member_contexts"][id]["activity_receipt_id"]=game._new_activity_receipt(a,"party_dungeon")
	ctx["nonce"]="%s:battle:%d:%08x"%[p["id"],int(p["fights"])+1,game.rng.randi()]
	p["pending_battle"]=ctx["nonce"];p["next_dungeon_at"]=float(game.time_min)+COOLDOWN;p["last_active"]=float(game.time_min)
	return plan
static func prepare_scheduled(game,actor:Dictionary,dungeon_id:int,stage:int,difficulty:String="normal",member_ids:Array=[],manual:bool=false)->Dictionary:
	if manual and str(actor.get("id",""))!="player":return _bad("Ручной режим доступен реальному игроку.")
	var plan=_plan(game,actor,dungeon_id,stage,difficulty,member_ids)
	if not bool(plan["ok"]):return plan
	var p=get_party(game,str(plan["context"]["party_id"]))
	# Preserve exact own mode fields for same-transaction rollback if the
	# player's durable reservation save fails before any worker is started.
	plan["context"]["rollback_party_last_active"]=p["last_active"]
	plan["context"]["rollback_pending_activity_present"]=p.has("pending_activity")
	plan["context"]["rollback_pending_activity"]=p.get("pending_activity","")
	var costs:Dictionary={}
	for id in plan["context"]["left_ids"]:costs[id]=ENERGY
	plan["left"]=plan["left"].map(func(a):return Worker.project_actor(a));plan["right"]=plan["right"].map(func(a):return Worker.project_actor(a))
	plan["costs"]=costs;plan["options"]={"controlled_ids":[str(actor["id"])] if manual else [],"detailed":str(actor["id"])=="player","rule":"normal","starting_hp":[]}
	return plan
static func start_scheduled(game,actor:Dictionary,dungeon_id:int,stage:int,difficulty:String="normal",member_ids:Array=[],manual:bool=false)->Dictionary:
	var plan=prepare_scheduled(game,actor,dungeon_id,stage,difficulty,member_ids,manual)
	if not bool(plan["ok"]):return plan
	var ctx:Dictionary=plan["context"];var p=get_party(game,str(ctx["party_id"]))
	var reserved=Scheduler.reserve_combat(game,"party_dungeon",ctx,plan["left"],plan["right"],plan["costs"],plan["options"])
	if not bool(reserved["ok"]):return reserved
	# Commit own mode lock only in the same main-thread reservation transaction.
	if p.is_empty() or not str(p["pending_battle"]).is_empty() or not ctx["left_ids"].all(func(id):return id in p["members"]):
		Scheduler.rollback_start(game,str(reserved["job_id"]));return _bad("Состав пати изменился до старта.")
	p["pending_battle"]=ctx["nonce"];p["pending_activity"]=reserved["job_id"];p["last_active"]=float(game.time_min)
	reserved["scheduled"]=true;reserved["title"]=ctx["title"];return reserved
static func rollback_scheduled_start(game,job_id:String)->bool:
	var j=Scheduler.job(game,job_id)
	if j.is_empty() or j["status"]!="reserved" or j["kind"]!="party_dungeon" or bool(j.get("legacy",false)):return false
	var ctx:Dictionary=j["context"];var p=get_party(game,str(ctx["party_id"]))
	if p.is_empty() or p.get("pending_battle")!=ctx["nonce"] or p.get("pending_activity")!=job_id or not ctx.has("rollback_party_last_active") or not ctx.get("rollback_pending_activity_present") is bool or not ctx.get("rollback_pending_activity") is String:return false
	if not Scheduler.rollback_start(game,job_id):return false
	p["pending_battle"]="";p["last_active"]=ctx["rollback_party_last_active"]
	if bool(ctx["rollback_pending_activity_present"]):p["pending_activity"]=ctx["rollback_pending_activity"]
	else:p.erase("pending_activity")
	return true
static func run_dungeon(game,actor:Dictionary,dungeon_id:int,stage:int,difficulty:String="normal",member_ids:Array=[])->Dictionary:
	if _timed(game):return start_scheduled(game,actor,dungeon_id,stage,difficulty,member_ids,false)
	var prep:Dictionary=_prepare(game,actor,dungeon_id,stage,difficulty,member_ids)
	if not prep["ok"]:return prep
	var result:Dictionary=Combat.team_fight(prep["left"],prep["right"],game.rng,str(actor["id"])=="player")
	return finish_manual(game,prep["context"],result)
static func begin_manual(game,actor:Dictionary,dungeon_id:int,stage:int,difficulty:String="normal",member_ids:Array=[])->Dictionary:
	if _timed(game):return start_scheduled(game,actor,dungeon_id,stage,difficulty,member_ids,true)
	var prep:Dictionary=_prepare(game,actor,dungeon_id,stage,difficulty,member_ids)
	if not prep["ok"]:return prep
	var rng:=RandomNumberGenerator.new()
	rng.seed=game.rng.randi()
	var session:Dictionary=Combat.begin_battle(prep["left"],prep["right"],rng,[str(actor["id"])],true)
	return _ok({"context":prep["context"],"session":session})
static func begin_manual_dungeon(game,actor:Dictionary,dungeon_id:int,stage:int,difficulty:String="normal",member_ids:Array=[])->Dictionary:
	return begin_manual(game,actor,dungeon_id,stage,difficulty,member_ids)
static func _metric(a:Dictionary,key:String,delta:int=1)->void:
	if a.has("metrics"):a["metrics"][key]=int(a["metrics"].get(key,0))+delta
	Seasons.metric(a,key,delta)
static func finish_manual(game,context:Dictionary,result:Dictionary)->Dictionary:
	return _settle_party(game,context,result)
static func settle_scheduled(game,packet:Dictionary)->Dictionary:
	var id=str(packet.get("job_id",""));var j=Scheduler.job(game,id)
	if j.is_empty() or j["status"]!="settling" or j["kind"]!="party_dungeon" or j["context"]!=packet.get("context",{}) or j["digest"]!=Worker.digest(packet.get("result",{})) or j["reward_seed"]!=packet.get("reward_seed") or j["end_ms"]!=Scheduler.now_ms(game):return _bad("Нет подтверждённого завершения подземелья пати.")
	var ctx:Dictionary=j["context"]
	if j["real_ids"]!=ctx.get("left_ids",[]):return _bad("Некорректный резерв пати.")
	for aid in j["real_ids"]:
		if int(j["costs"].get(aid,-1))!=ENERGY:return _bad("Некорректная энергия участника пати.")
	return _settle_party(game,ctx,packet["result"].duplicate(true),id,int(j["reward_seed"]),bool(j.get("legacy",false)))
static func _settle_party(game,context:Dictionary,result:Dictionary,job_id:String="",reward_seed:int=-1,legacy:bool=false)->Dictionary:
	var p:Dictionary=get_party(game,str(context.get("party_id","")))
	if p.is_empty() or str(context.get("nonce","")).is_empty() or str(p["pending_battle"])!=str(context["nonce"]) or not bool(result.get("ok",false)) or int(result.get("winner",-1)) not in [0,1]:
		return _bad("Результат группы уже учтён или некорректен.")
	var left:Array=[];var right:Array=[]
	for row in result.get("initial_units",[]):
		(left if int(row["side"])==0 else right).append(str(row["id"]))
	if left!=context["left_ids"] or right!=context["right_ids"]:return _bad("Неверный состав реального боя.")
	if not job_id.is_empty() and not legacy:
		if str(p.get("pending_activity",""))!=job_id:return _bad("Нет подтвержденной блокировки пати.")
	elif not str(p.get("pending_activity","" )).is_empty():return _bad("Паузу пати снимает только её каноническое завершение.")
	# Validate every real actor and member context BEFORE any reward/receipt.
	if left.size()<2 or left.size()>5 or not context.get("member_contexts") is Dictionary or context["member_contexts"].size()!=left.size():return _bad("Неполный реальный состав пати.")
	var actual:Dictionary={}
	for i in left.size():
		var aid:String=left[i];var a:Dictionary=_actor(game,aid);var ctx:Variant=context["member_contexts"].get(aid);var report:Variant=result.get("contributions",{}).get(aid)
		if a.is_empty() or actual.has(aid) or not aid in p["members"] or party_of(game,a)!=p or not ctx is Dictionary or not report is Dictionary or report.get("id")!=aid or report.get("side")!=0 or report.get("index")!=i:return _bad("Участник пати или его боевой контекст не найден.")
		if ctx.get("dungeon_id")!=context["dungeon_id"] or ctx.get("stage")!=context["stage"] or ctx.get("difficulty")!=context["difficulty"]:return _bad("Контекст этапа участника изменился.")
		actual[aid]=a
	p.erase("pending_activity")
	p["pending_battle"]="";p["last_receipt"]=str(context["nonce"]);p["fights"]+=1
	var won:bool=bool(result["won"])
	if won:p["wins"]+=1
	p["next_dungeon_at"]=maxf(float(p["next_dungeon_at"]),float(game.time_min)+COOLDOWN)
	var rewards:Dictionary={};var participants:Array=[]
	for id in context["left_ids"]:
		var a:Dictionary=actual[id]
		participants.append(a)
		a["party_next_at"]=maxf(float(a.get("party_next_at",0.0)),float(game.time_min)+COOLDOWN)
		var ctx:Dictionary=context["member_contexts"][id].duplicate(true)
		if not job_id.is_empty():
			ctx["reward_seed"]=hash(str(reward_seed)+":"+str(id))
			if not ctx.has("activity_receipt_id") and game.has_method("_new_activity_receipt"):ctx["activity_receipt_id"]=game._new_activity_receipt(a,"party_dungeon")
		# Each member independently settles the real, level-gated stage. Never
		# reuse another participant's item/reward dictionary.
		var one:Dictionary=result.duplicate(false)
		var completed:Dictionary=game._complete_dungeon(a,ctx,one)
		var reward:Dictionary=completed.get("reward",{})
		rewards[id]=reward
		_metric(a,"party_fights");_metric(a,"pve_attempts")
		_metric(a,"party_wins" if won else "party_losses")
		_metric(a,"dungeon_wins" if won else "dungeon_losses")
		if won and context["difficulty"]!="normal":_metric(a,str(context["difficulty"])+"_wins")
		if won:
			_metric(a,"gold_earned",int(reward.get("gold",0)));_metric(a,"xp_earned",int(reward.get("xp",0)))
			for item in reward.get("items",[]):
				_metric(a,"items_won")
				if int(item["rarity"])>=2:_metric(a,"rare_drops")
				if int(item["rarity"])==4:_metric(a,"legendary_drops")
				if int(item["rarity"])==5:
					_metric(a,"mythic_drops")
					if item["slot"]=="weapon":_metric(a,"mythic_weapon_drops")
			if id!="player" and job_id.is_empty():Economy.quick_equip(a) # timed NPC equipment maintenance follows its own shared activity rules
	if not bool(result.get("forfeit",false)):Relations.record_party(game,participants,won,"Пати",str(context["nonce"]),Relations.initial_levels(result))
	var text:String="«%s»: %s — %s. Участников %d." % [p["name"],context["title"],"победа" if won else "поражение",participants.size()]
	p["last_result"]={"time":float(game.time_min),"won":won,"participants":context["left_ids"],"difficulty":context["difficulty"],"dungeon_id":context["dungeon_id"],"stage":context["stage"],"summary":text,"contributions":result.get("contributions",{}),"scoreboard":result.get("scoreboard",[]),"mvp":result.get("mvp",{})}
	_log(game,p,"Подземелье",text,true)
	result["title"]=context["title"];result["kind"]="party_dungeon";result["summary"]=text
	result["participants"]=context["left_ids"];result["receipt"]=str(context["nonce"]);result["reward"]=rewards.get(str(context["actor_id"]),{});result["individual_rewards"]=rewards
	if game.has_method("record_battle_stats"):game.record_battle_stats(result,"party_dungeon",str(context["nonce"]))
	# Scheduled goal advancement runs later, after participant and party locks
	# release. The previous nested set_goal request during settlement could
	# never reserve its actual action while the leader was still occupied.
	return result

static func offer_help(game,npc:Dictionary,player:Dictionary,jid:String="")->Dictionary:
	if jid.is_empty() and Locks.enabled(game):return Locks.request(game,player,"party_offer_help",{"target_id":str(npc.get("id",""))})
	if not jid.is_empty() and not Locks.authorized_action(game,"player",jid,"party_offer_help",{"target_id":str(npc.get("id",""))}):return _bad("Просьба о помощи не подтверждена.")
	# Called only by the actual player's explicit social dialogue option.
	# Friendship expands willingness; it does not invent a ready opponent or guarantee success.
	if npc.is_empty() or player.is_empty() or str(player.get("id",""))!="player":
		return _bad("Герой недоступен.")
	if not _human_active(game,jid) or not _online(game,npc,jid):
		return _ok({"accepted":false,"message":"Сейчас не могу: я не в сети или занят."})
	var trust:float=friendship(npc,player)
	if trust<FRIEND_THRESHOLD:
		return _ok({"accepted":false,"message":"Мы пока не настолько хорошо знакомы для такой помощи."})
	if float(npc.get("party_help_next_at",0.0))>float(game.time_min):
		return _ok({"accepted":false,"message":"Дай немного времени, я ещё не готов к новой группе."})
	var npc_party:Dictionary=party_of(game,npc)
	var player_party:Dictionary=party_of(game,player)
	if not npc_party.is_empty() and (not player_party.is_empty() and npc_party!=player_party):
		return _ok({"accepted":false,"message":"Сейчас я уже в другом отряде."})
	if game.energy_of(npc)<ENERGY or game.energy_of(player)<ENERGY or float(npc.get("fatigue",0.0))>0.92:
		return _ok({"accepted":false,"message":"Нужно отдохнуть и восстановить энергию."})
	var goal:Dictionary=_goal(game,player,npc)
	if not player_party.is_empty():
		goal={"difficulty":player_party["difficulty"],"dungeon_id":player_party["dungeon_id"],"stage":player_party["stage"]}
	elif not npc_party.is_empty():
		goal={"difficulty":npc_party["difficulty"],"dungeon_id":npc_party["dungeon_id"],"stage":npc_party["stage"]}
	for a in [npc,player]:
		var reason:String=_available(game,a,str(goal["difficulty"]),int(goal["dungeon_id"]),int(goal["stage"]),jid)
		if not reason.is_empty():
			return _ok({"accepted":false,"message":"Не смогу на этот этап: "+reason})
	# Time, fatigue, personality and trust determine the independent response.
	npc["party_help_next_at"]=float(game.time_min)+20.0
	var willingness:float=float(_score(game,player,npc)["acceptance"])
	willingness*=1.0-0.44*float(npc.get("fatigue",0.0))
	if float(npc.get("session_end",game.time_min+60.0))-float(game.time_min)<8.0:willingness*=0.45
	if game.rng.randf()>clampf(willingness,0.10,0.92):
		return _ok({"accepted":false,"message":"Сегодня не получится, у меня другие планы. Давай позже."})
	if not player_party.is_empty():
		if npc_party==player_party:return _ok({"accepted":true,"party_id":player_party["id"],"message":"Я уже в твоём отряде, готов помогать."})
		if not _leader(player_party,player):return _ok({"accepted":false,"message":"Пусть лидер вашей группы пригласит меня."})
		var invited:Dictionary=invite(game,player,str(npc["id"]),jid)
		if not invited["ok"]:return _ok({"accepted":false,"message":str(invited["error"])})
		var joined:Dictionary=respond_invite(game,npc,str(player_party["id"]),true,jid)
		return _ok({"accepted":bool(joined["ok"]),"party_id":player_party["id"],"message":"Вступил в твой отряд. Можем вместе пройти этап." if joined["ok"] else str(joined["error"])})
	if not npc_party.is_empty():
		if not _leader(npc_party,npc):return _ok({"accepted":false,"message":"Я в чужом отряде, не могу приглашать."})
		var invited:Dictionary=invite(game,npc,str(player["id"]),jid)
		return _ok({"accepted":bool(invited["ok"]),"party_id":npc_party["id"],"message":"Пригласил тебя в отряд, присоединяйся." if invited["ok"] else str(invited["error"])})
	var made:Dictionary=create(game,npc,"Пати друзей · "+_nick(npc),true,3,jid)
	if not made["ok"]:return _ok({"accepted":false,"message":str(made["error"])})
	set_goal(game,npc,int(goal["dungeon_id"]),int(goal["stage"]),str(goal["difficulty"]),3,true,jid)
	var group:Dictionary=made["party"]
	var invited:Dictionary=invite(game,npc,str(player["id"]),jid)
	return _ok({"accepted":bool(invited["ok"]),"party_id":group["id"],"message":"Создал группу для нашего доступного этапа. Приглашение у тебя!" if invited["ok"] else str(invited["error"])})

static func _friend_offer(game,a:Dictionary)->bool:
	if not _human_active(game) or not party_of(game,game.player).is_empty() or not party_of(game,a).is_empty():return false
	var trust:float=friendship(a,game.player)
	if trust<FRIEND_THRESHOLD or game.energy_of(a)<ENERGY or game.energy_of(game.player)<ENERGY or float(a.get("party_help_next_at",0.0))>float(game.time_min):return false
	if Combat.power(a)<Combat.power(game.player)*1.15:return false
	var profile:Dictionary=a.get("profile",{})
	if game.rng.randf()>0.035+trust*0.16+float(profile.get("sociability",0.5))*0.06:return false
	if Locks.enabled(game):return bool(Locks.request(game,a,"party_friend_offer",{"target_id":"player"}).get("ok",false))
	return bool(finish_friend_offer(game,a).get("ok",false))
static func finish_friend_offer(game,a:Dictionary,jid:String="")->Dictionary:
	# The NPC's original voluntary decision is made once at enqueue time.
	# No reroll, forced human acceptance, or instant group on a failed job.
	if not jid.is_empty() and not Locks.authorized_action(game,str(a.get("id","")),jid,"party_friend_offer",{"target_id":"player"}):return _bad("Инициатива героя не подтверждена.")
	if not _human_active(game) or not _online(game,a,jid) or not party_of(game,game.player).is_empty() or not party_of(game,a).is_empty():return _bad("Друг сейчас недоступен.")
	if friendship(a,game.player)<FRIEND_THRESHOLD or game.energy_of(a)<ENERGY or game.energy_of(game.player)<ENERGY or float(a.get("party_help_next_at",0.0))>float(game.time_min) or Combat.power(a)<Combat.power(game.player)*1.15:return _bad("Друг не готов к походу.")
	var goal:Dictionary=_goal(game,game.player,a)
	var made:Dictionary=create(game,a,"Пати друзей · "+_nick(a),true,3,jid)
	if not made["ok"]:return made
	a["party_help_next_at"]=float(game.time_min)+20.0
	set_goal(game,a,int(goal["dungeon_id"]),int(goal["stage"]),str(goal["difficulty"]),3,true,jid)
	var offered:Dictionary=invite(game,a,str(game.player["id"]),jid)
	if not offered.get("ok",false) and made.get("player_group_changed",false):
		return _ok({"accepted":false,"party_id":str(made["party"]["id"]),"message":str(offered.get("error","Приглашение не отправлено.")),"player_group_changed":true})
	return offered
static func _candidate_sample(game,leader:Dictionary,p:Dictionary)->Array:
	var rows:Array=[];var seen:Dictionary={};var roster:Array=members(game,str(p["id"]))
	var ids:Array=[]
	# Existing trusted contacts are considered before an unbiased sample.
	for aid in leader.get("relations",{}):ids.append(str(aid))
	for i in range(24):
		var index:int=game.rng.randi_range(-1 if _human_active(game) else 0,game.npcs.size()-1)
		ids.append(str(game.player["id"]) if index<0 else str(game.npcs[index]["id"]))
	for id in ids:
		if seen.has(id):continue
		seen[id]=true
		var a:Dictionary=_actor(game,id)
		if not _free_member(game,a) or id==str(leader["id"]) or not _available(game,a,str(p["difficulty"]),int(p["dungeon_id"]),int(p["stage"])).is_empty():continue
		if _find(p["invitations"],id)>=0:continue
		var row:Dictionary=_score(game,leader,a,roster)
		if float(row["acceptance"])>0.0:rows.append(row)
	rows.sort_custom(func(x,y):return float(x["score"])>float(y["score"]))
	return rows
static func actor_action(game,a:Dictionary)->bool:
	if a.is_empty() or str(a["id"])=="player" or not _online(game,a):return false
	var p:Dictionary=party_of(game,a)
	if p.is_empty():
		for group in game.parties:
			var index:int=_find(group["invitations"],str(a["id"]))
			if index<0:continue
			var inviter:Dictionary=_actor(game,str(group["invitations"][index]["by"]))
			if inviter.is_empty():continue
			var score:Dictionary=_score(game,inviter,a,members(game,str(group["id"])))
			var available:bool=_available(game,a,str(group["difficulty"]),int(group["dungeon_id"]),int(group["stage"])).is_empty()
			var accept:bool=available and game.rng.randf()<float(score["acceptance"])
			var response:Dictionary=respond_invite(game,a,str(group["id"]),accept)
			if response["ok"]:
				a["activity"]="Решает вопрос о вступлении" if bool(response.get("scheduled",false)) else ("Вступил в пати" if accept else "Отказался от пати")
				return true
		if _friend_offer(game,a):a["activity"]="Предлагает другу помощь в пати";return true
		if game.energy_of(a)<ENERGY:return false
		var candidates:Array=list_open(game,a)
		if not candidates.is_empty() and game.rng.randf()<0.45:
			var best:Dictionary={};var score:float=-INF
			for i in range(mini(12,candidates.size())):
				var target:Dictionary=candidates[(i+game.rng.randi_range(0,candidates.size()-1))%candidates.size()]
				var chief:Dictionary=_actor(game,str(target["leader_id"]))
				if chief.is_empty():continue
				var row:Dictionary=_score(game,chief,a,members(game,str(target["id"])))
				if float(row["acceptance"])>0.0 and float(row["score"])>score:best=target;score=float(row["score"])
			if not best.is_empty() and game.rng.randf()<clampf(score-0.18,0.10,0.88):
				if join(game,a,str(best["id"]))["ok"]:a["activity"]="Ищет союзников в пати";return true
		var profile:Dictionary=a.get("profile",{})
		if game.rng.randf()<0.14+float(profile.get("sociability",0.5))*0.20:
			var made:Dictionary=create(game,a,"Пати "+_nick(a),game.rng.randf()<0.82,game.rng.randi_range(3,5))
			if made["ok"]:a["activity"]="Собирает пати";return true
		return false
	if _leader(p,a) and p["members"].size()<int(p["target_size"]) and str(p["pending_battle"]).is_empty():
		var options:Array=_candidate_sample(game,a,p)
		if not options.is_empty() and invite(game,a,str(options[0]["actor"]["id"]))["ok"]:
			a["activity"]="Приглашает союзника";return true
	return false
# Rare and only after multiple settled offenses from the SAME real party
# companion. Never expel the human or dissolve a real long-standing roster
# simply because its captain is asleep or the members lost one fight.
static func _review_disputes(game,p:Dictionary)->bool:
	var day:int=floori(float(game.calendar_minutes())/1440.0)
	if int(p.get("last_social_review_day",-1))==day or p["members"].size()<2:return false
	var since:Dictionary=_member_since(game,p);var roster:Array=members(game,str(p["id"]))
	var candidate:Dictionary={};var score:float=0.0
	for a in roster:
		var id:String=str(a["id"])
		if id=="player" or not _online(game,a) or float(game.time_min)-float(since.get(id,game.time_min))<1440.0:continue
		if _leader(p,a) and p["members"].size()==2 and "player" in p["members"]:continue
		var evidence:Dictionary=_roster_grievance(a,roster)
		if float(evidence["severity"])<0.60:continue
		var stability:float=clampf(float(a.get("identity",{}).get("stability",0.5)),0.0,1.0)
		var aggression:float=clampf(float(a.get("profile",{}).get("aggression",0.5)),0.0,1.0)
		var chance:float=0.06+0.07*(1.0-stability)+0.06*aggression
		if chance>score:candidate=a;score=chance
	if candidate.is_empty():return false
	p["last_social_review_day"]=day
	if game.rng.randf()>=score:return false
	return bool(leave(game,candidate).get("ok",false))

static func _review_goal(game,p:Dictionary,leader:Dictionary)->bool:
	var receipt:String=str(p.get("last_receipt",""))
	if receipt.is_empty() or receipt==str(p.get("goal_review_receipt","")) or not bool(p.get("last_result",{}).get("won",false)):return false
	if "player" in p["members"] or p["members"].size()<2:return false
	var goal:Dictionary=_group_goal(game,p,leader)
	if goal.is_empty() or (goal["difficulty"]==p["difficulty"] and goal["dungeon_id"]==p["dungeon_id"] and goal["stage"]==p["stage"]):
		p["goal_review_receipt"]=receipt;return false
	var booked:Dictionary=set_goal(game,leader,int(goal["dungeon_id"]),int(goal["stage"]),str(goal["difficulty"]),int(p["target_size"]),bool(p["open"]))
	if booked.get("ok",false):p["goal_review_receipt"]=receipt;return true
	return false

static func tick(game,minutes:float)->void:
	if minutes<=0.0:return
	for p in game.parties.duplicate():
		if Locks.occupied(game,Locks.party_key(str(p["id"]))):continue
		if float(p["next_action"])>float(game.time_min):continue
		p["next_action"]=float(game.time_min)+game.rng.randf_range(4.0,9.0)
		if not str(p["pending_battle"]).is_empty():continue
		for key in ["applications","invitations"]:
			for i in range(p[key].size()-1,-1,-1):
				if float(game.time_min)-float(p[key][i]["time"])>100.0:p[key].remove_at(i)
		var leader:Dictionary=_actor(game,str(p["leader_id"]))
		if leader.is_empty():_dissolve(game,p);continue
		if _review_disputes(game,p):continue
		if str(leader["id"])=="player":continue
		if not _online(game,leader):continue
		# A leader may close an abandoned never-played solo recruitment on
		# returning to the game. No offline actor or established roster is
		# automatically deleted: this is its existing canonical disband job.
		if p["members"].size()==1 and int(p.get("fights",0))==0 and p["applications"].is_empty() and p["invitations"].is_empty() and float(game.time_min)-float(p["last_active"])>1440.0:
			if disband(game,leader).get("ok",false):continue
		p["last_active"]=float(game.time_min)
		if _review_goal(game,p,leader):continue
		if not p["applications"].is_empty() and p["members"].size()<int(p["target_size"]):
			var id:String=str(p["applications"][0]["actor_id"])
			var applicant:Dictionary=_actor(game,id)
			if applicant.is_empty():p["applications"].pop_front()
			else:
				var row:Dictionary=_score(game,leader,applicant,members(game,str(p["id"])))
				if decide_application(game,leader,id,game.rng.randf()<float(row["acceptance"])).get("ok",false):continue
		if p["members"].size()<int(p["target_size"]):
			var options:Array=_candidate_sample(game,leader,p)
			if not options.is_empty() and invite(game,leader,str(options[0]["actor"]["id"])).get("ok",false):continue
		if "player" in p["members"] or p["members"].size()<2 or float(game.time_min)<float(p["next_dungeon_at"]):continue
		var ready:int=0
		for a in members(game,str(p["id"])):
			if _available(game,a,str(p["difficulty"]),int(p["dungeon_id"]),int(p["stage"])).is_empty():ready+=1
		if ready>=2 and game.rng.randf()<0.65:
			var result:Dictionary=run_dungeon(game,leader,int(p["dungeon_id"]),int(p["stage"]),str(p["difficulty"]))
			if result.get("ok",false):
				leader["activity"]="Групповое подземелье"

# Read-only cross-validation for Game's v4 payload before actor restoration.
# Old manual journals can be adopted by a legacy scheduler job, while every
# new scheduled party lock must point at exactly one authoritative job.
static func _valid_scheduled_context(p:Dictionary,ctx:Variant,actor_ids:Dictionary)->bool:
	if not ctx is Dictionary or ctx.get("kind")!="party_dungeon" or ctx.get("party_id")!=p.get("id") or ctx.get("nonce")!=p.get("pending_battle") or not ctx.get("left_ids") is Array or not ctx.get("right_ids") is Array or not ctx.get("member_contexts") is Dictionary:return false
	if ctx["left_ids"].size()<2 or ctx["left_ids"].size()>5 or ctx["right_ids"].is_empty() or ctx["member_contexts"].size()!=ctx["left_ids"].size() or not ctx.get("actor_id") in ctx["left_ids"] or ctx.get("reserved_energy")!=ENERGY:return false
	if not p.get("members") is Array or not ctx.get("stage") is int or not ctx.get("dungeon_id") is int or not ctx.get("difficulty") is String:return false
	var seen:Dictionary={}
	for id in ctx["left_ids"]:
		if not id is String or seen.has(id) or not id in p["members"] or not actor_ids.has(id):return false
		seen[id]=true;var member:Variant=ctx["member_contexts"].get(id)
		if not member is Dictionary or member.get("dungeon_id")!=ctx["dungeon_id"] or member.get("stage")!=ctx["stage"] or member.get("difficulty")!=ctx["difficulty"]:return false
	for id in ctx["right_ids"]:
		if not id is String or str(id).is_empty() or seen.has(id) or actor_ids.has(id):return false
		seen[id]=true
	return true
static func _job_matches_party(j:Variant,ctx:Dictionary,legacy:bool)->bool:
	if not j is Dictionary or j.get("kind")!="party_dungeon" or bool(j.get("legacy",false))!=legacy or j.get("context")!=ctx or j.get("real_ids")!=ctx["left_ids"] or not j.get("costs") is Dictionary:return false
	for id in j["real_ids"]:
		if j["costs"].get(id)!=ENERGY:return false
	return true
static func _valid_social_state(p:Dictionary)->bool:
	if p.has("member_since"):
		var book:Variant=p["member_since"]
		if not book is Dictionary or book.size()!=p.get("members",[]).size():return false
		for id in p["members"]:
			var value:Variant=book.get(id)
			if not (value is int or value is float) or not is_finite(float(value)) or float(value)<0.0:return false
	if p.has("last_social_review_day") and (not p["last_social_review_day"] is int or int(p["last_social_review_day"])<0):return false
	if p.has("goal_review_receipt") and (not p["goal_review_receipt"] is String or not str(p["goal_review_receipt"]).begins_with(str(p.get("id",""))+":")):return false
	return true

static func validate_scheduled(parties:Array,activity_data:Dictionary,actor_ids:Dictionary,manual:Dictionary={}) ->bool:
	if not activity_data.get("jobs",{}) is Dictionary:return false
	var jobs:Dictionary=activity_data.get("jobs",{});var matched:Dictionary={}
	var manual_context:Dictionary=manual.get("context",{}) if manual.get("context",{}) is Dictionary else {}
	var legacy_seen:bool=false
	for p in parties:
		if not p is Dictionary or not _valid_social_state(p):return false
		var pending:String=str(p.get("pending_battle",""));var id:String=str(p.get("pending_activity",""))
		if pending.is_empty():
			if not id.is_empty():return false
			continue
		if not id.is_empty():
			var j:Variant=jobs.get(id)
			if matched.has(id) or not j is Dictionary or not _valid_scheduled_context(p,j.get("context"),actor_ids) or not _job_matches_party(j,j["context"],false):return false
			matched[id]=true
		else:
			# Old immediate manual preparation only, optionally already migrated.
			var adopted:String=""
			for jid in jobs:
				var j:Variant=jobs[jid]
				if not j is Dictionary or not bool(j.get("legacy",false)) or j.get("kind")!="party_dungeon":continue
				if _valid_scheduled_context(p,j.get("context"),actor_ids) and _job_matches_party(j,j["context"],true):
					if not adopted.is_empty() or matched.has(jid):return false
					adopted=str(jid)
			if not adopted.is_empty():matched[adopted]=true;legacy_seen=true
			else:
				if legacy_seen or not _valid_scheduled_context(p,manual_context,actor_ids):return false
				var session:Variant=manual.get("session",{})
				if not session is Dictionary or not session.get("initial_units") is Array:return false
				var left:Array=[];var right:Array=[]
				for row in session["initial_units"]:
					if not row is Dictionary or not row.get("id") is String or not row.get("side") is int:return false
					(left if int(row["side"])==0 else right).append(row["id"])
				if left!=manual_context["left_ids"] or right!=manual_context["right_ids"]:return false
				legacy_seen=true
	for jid in jobs:
		var j:Variant=jobs[jid]
		if j is Dictionary and j.get("kind")=="party_dungeon" and not matched.has(jid):return false
	if manual_context.get("kind")=="party_dungeon" and not legacy_seen:
		var jid:String=str(manual.get("activity_job_id",""))
		if jid.is_empty() or not matched.has(jid) or not bool(jobs[jid].get("manual",false)):return false
	return true
