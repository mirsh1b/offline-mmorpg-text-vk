extends RefCounted
## Additive Stage2 QA fixture helpers, no production caller, no automatic run.
## Stage1 base intentionally lacks the future tactics APIs. Only a separately
## authorized exact Stage2 test runner may call these with fresh synthetic QA
## Game actors/saves, genuine canonical jobs and isolated private XDG storage.
const Scheduler=preload("res://scripts/activity_scheduler.gd")
const Worker=preload("res://scripts/activity_combat_worker.gd")
const Bracket=preload("res://scripts/season_tournament.gd")
const Guild=preload("res://scripts/guilds.gd")
const TimedEconomy=preload("res://scripts/economy_timing.gd")
const GameScript=preload("res://scripts/game.gd")
const TACTICS_PATH="res://scripts/tactics_experience.gd"
const BATTLE_CAP:int=18

static func _expect(report:Callable,ok:bool,label:String)->bool:
	report.call(ok,"A5 stage2: "+label)
	return ok

static func _private_fixture(game:Node)->bool:
	# An affirmative environment flag is necessary, not authorization itself;
	# controller also owns the resource gate and fresh private synthetic XDG.
	if OS.get_environment("A5_STAGE2_EDGE_CLEARANCE")!="confirmed":return false
	var private_root:String=OS.get_environment("A5_STAGE2_EDGE_PRIVATE_XDG").simplify_path()
	var live_root:String=OS.get_environment("XDG_DATA_HOME").simplify_path()
	if private_root.is_empty() or not private_root.is_absolute_path() or private_root!=live_root:return false
	var user_root:String=ProjectSettings.globalize_path("user://").simplify_path()
	var dest:String=game._save_absolute()
	if not user_root.begins_with(private_root.trim_suffix("/")+"/") or not dest.begins_with(user_root.trim_suffix("/")+"/"):return false
	var name:String=dest.get_file()
	return name.begins_with("stage2_a5_") or name.begins_with("tournament_qa_") or name.begins_with("tournament_mass_legacy_qa_") or name.begins_with("tactics_durable_qa_")

static func _canonical_digest(game:Node)->String:
	return Worker.digest(game._capture_save_state(0.0))

static func _state_digest(game:Node)->String:
	return Worker.digest([game._capture_save_state(0.0),game._activity_unsaved,game._activity_clock_error,game._save_generation,game._save_committed_generation])

static func _actor_map(data:Dictionary)->Dictionary:
	var actors:Dictionary={}
	for a in [data["player"]]+data["npcs"]:actors[a["id"]]=a
	return actors

static func _ids(actors:Dictionary)->Dictionary:
	var result:Dictionary={}
	for id in actors:result[id]=true
	return result

static func _foreign_contexts()->Array:
	# Presence, not truthiness. A null/empty field cannot be reinterpreted
	# as ordinary valid activity. Each malformed row is only a negative.
	var rows:Array=[]
	for key in ["tournament","tournament_joined_ms","tournament_enemy_ids","tactic_plan","tactic_seal"]:
		for value in [null,{},[],""]:
			var entry:Dictionary={};entry[key]=value
			rows.append({"label":key+"/"+type_string(typeof(value)),"fields":entry})
	for key in ["tactic_events","tactic_ended_by","tactic_disabled","tactic_command","tactics_receipt","tactics"]:
		var residual:Dictionary={};residual[key]=null
		rows.append({"label":key+"/null","fields":residual})
	rows.append({"label":"pair+empty-plan","fields":{"tournament":{"epoch":"qa_epoch","match_id":"qa_match"},"tournament_joined_ms":{"qa":0},"tactic_plan":{}}})
	rows.append({"label":"pair+sealed-shape","fields":{"tournament":{"epoch":"qa_epoch","match_id":"qa_match"},"tournament_joined_ms":{"qa":0},"tactic_seal":"x".repeat(64)}})
	return rows

static func _try_foreign_noncombat(game:Node,report:Callable,aid:String,base:Dictionary,phase:String)->bool:
	var canonical:String=_state_digest(game)
	for test in _foreign_contexts():
		var ctx:Dictionary=base.duplicate(true);ctx.merge(test["fields"],true)
		var exact:Dictionary=ctx.duplicate(true)
		var reply:Dictionary=Scheduler.reserve_activity(game,"rest",ctx,[aid],{aid:0},5)
		if not _expect(report,not bool(reply.get("ok",false)) and ctx==exact and _state_digest(game)==canonical,phase+" direct noncombat rejects "+test["label"]+"; no state, RNG, energy, lock, seq or caller mutation"):
			return false # do not mask an unexpected reservation with test repair
	return true

static func direct_noncombat(game:Node,report:Callable)->bool:
	# Invoke on fresh, idle synthetic world before other fixture jobs. Real
	# ordinary rest reservation is the positive control for both API and load.
	if not _expect(report,_private_fixture(game) and not game.is_processing() and game.npcs.size()==1000 and not game.player.is_empty() and not game.save_enabled,"direct negative fixture isolated, full synthetic actors, no live writer"):return false
	var aid:String=str(game.player["id"])
	var base:Dictionary={"kind":"rest","actor_id":aid,"minutes":5}
	Scheduler.ensure_data(game)
	if not _expect(report,not Scheduler.is_busy(game,aid) and game.activity_data["jobs"].is_empty(),"idle actual actor and empty scheduler job map"):return false
	if not _try_foreign_noncombat(game,report,aid,base,"initialized"):return false
	# A separate negative branch on the same isolated *memory-only* fixture
	# deliberately omits scheduler state, to prove denial before ensure_data.
	# Restore the original only once all malformed calls were read-only; any
	# unexpected mutation fails and aborts owner fixture, never repaired as pass.
	var initial_data:Dictionary=game.activity_data
	game.activity_data={}
	if not _try_foreign_noncombat(game,report,aid,base,"empty-before-ensure"):return false
	if not _expect(report,game.activity_data.is_empty(),"denied mixed reservation did not initialize scheduler"):return false
	game.activity_data=initial_data
	var before:String=_state_digest(game)
	var good:Dictionary=Scheduler.reserve_activity(game,"rest",base,[aid],{aid:0},5)
	if not _expect(report,bool(good.get("ok",false)),"unmodified actual ordinary rest positive control reserves"):return false
	var id:String=str(good["job_id"])
	var stage:Dictionary=game.activity_data.duplicate(true)
	var actors:Dictionary={"player":true}
	for a in game.npcs:actors[a["id"]]=true
	var clock:int=Scheduler.now_ms(game)
	if not _expect(report,Scheduler.validate_loaded(stage,actors,game.manual_pending,clock),"untampered actual timed noncombat job validates"):return false
	for test in _foreign_contexts():
		var bad:Dictionary=stage.duplicate(true);bad["jobs"][id]["context"].merge(test["fields"],true)
		var baseline:String=Worker.digest(bad)
		if not _expect(report,not Scheduler.validate_loaded(bad,actors,game.manual_pending,clock) and Worker.digest(bad)==baseline and game.activity_data==stage,"staged noncombat rejects "+test["label"]+" before early return; no live/staged mutation"):
			return false
	for field in ["options","result"]:
		for key in ["tournament","tactic_plan","tactics"]:
			var altered:Dictionary=stage.duplicate(true);altered["jobs"][id][field][key]=null
			if field=="result":altered["jobs"][id]["digest"]=Worker.digest(altered["jobs"][id]["result"])
			var altered_before:String=Worker.digest(altered)
			if not _expect(report,not Scheduler.validate_loaded(altered,actors,game.manual_pending,clock) and Worker.digest(altered)==altered_before and game.activity_data==stage,"staged noncombat rejects residual mode field "+field+"/"+key+" even with exact result digest"):
				return false
	return _expect(report,Scheduler.rollback_start(game,id) and _state_digest(game)==before,"ordinary positive control rollback exact; no elapsed time or reward")

static func _find_bracket(state:Dictionary,job_id:String)->Dictionary:
	for cycle in state.get("cycles",[]):
		for kind in cycle.get("modes",{}):
			for rows in cycle["modes"][kind].get("rounds",[]):
				for row in rows:
					if row.get("job_id")==job_id:return {"row":row,"cycle":cycle,"kind":kind}
	return {}

static func _raw_clone(path:String,data:Dictionary)->bool:
	# Only the caller-created fresh QA clone, never an original or user save.
	if FileAccess.file_exists(path) or DirAccess.dir_exists_absolute(path):return false
	var f:=FileAccess.open(path,FileAccess.WRITE)
	if f==null:return false
	f.store_var(data,false);f.flush();var ok:bool=f.get_error()==OK;f=null
	return ok and not FileAccess.get_sha256(path).is_empty()

static func retained_tournament_conflict(game:Node,actual_tournament_job_id:String,report:Callable)->bool:
	# Requires a real already settled tournament from the existing owner QA,
	# actual persisted result/digest/participants, no other pending jobs. The
	# retention shape and malicious award below are ONLY staged clone inputs;
	# none is asserted as played, awarded, or written into the fixture world.
	if not _expect(report,_private_fixture(game) and not game.is_processing() and game.npcs.size()==1000 and game.activity_data.get("jobs",{}).is_empty() and game.manual_pending.is_empty(),"retention fixture isolated with no pending activity"):return false
	var xp:Variant=load(TACTICS_PATH) if ResourceLoader.exists(TACTICS_PATH) else null
	if not _expect(report,xp!=null,"Stage2 tactics API present (Stage1 alone BLOCKED)"):return false
	var actual:Dictionary=_find_bracket(game.season_tournaments,actual_tournament_job_id)
	if not _expect(report,not actual.is_empty() and actual["row"].get("status")=="settled","real settled retained tournament row supplied by owner"):return false
	var row:Dictionary=actual["row"];var proof:Dictionary=row["result"]
	var actual_receipts:Array=game.activity_data["receipts"].filter(func(r):return r.get("id")==actual_tournament_job_id)
	if not _expect(report,actual_receipts.size()==1 and actual_receipts[0].size()==5 and not actual_receipts[0].has("tactics") and actual_receipts[0].get("digest")==proof.get("digest") and actual_receipts[0].get("end_ms")==proof.get("end_ms"),"real existing ordinary-only tournament receipt, before staged retention eviction"):return false
	var source_hash:String=FileAccess.get_sha256(game._save_absolute())
	if not _expect(report,not source_hash.is_empty(),"actual fixture source is durable before clone"):return false
	var saved_source:Variant=game._read_save_data(game._save_absolute())
	if not _expect(report,saved_source is Dictionary and _find_bracket(saved_source.get("season_tournaments",{}),actual_tournament_job_id).get("row",{})==row,"actual settled bracket proof already present in the protected fixture file"):return false
	var live_digest:String=_state_digest(game)
	var staged:Dictionary=game._capture_save_state(0.0).duplicate(true)
	var compact:Dictionary=staged["season_tournaments"]
	# Exercise actual compactor on the COPY as an explicit retention-state
	# fixture, without changing actual clock, actors, economy or tournament.
	Bracket.compact(compact,maxi(Scheduler.now_ms(game),int(actual["cycle"]["end_ms"])))
	var kept:Dictionary=_find_bracket(compact,actual_tournament_job_id)
	if not _expect(report,not kept.is_empty() and not kept["row"]["result"].has("combat_result") and kept["row"]["result"].get("digest")==proof["digest"] and kept["row"]["result"].get("proof_digest")==proof["proof_digest"],"actual bracket proof retained after raw replay compaction on isolated copy"):return false
	var data:Dictionary=staged["activity_data"]
	var stamp:int=maxi(int(proof["end_ms"]),int(data["last_completed_ms"]))
	var original_seq:int=int(data["seq"])
	data["receipts"]=[]
	# Synthetic validator-retention shape, as existing season_tournament_qa.
	# It is NOT a runtime event ledger or simulated reward history. Full ring
	# is required to exercise the exact historical fallback of BOTH validators.
	for i in Scheduler.RECEIPT_LIMIT:
		var seq:int=original_seq+i+1
		data["receipts"].append({"id":"activity_job:%d"%seq,"seq":seq,"kind":"rest","end_ms":stamp,"digest":Worker.digest(["a5-test-retention-only",seq])})
	data["seq"]=original_seq+Scheduler.RECEIPT_LIMIT;data["last_completed_ms"]=stamp
	var actors:Dictionary=_actor_map(staged);var ids:Dictionary=_ids(actors);var clock:int=Scheduler.now_ms(game)
	if not _expect(report,stamp<=clock and data["receipts"].size()==Scheduler.RECEIPT_LIMIT and data["receipts"].all(func(r):return r["id"]!=actual_tournament_job_id) and Scheduler.validate_loaded(data,ids,staged["manual_pending"],clock) and Bracket.validate_loaded(compact,ids,data,clock,actors),"stage retention shape independently validates, actual tournament ID absent from full global ring"):return false
	var holder_id:String=""
	for id in row["context"]["left_ids"]:
		if id!="player" and actors[id].get("tactics_experience",{}).is_empty():holder_id=id;break
	if not _expect(report,not holder_id.is_empty(),"actual NPC participant without prior portfolio, not forged actor identity"):return false
	var prefix:String=ProjectSettings.globalize_path("user://stage2_a5_compact_%d"%OS.get_process_id())
	var good_path:String=prefix+"_control.save";var bad_path:String=prefix+"_forged.save"
	if not _expect(report,_raw_clone(good_path,staged),"positive retention-control staged copy written only in private fixture storage"):return false
	var probe:Node=GameScript.new();probe.set_process(false);probe.activity_worker_count=1;probe.save_enabled=true;probe.save_path=good_path
	var good_hash:String=FileAccess.get_sha256(good_path)
	var accepted:bool=probe.load_game(false)
	if not _expect(report,accepted and probe.npcs.size()==1000 and probe.season_tournaments==compact and probe.activity_data["receipts"]==data["receipts"],"untampered compact+evicted positive control loads actual full Game without catch-up"):
		probe.save_enabled=false;probe.free();return false
	var before:String=_canonical_digest(probe)
	var bad:Dictionary=staged.duplicate(true);var bad_actors:Dictionary=_actor_map(bad)
	var holder:Dictionary=bad_actors[holder_id]
	# Deliberately malicious, syntactically plausible historical XP receipt.
	# Reuses the ACTUAL tournament ID, digest, completion clock and actor IDs.
	# Fake seal/award is an explicit negative-test input, never a real award.
	var collision:Dictionary={"id":actual_tournament_job_id,"time":Scheduler.to_minutes(int(proof["end_ms"])),"target_key":str(actual["kind"])+":"+str(row["context"]["enemy_guild_id"]),"seal":"f".repeat(64),"source":"npc","issuer_id":holder_id,"result_digest":proof["digest"],"xp":1,"awards":[{"round":1,"fighter":holder_id,"target":row["context"]["right_ids"][0],"skill":"basic","xp":1}]}
	holder["tactics_experience"]={"xp":1,"battles":1,"receipts":[collision]}
	if not _expect(report,bool(xp.valid_state(holder)) and bool(xp.valid_receipt_links([bad["player"]]+bad["npcs"],bad["activity_data"])) and Bracket.validate_loaded(bad["season_tournaments"],ids,bad["activity_data"],clock) and not Bracket.validate_loaded(bad["season_tournaments"],ids,bad["activity_data"],clock,bad_actors) and _raw_clone(bad_path,bad),"malicious actor receipt passes independent historical portfolio/ring and compact bracket shape, but exact cross-domain actor map rejects; staged forged clone written"):
		probe.save_enabled=false;probe.free();return false
	var bad_hash:String=FileAccess.get_sha256(bad_path);probe.save_path=bad_path
	var rejected:bool=not probe.load_game(false)
	var ok:bool=_expect(report,rejected and _canonical_digest(probe)==before,"FULL staged load rejects cross-domain historical tournament/XP ID collision before live replacement")
	if rejected:
		ok=_expect(report,not probe.save_game() and not probe.request_save() and FileAccess.get_sha256(bad_path)==bad_hash,"failed clone cannot overwrite source by sync/async save") and ok
	ok=_expect(report,FileAccess.get_sha256(good_path)==good_hash and FileAccess.get_sha256(game._save_absolute())==source_hash and _state_digest(game)==live_digest,"positive clone and actual source fixture stay byte/canonical unchanged") and ok
	probe.save_enabled=false;probe.free()
	return ok

static func _actual_positive(game:Node,xp:Variant,id:String)->Dictionary:
	var job:Dictionary=Scheduler.job(game,id)
	var ctx:Dictionary=job.get("context",{});var plan:Dictionary=ctx.get("tactic_plan",{})
	if job.get("status")!="timed" or bool(job.get("manual",false)) or bool(job.get("legacy",false)) or not job.get("kind") in ["guild_raid","guild_war","guild_mass_war"] or "player" in job.get("real_ids",[]) or ctx.has("tournament") or plan.get("mode")!="npc" or plan.get("authorization",{}).get("source")!="npc_leader":return {}
	var issuer:String=str(plan.get("issuer_id",""));var actor:Dictionary=game.get_actor(issuer)
	if actor.is_empty() or issuer=="player" or not issuer in job.get("real_ids",[]) or not bool(xp.valid_bound(plan,ctx,job["left"],job["right"],false)) or Worker.digest(job["result"])!=job.get("digest") or job["result"].get("tactic_seal")!=plan.get("seal"):return {}
	var guild:Dictionary=Guild.guild_of(game,actor)
	if guild.is_empty() or guild.get("id")!=ctx.get("guild_id"):return {}
	var award:Dictionary=xp.qualified(plan,job["result"])
	var diagnostic:Dictionary=xp.diagnostics(plan,job["result"])
	var view:Dictionary=xp.view(actor);var expected:int=mini(int(award.get("xp",0)),int(xp.MAX_XP)-int(view["xp"]))
	var target_key:String=str(job["kind"])+":"+str(ctx.get("raid_id",ctx.get("enemy_guild_id","")))
	for prior in view["recent"]:
		if prior.get("id")==id or (prior.get("target_key")==target_key and Scheduler.to_minutes(int(job["end_ms"]))-float(prior["time"])<float(xp.REPEAT_MINUTES)):return {}
	if expected<1 or expected>BATTLE_CAP:return {} # zero is never positive proof
	var record_key:String="last_raid" if job["kind"]=="guild_raid" else ("last_mass_war" if job["kind"]=="guild_mass_war" else "last_war")
	return {"id":id,"job":job,"issuer":issuer,"guild_id":guild["id"],"record_key":record_key,"expected":expected,"before":int(view["xp"]),"target_key":target_key,"awards":xp.trim_awards(award["awards"],expected),"diagnostic":diagnostic}

static func _actual_award(game:Node,xp:Variant,expectation:Dictionary)->Dictionary:
	var id:String=expectation["id"];var j:Dictionary=expectation["job"]
	var actor:Dictionary=game.get_actor(expectation["issuer"]);var view:Dictionary=xp.view(actor)
	var matches:Array=view["recent"].filter(func(r):return r.get("id")==id)
	var canonical:Array=game.activity_data["receipts"].filter(func(r):return r.get("id")==id)
	if not Scheduler.job(game,id).is_empty() or matches.size()!=1 or canonical.size()!=1 or int(view["xp"])!=int(expectation["before"])+int(expectation["expected"]):return {}
	var r:Dictionary=matches[0];var c:Dictionary=canonical[0];var t:Dictionary=c.get("tactics",{})
	if c.size()!=6 or t.size()!=8 or c.get("kind")!=j["kind"] or c.get("seq")!=j["seq"] or c.get("end_ms")!=j["end_ms"] or c.get("digest")!=j["digest"] or t.get("issuer_id")!=expectation["issuer"] or t.get("source")!="npc" or t.get("reason")!="earned" or t.get("xp")!=expectation["expected"] or t.get("seal")!=j["context"]["tactic_plan"]["seal"] or t.get("target_key")!=expectation["target_key"] or t.get("executed_count")!=expectation["diagnostic"]["executed_count"] or t.get("ended_by")!=expectation["diagnostic"]["ended_by"]:return {}
	if r.get("issuer_id")!=t["issuer_id"] or r.get("source")!=t["source"] or r.get("seal")!=t["seal"] or r.get("xp")!=t["xp"] or r.get("target_key")!=t["target_key"] or r.get("result_digest")!=j["digest"] or Scheduler.to_ms(float(r["time"]))!=int(j["end_ms"]) or r.get("awards")!=expectation["awards"]:return {}
	var guild:Dictionary=Guild.guild_of(game,actor);var record:Dictionary=guild.get(expectation["record_key"],{})
	var summary:Dictionary=record.get("tactic_command",{})
	if guild.get("id")!=expectation["guild_id"] or record.get("tactics_receipt")!=r or summary.size()!=11 or summary.get("receipt_id")!=id or summary.get("result_digest")!=j["digest"] or summary.get("diagnostic")!=expectation["diagnostic"]:return {}
	for key in ["issuer_id","seal","source","xp","target_key","executed_count","reason","ended_by"]:
		if summary.get(key)!=t.get(key):return {}
	return {"actor_receipt":r.duplicate(true),"canonical_receipt":c.duplicate(true),"guild_summary":summary.duplicate(true)}

static func _pending_isolated(game:Node,generation:int)->bool:
	return not game._activity_unsaved.is_empty() and game._activity_unsaved.get("generation")==generation and game._activity_unsaved.get("presentations",[]).is_empty()

static func pending_two_positive(game:Node,first_id:String,second_id:String,report:Callable)->bool:
	# Caller predeclares two genuine ordinary NPC-only encounters, computes
	# actual immutable engine outcomes, verifies distinct issuers/participants,
	# then hands both timed job IDs here. Never search seeds until positive.
	if not _expect(report,_private_fixture(game) and not game.is_processing() and game.save_enabled and not game.offline_catchup_active and game._activity_unsaved.is_empty() and game._activity_clock_error.is_empty() and game.npcs.size()==1000,"actual two-job fault fixture isolated; live writer enabled only for QA slot"):return false
	var xp:Variant=load(TACTICS_PATH) if ResourceLoader.exists(TACTICS_PATH) else null
	if not _expect(report,xp!=null,"Stage2 tactics API present"):return false
	var first:Dictionary=_actual_positive(game,xp,first_id);var second:Dictionary=_actual_positive(game,xp,second_id)
	if not _expect(report,not first.is_empty() and not second.is_empty() and first_id!=second_id,"both predeclared actual timed NPC jobs qualify positive XP; missing/zero is BLOCKED, never fabricated"):return false
	var end1:int=int(first["job"]["end_ms"]);var end2:int=int(second["job"]["end_ms"])
	if not _expect(report,first["issuer"]!=second["issuer"] and first["guild_id"]!=second["guild_id"] and end1<end2 and Scheduler.now_ms(game)<end1 and game.activity_data["jobs"].size()==2 and game.manual_pending.is_empty(),"two distinct issuer/guild jobs, strictly ordered true boundaries, no unrelated settlement or manual job"):return false
	for aid in first["job"]["real_ids"]:
		if not _expect(report,not aid in second["job"]["real_ids"],"actual independent occupied rosters"):return false
	# Observe actual independent market due clock; do not clear auctions,
	# postpone/prune events or adjust the fixture time to manufacture readiness.
	var market_before:String=_state_digest(game)
	var market_due:int=TimedEconomy.next_passive_ms(game)
	if not _expect(report,(market_due<0 or market_due>end2) and _state_digest(game)==market_before,"actual independent market clock has no due passive event within fault/retry horizon; read-only preflight"):return false
	# Drain unrelated autosave BEFORE baseline. A controlled genuine earlier
	# auto snapshot is started only AFTER the first failed positive settlement,
	# capturing first receipt plus the still-timed second job.
	game._drain_autosave(false)
	if not _expect(report,game.save_game(),"real timed two-job baseline atomic save before fault"):return false
	var dest:String=game._save_absolute();var original_hash:String=FileAccess.get_sha256(dest)
	var committed:int=int(game._save_committed_generation);var generation:int=int(game._save_generation)
	var persisted:Variant=game._read_save_data(dest)
	if not _expect(report,not original_hash.is_empty() and committed==generation and game._save_lease.held(dest) and persisted is Dictionary and persisted.get("activity_data",{}).get("jobs",{}).get(first_id)==first["job"] and persisted.get("activity_data",{}).get("jobs",{}).get(second_id)==second["job"],"same exact unique durable writer lease and generation with BOTH genuine timed jobs persisted"):return false
	var fault_path:String=dest+".sync_%s_%d.tmp"%[game._save_lease.token,generation+1]
	if not _expect(report,not FileAccess.file_exists(fault_path) and not DirAccess.dir_exists_absolute(fault_path) and DirAccess.make_dir_absolute(fault_path)==OK,"inject actual first write failure only at fresh own sync temp directory"):return false
	var signal_counts:Dictionary={"activity":0,"battle":0}
	var on_activity:Callable=func(_outcome):signal_counts["activity"]+=1
	var on_battle:Callable=func(_result):signal_counts["battle"]+=1
	game.activity_completed.connect(on_activity);game.battle_started.connect(on_battle)
	# Real Game dispatch invokes Scheduler.complete -> Guild._settle_combat ->
	# actor award -> scheduler ring -> Game._activity_after_complete. No fabricated
	# completion envelope, no direct award call, no manual time/RNG/actor edit.
	var a:Dictionary=game.activity_process_due_until(end1)
	var award1:Dictionary=_actual_award(game,xp,first)
	var first_pending:int=generation+2
	var ok:bool=_expect(report,bool(a.get("ok",false)) and not award1.is_empty() and int(game._save_generation)==generation+1 and int(game._save_committed_generation)==committed and _pending_isolated(game,first_pending) and FileAccess.get_sha256(dest)==original_hash,"first actual positive settlement survives failed writer in memory once; disk/generation/protected receipt visibility pending")
	if ok:
		# Real Game request_save captures an immutable earlier snapshot. The
		# fixture caller keeps process disabled; do not poll/commit it yet.
		ok=_expect(report,game.request_save() and game._autosave_thread!=null and int(game._autosave_generation)==first_pending and int(game._save_generation)==first_pending and int(game._save_committed_generation)==committed and _pending_isolated(game,first_pending) and FileAccess.get_sha256(dest)==original_hash,"actual older async snapshot in flight after first; no premature pending clear")
	var award2:Dictionary={}
	var pending_generation:int=first_pending+1
	if ok:
		var b:Dictionary=game.activity_process_due_until(end2)
		award2=_actual_award(game,xp,second)
		ok=_expect(report,bool(b.get("ok",false)) and not award2.is_empty() and _actual_award(game,xp,first)==award1 and int(game._save_generation)==first_pending and int(game._save_committed_generation)==committed and _pending_isolated(game,pending_generation) and FileAccess.get_sha256(dest)==original_hash,"second actual positive raises pending threshold past in-flight generation, without another forced sync or human buffer")
	# Remove ONLY our empty fault directory, never recurse or touch base save.
	var removed:bool=DirAccess.dir_exists_absolute(fault_path) and DirAccess.remove_absolute(fault_path)==OK
	ok=_expect(report,removed,"remove only own injected empty sync-temp fault") and ok
	var stale_path:String=dest+".a5_stale_%d_%d.tmp"%[OS.get_process_id(),first_pending]
	var old_hash:String=""
	if ok:
		# Publish the actual older worker blob through the real ordinary commit.
		# It must not clear the newer generation barrier or overwrite in-memory XP.
		game._drain_autosave(true)
		old_hash=FileAccess.get_sha256(dest)
		var old:Variant=game._read_save_data(dest)
		var shape:bool=false
		if old is Dictionary:
			var old_data:Dictionary=old["activity_data"];var old_actors:Dictionary=_actor_map(old)
			var old_ring:Array=old_data["receipts"]
			var old_guilds:Array=old["guilds"].filter(func(g):return g.get("id")==first["guild_id"])
			var old_record:Dictionary=old_guilds[0].get(first["record_key"],{}) if old_guilds.size()==1 else {}
			shape=not old_data["jobs"].has(first_id) and old_data["jobs"].get(second_id)==second["job"] and old_ring.filter(func(r):return r.get("id")==first_id)==[award1["canonical_receipt"]] and old_ring.all(func(r):return r.get("id")!=second_id) and xp.view(old_actors[first["issuer"]])["recent"].has(award1["actor_receipt"]) and int(xp.view(old_actors[second["issuer"]])["xp"])==int(second["before"]) and old_record.get("tactics_receipt")==award1["actor_receipt"] and old_record.get("tactic_command")==award1["guild_summary"]
		ok=_expect(report,shape and not old_hash.is_empty() and old_hash!=original_hash and int(game._save_committed_generation)==first_pending and int(game._save_generation)==first_pending and _pending_isolated(game,pending_generation) and _actual_award(game,xp,first)==award1 and _actual_award(game,xp,second)==award2,"actual older async writes first-only snapshot, cannot clear newer pending barrier or in-memory second award")
	else:
		# Stop only our isolated real worker; preserve failed fixture evidence.
		game._drain_autosave(false)
	if ok:
		ok=_expect(report,not FileAccess.file_exists(stale_path) and not DirAccess.dir_exists_absolute(stale_path) and DirAccess.copy_absolute(dest,stale_path)==OK and FileAccess.get_sha256(stale_path)==old_hash,"preserve exact actual older worker blob in unique private QA temp for stale-publication negative")
	if ok:
		var durable_before:String=_canonical_digest(game)
		ok=_expect(report,game.save_game() and game._activity_unsaved.is_empty() and int(game._save_committed_generation)==pending_generation and int(game._save_generation)==pending_generation and FileAccess.get_sha256(dest)!=old_hash,"one next real successful same-lease sync persists BOTH pending awards")
		if ok:
			var durable_hash:String=FileAccess.get_sha256(dest)
			ok=_expect(report,not game._commit_save_blob(stale_path,dest,first_pending,false,old_hash,{}) and not FileAccess.file_exists(stale_path) and FileAccess.get_sha256(dest)==durable_hash and int(game._save_committed_generation)==pending_generation and game._activity_unsaved.is_empty(),"actual older snapshot republish rejected after newer retry; final bytes and barrier unchanged")
			if ok:ok=_expect(report,game.load_game(false) and _canonical_digest(game)==durable_before and _actual_award(game,xp,first)==award1 and _actual_award(game,xp,second)==award2 and game._activity_unsaved.is_empty(),"exact no-catchup durable reload contains each actual canonical and actor receipt once")
			if ok:
				var replay_before:String=_canonical_digest(game)
				var replay1:Dictionary=Scheduler.complete(game,first_id,Callable(game,"_activity_settle"))
				var replay2:Dictionary=Scheduler.complete(game,second_id,Callable(game,"_activity_settle"))
				ok=_expect(report,not bool(replay1.get("ok",false)) and not bool(replay2.get("ok",false)) and _canonical_digest(game)==replay_before and FileAccess.get_sha256(dest)==durable_hash,"completed jobs cannot replay, credit, reward or write again")
	ok=_expect(report,signal_counts=={"activity":0,"battle":0},"NPC-only fault/retry emits no player completion/battle presentation") and ok
	game.activity_completed.disconnect(on_activity);game.battle_started.disconnect(on_battle)
	return ok
