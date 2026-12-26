extends "res://tests/guild_tactics_durable_integration_qa.gd"
## QA ONLY. Run on actual Stage3 integrated core, not Stage2 alone.
## Reuses exact Stage2 actual three-battle 1,000-NPC fixture; no second
## world, no altered seeds/rosters/rewards or injected observer entries.
const Dialogue=preload("res://scripts/world_dialogue.gd")
const Origin=preload("res://scripts/game_provenance.gd")
const Market=preload("res://scripts/market_provenance.gd")
var bridge_job:String=""
var bridge_timed:Dictionary={}
var first_commander:String=""
var checked_battles:int=0
var accepted_typed:String=""

func advance(ms:int)->bool:
	# Record only the actual immutable timed job immediately before the
	# inherited canonical due. Never construct or call a fake settlement.
	if not bridge_job.is_empty():
		var job:Dictionary=Scheduler.job(game,bridge_job)
		if job.get("status")=="timed" and int(job.get("end_ms",-1))==ms:
			bridge_timed=job.duplicate(true)
	return super.advance(ms)

func _archive()->Dictionary:return game._provenance.archive_for_save().duplicate(true)
func _receipt(id:String)->Array:return game.activity_data["receipts"].filter(func(r):return r.get("id")==id)

func finish_and_reload(job_id:String,issuer_id:String,positive:bool=false)->bool:
	var prior:Dictionary=_archive()
	var before_job:Dictionary=Scheduler.job(game,job_id).duplicate(true)
	if first_commander.is_empty() and before_job.get("context",{}).get("actor_id")=="player" and issuer_id!="player":
		first_commander=issuer_id
	bridge_job=job_id;bridge_timed={}
	var notices:Array=[]
	var observer:Callable=func(outcome):
		if outcome.get("job_id")==job_id:notices.append(outcome.duplicate(true))
	game.activity_completed.connect(observer)
	var ok:bool=super.finish_and_reload(job_id,issuer_id,positive)
	game.activity_completed.disconnect(observer)
	bridge_job=""
	if not ok:return false
	var actual:Dictionary=bridge_timed
	if actual.is_empty():
		check(false,"Stage3 bridge observed actual timed ordinary job");return false
	var rows:Array=_receipt(job_id)
	var plan:Dictionary=actual["context"]["tactic_plan"]
	var actor:Dictionary=game.get_actor(issuer_id)
	var own:Dictionary=Guild.guild_of(game,actor)
	var record_key:String="last_raid" if actual["kind"]=="guild_raid" else ("last_mass_war" if actual["kind"]=="guild_mass_war" else "last_war")
	var summary:Dictionary=own.get(record_key,{}).get("tactic_command",{})
	var expected:Dictionary={"id":job_id,"seq":actual["seq"],"kind":actual["kind"],"end_ms":actual["end_ms"],"digest":actual["digest"]}
	var fields:Array=["issuer_id","seal","source","xp","target_key","executed_count","reason","ended_by"]
	var command:Dictionary={}
	for field in fields:
		if summary.has(field):command[field]=summary[field]
	expected["tactics"]=command
	check(not actual["context"].has("tournament") and rows.size()==1 and command.size()==8 and rows[0]==expected and command.get("seal")==plan["seal"] and not rows[0].has("context_digest"),"Stage3 observer preserves exact ordinary six-key Scheduler receipt / eight-key command")
	check(Worker.digest(actual["result"])==actual["digest"] and Experience.valid_receipt_links([game.player]+game.npcs,game.activity_data),"Stage3 leaves raw engine digest and durable tactics portfolio authority exact")
	# Actual Guild fighter rewards use loot={} (cash/XP/activity crystals).
	# Raid bank loot has guild custody and is not a player acquisition.
	# Do not invent personal gear, including if this actual job is NPC-only.
	var player_active:bool="player" in actual["real_ids"] and not "player" in actual.get("passive_ids",[])
	if player_active and actual["context"].get("actor_id")=="player":
		check(notices.size()==1 and notices[0].get("durable",false) and notices[0].get("result",{}).get("reward",{}).get("items",[]).is_empty(),"actual human guild outcome has no personal item reward")
	elif not player_active:
		check(notices.is_empty() and not "player" in actual["real_ids"],"actual NPC-only battle has no fabricated human completion")
	var after:Dictionary=_archive()
	check(after["reward_rows"]==prior["reward_rows"] and after["evicted_reward_rows"]==prior["evicted_reward_rows"] and after["materials"]==prior["materials"] and after["dialogue"]==prior["dialogue"],"actual ordinary battle creates no fabricated personal origin, material award or typed reply")
	check(game.material_status().get("enabled",true)==false,"unapproved material policy stays disabled")
	if actual["kind"]=="guild_raid":
		for item in own.get("bank",[]):
			check(item.get("owner_id","")==own["id"] and not game.item_provenance(str(item["id"])).get("ok",false),"actual raid bank custody, no personal origin disclosure")
	checked_battles+=1
	return true

func _fixture_ready(id:String)->void:
	# Same explicit synthetic availability pattern as exact107/76, only
	# AFTER the three original Stage2 battle fixtures have fully settled.
	# No roster/consent/receipt fabricated, no presence forced after booking.
	var a:Dictionary=game.get_actor(id)
	a["online"]=true;a["energy"]=100.0;a["energy_time"]=game.time_min;a["break_until"]=0.0
	if id=="player":
		Scheduler.transition_presence(game,id,true)
		return
	a["session_end"]=game.time_min+120.0
	a["time_profile"]["work_kind"]="none";a["time_profile"]["work_duration_min"]=0;a["time_profile"]["work_week_mask"]=0
	a["schedule"]["week_mask"]=127;a["schedule"]["windows"]=[{"start":0.0,"duration":1440.0}]
	Scheduler.transition_presence(game,id,true)

func _authority(home_id:String)->Dictionary:
	# Explicit authoritative fields, not every world timer (the one canonical
	# second legitimately advances). Never use typed text as authority.
	var home:Dictionary=Guild.get_guild(game,home_id)
	var actors:Dictionary={}
	for id in home["members"]:
		var a:Dictionary=game.get_actor(str(id))
		actors[id]=[a.get("guild_id"),a.get("guild_rank"),a.get("guild_joined_at"),Experience.view(a),a.get("last_guild_rsvp_decision","")]
	return {"home_id":home_id,"leader":home["leader_id"],"members":home["members"].duplicate(true),"plan":home.get("activity_plan",{}).duplicate(true),"appointment":home.get("tactics_appointment",{}).duplicate(true),"actors":actors,"tournaments":game.season_tournaments.duplicate(true),"prior_receipts":game.activity_data["receipts"].duplicate(true),"materials":game.material_status().duplicate(true),"reward_rows":_archive()["reward_rows"],"gold":game.player["gold"],"xp":game.player["xp"]}

func _typed_authority()->void:
	var home:Dictionary=Guild.guild_of(game,game.player)
	if home.is_empty() or home.get("leader_id")!="player" or first_commander.is_empty() or not first_commander in home["members"]:
		check(false,"actual original founder and previously delegated NPC still available");return
	var home_id:String=home["id"]
	# Original fixture explicitly revoked the first commander future role;
	# re-offer and receive through actual existing NPC command decision.
	_fixture_ready(first_commander)
	if not game.guild_tactics_offer(first_commander).get("ok",false):
		check(false,"fresh actual commander offer");return
	if not Guild.actor_action(game,game.get_actor(first_commander)) or Role.active(game,home).get("npc_id")!=first_commander:
		check(false,"actual NPC independently accepts fresh offer");return
	if not reload():return
	# A command title is not officer rank; legal leader promotion needed for
	# ordinary NPC calendar manager, not fabricated by the typed question.
	if not action(game.guild_set_rank(first_commander,"officer")):return
	home=Guild.get_guild(game,home_id)
	var rival:Dictionary={}
	for g in game.guilds:
		if g["id"]!=home_id and g.get("leader_id","")!="player" and g["members"].size()>=3:
			# Select the already-created actual rival from baseline fixture.
			if g.get("name","")=="QA rival commander":rival=g;break
	if rival.is_empty():
		check(false,"actual baseline rival exists for planner");return
	for g in [home,rival]:
		for id in g["members"]:_fixture_ready(str(id))
	var manager:Dictionary=Guild._npc_manager(game,home)
	if manager.is_empty():
		check(false,"actual legally appointed officer manager available");return
	# QA readiness of calendar due only, real planner produces actual plan;
	# never assign a source row, RSVP, appointment or tournament result.
	home["next_plan_at"]=game.time_min;home["next_war_at"]=game.time_min;rival["next_war_at"]=game.time_min
	if not Guild._plan_valid(home,game.time_min) and not Guild._schedule_plan(game,home,manager):
		check(false,"actual planner produced current legal window");return
	var plan:Dictionary=home["activity_plan"].duplicate(true)
	if not reload():return
	var prior:Dictionary=_authority(home_id)
	var confirmed:Dictionary=_archive()
	var prior_messages:Array=game.dialogue_messages()
	var preview:Dictionary=game.contextual_dialogue_preview(first_commander,"ask_guild_plan",plan["id"],"guild")
	check(preview.get("ok",false) and _authority(home_id)==prior,"actual guild-plan preview cannot grant command, RSVP, reward or authority")
	if not preview.get("ok",false):return
	var ticket:Dictionary=game.contextual_dialogue(first_commander,"ask_guild_plan",plan["id"],"guild",preview["context"])
	if not ticket.get("ok",false) or not ticket.get("pending",false):
		check(false,"actual typed guild reservation");return
	var id:String=ticket["job_id"];var frozen:Dictionary=Scheduler.job(game,id).duplicate(true)
	check(frozen.get("context")==preview["context"] and frozen.get("real_ids")==["player"] and int(frozen["end_ms"])-int(frozen["start_ms"])==1000 and game.dialogue_messages()==prior_messages,"actual one-second private typed job, not a group authority or early message")
	if not reload():return
	check(Scheduler.job(game,id)==frozen and game.dialogue_messages()==prior_messages,"pending typed guild receipt exact durable reload")
	if not advance(int(frozen["end_ms"])):return
	var rows:Array=_receipt(id)
	var after:Dictionary=_authority(home_id)
	var after_receipts:Array=after["prior_receipts"];after.erase("prior_receipts")
	var prior_receipts:Array=prior["prior_receipts"];prior.erase("prior_receipts")
	var kept: Array=prior_receipts.slice(maxi(0,prior_receipts.size()+1-Scheduler.RECEIPT_LIMIT))
	check(after==prior and after_receipts.slice(0,after_receipts.size()-1)==kept and rows.size()==1 and rows[0]=={"id":id,"seq":frozen["seq"],"kind":"chat_reply","end_ms":frozen["end_ms"],"digest":frozen["digest"]},"actual typed reply changes no role/RSVP/tournament/portfolio/reward and adds original five-key receipt only")
	var messages:Array=game.dialogue_messages()
	check(messages.size()==prior_messages.size()+2 and messages[-1].get("dialogue_receipt")==id and messages[-1].get("channel")=="Гильдия" and _archive()["reward_rows"]==confirmed["reward_rows"],"actual one accepted private question+reply, no acquisition")
	var state:Dictionary=_archive()["dialogue"]
	check(Dialogue.visible(game,state,first_commander).any(func(r):return r.get("receipt")==id) and not Dialogue.visible(game,state,str(rival["leader_id"])).any(func(r):return r.get("receipt")==id),"actual same-guild tenure sees typed row, unrelated real rival cannot")
	check(reload() and game.dialogue_messages()==messages and _receipt(id).size()==1,"typed proof + existing actual command portfolio same durable reload")
	accepted_typed=id

func stop()->void:
	# Only add the cross-feature action after all inherited real baseline
	# battles have passed. On early fixture failure do not proceed or retry.
	if failures==0 and checked_battles==3 and positive_npc_count>0 and positive_human_count>0:
		_typed_authority()
	else:
		check(false,"three actual baseline ordinary battles and positive controls required")
	check(not accepted_typed.is_empty(),"actual accepted typed non-authority receipt present")
	print("STAGE3 TACTICS OBSERVER BRIDGE battles=",checked_battles," typed_receipt=",accepted_typed," failures=",failures)
	super.stop()
