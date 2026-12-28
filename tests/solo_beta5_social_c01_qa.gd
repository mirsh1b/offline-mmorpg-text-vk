extends SceneTree
## Focused actual Game/GroupTiming and one real arena settlement on an isolated
## world. Explicit historical/offline fixtures below are NOT natural world
## observations; canonical jobs and raw committed v4 data are actual.
const S=preload("res://scripts/activity_scheduler.gd")
const P=preload("res://scripts/parties.gd")
const R=preload("res://scripts/world_relations.gd")
var game:Node
var checks:int=0
var failures:int=0
func _initialize()->void:_run.call_deferred()
func ck(ok:bool,label:String)->bool:
	checks+=1
	if not ok:failures+=1;push_error("FAIL "+label)
	else:print("PASS ",label)
	return ok
func stop()->void:
	if game!=null:game.save_enabled=false
	print("BETA5_SOCIAL_C01 ",checks-failures,"/",checks," failures=",failures)
	quit(0 if failures==0 else 1)
func disk()->Dictionary:
	var raw:Variant=game._read_save_data(game._save_absolute())
	return raw if raw is Dictionary else {}
func record(rows:Array,id:String)->Dictionary:
	for row in rows:
		if row.get("id")==id:return row
	return {}
func in_receipt(raw:Dictionary,id:String,kind:String)->bool:
	var rows:Array=raw.get("activity_data",{}).get("receipts",[]).filter(func(r):return r.get("id")==id and r.get("kind")==kind)
	return rows.size()==1
func invited(p:Dictionary,id:String)->bool:
	return p.get("invitations",[]).any(func(row):return row.get("actor_id")==id)
func finish(ticket:Dictionary,kind:String,player_participant:bool)->String:
	if not ck(ticket.get("ok",false) and not str(ticket.get("job_id","")).is_empty(),"canonical reservation "+kind):return ""
	var jid:String=str(ticket["job_id"]);var job:Dictionary=S.job(game,jid)
	if not ck(job.get("kind")==kind and ("player" in job.get("real_ids",[]))==player_participant,"exact participant scope "+kind):return ""
	if kind!="arena" and not ck(job.get("duration_ms")==1000,"one game second "+kind):return ""
	for _attempt in range(12):
		if S.job(game,jid).is_empty():break
		var due:int=S.next_due_ms(game)
		if due<0 or not game.activity_process_due_until(due).get("ok",false):ck(false,"actual scheduler completion "+kind);return ""
	if not ck(S.job(game,jid).is_empty() and in_receipt({"activity_data":game.activity_data},jid,kind),"one committed actual receipt "+kind):return ""
	return jid
func acquaintance(a:Dictionary)->Dictionary:
	return {"nick":a["nick"],"kind":"Знакомый","trust":0.0,"rivalry":0.0,"matches":0,"wins":0,"losses":0,"last_time":float(game.time_min)}
func _run()->void:
	var xdg:String=OS.get_environment("XDG_DATA_HOME").simplify_path()
	var expected:String=OS.get_environment("RUBEZH_SOLO_QA_XDG").simplify_path()
	if not ck(expected.is_absolute_path() and expected==xdg and ProjectSettings.globalize_path("user://").simplify_path().begins_with(expected.trim_suffix("/")+"/"),"explicit isolated synthetic namespace"):stop();return
	game=root.get_node_or_null("Game")
	if not ck(game!=null and game.player.is_empty() and root.get_node_or_null("CoopSession")==null,"fresh actual solo autoload"):stop();return
	game.set_process(false);game.activity_worker_count=1
	game.save_path="user://solo_beta5_social_c01.save"
	if not ck(not FileAccess.file_exists(game.save_path) and game.create_character("QA Соц",0,"warrior","QA Соц мир","f2p",928137).get("ok",false) and game.npcs.size()==1000,"actual new 1000 NPC world"):stop();return
	game.set_speed(0)
	var candidates:Array=[]
	for a in game.npcs:
		if P.party_of(game,a).is_empty() and P._available(game,a,"normal",0,1).is_empty():candidates.append(str(a["id"]))
		if candidates.size()==2:break
	if not ck(candidates.size()==2,"two natural available real NPCs, unchanged presence"):stop();return
	var aid:String=candidates[0];var bid:String=candidates[1]
	if finish(game.party_create("QA игрок",true,3),"party_create",true).is_empty():stop();return
	var player_pid:String=str(game.player["party_id"])
	if finish(game.party_invite(aid),"party_invite",true).is_empty():stop();return
	var prior:Dictionary=disk();var gen:int=game._save_committed_generation
	if not ck(invited(record(prior.get("parties",[]),player_pid),aid),"actual outgoing player invitation exists on disk"):stop();return
	var jid:String=finish(P.create(game,game.get_actor(aid),"QA NPC",true,3),"party_create",false)
	if jid.is_empty():stop();return
	var pid:String=str(game.get_actor(aid)["party_id"]);var raw:Dictionary=disk()
	if not ck(game._save_committed_generation>gen and not invited(record(raw.get("parties",[]),player_pid),aid) and record(raw.get("parties",[]),pid).get("members")==[aid] and in_receipt(raw,jid,"party_create"),"NPC creation clears player's unrelated invite in exact new durable generation"):stop();return
	if finish(game.party_invite(bid),"party_invite",true).is_empty() or finish(P.invite(game,game.get_actor(aid),bid),"party_invite",false).is_empty():stop();return
	gen=game._save_committed_generation
	jid=finish(P.respond_invite(game,game.get_actor(bid),pid,true),"party_respond_invite",false)
	if jid.is_empty():stop();return
	raw=disk()
	if not ck(game._save_committed_generation>gen and not invited(record(raw.get("parties",[]),player_pid),bid) and record(raw.get("parties",[]),pid).get("members")==[aid,bid] and in_receipt(raw,jid,"party_respond_invite"),"NPC joins other real party and clears actual player invite durably"):stop();return
	if not ck(game.load_game(false) and P.get_party(game,pid).get("members")==[aid,bid] and not invited(P.get_party(game,player_pid),bid),"raw generation reload same actual roster and request cleanup"):stop();return
	# Explicit simulated old last-active/presence fixture: test the actual party
	# tick branch without pretending to have simulated five natural hours.
	var party:Dictionary=P.get_party(game,pid);var captain:Dictionary=game.get_actor(aid)
	var old_active:float=float(party["last_active"]);var old_next:float=float(party["next_action"]);var old_online:bool=bool(captain["online"])
	party["last_active"]=float(game.time_min)-300.0;party["next_action"]=float(game.time_min);captain["online"]=false
	P.tick(game,1.0)
	if not ck(P.get_party(game,pid).get("members")==[aid,bid] and game.get_actor(aid)["party_id"]==pid and game.get_actor(bid)["party_id"]==pid,"controlled old-offline captain branch preserves real established roster"):stop();return
	party["last_active"]=old_active;party["next_action"]=old_next;captain["online"]=old_online
	# Historical relation cap fixture deliberately uses actual canonical actor
	# IDs with seeded social memory, not claimed natural friendship/grievances.
	var book:Dictionary={};var protected:Array=[]
	for a in game.npcs:
		var id:String=str(a["id"])
		if id in [aid,bid]:continue
		book[id]=acquaintance(a)
		if protected.size()<2:protected.append(id)
		if book.size()==48:break
	if not ck(book.size()==48 and protected.size()==2,"explicit bounded social-history fixture"):stop();return
	var friend_id:String=protected[0];var dispute_id:String=protected[1]
	var friend:Dictionary=book[friend_id];friend["kind"]="Друг";friend["trust"]=0.80;friend["friend_since"]=0.0;friend["shared_wins"]=8
	var reverse:Dictionary=acquaintance(game.player);reverse["kind"]="Друг";reverse["trust"]=0.80;reverse["friend_since"]=0.0;reverse["shared_wins"]=8
	game.get_actor(friend_id)["relations"]["player"]=reverse
	var dispute:Dictionary=book[dispute_id];dispute["loot_unfair_count"]=2;dispute["loot_grievance"]=0.80;dispute["treasury_unfair_count"]=3;dispute["treasury_grievance"]=0.65
	game.player["relations"]=book
	if not ck(R.friendship(game.player,game.get_actor(friend_id))>=0.58 and R.repeated_grievance(game.player,game.get_actor(dispute_id)).get("kind")=="treasury","directional count and severity never combine distinct fixture grievance kinds"):stop();return
	var passive_before:Dictionary=game.get_actor(aid).get("relations",{}).duplicate(true)
	jid=finish(game.player_arena(aid,false),"arena",true)
	if jid.is_empty():stop();return
	raw=disk();var actual_book:Dictionary=raw.get("player",{}).get("relations",{})
	if not ck(actual_book.size()==48 and actual_book.has(friend_id) and actual_book.has(dispute_id) and actual_book.get(aid,{}).get("matches")==1 and in_receipt(raw,jid,"arena"),"actual arena receipt retains protected social history at shared cap on disk"):stop();return
	if not ck(game.get_actor(aid).get("relations",{})==passive_before,"actual passive arena defense invents no reciprocal interaction"):stop();return
	if not ck(game.load_game(false) and game.player.get("relations",{})==actual_book and P.get_party(game,pid).get("members")==[aid,bid],"same real roster and directional relation data after reload"):stop();return
	stop()
