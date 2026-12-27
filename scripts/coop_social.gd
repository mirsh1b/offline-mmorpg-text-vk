extends RefCounted
## Actor-scoped co-op social/membership adapter. It never mutates a roster,
## manufactures consent or substitutes Game.player; actual Guild/GroupTiming
## own quote, reservation, domain execution, locks and one-second receipts.
const Guild=preload("res://scripts/guilds.gd")
const Party=preload("res://scripts/parties.gd")
const Group=preload("res://scripts/group_timing.gd")
const Combat=preload("res://scripts/combat.gd")
const Worker=preload("res://scripts/activity_combat_worker.gd")
const GUILD=["guild_create","guild_apply","guild_join","guild_leave","guild_invite","guild_decide_application","guild_kick","guild_contribute"]
const PARTY=["party_create","party_set_goal","party_join","party_invite","party_respond_invite","party_decide_application","party_leave","party_kick","party_disband"]
const ACTIONS=GUILD+PARTY
const SECTIONS=["guild","party"]

static func _bad(error:String)->Dictionary:return {"ok":false,"error":error}
static func section(kind:String)->String:return "guild" if kind in GUILD else "party" if kind in PARTY else ""
static func domain_args(args:Dictionary)->Dictionary:
	var out:Dictionary=args.duplicate(true);out.erase("view_revision");return out
static func valid_command(kind:String,args:Dictionary)->bool:
	if not kind in ACTIONS or not args.get("view_revision") is int or int(args["view_revision"])<0:return false
	var a:Dictionary=domain_args(args)
	return Guild._args_valid(kind,a) if kind in GUILD else Group._valid_args(kind,a)
static func _human(game,aid:String)->bool:
	return aid=="player" or (game.has_method("coop_real_human") and game.coop_real_human(aid))
static func _find(rows:Array,id:String)->Dictionary:
	for row in rows:
		if row is Dictionary and row.get("id")==id:return row
	return {}
static func _actor_row(a:Dictionary)->Dictionary:
	if a.is_empty():return {}
	return {"id":str(a.get("id","")),"nick":str(a.get("nick","")),"class_id":str(a.get("class_id","")),"level":int(a.get("level",1))}
static func _requests(rows:Array,actors:Dictionary)->Array:
	var out:Array=[]
	for row in rows:
		if not row is Dictionary:continue
		var id:String=str(row.get("actor_id",""));var a:Dictionary=actors.get(id,{})
		if a.is_empty():continue
		out.append({"actor_id":id,"nick":str(a.get("nick","")),"time":float(row.get("time",0.0)),"by":str(row.get("by",""))})
	return out
static func _own_view(a:Dictionary,actors:Dictionary,groups:Array,which:String)->Dictionary:
	var aid:String=str(a.get("id",""));var is_guild:bool=which=="guild";var group:Dictionary=_find(groups,str(a.get("guild_id" if is_guild else "party_id","")))
	var own:Dictionary={};var incoming:Array=[];var outgoing:Array=[];var requests:Array=[];var invited:Array=[]
	var permissions:Dictionary={"create":group.is_empty() and (not is_guild or int(a.get("gold",0))>=Guild.CREATE_COST),"apply":group.is_empty(),"leave":not group.is_empty(),"invite":false,"decide":false,"kick":false,"contribute":false,"set_goal":false,"disband":false}
	if not group.is_empty() and aid in group.get("members",[]):
		var leader:bool=group.get("leader_id")==aid;var manager:bool=Guild._can_manage(group,a) if is_guild else leader
		var roster:Array=[]
		for mid in group.get("members",[]):
			var member:Dictionary=actors.get(mid,{})
			if member.is_empty():continue
			var row:Dictionary=_actor_row(member)
			if is_guild:row["rank"]=str(member.get("guild_rank",""))
			row["can_kick"]=manager and mid!=aid and mid!=group.get("leader_id") and (not is_guild or leader or member.get("guild_rank") in ["recruit","member"])
			roster.append(row)
		own={"id":group["id"],"name":group.get("name",""),"leader_id":group.get("leader_id",""),"role":str(a.get("guild_rank","")) if is_guild else ("leader" if leader else "member"),"member_ids":group.get("members",[]).duplicate(),"members":roster,"open":bool(group.get("open",false))}
		if is_guild:
			own["joined_ms"]=roundi(float(a.get("guild_joined_at",0.0))*60000.0)
			own["treasury"]=int(group.get("treasury",0));own["capacity"]=Guild._recruit_limit(group);own["min_level"]=int(group.get("min_level",1));own["level"]=int(group.get("level",1))
		else:
			own["target_size"]=int(group.get("target_size",3));own["difficulty"]=str(group.get("difficulty","normal"));own["dungeon_id"]=int(group.get("dungeon_id",0));own["stage"]=int(group.get("stage",1))
		permissions["invite"]=manager;permissions["decide"]=manager;permissions["kick"]=manager;permissions["contribute"]=is_guild
		permissions["set_goal"]=not is_guild and leader;permissions["disband"]=not is_guild and leader
		if manager:
			requests=_requests(group.get("applications",[]),actors)
			invited=_requests(group.get("invitations",[]),actors)
	for g in groups:
		for key in ["invitations","applications"]:
			for entry in g.get(key,[]):
				if entry is Dictionary and entry.get("actor_id")==aid:
					var item:Dictionary={"id":str(g["id"]),"name":str(g.get("name","")),"by":str(entry.get("by","")),"time":float(entry.get("time",0.0))}
					if key=="invitations":incoming.append(item)
					else:outgoing.append(item)
	return {"actor_id":aid,"own":own,"permissions":permissions,"invitations":incoming,"applications":outgoing,"requests":requests,"invited":invited}
static func frozen(snapshot:Dictionary)->Dictionary:
	# Only private own membership/consent is retained from the exact save.
	# Public registry/candidates are projected separately from authorized live
	# data, never whole actor or guild records, logs, inventories or replies.
	var out:Dictionary={};var actors:Dictionary={}
	if snapshot.get("peer_actors",[]).is_empty():return out
	for a in [snapshot.get("player",{})]+snapshot.get("npcs",[])+snapshot.get("peer_actors",[]):
		if a is Dictionary and not a.is_empty():actors[str(a.get("id",""))]=a
	for a in snapshot.get("peer_actors",[]):
		out[a["id"]]={"guild":_own_view(a,actors,snapshot.get("guilds",[]),"guild"),"party":_own_view(a,actors,snapshot.get("parties",[]),"party")}
	return out
static func current(game,aid:String,which:String)->Dictionary:
	var a:Dictionary=game.get_actor(aid)
	if a.is_empty() or not game.coop_real_human(aid) or not which in SECTIONS:return {}
	var actors:Dictionary={}
	for x in [game.player]+game.npcs+game.peer_actors:
		if not x.is_empty():actors[str(x["id"])]=x
	return _own_view(a,actors,game.guilds if which=="guild" else game.parties,which)
static func _authority(view:Dictionary)->Dictionary:
	var own:Dictionary=view.get("own",{})
	return {"id":own.get("id",""),"role":own.get("role",""),"leader_id":own.get("leader_id",""),"joined_ms":own.get("joined_ms",0)}
static func live_access(game,aid:String,which:String,confirmed:Dictionary)->bool:
	if confirmed.get("actor_id")!=aid:return false
	var a:Dictionary=game.get_actor(aid)
	if a.is_empty() or not game.coop_real_human(aid):return false
	var is_guild:bool=which=="guild";var g:Dictionary=Guild.guild_of(game,a) if is_guild else Party.party_of(game,a)
	var scope:Dictionary={"id":"","role":"","leader_id":"","joined_ms":0}
	if not g.is_empty() and aid in g.get("members",[]):
		scope={"id":g["id"],"role":str(a.get("guild_rank","")) if is_guild else ("leader" if g.get("leader_id")==aid else "member"),"leader_id":g["leader_id"],"joined_ms":roundi(float(a.get("guild_joined_at",0.0))*60000.0) if is_guild else 0}
	return scope==_authority(confirmed)
static func guard(game,aid:String,kind:String,args:Dictionary,confirmed:Dictionary)->bool:
	var which:String=section(kind)
	if not valid_command(kind,args) or not live_access(game,aid,which,confirmed):return false
	var live:Dictionary=current(game,aid,which)
	# Exact already-authorized invitation/application, not another request
	# that happens to reuse a group or account identifier.
	if kind in ["guild_join","party_respond_invite"]:
		var id:String=str(args.get("guild_id",args.get("party_id","")))
		var old:Dictionary=_find(confirmed.get("invitations",[]),id)
		return not old.is_empty() and old==_find(live.get("invitations",[]),id)
	if kind in ["guild_decide_application","party_decide_application"]:
		var id:String=str(args["applicant_id"]);var old:Dictionary={};var found:Dictionary={}
		for r in confirmed.get("requests",[]):
			if r.get("actor_id")==id:old=r
		for r in live.get("requests",[]):
			if r.get("actor_id")==id:found=r
		return not old.is_empty() and old==found
	return true
static func start(game,actor_id:String,kind:String,args:Dictionary)->Dictionary:
	var a:Dictionary=game.get_actor(actor_id)
	if a.is_empty() or not game.coop_controls_actor(actor_id) or not valid_command(kind,args):return _bad("Нет разрешённого героя или команды.")
	var actual:Dictionary=domain_args(args)
	if kind in GUILD:return Guild.start_scheduled_action(game,a,kind,actual)
	var result:Dictionary=Group.start_scheduled(game,a,kind,actual)
	if result.get("ok",false):result["pending"]=true
	return result
static func rollback(game,id:String,kind:String)->bool:
	return Guild.rollback_scheduled_action_start(game,id) if kind in GUILD else Group.rollback_scheduled_start(game,id)
static func _party_accept_shape(kind:String,ctx:Dictionary,ids:Array)->bool:
	return kind=="party_decide_application" and ctx.get("actor_id") is String and ctx.get("args") is Dictionary and Group._valid_args(kind,ctx["args"]) and ctx["args"].get("accept")==true and ctx["args"].get("applicant_id")!=ctx["actor_id"] and ids==[ctx["actor_id"],ctx["args"]["applicant_id"]]
static func explicit_party_accept(game,kind:String,ctx:Dictionary,ids:Array)->bool:
	if not _party_accept_shape(kind,ctx,ids):return false
	var leader:Dictionary=game.get_actor(str(ids[0]));var applicant:Dictionary=game.get_actor(str(ids[1]))
	if leader.is_empty() or applicant.is_empty():return false
	var p:Dictionary=Party.party_of(game,leader)
	if p.is_empty() or p.get("leader_id")!=ids[0] or not Party.party_of(game,applicant).is_empty() or Party._find(p.get("applications",[]),str(ids[1]))<0:return false
	var scope:Dictionary=Group._scope(kind,str(ids[0]),ctx["args"],game.parties,game.team_arena_data,Group._actor_ids(game,str(ids[0]),ctx["args"]))
	return scope.get("ok",false) and scope.get("participants")==ids and scope.get("group_keys")==ctx.get("group_keys")
static func owned_job(job:Dictionary,aid:String)->bool:
	if not job.get("context") is Dictionary or not job.get("real_ids") is Array:return false
	var ctx:Dictionary=job["context"];var ids:Array=job["real_ids"]
	if ctx.get("actor_id")!=aid or not job.get("passive_ids",[]).is_empty() or job.get("manual",true):return false
	return ids==[aid] or _party_accept_shape(str(job.get("kind","")),ctx,ids)
static func external_party_job(job:Dictionary,aid:String)->bool:
	if not job.get("context") is Dictionary or not job.get("real_ids") is Array:return false
	var ctx:Dictionary=job["context"];var ids:Array=job["real_ids"]
	# GroupTiming.validate_loaded independently reconstructs actual persisted
	# party leader, applicant request, locks and participants. No fake binding.
	return _party_accept_shape(str(job.get("kind","")),ctx,ids) and ids[1]==aid and job.get("passive_ids",[]).is_empty() and not job.get("manual",true)

static func _asset_ids(a:Dictionary)->Array:
	var ids:Array=[]
	for item in a.get("inventory",[])+a.get("equipment",{}).values():
		if item is Dictionary and not item.is_empty():ids.append(str(item.get("id","")))
	ids.sort();return ids
static func _scope_delta(game,a:Dictionary,which:String)->Dictionary:
	var aid:String=str(a["id"]);var is_guild:bool=which=="guild"
	var group:Dictionary=Guild.guild_of(game,a) if is_guild else Party.party_of(game,a)
	var all:Array=game.guilds if is_guild else game.parties
	var authority:Dictionary={"id":group.get("id",""),"role":str(a.get("guild_rank","")) if is_guild else ("leader" if group.get("leader_id")==aid else "member" if not group.is_empty() else ""),"leader_id":group.get("leader_id",""),"joined_ms":roundi(float(a.get("guild_joined_at",0.0))*60000.0) if is_guild else 0}
	var manager:bool=Guild._can_manage(group,a) if is_guild else group.get("leader_id")==aid
	var incoming:Array=[];var outgoing:Array=[]
	for g in all:
		for key in ["invitations","applications"]:
			for entry in g.get(key,[]):
				if entry is Dictionary and entry.get("actor_id")==aid:
					var item:Dictionary={"id":g["id"],"record":entry.duplicate(true)}
					if key=="invitations":incoming.append(item)
					else:outgoing.append(item)
	return {"authority":authority,"members":group.get("members",[]).duplicate(),"invitations":incoming,"applications":outgoing,"requests":group.get("applications",[]).duplicate(true) if manager else [],"invited":group.get("invitations",[]).duplicate(true) if manager else []}
static func capture(game)->Dictionary:
	# No world or inventory dump and no scanning 1000 actor projections per
	# NPC action. Only real peer critical scope/custody and actual requests.
	var out:Dictionary={}
	for aid in game.coop_accounts:
		var a:Dictionary=game.get_actor(aid)
		if a.is_empty():continue
		out[aid]={"groups":{"guild":_scope_delta(game,a,"guild"),"party":_scope_delta(game,a,"party")},"gold":int(a.get("gold",0)),"items":_asset_ids(a)}
	return out
static func public_view(game,aid:String,which:String,confirmed:Dictionary)->Dictionary:
	if not live_access(game,aid,which,confirmed):return {}
	var a:Dictionary=game.get_actor(aid);var is_guild:bool=which=="guild";var groups:Array=game.guilds if is_guild else game.parties
	var own:Dictionary=Guild.guild_of(game,a) if is_guild else Party.party_of(game,a);var catalog:Array=[];var candidates:Array=[];var goals:Array=[]
	for g in groups:
		var chief:Dictionary=game.get_actor(str(g.get("leader_id","")))
		var row:Dictionary={"id":g["id"],"name":g.get("name",""),"leader_id":g.get("leader_id",""),"leader_nick":chief.get("nick",""),"count":g.get("members",[]).size(),"open":bool(g.get("open",false))}
		if is_guild:
			row["capacity"]=Guild._recruit_limit(g);row["min_level"]=int(g.get("min_level",1));row["level"]=int(g.get("level",1))
			row["can_apply"]=own.is_empty() and Guild._room(g) and int(a["level"])>=int(g.get("min_level",1)) and Guild._find_request(g.get("applications",[]),aid)<0
		else:
			row["target_size"]=int(g.get("target_size",3));row["difficulty"]=str(g.get("difficulty","normal"));row["dungeon_id"]=int(g.get("dungeon_id",0));row["stage"]=int(g.get("stage",1))
			row["can_apply"]=own.is_empty() and row["count"]<row["target_size"] and str(g.get("pending_battle","")).is_empty() and Party._find(g.get("applications",[]),aid)<0 and Party._gate(a,row["difficulty"],row["dungeon_id"],row["stage"]).is_empty()
		catalog.append(row)
	if confirmed.get("permissions",{}).get("invite",false) and not own.is_empty():
		for x in [game.player]+game.npcs+game.peer_actors:
			if x.is_empty() or x.get("id")==aid:continue
			var id:String=str(x["id"])
			var legal:bool=Guild._can_receive_offer(game,x,own) and Guild._find_request(own.get("invitations",[]),id)<0 if is_guild else Party._free_member(game,x) and Party._find(own.get("invitations",[]),id)<0 and own["members"].size()<int(own["target_size"]) and Party._gate(x,str(own["difficulty"]),int(own["dungeon_id"]),int(own["stage"])).is_empty()
			if legal:
				var candidate:Dictionary=_actor_row(x);candidate["can_invite"]=true;candidates.append(candidate)
	if not is_guild and confirmed.get("permissions",{}).get("set_goal",false):
		for difficulty in ["normal","elite","heroic"]:
			for d in Combat.dungeons(difficulty):
				for stage in range(1,5):
					if Party._gate(a,difficulty,int(d["id"]),stage).is_empty():goals.append({"dungeon_id":int(d["id"]),"name":str(d["name"]),"stage":stage,"difficulty":difficulty})
	var out:Dictionary=confirmed.duplicate(true);out["catalog"]=catalog;out["candidates"]=candidates;out["goals"]=goals
	return out if Worker.plain(out) else {}
