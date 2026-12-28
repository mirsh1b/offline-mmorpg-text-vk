extends RefCounted
## Actor-scoped title and official tournament decisions. Direct durable
## state changes, never fabricated Scheduler jobs or NPC impersonation.
const Guild=preload("res://scripts/guilds.gd")
const Titles=preload("res://scripts/guild_tactics.gd")
const Authority=preload("res://scripts/guild_authority.gd")
const Experience=preload("res://scripts/tactics_experience.gd")
const Tournament=preload("res://scripts/season_tournament_adapter.gd")
const Bracket=preload("res://scripts/season_tournament.gd")
const KINDS=["guild_war","guild_mass_war"]
const ACTIONS=Titles.HUMAN_ACTIONS+["tournament_register","tournament_rsvp"]

static func _bad(message:String)->Dictionary:return {"ok":false,"error":message}
static func _find(rows:Array,id:String)->Dictionary:
	for row in rows:
		if row is Dictionary and row.get("id")==id:return row
	return {}
static func _scope(g:Dictionary,a:Dictionary)->Dictionary:
	return {"guild_id":str(g.get("id","")),"joined_ms":roundi(float(a.get("guild_joined_at",0.0))*60000.0),"role":Guild.member_role(g,a),"leader":str(g.get("leader_id","")),"deputy":Authority.state(g)}
static func _title_record(record:Dictionary,actors:Dictionary)->Dictionary:
	if record.is_empty():return {}
	var id:String=Titles.commander_id(record);var a:Dictionary=actors.get(id,{})
	if a.is_empty():return {}
	var xp:Dictionary=Experience.view(a)
	return {"id":id,"name":str(a.get("nick",id)),"kind":str(record.get("commander_kind","npc")),"level":int(xp["level"]),"revision":int(record.get("revision",0))}
static func _title_view(g:Dictionary,a:Dictionary,actors:Dictionary,peers:Dictionary)->Dictionary:
	var state:Dictionary=g.get("tactics_appointment",{})
	var aid:String=str(a["id"]);var manager:bool=Authority.operational(g,a)
	var active:Dictionary=_title_record(state.get("active",{}),actors)
	var pending:Dictionary=_title_record(state.get("offer",{}),actors)
	# Pending invitations are private to the actor and authorized managers.
	if not manager and pending.get("id")!=aid:pending={}
	var candidates:Array=[]
	if manager:
		for id in g.get("members",[]):
			if id in [aid,g.get("leader_id")]:continue
			var other:Dictionary=actors.get(id,{})
			if other.is_empty() or not Authority.member(g,other):continue
			var xp:Dictionary=Experience.view(other)
			candidates.append({"id":id,"name":str(other.get("nick",id)),"kind":"human" if id=="player" or peers.has(id) else "npc","joined_ms":roundi(float(other.get("guild_joined_at",0.0))*60000.0),"level":int(xp["level"])})
	return {"revision":int(state.get("revision",0)),"active":active,"pending":pending,"candidates":candidates,"may_offer":manager,"may_revoke":manager and (not active.is_empty() or not pending.is_empty()),"may_respond":pending.get("id")==aid and pending.get("kind")=="human","may_resign":active.get("id")==aid and active.get("kind")=="human","own_level":int(Experience.view(a)["level"])}

static func _current_cycle(season:Dictionary,ledger:Dictionary)->Dictionary:
	if season.get("calendar_epoch")!="season30" or int(season.get("days",0))!=30:return {}
	var start:int=roundi(float(season.get("start",0.0))*60000.0)
	if roundi(float(season.get("end",0.0))*60000.0)-start!=30*Bracket.DAY_MS:return {}
	var c:Dictionary=Bracket.find_cycle(ledger,Bracket.epoch(int(season["index"]),start))
	return Bracket.cycle(int(season["index"]),start) if c.is_empty() else c
static func _season_view(g:Dictionary,a:Dictionary,season:Dictionary,ledger:Dictionary,clock:int,actors:Dictionary)->Dictionary:
	var c:=_current_cycle(season,ledger)
	if c.is_empty():return {}
	var out:Dictionary={"epoch":c["id"],"registration_end_ms":Bracket.registration_end(c),"modes":{}}
	var gid:String=str(g["id"]);var aid:String=str(a["id"])
	var joined:int=roundi(float(a.get("guild_joined_at",0.0))*60000.0)
	for kind in KINDS:
		var b:Dictionary=c["modes"][kind];var minimum:int=20 if kind=="guild_mass_war" else 1
		var count:int=0
		for id in g.get("members",[]):
			var member:Dictionary=actors.get(id,{})
			if not member.is_empty() and Authority.member(g,member) and int(member.get("level",0))>=minimum:count+=1
		var registered:bool=b["entries"].has(gid)
		var can_register:bool=not registered and not b["closed"] and clock<Bracket.registration_end(c) and b["entries"].size()<Bracket.MAX_ENTRIES and Guild._can_manage(g,a) and int(a.get("level",0))>=minimum and count>=int(Bracket.MODES[kind]) and (kind!="guild_mass_war" or int(g.get("level",0))>=9)
		var own_rows:Array=[]
		for rr in b["rounds"]:
			for row in rr:
				if not gid in row.get("guild_ids",[]):continue
				var reply:Dictionary=row.get("rsvp",{}).get(gid,{}).get(aid,{})
				if reply.get("joined_ms")!=joined:reply={}
				var names:Array=[];var counts:Array=[]
				for opponent in row["guild_ids"]:
					names.append(str(b["entries"].get(opponent,{}).get("name","Гильдия")))
					var yes:int=0
					for id in row.get("rsvp",{}).get(opponent,{}):
						var entry:Dictionary=row["rsvp"][opponent][id]
						var member:Dictionary=actors.get(id,{})
						if entry.get("yes")==true and (row["status"]!="waiting" or (member.get("guild_id")==opponent and roundi(float(member.get("guild_joined_at",0.0))*60000.0)==entry.get("joined_ms"))):yes+=1
					counts.append(yes)
				own_rows.append({"id":row["id"],"names":names,"consent":counts,"open_ms":row["open_ms"],"close_ms":row["close_ms"],"status":row["status"],"rsvp":("yes" if reply["yes"] else "no") if reply.has("yes") else "","can_rsvp":row["status"]=="waiting" and clock<int(row["close_ms"]) and int(a.get("level",0))>=minimum,"winner":str(b["entries"].get(row.get("winner",""),{}).get("name","")),"receipt":str(row.get("result",{}).get("id","")),"can_offer_shared":false})
		out["modes"][kind]={"registered":registered,"can_register":can_register,"registered_count":b["entries"].size(),"required":Bracket.MODES[kind],"own_rows":own_rows}
	return out

static func project(g:Dictionary,a:Dictionary,actors:Dictionary,peers:Dictionary,season:Dictionary,ledger:Dictionary,clock:int)->Dictionary:
	if not Authority.member(g,a):return {}
	return {"actor_id":a["id"],"scope":_scope(g,a),"title":_title_view(g,a,actors,peers),"season":_season_view(g,a,season,ledger,clock,actors),"private_stamp":_private_stamp(g,a,season,ledger)}

static func frozen(snapshot:Dictionary)->Dictionary:
	var actors:Dictionary={};var peers:Dictionary={}
	for a in [snapshot.get("player",{})]+snapshot.get("npcs",[])+snapshot.get("peer_actors",[]):
		if a is Dictionary and a.get("id") is String:actors[a["id"]]=a
	for a in snapshot.get("peer_actors",[]):peers[a["id"]]=true
	var out:Dictionary={}
	for aid in peers:
		var a:Dictionary=actors[aid];var g:Dictionary=_find(snapshot.get("guilds",[]),str(a.get("guild_id","")))
		out[aid]=project(g,a,actors,peers,snapshot.get("season_state",{}),snapshot.get("season_tournaments",{}),roundi(float(snapshot.get("time_min",0.0))*60000.0))
	return out

static func current(game,aid:String)->Dictionary:
	var a:Dictionary=game.get_actor(aid)
	if a.is_empty() or (aid!="player" and not game.coop_real_human(aid)):return {}
	var actors:Dictionary={}
	for other in [game.player]+game.npcs+game.peer_actors:
		if not other.is_empty():actors[other["id"]]=other
	return project(Guild.guild_of(game,a),a,actors,game.coop_accounts,game.season_state,game.season_tournaments,roundi(float(game.time_min)*60000.0))

static func public_view(game,aid:String,confirmed:Dictionary)->Dictionary:
	if confirmed.is_empty():return {}
	var a:Dictionary=game.get_actor(aid);var g:Dictionary=Guild.guild_of(game,a)
	if not Authority.member(g,a) or confirmed.get("actor_id")!=aid or confirmed.get("scope")!=_scope(g,a):return {}
	var live:Dictionary=current(game,aid)
	# Revocation wins: never transmit a stale personal title or RSVP.
	if not scope_live(game,aid,confirmed):return {}
	var view:Dictionary=confirmed.duplicate(true)
	view.erase("private_stamp")
	for kind in KINDS:
		var b:Dictionary=view.get("season",{}).get("modes",{}).get(kind,{})
		var current_board:Dictionary=live.get("season",{}).get("modes",{}).get(kind,{})
		if live.get("season",{}).get("epoch")!=view.get("season",{}).get("epoch"):return {}
		for row in b.get("own_rows",[]):
			if row.get("status")=="waiting":
				row["can_offer_shared"]=Tournament.shared_fixture(game,a,kind,str(view["season"]["epoch"]),str(row["id"])).get("ok",false)
	return view

static func _domain_args(args:Dictionary)->Dictionary:
	var out:Dictionary=args.duplicate(true);out.erase("view_revision");return out
static func valid_command(action:String,args:Dictionary)->bool:
	if not action in ACTIONS or not args.get("view_revision") is int or int(args["view_revision"])<0:return false
	var p:=_domain_args(args)
	if action in Titles.HUMAN_ACTIONS:return Titles.valid_human_action(action,p)
	if not p.get("kind") in KINDS or not p.get("epoch") is String or p["epoch"].is_empty() or p["epoch"].length()>128 or not p.get("joined_ms") is int or int(p["joined_ms"])<0:return false
	if action=="tournament_register":return p.size()==3
	return p.size()==5 and p.get("match_id") is String and not p["match_id"].is_empty() and p["match_id"].length()<=128 and p.get("yes") is bool

static func guard(game,aid:String,action:String,args:Dictionary,confirmed:Dictionary)->bool:
	if not valid_command(action,args) or confirmed.is_empty() or confirmed.get("actor_id")!=aid:return false
	var live:Dictionary=current(game,aid)
	if live.is_empty() or live.get("scope")!=confirmed.get("scope"):return false
	if action in Titles.HUMAN_ACTIONS:
		var old:Dictionary=confirmed["title"];var fresh:Dictionary=live["title"]
		if old!=fresh or args["expected_revision"]!=old["revision"]:return false
		if action in ["tactic_offer_human","tactic_offer_npc"]:
			if not old["may_offer"]:return false
			for row in old["candidates"]:
				if row["id"]==args["target_id"] and row["joined_ms"]==args["joined_ms"] and row["kind"]==("human" if action=="tactic_offer_human" else "npc"):return true
			return false
		return old["may_respond"] if action=="tactic_respond_human" else (old["may_resign"] if action=="tactic_resign_human" else old["may_revoke"])
	if args["joined_ms"]!=confirmed["scope"]["joined_ms"]:return false
	var old_season:Dictionary=confirmed["season"];var fresh_season:Dictionary=live["season"]
	if old_season.get("epoch")!=args["epoch"] or fresh_season.get("epoch")!=args["epoch"]:return false
	var old_board:Dictionary=old_season.get("modes",{}).get(args["kind"],{});var current_board:Dictionary=fresh_season.get("modes",{}).get(args["kind"],{})
	if action=="tournament_register":return old_board.get("can_register",false) and current_board.get("can_register",false)
	var old_row:Dictionary=_find(old_board.get("own_rows",[]),args["match_id"]);var fresh_row:Dictionary=_find(current_board.get("own_rows",[]),args["match_id"])
	if old_row.is_empty() or fresh_row.is_empty() or not old_row.get("can_rsvp",false) or not fresh_row.get("can_rsvp",false):return false
	for key in ["id","status","open_ms","close_ms","rsvp"]:
		if old_row.get(key)!=fresh_row.get(key):return false
	return true

static func execute(game,aid:String,action:String,args:Dictionary,confirmed:Dictionary)->Dictionary:
	if not guard(game,aid,action,args,confirmed):return _bad("Состав, сезон или назначение изменилось. Обновите раздел.")
	var a:Dictionary=game.get_actor(aid);var g:Dictionary=Guild.guild_of(game,a)
	var result:Dictionary={}
	if action in Titles.HUMAN_ACTIONS:result=Titles.human_action(game,g,a,action,_domain_args(args))
	elif action=="tournament_register":result=Tournament.register_human(game,a,args["kind"],args["epoch"])
	else:result=Tournament.rsvp_human(game,a,args["kind"],args["match_id"],args["yes"],args["epoch"])
	if result.get("ok",false):result["durable"]=bool(game.save_enabled)
	return result

static func _private_stamp(g:Dictionary,a:Dictionary,season:Dictionary,ledger:Dictionary)->Dictionary:
	if not Authority.member(g,a):return {}
	var c:=_current_cycle(season,ledger)
	var rows:Array=[]
	if not c.is_empty():
		for kind in KINDS:
			var b:Dictionary=c["modes"][kind]
			rows.append([kind,c["id"],b["entries"].get(g["id"],{}),b["closed"]])
			for rr in b["rounds"]:
				for row in rr:
					if g["id"] in row["guild_ids"]:
						rows.append([row["id"],row["status"],row["winner"],row["rsvp"].get(g["id"],{}).get(a["id"],{})])
	return {"title_revision":int(g.get("tactics_appointment",{}).get("revision",0)),"season":rows.duplicate(true)}

static func capture(game,aid:String)->Dictionary:
	var a:Dictionary=game.get_actor(aid)
	return _private_stamp(Guild.guild_of(game,a),a,game.season_state,game.season_tournaments)

static func scope_live(game,aid:String,confirmed:Dictionary)->bool:
	var a:Dictionary=game.get_actor(aid);var g:Dictionary=Guild.guild_of(game,a)
	if not Authority.member(g,a):return confirmed.is_empty()
	return confirmed.get("scope")==_scope(g,a) and confirmed.get("private_stamp")==capture(game,aid)
