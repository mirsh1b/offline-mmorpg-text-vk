extends SceneTree
# QA-only Stage 2 ordinary tournament / tactical authority disjointness.
# A real 1000-NPC world and actual player founding, explicit synthetic
# readiness/seed ordering and genuine independent consent, no fake results.
const B=preload("res://scripts/season_tournament.gd")
const T=preload("res://scripts/season_tournament_adapter.gd")
const Guild=preload("res://scripts/guilds.gd")
const S=preload("res://scripts/activity_scheduler.gd")
const W=preload("res://scripts/activity_combat_worker.gd")
const X=preload("res://scripts/tactics_experience.gd")
const Roles=preload("res://scripts/guild_tactics.gd")
const SaveWorker=preload("res://scripts/save_worker.gd")
const Modes=["guild_war","guild_mass_war"]
var game:Node
var checks:=0
var failures:=0
var good_path:=""
var own_id:=""
var rival_id:=""
var commander_id:=""
var negative_baseline:Array=[]
func _initialize()->void:_run.call_deferred()
func check(ok:bool,msg:String,detail:Variant="")->bool:
	checks+=1
	if not ok:failures+=1;push_error("FAIL "+msg+" | "+str(detail))
	return ok
func finish()->void:
	print("STAGE2 TOURNAMENT ORDINARY AUTHORITY QA checks=",checks," failures=",failures)
	quit(0 if failures==0 else 1)
func step(at:int)->bool:
	var r:Dictionary=game.activity_process_due_until(at)
	return check(r.get("ok",false),"actual canonical event "+str(at),r.get("error",""))
func readiness(a:Dictionary)->void:
	a["level"]=maxi(20,int(a["level"]));a["online"]=true;a["energy"]=100.0;a["energy_time"]=game.time_min
	game.activity_data["physiology"].erase(a["id"])
	S.transition_presence(game,str(a["id"]),true)
func actor_ids()->Dictionary:
	var ids:Dictionary={"player":true}
	for a in game.npcs:ids[a["id"]]=true
	return ids
func actors()->Dictionary:
	var ids:Dictionary={"player":game.player}
	for a in game.npcs:ids[a["id"]]=a
	return ids
func canonical_fields()->Array:
	return [game.player,game.npcs,game.guilds,game.parties,game.team_arena_data,game.activity_data,game.season_tournaments,game.season_state,game.rng.state,game.time_min]
func digest()->String:
	return W.digest(canonical_fields())
func transaction_fields()->Array:
	# Entire canonical domain plus actual transaction/lease/UI outcome state.
	var path:String=ProjectSettings.globalize_path(good_path)
	return [canonical_fields(),game.manual_pending,game.time_scale,game.farm_enabled,game._activity_unsaved,game._activity_clock_error,game._save_generation,game._save_committed_generation,game._save_expected_path,game._save_expected_hash,game._journal_expected_hash,game._save_expected_stamp,game.rng.seed,game.save_path,game.offline_catchup_active,game.player_resting,game._file_identity(path),game._file_identity(path+".manual"),game.last_action,game.last_battle,game.events,game.chat,game.rare_drops]
func exact_serialized_sha(fields:Array)->String:
	# Native exact serialization/SHA, identical byte mechanism to Worker.digest.
	# Verified plain once per immutable baseline; every subsequent comparison
	# also checks deep value equality against that plain immutable duplicate.
	var bytes:PackedByteArray=var_to_bytes(fields)
	if bytes.is_empty():return ""
	var hashing:=HashingContext.new()
	if hashing.start(HashingContext.HASH_SHA256)!=OK or hashing.update(bytes)!=OK:return ""
	return hashing.finish().hex_encode()
func begin_negative_snapshot()->String:
	var fields:=transaction_fields()
	if not W.plain(fields):
		negative_baseline.clear()
		return ""
	negative_baseline=fields.duplicate(true)
	return exact_serialized_sha(fields)
func negative_digest()->String:
	var fields:=transaction_fields()
	if negative_baseline.is_empty() or fields!=negative_baseline:return ""
	return exact_serialized_sha(fields)
func progress(label:String)->void:
	print("STAGE2_AUTHORITY ",label," checks=",checks," failures=",failures)
func willing(a:Dictionary)->bool:
	# Exactly the existing actual offer and per-battle decision rules, not a
	# changed personality, seed search or forced response.
	var p:Dictionary=a.get("profile",{});var identity:Dictionary=a.get("identity",{})
	var social:float=float(p.get("sociability",0.5));var builds:float=float(p.get("builds",0.5));var ambition:float=float(identity.get("ambition",0.5))
	return social*0.40+builds*0.20+ambition*0.40>=0.43 and social*0.45+builds*0.25+ambition*0.30>=0.35
func current_row(kind:String)->Dictionary:
	var c:=T._cycle(game)
	return c["modes"][kind]["rounds"][0][0]
func tactical_fields(ids:Array)->Dictionary:
	var out:Dictionary={}
	for id in ids:
		var actor:Dictionary=game.get_actor(str(id))
		out[id]=actor.get("tactics_experience",{}).duplicate(true)
	for gid in [own_id,rival_id]:
		var g:=Guild.get_guild(game,gid)
		out[gid]=g.get("tactics_appointment",{}).duplicate(true)
	return out
func rejected(label:String,action:Callable,before:String)->bool:
	if not check(not before.is_empty(),"nonempty exact transaction digest before "+label):return false
	var result:Variant=action.call()
	# All deliberately mixed requests must reject before any actual debit,
	# reservation, Guild change, RNG advance, or bracket binding.
	return check(result is Dictionary and not result.get("ok",false) and negative_digest()==before,label+" rejected + exact transaction/save/RNG/disk unchanged",str(result.get("error","")).left(240) if result is Dictionary else str(typeof(result)))
func parameter_negatives(kind:String,p:Dictionary,ordinary_seal:String)->bool:
	var before:=begin_negative_snapshot()
	var alternatives:Array=[]
	for bad_seal in [null,"","f".repeat(64),ordinary_seal]:
		var bad:Dictionary=p.duplicate(true);bad["tactic_seal"]=bad_seal
		alternatives.append(["tactic_seal present "+str(typeof(bad_seal))+":"+str(bad_seal).left(4),bad])
	for missing in ["tournament","tournament_enemy_ids"]:
		var bad:Dictionary=p.duplicate(true);bad.erase(missing)
		alternatives.append(["one-sided missing "+missing,bad])
		var only_null:Dictionary=bad.duplicate(true)
		only_null["tournament_enemy_ids" if missing=="tournament" else "tournament"]=null
		alternatives.append(["one-sided null "+missing,only_null])
	for key in ["tournament","tournament_enemy_ids"]:
		for value in [null,{} if key=="tournament" else []]:
			var bad:Dictionary=p.duplicate(true);bad[key]=value
			alternatives.append(["malformed "+key+":"+str(value),bad])
	for key in ["tactic_plan","tactics_receipt","tactic_events","tournament_joined_ms","manual","controlled_ids"]:
		var bad:Dictionary=p.duplicate(true);bad[key]=null
		alternatives.append(["caller-only hybrid metadata "+key,bad])
	var progress_index:=0
	for entry in alternatives:
		var bad:Dictionary=entry[1]
		var label:String=kind+" "+entry[0]
		if not rejected(label+" prepare",func():return Guild.prepare_scheduled(game,game.player,kind,bad,false),before):return false
		if not rejected(label+" direct start",func():return Guild.start_scheduled(game,game.player,kind,bad,false),before):return false
		if not rejected(label+" direct preview",func():return Guild.tactics_preview(game,game.player,kind,bad,false),before):return false
		if not rejected(label+" direct adapter authority",func():return game.tournament_authorize_reservation(game.player,kind,bad),before):return false
		progress_index+=1
		if progress_index%4==0:progress(kind+" mixed parameter batch "+str(progress_index))
	if not rejected(kind+" genuine tournament preview cannot become a tactic quote",func():return Guild.tactics_preview(game,game.player,kind,p,false),before):return false
	if not rejected(kind+" actual eligible human manual prepare",func():return Guild.prepare_scheduled(game,game.player,kind,p,true),before):return false
	if not rejected(kind+" actual eligible human manual start",func():return Guild.start_scheduled(game,game.player,kind,p,true),before):return false
	# A normal actual raid on the same roster is preparable. Adding genuine
	# tournament caller tags must never route into this ordinary raid fallback.
	var raid:Dictionary={"raid_id":0,"member_ids":p["member_ids"].slice(0,3),"attend_human":true}
	if not check(Guild.prepare_scheduled(game,game.player,"guild_raid",raid,false).get("ok",false) and negative_digest()==before,"ordinary actual raid preparation available, read-only"):return false
	raid["tournament"]=p["tournament"].duplicate(true);raid["tournament_enemy_ids"]=p["tournament_enemy_ids"].duplicate()
	if not rejected(kind+" raid with genuine tournament tags",func():return Guild.start_scheduled(game,game.player,"guild_raid",raid,false),before):return false
	return true

func scheduler_negatives(kind:String,prepared:Dictionary)->bool:
	var before:=begin_negative_snapshot()
	var ctx:Dictionary=prepared["context"].duplicate(true)
	var opts:Dictionary=prepared["options"].duplicate(true)
	if not check(ctx.has("tournament") and ctx.has("tournament_joined_ms") and not ctx.has("tactic_plan") and not bool(opts.get("manual",false)) and opts["controlled_ids"].is_empty(),"real ordinary automatic prepared context with current tenure, no tactic plan"):return false
	# A deliberately mixed copy of an otherwise valid ordinary human seal,
	# built from the same exact prepared actors, not a real consent to this
	# tournament. Its validity is proved only in the non-tournament context.
	var plain:Dictionary=ctx.duplicate(true);plain.erase("tournament");plain.erase("tournament_joined_ms")
	var seal:=X.seal(plain,prepared["left"],prepared["right"],true,"player","human",0,{"player":true},{})
	if not check(X.valid_bound(seal,plain,prepared["left"],prepared["right"],true),"otherwise-valid ordinary human manual seal on exact actual snapshot for rejection test"):return false
	var variants:Array=[]
	for val in [null,{},{"forged":true},seal]:
		var bad:Dictionary=ctx.duplicate(true);bad["tactic_plan"]=val
		var b_opts:Dictionary=opts.duplicate(true)
		if val==seal:b_opts["controlled_ids"]=["player"]
		variants.append(["tactic_plan key "+str(typeof(val))+":"+str(val is Dictionary and not val.is_empty()),bad,b_opts])
	var controlled:Dictionary=opts.duplicate(true);controlled["controlled_ids"]=["player"]
	variants.append(["manual controlled actual player without plan",ctx.duplicate(true),controlled])
	for key in ["tournament","tournament_joined_ms"]:
		var bad:Dictionary=ctx.duplicate(true);bad.erase(key)
		variants.append(["one-sided stored tournament "+key,bad,opts.duplicate(true)])
	for key in ["tournament","tournament_joined_ms"]:
		var bad:Dictionary=ctx.duplicate(true);bad[key]={}
		variants.append(["empty stored typed field "+key,bad,opts.duplicate(true)])
	var blank_epoch:Dictionary=ctx.duplicate(true);blank_epoch["tournament"]["epoch"]=""
	variants.append(["empty actual epoch identity",blank_epoch,opts.duplicate(true)])
	var wrong_join:Dictionary=ctx.duplicate(true);wrong_join["tournament_joined_ms"][ctx["left_ids"][0]]=null
	variants.append(["wrong current tenure type",wrong_join,opts.duplicate(true)])
	for key in ["tournament_enemy_ids","tactic_seal","tactic_events","manual","controlled_ids"]:
		var bad:Dictionary=ctx.duplicate(true);bad[key]=null
		variants.append(["forbidden stored caller/mode metadata "+key,bad,opts.duplicate(true)])
	for key in ["manual","tactic_plan","tactic_seal","tournament"]:
		var bad_opts:Dictionary=opts.duplicate(true);bad_opts[key]=null
		variants.append(["forbidden metadata in worker options "+key,ctx.duplicate(true),bad_opts])
	for entry in variants:
		var bad:Dictionary=entry[1];var options:Dictionary=entry[2]
		if not rejected(kind+" direct Scheduler "+entry[0],func():return S.reserve_combat(game,kind,bad,prepared["left"],prepared["right"],prepared["costs"],options),before):return false
	return true

func corrupt_pending(kind:String,id:String)->bool:
	var before:=digest()
	if not check(not before.is_empty(),"nonempty canonical staged-load snapshot"):return false
	var stage:Dictionary=game._capture_save_state().duplicate(true)
	var actual:Dictionary=stage["activity_data"]["jobs"][id]
	var row:=B.match_by_id(B.find_cycle(stage["season_tournaments"],actual["context"]["tournament"]["epoch"]),kind,actual["context"]["tournament"]["match_id"])
	# Corrupt COPIES ONLY. Preserve matching bracket+job context and Guild
	# pending digest, so rejection tests typed boundary not a stale checksum.
	actual["context"]["tactic_plan"]={}
	row["context"]=actual["context"].duplicate(true)
	for g in stage["guilds"]:
		if g["id"] in [own_id,rival_id] and g.get("pending_activity")==id:g["pending_activity_digest"]=W.digest(actual["context"])
	var clock:int=S.now_ms(game)
	check(not S.validate_loaded(stage["activity_data"],actor_ids(),stage["manual_pending"],clock),"copied hybrid Scheduler snapshot rejected")
	check(not Guild.validate_scheduled(stage["guilds"],stage["activity_data"],actor_ids(),stage["manual_pending"],actors()),"copied hybrid Guild pending context rejects even matching locks/digest")
	check(not B.validate_loaded(stage["season_tournaments"],actor_ids(),stage["activity_data"],clock,actors()),"copied hybrid tournament bracket rejects even matching context")
	# Actual staged loader must reject corrupted copy before replacing live
	# world, then the original genuine pending reservation still loads intact.
	var bad_path:String="user://stage2_tournament_hybrid_%s_%d.save"%[kind,OS.get_process_id()]
	var result:=SaveWorker.write_blob(stage,ProjectSettings.globalize_path(bad_path))
	if not check(result.get("ok",false),"write isolated deliberately invalid QA copy only"):return false
	game.save_path=bad_path
	var rejected_load:bool=not game.load_game(false)
	var unchanged:bool=digest()==before
	game.save_path=good_path
	if not check(rejected_load and unchanged,"actual staged loader rejects hybrid without replacing live state"):return false
	if not check(game.load_game(false) and digest()==before and S.job(game,id).get("status")=="reserved","original genuine ordinary pending save loads unchanged"):return false
	return true

func corrupt_timed_raw(kind:String,id:String)->bool:
	var before:=begin_negative_snapshot()
	if not check(not before.is_empty(),"nonempty exact timed-raw corruption snapshot"):return false
	for key in ["tactic_events","tactic_seal","tactic_ended_by"]:
		var bad:Dictionary=game.activity_data.duplicate(true)
		var j:Dictionary=bad["jobs"][id]
		# Deliberate copied raw metadata, even empty; recompute matching digest
		# so rejection isn't merely a checksum discrepancy.
		j["result"][key]=[] if key=="tactic_events" else ""
		j["digest"]=W.digest(j["result"])
		if not check(not S.validate_loaded(bad,actor_ids(),game.manual_pending,S.now_ms(game)) and not B.validate_loaded(game.season_tournaments,actor_ids(),bad,S.now_ms(game),actors()) and negative_digest()==before,"actual completed ordinary worker result rejects copied empty hybrid metadata "+key):return false
	return true

func corrupt_receipts(kind:String,id:String)->bool:
	var before:=begin_negative_snapshot()
	if not check(not before.is_empty(),"nonempty exact retained-receipt corruption snapshot"):return false
	var forged:Dictionary={"issuer_id":"player","seal":"a".repeat(64),"source":"human","xp":0,"target_key":kind+":"+rival_id,"executed_count":0,"reason":"no_credit","ended_by":""}
	for val in [null,{},forged]:
		var bad:Dictionary=game.activity_data.duplicate(true)
		for r in bad["receipts"]:
			if r["id"]==id:r["tactics"]=val
		if not check(not B.validate_loaded(game.season_tournaments,actor_ids(),bad,S.now_ms(game),actors()) and negative_digest()==before,"retained actual tournament receipt rejects any tactic field in corrupt copy"):return false
	return true

func actual_ordinary(kind:String)->bool:
	var row:=current_row(kind)
	var mine:=Guild.get_guild(game,own_id);var enemy:=Guild.get_guild(game,rival_id)
	for g in [mine,enemy]:
		for a in Guild.members(game,str(g["id"])):readiness(a)
	var left:=T._ready(game,row,mine,kind);var right:=T._ready(game,row,enemy,kind)
	var num:int=B.MODES[kind]
	if not check(left.size()==num and right.size()==num and left[0]=="player","actual full eligible current-tenure player-left roster "+kind):return false
	var params:Dictionary={"target_guild_id":rival_id,"member_ids":left,"tournament_enemy_ids":right,"tournament":{"epoch":T._cycle(game)["id"],"match_id":row["id"]},"attend_human":true}
	var before:=begin_negative_snapshot()
	if not check(not before.is_empty(),"nonempty exact ordinary/tournament preflight snapshot"):return false
	if not check(commander_id in left and Roles.active(game,mine).get("npc_id")==commander_id and FileAccess.file_exists(ProjectSettings.globalize_path(good_path)),"real accepted current commander included in both tournament rosters; existing committed isolated bytes"):return false
	# Positive comparator: real current role can give an otherwise-valid
	# ordinary same-target exact-left-roster quote under fresh battle consent.
	# Its seal is not permission to book or to combine it with tournament RSVP.
	var ordinary:Dictionary=game.guild_tactics_preview(kind,rival_id,left,false)
	if not check(ordinary.get("ok",false) and ordinary.get("plan",{}).get("issuer_id")==commander_id and ordinary["plan"]["left_ids"]==left and ordinary["plan"]["consents"].get(commander_id)==true and ordinary["plan"]["consents"].get("player")==true and negative_digest()==before,"real active role and otherwise-valid same-target ordinary preview quote, read-only",ordinary.get("error","")):return false
	if not check(game.tournament_authorize_reservation(game.player,kind,params).get("ok",false) and negative_digest()==before,"actual exact tournament authority valid before negative tests"):return false
	var prepared:=Guild.prepare_scheduled(game,game.player,kind,params,false)
	if not check(prepared.get("ok",false) and negative_digest()==before,"actual ordinary tournament preparation read-only and legal"):return false
	progress(kind+" actual role + ordinary preview + tournament authority verified")
	if not parameter_negatives(kind,params,str(ordinary["plan"]["seal"])):return false
	progress(kind+" all caller/adapter mixed requests rejected no mutation")
	if not scheduler_negatives(kind,prepared):return false
	progress(kind+" all direct scheduler mixed requests rejected no mutation")
	var xp_before:=tactical_fields(left+right)
	game.save_enabled=true
	if not check(T._start(game,T._cycle(game),kind,row,left,right),"actual ordinary-only single durable tournament reservation "+kind):return false
	var id:String=row["job_id"]
	var reserved:=S.job(game,id)
	if not check(reserved["real_ids"]==left+right and not reserved["manual"] and not X.has_tactical_metadata(reserved["context"]) and row["winner"]=="","canonical book binds plain automatic roster, no early winner"):return false
	progress(kind+" actual ordinary reservation bound")
	if not corrupt_pending(kind,id):return false
	progress(kind+" actual staged corrupt load rejected, genuine pending reload intact")
	if not step(S.now_ms(game)):return false
	var job:=S.job(game,id)
	var raw:Dictionary=job.get("result",{}).duplicate(true)
	if not check(job.get("status")=="timed" and raw.get("scoreboard",[]).size()==num*2 and not X.has_mode_metadata(raw) and W.digest(raw)==job["digest"],"actual ordinary Combat raw digest with no tactical metadata "+kind):return false
	if not corrupt_timed_raw(kind,id):return false
	progress(kind+" actual ordinary raw combat computed; copied timed-raw corruption rejected")
	if not step(int(job["end_ms"])):return false
	row=current_row(kind)
	var rec:Array=game.activity_data["receipts"].filter(func(r):return r["id"]==id)
	if not check(rec.size()==1 and rec[0]=={"id":id,"seq":job["seq"],"kind":kind,"end_ms":job["end_ms"],"digest":job["digest"]} and row["result"]["id"]==id and row["result"]["digest"]==job["digest"] and row["result"]["summary"]==B.combat_summary(raw) and row["winner"]==row["guild_ids"][raw["winner"]] and T._cycle(game)["modes"][kind]["champion"]==row["winner"],"actual ordinary tournament five-key receipt and genuine final champion "+kind):return false
	if not check(tactical_fields(left+right)==xp_before and B.validate_loaded(game.season_tournaments,actor_ids(),game.activity_data,S.now_ms(game),actors()),"every participant tactics XP and Guild appointment unchanged; actual bracket validates "+kind):return false
	if not corrupt_receipts(kind,id):return false
	progress(kind+" real ordinary receipt/champion and unchanged commander verified")
	var settled:=digest()
	if not check(not settled.is_empty(),"nonempty exact completed canonical reload snapshot"):return false
	if not check(game.save_game() and game.load_game(false) and digest()==settled,"true ordinary completed tournament durable reload "+kind):return false
	var duplicate_ok:=check(step(S.now_ms(game)) and digest()==settled,"actual duplicate same boundary no second debit/reward/command "+kind)
	if duplicate_ok:progress(kind+" completed ordinary durable reload and duplicate boundary")
	return duplicate_ok

func _run()->void:
	game=root.get_node("Game");game.set_process(false);game.activity_worker_count=1;game.save_enabled=false
	game.save_path="user://stage2_tournament_ordinary_%d.save"%OS.get_process_id();good_path=game.save_path
	if not check(game.create_character("QA ordinary tournament",0,"warrior","QA authority","f2p",991736).get("ok",false),"fresh actual synthetic 1000 NPC world"):finish();return
	progress("fresh actual 1000 NPC world")
	game.set_speed(0)
	var founding:Dictionary=game.guild_create("QA Ordinary Guild",true)
	if not check(founding.get("ok",false) and founding.has("job_id"),"actual human guild founding reserve"):finish();return
	if not step(int(S.job(game,str(founding["job_id"]))["end_ms"])):finish();return
	var mine:=Guild.guild_of(game,game.player)
	if not check(mine.get("leader_id")=="player","actual human manager"):finish();return
	var enemy:Dictionary={}
	for g in game.guilds:
		if g["id"]!=mine["id"]:enemy=g;break
	if not check(not enemy.is_empty(),"actual rival guild exists"):finish();return
	# QA readiness only: deterministic seed order and thirty actual IDs.
	mine["rating"]=1200;mine["mass_rating"]=1200;enemy["rating"]=1000;enemy["mass_rating"]=1000
	own_id=mine["id"];rival_id=enemy["id"]
	var pool:Array=game.npcs.filter(func(a):return str(a.get("guild_id","")).is_empty() and not S.is_busy(game,str(a["id"])))
	pool.sort_custom(func(a,b):return str(a["id"])<str(b["id"]))
	# Choose first actual willing profile deterministically, no seed reroll or
	# personality edit. Put this actual member among the first ready IDs of
	# the 5x5 and 30x30 roster by the declared fixture recruitment policy.
	for a in pool:
		if willing(a):commander_id=str(a["id"]);break
	if not check(not commander_id.is_empty(),"actual existing willing NPC for role/consent comparator"):finish();return
	for g in [mine,enemy]:
		g["level"]=9;g["recruit_target"]=32;g["next_war_at"]=0.0;g["next_mass_war_at"]=0.0;g["next_raid_at"]=0.0
		if g==mine:
			var candidate:Dictionary=game.get_actor(commander_id)
			readiness(candidate);Guild._join(game,candidate,g)
		for a in pool:
			if g["members"].size()>=30:break
			if str(a.get("guild_id","")).is_empty() and (g!=mine or str(a["id"])>commander_id):readiness(a);Guild._join(game,a,g)
		if not check(g["members"].size()==30,"thirty distinct actual guild actors in synthetic readiness fixture"):finish();return
		for a in Guild.members(game,str(g["id"])):readiness(a)
	game.save_enabled=true
	if not check(game.guild_tactics_offer(commander_id).get("ok",false) and Roles.active(game,mine).is_empty() and Roles.status(game,mine)["offer"].get("npc_id")==commander_id,"real durable leader offer, no implied acceptance"):finish();return
	if not check(Guild.actor_action(game,game.get_actor(commander_id)) and Roles.active(game,mine).get("npc_id")==commander_id,"actual NPC independently accepts via existing actor decision rule"):finish();return
	if not check(game.save_game(),"save real accepted role before tournament registration and negatives"):finish();return
	progress("real accepted commander durable; current actual role held")
	for kind in Modes:
		if not check(game.tournament_register(kind).get("ok",false) and T._register(game,T._cycle(game),game.get_actor(str(enemy["leader_id"])),kind),"genuine own/rival manager registration "+kind):finish();return
	var c:=T._cycle(game)
	if not step(B.registration_end(c)):finish();return
	B.advance(c,S.now_ms(game))
	for kind in Modes:
		var row:=current_row(kind)
		if not check(row["guild_ids"]==[own_id,rival_id] and row["winner"]=="","real deterministic actual final seed "+kind):finish();return
		if not check(game.tournament_rsvp(kind,row["id"],true).get("ok",false),"actual player independent current-tenure RSVP "+kind):finish();return
		for g in [mine,enemy]:
			for a in Guild.members(game,str(g["id"])):
				if a["id"]!="player" and not check(T.rsvp_actor(game,row,kind,str(g["id"]),a,true),"actual separate NPC current-tenure decision "+kind):finish();return
	if not step(int(current_row("guild_war")["open_ms"])):finish();return
	progress("both genuine brackets/rosters independent RSVP ready at actual open")
	for kind in Modes:
		if not actual_ordinary(kind):finish();return
	finish()
