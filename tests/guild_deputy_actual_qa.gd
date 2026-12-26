extends SceneTree
# Actual isolated Game deputy regression; never run on a personal save.
# Two separately bounded modes: player operational/tactical custody and
# NPC genuine friendship/career choice. Explicit QA readiness/wallet only;
# no synthetic member ranks, deputy authority, relations, loot or receipts.
const G=preload("res://scripts/guilds.gd")
const A=preload("res://scripts/guild_authority.gd")
const T=preload("res://scripts/guild_tactics.gd")
const E=preload("res://scripts/economy.gd")
const S=preload("res://scripts/activity_scheduler.gd")
const W=preload("res://scripts/activity_combat_worker.gd")
const C=preload("res://scripts/guild_career.gd")
const M=preload("res://scripts/market_provenance.gd")
const I=preload("res://scripts/save_integrity.gd")
var game:Node
var failures:int=0
var checks:int=0
var incomplete:bool=false
func _initialize()->void:_run.call_deferred()
func check(ok:bool,label:String)->bool:
	checks+=1
	if not ok:failures+=1;printerr("FAIL: ",label)
	return ok
func actor(id:String)->Dictionary:return game.get_actor(id)
func guild(id:String)->Dictionary:return G.get_guild(game,id)
func receipt(id:String)->Dictionary:
	for row in game.activity_data["receipts"]:
		if row["id"]==id:return row
	return {}
func advance(ms:int)->bool:
	var result:Dictionary=game.activity_process_due_until(ms)
	return check(result.get("ok",false) and S.now_ms(game)==ms,"actual canonical due "+str(ms)+" "+str(result.get("error","")))
func finish(ticket:Dictionary,kind:String)->bool:
	if not check(ticket.get("ok",false) and ticket.get("pending",false) and ticket.get("job_id") is String,"actual reserve "+kind+" "+str(ticket.get("error",""))):return false
	var id:String=ticket["job_id"];var pending:Dictionary=S.job(game,id)
	if not check(pending.get("kind")==kind and not pending.is_empty(),"exact pending kind "+kind):return false
	if not advance(int(pending["end_ms"])):return false
	var row:Dictionary=receipt(id)
	return check(row.get("kind")==kind and row.get("end_ms")==pending["end_ms"] and S.job(game,id).is_empty(),"one actual completed receipt "+kind)
func complete_combat(ticket:Dictionary,kind:String)->bool:
	if not check(ticket.get("ok",false) and ticket.get("job_id") is String,"actual combat reserve "+kind+" "+str(ticket.get("error",""))):return false
	var id:String=ticket["job_id"]
	if S.job(game,id).get("status")!="timed" and not advance(S.now_ms(game)):return false
	var job:Dictionary=S.job(game,id)
	if not check(job.get("kind")==kind and job.get("status")=="timed","actual calculated combat "+kind):return false
	if not advance(int(job["end_ms"])):return false
	return check(receipt(id).get("digest")==job["digest"] and S.job(game,id).is_empty(),"actual combat settles once with raw digest")
func ready(id:String)->void:
	var a:Dictionary=actor(id)
	# Isolated test precondition, not progression or actual earned wealth.
	# Preserve generated identity/class/skills/gear/profile/relations.
	a["level"]=maxi(10,int(a["level"]));a["energy"]=100.0;a["energy_time"]=game.time_min
	if id!="player":
		a["online"]=true;a["session_start"]=game.time_min;a["session_end"]=game.time_min+1440.0;a["break_until"]=0.0
		a["schedule"]={"windows":[{"start":0.0,"duration":1440.0}],"week_mask":127}
	S.transition_presence(game,id,true)
func pool(n:int)->Array:
	var ids:Array=[]
	for a in game.npcs:
		if not a.get("guild_id","").is_empty() or S.is_busy(game,a["id"]):continue
		var p:Dictionary=a.get("profile",{});var identity:Dictionary=a.get("identity",{})
		if float(p.get("sociability",0.5))*0.40+float(p.get("builds",0.5))*0.20+float(identity.get("ambition",0.5))*0.40<0.43:continue
		if float(p.get("sociability",0.5))*0.60+float(p.get("builds",0.5))*0.20<0.32:continue
		ids.append(str(a["id"]))
		if ids.size()==n:break
	return ids
func new_world(label:String)->bool:
	game.save_enabled=false;game.save_path="user://deputy_%s_%d.save"%[label,OS.get_process_id()]
	if not check(game.create_character("QA deputy",0,"warrior","QA deputy","f2p",5193781).get("ok",false) and game.npcs.size()==1000,"actual isolated 1000 NPC world"):return false
	game.set_speed(0);ready("player");game.player["gold"]=1000
	game.save_enabled=true
	return check(game.save_game(),"actual fresh isolated save")
func join(gid:String,id:String)->bool:
	ready(id)
	if not finish(G.apply(game,actor(id),gid),"guild_apply"):return false
	if actor(id).get("guild_id")!=gid:
		if not finish(G.decide_application(game,actor(str(guild(gid)["leader_id"])),id,true),"guild_decide_application"):return false
	return check(actor(id).get("guild_id")==gid and id in guild(gid)["members"],"actual lawful membership "+id)
func npc_founder(ids:Array,label:String)->String:
	var chief:String=ids[0];ready(chief);actor(chief)["gold"]=1000
	if not finish(G.create(game,actor(chief),label,true),"guild_create"):return ""
	var gid:String=str(actor(chief)["guild_id"])
	for id in ids.slice(1):
		if not join(gid,id):return ""
	return gid
func disk_guild(gid:String)->Dictionary:
	var disk:Variant=game._read_save_data(game.save_path)
	if disk is Dictionary:
		for g in disk.get("guilds",[]):
			if g.get("id")==gid:return g
	return {}
func denied(ticket:Dictionary,base_seq:int,label:String)->void:
	check(not ticket.get("ok",false) and int(game.activity_data["seq"])==base_seq,label+" rejected without reservation")
func all_actors()->Dictionary:
	var out:Dictionary={"player":game.player}
	for a in game.npcs:out[a["id"]]=a
	return out
func role_rejection_digest(gid:String,ids:Array)->String:
	return W.digest([guild(gid),ids.map(func(id):return actor(id)),game.activity_data,game.rng.state,game.time_min])

func player_case()->void:
	if not new_world("player"):return
	if not finish(game.guild_create("QA home",true),"guild_create"):return
	var home_id:String=game.player["guild_id"];var ids:Array=pool(10)
	if not check(ids.size()==10,"actual available real candidate pool"):return
	var deputy:String=ids[0];var officer:String=ids[1];var commander:String=ids[2];var member:String=ids[3];var spare:String=ids[4];var outsider:String=ids[5]
	var roster:Array=ids.slice(0,5);var rival_ids:Array=ids.slice(6,10)
	for id in roster:
		if not join(home_id,id):return
	var rival_id:String=npc_founder(rival_ids,"QA rival")
	if rival_id.is_empty():return
	if not finish(game.guild_set_rank(officer,"officer"),"guild_rank") or not finish(game.guild_set_rank(deputy,"member"),"guild_rank"):return
	# Pending appointment is not authority. Simulate an actual failed write at
	# completion; the normal Game generation barrier must hold human actions.
	var original_path:String=game.save_path
	var ticket:Dictionary=game.guild_set_deputy(deputy,true)
	if not check(ticket.get("ok",false) and A.state(guild(home_id))["id"]=="" and not G.leader_operations(guild(home_id),actor(deputy)) and disk_guild(home_id).get("pending_action")==ticket["job_id"],"real durable reservation, no early deputy privilege"):return
	game.save_path="user://missing_deputy_%d/save.dat"%OS.get_process_id()
	if not finish(ticket,"guild_deputy"):return
	check(game.activity_status().get("pending_save",false) and A.is_deputy(guild(home_id),actor(deputy)) and not game.guild_set_deputy(officer,true).get("ok",false),"actual failed write blocks new host authority action")
	game.save_path=original_path
	if not check(game.save_game() and not game.activity_status().get("pending_save",true) and A.state(disk_guild(home_id))==A.state(guild(home_id)),"same actual role saved by retry"):return
	if not check(game.load_game(false) and A.is_deputy(guild(home_id),actor(deputy)) and actor(deputy)["guild_rank"]=="member" and guild(home_id)["leader_id"]=="player","exact durable unique deputy, underlying rank and true leader unchanged"):return
	var rev:int=int(guild(home_id)["deputy_revision"]);var seq:int=int(game.activity_data["seq"]);var digest:String=role_rejection_digest(home_id,["player",deputy,officer,member])
	denied(G.set_deputy(game,actor(deputy),officer,true),seq,"deputy cannot appoint another")
	denied(G.set_deputy(game,actor(deputy),deputy,false),seq,"deputy cannot release own delegated office")
	denied(G.set_rank(game,actor(deputy),"player","member"),seq,"deputy cannot demote true leader")
	denied(G.set_rank(game,actor(deputy),member,"leader"),seq,"deputy cannot transfer leader identity")
	denied(G.kick(game,actor(officer),deputy),seq,"ordinary officer cannot kick underlying member deputy")
	denied(G.kick(game,actor(deputy),"player"),seq,"deputy cannot kick true leader")
	check(role_rejection_digest(home_id,["player",deputy,officer,member])==digest,"all denied authority actions leave actual ranks/custody/RNG/clock/receipts exact")
	if not finish(G.set_rank(game,actor(deputy),member,"veteran"),"guild_rank"):return
	check(actor(member)["guild_rank"]=="veteran" and guild(home_id)["deputy_revision"]==rev,"deputy assigns ordinary rank without replacing role")
	actor(deputy)["gold"]=1000 # explicit QA control wallet before real contribution
	if not finish(G.contribute(game,actor(deputy),500),"guild_contribute"):return
	var before:int=int(guild(home_id)["treasury"]);var target_gold:int=int(actor(member)["gold"])
	if not finish(G.grant_treasury(game,actor(deputy),member,50),"guild_grant_treasury"):return
	check(int(guild(home_id)["treasury"])==before-50 and int(actor(member)["gold"])==target_gold+50,"actual treasury grant, equal debit/credit")
	before=int(guild(home_id)["treasury"])
	if not finish(G.invest(game,actor(deputy),100),"guild_invest"):return
	check(int(guild(home_id)["treasury"])==before-100,"actual deputy development debit")
	if not finish(G.set_recruit_policy(game,actor(deputy),G.capacity(guild(home_id)),"balanced",false,1),"guild_policy"):return
	if not finish(G.set_loot_policy(game,actor(deputy),"need"),"guild_loot_policy"):return
	check(not guild(home_id)["open"] and guild(home_id)["loot_policy"]=="need","actual deputy controls existing policies")
	ready(outsider)
	if not finish(G.apply(game,actor(outsider),home_id),"guild_apply") or not finish(G.decide_application(game,actor(deputy),outsider,true),"guild_decide_application"):return
	if not check(actor(outsider)["guild_id"]==home_id,"actual deputy admits applicant"):return
	if not finish(G.kick(game,actor(deputy),outsider),"guild_kick"):return
	if not finish(G.invite(game,actor(deputy),outsider),"guild_invite") or not finish(G.accept_invite(game,actor(outsider),home_id),"guild_join"):return
	check(actor(outsider)["guild_id"]==home_id,"actual deputy recruits; actor voluntarily accepts")
	if not finish(G.kick(game,actor(deputy),outsider),"guild_kick"):return
	# Actual leader replacement/revoke; no simultaneous deputies, no rank/leader swap.
	if not finish(game.guild_set_deputy(officer,true),"guild_deputy"):return
	check(A.is_deputy(guild(home_id),actor(officer)) and not A.is_deputy(guild(home_id),actor(deputy)) and actor(officer)["guild_rank"]=="officer","one deputy replaced; old rights gone")
	if not finish(game.guild_set_deputy(officer,false),"guild_deputy") or not finish(game.guild_set_deputy(deputy,true),"guild_deputy"):return
	# Actual deputy-issued NPC command and normal recipient decision.
	if not check(G.tactics_offer(game,actor(deputy),commander).get("ok",false) and T.status(game,guild(home_id))["offer"].get("leader_id")=="player" and T.status(game,guild(home_id))["offer"].get("deputy_authority")==A.state(guild(home_id)),"actual deputy offer, true titular identity preserved"):return
	if not check(G.actor_action(game,actor(commander)) and T.active(game,guild(home_id)).get("npc_id")==commander,"real NPC accepts its own separate tactical title"):return
	if not advance(maxi(S.now_ms(game),S.to_ms(float(guild(home_id)["next_raid_at"])))):return
	var params:Dictionary={"raid_id":0,"member_ids":roster,"attend_human":false}
	var preview:Dictionary=G.tactics_preview(game,actor(deputy),"guild_raid",params,false)
	if not check(preview.get("ok",false),"actual deputy tactical preview "+str(preview.get("error",""))):return
	var plan:Dictionary=preview["plan"]
	check(plan["authorization"]["source"]=="npc_deputy" and plan["authorization"]["authorized_by"]==deputy and plan["authorization"]["deputy"]==A.state(guild(home_id)) and plan["authorization"]["appointment"]["leader_id"]=="player","actual deputy auth seal, no fake leader/consent")
	params["tactic_seal"]=plan["seal"]
	ticket=G.start_scheduled(game,actor(deputy),"guild_raid",params,false)
	if not check(ticket.get("ok",false),"actual deputy books sealed raid "+str(ticket.get("error",""))):return
	var id:String=ticket["job_id"]
	if not advance(S.now_ms(game)):return
	var frozen:Dictionary=S.job(game,id).duplicate(true)
	if not check(frozen.get("status")=="timed" and int(frozen["end_ms"])>S.now_ms(game)+1000 and frozen["context"]["tactic_plan"]==plan,"actual computed raid leaves real revoke boundary"):return
	if not finish(game.guild_set_deputy(deputy,false),"guild_deputy"):return
	check(not A.is_deputy(guild(home_id),actor(deputy)) and T.active(game,guild(home_id)).is_empty() and S.job(game,id)==frozen,"revocation clears future authority/appointment, preserves frozen actual combat")
	if not check(game.load_game(false) and S.job(game,id)==frozen and not A.is_deputy(guild(home_id),actor(deputy)),"actual reload validates frozen booked deputy after later actual revoke"):return
	if not advance(int(frozen["end_ms"])):return
	check(receipt(id).get("digest")==frozen["digest"] and S.job(game,id).is_empty(),"real frozen combat settles once after revoke")
	if not finish(game.guild_set_deputy(deputy,true),"guild_deputy"):return
	var g:Dictionary=guild(home_id)
	var bank:Array=g.get("bank",[])
	if bank.is_empty():
		incomplete=true;print("NOT_EXERCISED actual raid bank loot not produced; no synthetic trophy")
	else:
		var item_id:String=str(bank[0]["id"]);var origin:String=bank[0]["origin_owner"]
		if not finish(G.allocate_loot(game,actor(deputy),item_id,member),"guild_allocate_loot"):return
		var owned:Dictionary=E.find_item(actor(member),item_id)
		check(owned.get("owner_id")==member and owned.get("origin_owner")==origin and M.custody(all_actors(),game.guilds,game.auction_state).get("ok",false),"actual bank physical loot moves once; original mint origin unchanged")
	# Actual ordinary war by same operational deputy, genuine rival roster.
	if not advance(maxi(S.now_ms(game),S.to_ms(maxf(float(guild(home_id)["next_war_at"]),float(guild(rival_id)["next_war_at"]))))):return
	if not complete_combat(G.war(game,actor(deputy),rival_id,[deputy,officer,commander],false),"guild_war"):return
	check(guild(home_id).get("last_war",{}).size()>0,"actual deputy's ordinary war result")
	# Actual deputy departure removes tenure. Rejoin cannot regain rights.
	if not finish(G.leave(game,actor(deputy)),"guild_leave"):return
	check(A.state(guild(home_id))["id"]=="" and not A.is_deputy(guild(home_id),actor(deputy)),"deputy actual departure clears office")
	if not join(home_id,deputy):return
	check(not G.leader_operations(guild(home_id),actor(deputy)),"same actor rejoin no stale privilege")
	if not finish(game.guild_set_deputy(deputy,true),"guild_deputy"):return
	if not finish(game.guild_set_rank(officer,"leader"),"guild_rank"):return
	check(guild(home_id)["leader_id"]==officer and actor("player")["guild_rank"]=="officer" and A.state(guild(home_id))["id"]=="","true leader transfer invalidates delegated office; no second leader")
	if not check(game.save_game() and game.load_game(false),"actual final authority durable reload"):return
	var corrupt:Dictionary=game._read_save_data(game.save_path)
	for g_saved in corrupt["guilds"]:
		if g_saved["id"]==home_id:g_saved["deputy_id"]=deputy;g_saved["deputy_joined_at"]=float(actor(deputy)["guild_joined_at"])+1.0
	check(not I.validate(corrupt).is_empty(),"malformed current deputy tenure rejected before install (not old migration)")

func npc_case()->void:
	if not new_world("npc"):return
	var ids:Array=pool(5)
	if not check(ids.size()==5,"actual real NPC chief and four members"):return
	var gid:String=npc_founder(ids,"QA deputy NPC")
	if gid.is_empty():return
	var chief:String=ids[0]
	for id in [ids[1],ids[2]]:
		if not finish(G.set_rank(game,actor(chief),id,"officer"),"guild_rank"):return
	check(G.deputy_candidate(game,guild(gid),actor(chief)).is_empty(),"fresh officer rank alone cannot manufacture deputy trust")
	# Establish trust/reliability through three real shared raids, not fake
	# relation/history/service fields. Canonical existing cooldowns only.
	for i in range(3):
		if not advance(maxi(S.now_ms(game),S.to_ms(float(guild(gid)["next_raid_at"])))):return
		if not complete_combat(G.raid(game,actor(chief),0,ids,false),"guild_raid"):return
	var tenure:float=0.0
	for id in [ids[1],ids[2]]:tenure=maxf(tenure,float(actor(id)["guild_joined_at"])+180.0)
	if not advance(maxi(S.now_ms(game),S.to_ms(tenure))):return
	var chosen:Dictionary=G.deputy_candidate(game,guild(gid),actor(chief))
	if chosen.is_empty():
		incomplete=true;print("NOT_EXERCISED no real trusted candidate after fixed normal battles; no synthetic relationship/seed retry");return
	var chosen_id:String=chosen["id"];var seq:int=int(game.activity_data["seq"]);var before_rng:int=game.rng.state
	check(chosen_id in [ids[1],ids[2]] and G.deputy_candidate(game,guild(gid),actor(chief)).get("id")==chosen_id and game.rng.state==before_rng,"actual established trusted officer choice deterministic and no selection RNG")
	if not check(G._auto_deputy(game,guild(gid),actor(chief)) and int(game.activity_data["seq"])==seq+1 and A.state(guild(gid))["id"]=="","actual NPC automatic deputy reservation, not pre-granted"):return
	var id:String=S.busy_job(game,chief);var job:Dictionary=S.job(game,id)
	if not check(job.get("kind")=="guild_deputy" and job["context"]["args"]=={"target_id":chosen_id,"appoint":true},"exact actual candidate booked"):return
	if not advance(int(job["end_ms"])):return
	check(A.is_deputy(guild(gid),actor(chosen_id)) and A.state(disk_guild(gid))==A.state(guild(gid)) and receipt(id).get("kind")=="guild_deputy","actual NPC grant same durable receipt and true chief")
	check(game.load_game(false) and A.is_deputy(guild(gid),actor(chosen_id)) and not G._auto_deputy(game,guild(gid),actor(chief)),"durable NPC role, no repeated extra appointment")

func _run()->void:
	var declared:String=OS.get_environment("C01_DEPUTY_QA_XDG").simplify_path()
	var actual:String=OS.get_environment("XDG_DATA_HOME").simplify_path()
	var user_root:String=ProjectSettings.globalize_path("user://").simplify_path()
	if OS.get_environment("C01_DEPUTY_QA_CLEARANCE")!="confirmed" or not declared.is_absolute_path() or declared!=actual or not user_root.begins_with(declared.trim_suffix("/")+"/"):
		printerr("FAIL isolated deputy QA clearance/path missing");quit(1);return
	game=root.get_node("Game");game.set_process(false);game.activity_worker_count=1
	if "--npc" in OS.get_cmdline_user_args():npc_case()
	else:player_case()
	game.save_enabled=false
	print("GUILD DEPUTY ACTUAL QA ",checks-failures,"/",checks," failures=",failures," incomplete=",incomplete)
	quit(1 if failures>0 or checks==0 else (2 if incomplete else 0))
