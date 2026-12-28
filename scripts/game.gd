extends Node
## Authoritative local session, persistence and shared player/NPC activity API.

const Combat = preload("res://scripts/combat.gd")
const Economy = preload("res://scripts/economy.gd")
const World = preload("res://scripts/world.gd")
const Guild = preload("res://scripts/guilds.gd")
const Tactics=preload("res://scripts/tactics_experience.gd")
const SaveWorker = preload("res://scripts/save_worker.gd")
const SaveIntegrity = preload("res://scripts/save_integrity.gd")
const SaveLease = preload("res://scripts/save_lease.gd")
const TeamArena = preload("res://scripts/team_arena.gd")
const ActivityScheduler = preload("res://scripts/activity_scheduler.gd")
const ActivityGameClock = preload("res://scripts/activity_game_clock.gd")
const SeasonTournament=preload("res://scripts/season_tournament.gd")
const TournamentAdapter=preload("res://scripts/season_tournament_adapter.gd")
const RaidPresentation=preload("res://scripts/raid_presentation.gd")
const TimedEconomy = preload("res://scripts/economy_timing.gd")
const GroupTiming = preload("res://scripts/group_timing.gd")
const ActiveCareer = preload("res://scripts/activity_career_history.gd")
const GameBattleReports = preload("res://scripts/game_battle_reports.gd")
const GameProvenance = preload("res://scripts/game_provenance.gd")
const MarketCustody = preload("res://scripts/market_provenance.gd")
const WorldChatPolicy = preload("res://scripts/world_chat.gd")
const CoopAccounts = preload("res://scripts/coop_accounts.gd")
const CoopEconomy = preload("res://scripts/coop_economy.gd")
const CoopSocial=preload("res://scripts/coop_social.gd")
const PeerTrade=preload("res://scripts/peer_trade.gd")
const CoopTrade=preload("res://scripts/coop_trade_adapter.gd")
const CoopBattle=preload("res://scripts/coop_battle_contract.gd")
# Integration branch only: all mode adapters and global chronology must pass
# before this constant becomes true in a user-facing build. Tests explicitly
# enable the staged bridge; there is no production UI toggle for partial timing.
const ACTIVITY_TIMING_READY := true

signal changed
signal battle_started(result: Dictionary)
signal pack_opened(items: Array)
signal notice(message: String)
signal session_created
signal manual_updated(snapshot: Dictionary)
signal activity_completed(outcome: Dictionary)

const SAVE_VERSION := 4
const COOP_SAVE_VERSION := 6
const DEFAULT_SAVE := "user://rubezh_v4.save"
const NPC_COUNT := 1000
const OFFLINE_CAP_MINUTES := 720
const ENERGY_MAX := 100.0
const ENERGY_REGEN := 2.0
const ENERGY_COST := {"dungeon": 12, "tower": 15, "arena": 10, "boss": 20, "guild_raid": 20, "guild_war": 15, "guild_mass_war": 25, "party_dungeon": 15}
const SPEEDS := [0, 1, 5, 20]
const COOP_SPEEDS := [0, 1, 3, 5, 20]
const CLASSES := ["warrior", "assassin", "mage", "berserker", "archer"]
const MODES := ["f2p", "small", "medium", "whale", "sandbox"]
const RARITY_NAMES := ["Обычный", "Необычный", "Редкий", "Эпический", "Легендарный", "Мифический"]
const BOSS_INTERVAL := 120
const BOSS_OPEN := 25
const MAX_EVENTS := 600
const MAX_CHAT := 500

var player: Dictionary = {}
var npcs: Array[Dictionary] = []
# Distinct created human peer heroes; never part of NPC_COUNT/autonomy.
var peer_actors: Array[Dictionary] = []
var coop_accounts:Dictionary={}
# Co-op-only canonical direct trade ledger; offers and consent are transient.
var coop_trade:Dictionary=PeerTrade.fresh_state()
var _coop_trade_indeterminate:bool=false
var _coop_v5:bool=false
var _actor_index: Dictionary = {}
var guilds: Array[Dictionary] = []
var parties: Array[Dictionary] = []
var _party_module: Variant = null
var manual_pending: Dictionary = {}
var manual_sequence := 0
var world_nonce := ""
var season_state: Dictionary = {}
var season_days := 30
var season_tournaments: Dictionary = SeasonTournament.fresh()
var auction_state: Dictionary = {}
var team_arena_data: Dictionary = {}
var activity_data: Dictionary = {}
var _battle_reports = GameBattleReports.new()
var _provenance = GameProvenance.new()
var activity_worker_count: int = 0 # Auto: all available logical processors.
var activity_timing_test_enabled := false
# Only the source/editor headless regression harness may request the legacy
# instantaneous contract. Exported games never honor this argument.
var _legacy_immediate_qa := OS.has_feature("editor") and DisplayServer.get_name()=="headless" and "--legacy-immediate-qa" in OS.get_cmdline_user_args()
# A failed completion write cannot announce success or permit new player
# actions. The prior durable reservation remains replayable with exact seeds.
var _activity_unsaved: Dictionary = {}
# Transient opt-in co-op authority. Never part of the save schema.
var _coop_default_save_path:String=""
var _coop_controlled_actor_id:String=""
var _coop_dispatch_actor_id:String=""
var _coop_battle_scope:Dictionary={}
var _activity_clock_error := ""
var _sleep_fast_forward := false
var _sleep_restore_speed := 1
var _auction_module: Variant = null
var save_load_error := ""
var rng := RandomNumberGenerator.new()
var server_name := "Рубеж"
var time_min := 0.0
var clock_origin_min := 0.0
var time_scale := 1
var offline_catchup_active := false
var player_resting := false
var offline_summary: Dictionary = {}
var _offline_before: Dictionary = {}
var _offline_refresh := 0
var _offline_started_at := 0.0
var _offline_player_gold := 0
var _last_tick_ms := 0
var events: Array[Dictionary] = []
var chat: Array[Dictionary] = []
var rare_drops: Array[Dictionary] = []
var last_battle: Dictionary = {}
var last_action: Dictionary = {}
var farm_enabled := false
var save_path := DEFAULT_SAVE
var save_enabled := true
var _carry := 0.0
var _save_elapsed := 0.0
var _save_generation := 0
var _save_committed_generation := 0
var _autosave_thread: Thread
var _autosave_generation := 0
var _autosave_temp := ""
var _autosave_destination := ""
var _autosave_queued := false
var _autosave_report_snapshot: Dictionary = {}
var _autosave_provenance_snapshot: Dictionary = {}
var _autosave_coop_snapshot:Dictionary={}
var _save_lease = SaveLease.new()
# A missing file has a different identity from an unreadable one. These are
# transient guards, not save format fields or gameplay RNG.
var _save_expected_path := ""
var _save_expected_hash := ""
var _journal_expected_hash := ""
var _save_expected_stamp: Array = []
var _save_conflict_path := ""
var _next_farm := 0.0
var _last_boss_announced := -1
var _last_boss_warning := -1

func _ready() -> void:
	_legacy_immediate_qa = OS.has_feature("editor") and DisplayServer.get_name()=="headless" and "--legacy-immediate-qa" in OS.get_cmdline_user_args()
	rng.randomize()
	_last_tick_ms = Time.get_ticks_msec()
	# The separately exported QA/beta executable defaults to its own save
	# slot. A player may explicitly copy a closed v4 save into that slot;
	# normal beta play never opens or replaces the production save.
	if OS.has_feature("rubezh_qa"):
		save_path = "user://rubezh_beta_v4.save"
		get_window().title = "Рубеж — Бета"
	for arg in OS.get_cmdline_user_args():
		if OS.has_feature("rubezh_qa") and arg.begins_with("--rubezh-visual="):
			# QA export only. Never open or overwrite a player's production save.
			call_deferred("_visual_qa", arg.trim_prefix("--rubezh-visual="))
			return
	_coop_default_save_path=save_path
	var coop:Node=get_node_or_null("/root/CoopSession")
	if coop!=null and coop.has_method("startup_requires_mode") and coop.startup_requires_mode():
		# An actual guest never loads a local solo or host world, never runs
		# its own clock and never writes a local game save.
		save_enabled=false;set_process(false);return
	_open_startup_world()

func _open_startup_world()->bool:
	# Same historical solo loading/elapsed time behavior after choosing solo.
	if FileAccess.file_exists(save_path) and not load_game(true,true):
		if save_load_error.is_empty():save_load_error="Не удалось открыть сохранение. Игра не будет перезаписывать его автоматически."
		return false
	return true

func coop_begin_local(host_mode:bool)->Dictionary:
	if not player.is_empty():return {"ok":false,"error":"Мир уже открыт."}
	if _coop_default_save_path.is_empty():_coop_default_save_path=save_path
	# Hosting is an explicit distinct local slot; never open/overwrite the
	# ordinary solo save merely by switching to network mode.
	_coop_v5=host_mode
	save_path=("user://rubezh_coop_beta_v6.save" if OS.has_feature("rubezh_qa") else "user://rubezh_coop_v6.save") if host_mode else _coop_default_save_path
	var migrated:bool=false
	save_enabled=true;set_process(false);_last_tick_ms=Time.get_ticks_msec()
	if host_mode:
		var legacy_coop:String="user://rubezh_coop_beta_v5.save" if OS.has_feature("rubezh_qa") else "user://rubezh_coop_v5.save"
		# Existing v6 always has precedence, even if unreadable. Never silently
		# substitute an older world. An absent v6 can only be created from the
		# actual validated v5 seed, or as a fresh world when no v5 exists.
		if FileAccess.file_exists(legacy_coop) and not FileAccess.file_exists(save_path):
			if not _migrate_coop_v5(legacy_coop):
				save_enabled=false;set_process(false);_coop_v5=false
				return {"ok":false,"error":save_load_error}
			migrated=true
	set_process(true)
	if not migrated and not _open_startup_world():
		save_enabled=false;set_process(false);_coop_v5=false
		return {"ok":false,"error":save_load_error}
	return {"ok":true,"needs_character":player.is_empty()}

const CoopV5Accounts=preload("res://scripts/coop_v5_accounts.gd")
const COOP_V5_ACTIONS=["rest","sleep","dungeon","tower","pack_open","pack_buy","equip","quick_equip","unequip","upgrade","sell","sell_rarity","buy_gear","buy_crystals","daily","collection_claim","tower_claim","auction_list","auction_buy","auction_bid","auction_cancel","auction_claim","cosmetic_equip","title_equip"]
const COOP_V5_FIELDS=["version","server_name","player","npcs","guilds","parties","manual_pending","manual_sequence","world_nonce","season_state","season_days","season_tournaments","auction_state","team_arena_data","activity_data","battle_reports","provenance","time_min","time_scale","clock_origin_min","carry","saved_at_unix","events","chat","rare_drops","rng_state","rng_seed","last_action","last_boss_announced","last_boss_warning","peer_actors","coop_accounts"]
func _valid_coop_v5_seed(v:Variant)->bool:
	# The actual beta.3 writer's v5 shape only. Never reinterpret a new
	# ledger, unsupported participant, forged downgraded schema or receipt.
	if not v is Dictionary or not v.get("version") is int or v["version"]!=5 or v.size()!=COOP_V5_FIELDS.size():return false
	for key in COOP_V5_FIELDS:
		if not v.has(key):return false
	for key in ["player","manual_pending","season_state","season_tournaments","auction_state","team_arena_data","activity_data","battle_reports","provenance","last_action","coop_accounts"]:
		if not v[key] is Dictionary:return false
	for key in ["npcs","guilds","parties","events","chat","rare_drops","peer_actors"]:
		if not v[key] is Array:return false
	if not v["server_name"] is String or not v["time_scale"] is int or not v["manual_sequence"] is int or v["manual_sequence"]<0 or not v["season_days"] is int or v["season_days"]<=0 or not v["last_boss_announced"] is int or not v["last_boss_warning"] is int:return false
	for key in ["time_min","clock_origin_min","carry","saved_at_unix"]:
		if not (v[key] is float or v[key] is int) or not is_finite(float(v[key])) or float(v[key])<0.0:return false
	if not v.get("world_nonce") is String or v["world_nonce"].is_empty() or not v.get("time_scale") in [0,1,3,5,20] or not (v.get("time_min") is int or v.get("time_min") is float) or not is_finite(float(v["time_min"])) or float(v["time_min"])<0.0:return false
	if not (v.get("saved_at_unix") is int or v.get("saved_at_unix") is float) or not is_finite(float(v["saved_at_unix"])) or float(v["saved_at_unix"])<0.0:return false
	if not v.get("rng_seed") is int or not v.get("rng_state") is int or not v.get("manual_pending") is Dictionary:return false
	if not v["manual_pending"].is_empty() and not v["manual_pending"].has("activity_job_id"):return false
	if not CoopV5Accounts.validate(v["peer_actors"],v["coop_accounts"],v["activity_data"],ActivityScheduler.to_ms(float(v["time_min"]))):return false
	for a in [v["player"]]+v["npcs"]+v["peer_actors"]:
		if not a is Dictionary or a.has("party_tenure"):return false
	for a in v["peer_actors"]:
		if not str(a.get("guild_id","")).is_empty() or not str(a.get("party_id","")).is_empty():return false
	for account in v["coop_accounts"].values():
		# Every account written by the released beta.3 Game includes its market ledger.
		if account.size()!=6 or not account.has("market_events"):return false
		var rec:Dictionary=account["receipt"]
		if not rec.is_empty() and (rec.size()!=9 or not rec.get("kind") in COOP_V5_ACTIONS or rec.has("battle")):return false
		for binding in account["jobs"].values():
			if binding.size()!=3 or not binding.get("kind") in COOP_V5_ACTIONS:return false
	for job in v["activity_data"].get("jobs",{}).values():
		if not job is Dictionary or not job.get("context") is Dictionary or job.get("kind")=="guild_deputy" or job["context"].has("coop_battle") or job["context"].has("deputy_authority"):return false
	for row in v["activity_data"].get("receipts",[]):
		if not row is Dictionary or row.has("coop_battle") or row.get("kind")=="guild_deputy":return false
	if not v.get("guilds") is Array:return false
	for guild in v["guilds"]:
		if not guild is Dictionary:return false
		for field in ["deputy_id","deputy_joined_at","deputy_revision","deputy_updated_at"]:
			if guild.has(field):return false
	return true

# Physical custody and historical wallet/gear records cannot silently change
# during the staged loader or the atomic copy. Preserve blocked lots as well
# as live lots, frozen bank stacks and pending gold. Interrupted computation
# may only recover computing -> reserved, without changing its actual seed.
func _v5_copy_matches(seed:Dictionary,copy:Dictionary)->bool:
	for key in ["world_nonce","saved_at_unix","time_min","time_scale","clock_origin_min","carry","rng_seed","rng_state","manual_pending","manual_sequence","coop_accounts"]:
		if copy.get(key)!=seed[key]:return false
	var seed_jobs:Dictionary=seed["activity_data"]["jobs"].duplicate(true)
	for j in seed_jobs.values():
		if j.get("status")=="computing":j["status"]="reserved"
	if copy.get("activity_data",{}).get("jobs")!=seed_jobs or copy["activity_data"].get("receipts")!=seed["activity_data"]["receipts"]:return false
	var old_actors:Array=[seed["player"]]+seed["npcs"]+seed["peer_actors"]
	var new_actors:Array=[copy.get("player",{})]+copy.get("npcs",[])+copy.get("peer_actors",[])
	if new_actors.size()!=old_actors.size():return false
	for i in old_actors.size():
		var a:Dictionary=old_actors[i];var b:Dictionary=new_actors[i]
		for key in ["id","level","xp","gold","crystals","budget","donated","inventory","equipment","keys","pity","progress","tower","rating","item_seq"]:
			if a.has(key)!=b.has(key) or a.get(key)!=b.get(key):return false
	var old_guilds:Array=seed["guilds"];var new_guilds:Array=copy.get("guilds",[])
	if new_guilds.size()!=old_guilds.size():return false
	for i in old_guilds.size():
		var a:Dictionary=old_guilds[i];var b:Dictionary=new_guilds[i]
		for key in ["id","bank","treasury","treasury_ledger","treasury_seq","item_seq"]:
			if a.has(key)!=b.has(key) or a.get(key)!=b.get(key):return false
	for key in ["listings","pending_gold","history","fees_collected","next_id"]:
		if seed["auction_state"].has(key)!=copy.get("auction_state",{}).has(key) or seed["auction_state"].get(key)!=copy.get("auction_state",{}).get(key):return false
	return true

func _coop_migration_failure(old_lease,message:String)->bool:
	old_lease.release();_save_lease.release()
	_save_expected_path="";_save_expected_hash="";_journal_expected_hash="";_save_expected_stamp=[]
	# Never remove or roll back a possibly already committed new file.
	return _save_problem(message+" Мы не перезаписывали исходный файл v5. Перезапустите хост.")

func _migrate_coop_v5(legacy_path:String)->bool:
	if not _coop_v5 or not save_enabled or not player.is_empty():return _save_problem("Обновление мира сейчас недоступно.")
	var old_path:String=SaveLease.canonical(legacy_path);var destination:String=_save_absolute()
	if old_path==destination or not FileAccess.file_exists(old_path) or FileAccess.file_exists(destination):return _save_problem("Неверный путь обновления мира.")
	var old_lease=SaveLease.new()
	if not old_lease.acquire(old_path):return _save_problem("Старый совместный мир ещё используется или не удалось подтвердить его блокировку. "+old_lease.last_error)
	var original_hash:String=_file_identity(old_path);var original_journal:String=_file_identity(old_path+".manual")
	if not CoopAccounts.hex(original_hash,64) or original_journal.is_empty():return _coop_migration_failure(old_lease,"Не удалось подтвердить старый файл.")
	var raw:Variant=_read_save_data(old_path)
	if not _valid_coop_v5_seed(raw) or _file_identity(old_path)!=original_hash or _file_identity(old_path+".manual")!=original_journal or not old_lease.held(old_path):
		return _coop_migration_failure(old_lease,"Не удалось подтвердить настоящие данные v5.")
	if not _save_lease.acquire(destination):return _coop_migration_failure(old_lease,"Не удалось получить отдельный новый слот.")
	if _file_identity(destination)!="missing" or _file_identity(destination+".manual")!="missing":return _coop_migration_failure(old_lease,"Новый слот уже существует.")
	var staged:Dictionary=raw.duplicate(true)
	var stamp:float=float(raw["saved_at_unix"]);var old_ids:Array=raw["activity_data"]["jobs"].keys();old_ids.sort()
	staged["version"]=COOP_SAVE_VERSION
	# New authority generation for verified existing current membership only,
	# not an invented historical join time. Old private party chat is not
	# backfilled. New v6 state starts with the real empty trade ledger.
	staged["player"]["party_tenure"]=0 if str(staged["player"].get("party_id","")).is_empty() else 1
	for a in staged["peer_actors"]:a["party_tenure"]=0
	staged["coop_trade"]=PeerTrade.fresh_state()
	# Same full staged loader, but no offline progress until a real v6
	# snapshot is atomically installed. Writable path is NEVER old_path.
	if not _load_game_checked(false,false,destination,"missing","missing",staged):return _coop_migration_failure(old_lease,"Не удалось проверить сохранение для v6.")
	# Restore the released writer’s exact nonnegative carry after the ordinary loader clamp.
	_carry=float(raw["carry"])
	var live_ids:Array=activity_data["jobs"].keys();live_ids.sort()
	if live_ids!=old_ids or world_nonce!=raw["world_nonce"] or _file_identity(old_path)!=original_hash or _file_identity(old_path+".manual")!=original_journal:
		return _coop_migration_failure(old_lease,"Изменились исходные данные или незавершённые действия.")
	# Same actual atomic writer, retaining old wall timestamp. No rewards,
	# progress, game clock or RNG are advanced by this copy itself.
	if not _v5_copy_matches(raw,_capture_save_state(stamp)):return _coop_migration_failure(old_lease,"Загрузка изменила имущественные записи или незавершённое действие.")
	if not save_game(stamp):return _coop_migration_failure(old_lease,"Не удалось атомарно записать новый совместный мир.")
	var committed:Variant=_read_save_data(destination)
	if not committed is Dictionary or committed.get("version")!=COOP_SAVE_VERSION or committed.get("world_nonce")!=raw["world_nonce"] or float(committed.get("saved_at_unix",-1.0))!=stamp or committed.get("time_min")!=raw["time_min"] or committed.get("rng_seed")!=raw["rng_seed"] or committed.get("rng_state")!=raw["rng_state"] or committed.get("coop_accounts")!=coop_accounts or committed.get("coop_trade")!=PeerTrade.fresh_state() or _file_identity(destination)!=_save_expected_hash or not _save_lease.held(destination) or not old_lease.held(old_path) or _file_identity(old_path)!=original_hash or _file_identity(old_path+".manual")!=original_journal:
		return _coop_migration_failure(old_lease,"Не удалось подтвердить записанный новый мир.")
	var actual_ids:Array=committed.get("activity_data",{}).get("jobs",{}).keys();actual_ids.sort()
	if actual_ids!=old_ids or not _v5_copy_matches(raw,committed):return _coop_migration_failure(old_lease,"Не подтверждены сохранённые незавершённые действия и имущество.")
	old_lease.release()
	# Only after verified copy, run the ordinary current offline catch-up
	# exactly once from the original real saved timestamp.
	_prepare_offline(maxf(0.0,Time.get_unix_time_from_system()-stamp),true)
	# Validation and atomic copying are not game-time progress. This also covers
	# no-op catch-up (under one minute), when _finish_offline is not called.
	_last_tick_ms=Time.get_ticks_msec()
	return true

func coop_real_human(id:String)->bool:
	return not id.is_empty() and coop_accounts.has(id) and CoopAccounts.peer_id(id)

func coop_account(id:String)->Dictionary:
	return coop_accounts.get(id,{}) if coop_real_human(id) else {}

func coop_create_peer_actor(id:String,token_hash:String,nick:String,class_id:String,avatar:int,budget_mode:String="f2p")->Dictionary:
	# Session authenticated registration is the only creation route. The
	# same host initializer, actual RNG/equipment/currency rules as solo.
	var coop:Node=get_node_or_null("/root/CoopSession")
	if not _coop_v5 or coop==null or not coop.registration_dispatch_allowed(id,token_hash) or not save_enabled or player.is_empty() or offline_catchup_active or not _activity_unsaved.is_empty() or not _activity_clock_error.is_empty():return {"ok":false,"error":"Создание героя сейчас недоступно."}
	if not CoopAccounts.peer_id(id) or not CoopAccounts.hex(token_hash,64) or not peer_actors.is_empty() or not coop_accounts.is_empty() or not get_actor(id).is_empty():return {"ok":false,"error":"В этом мире уже есть герой другого игрока."}
	var clean:=nick.strip_edges()
	if clean.is_empty() or clean.length()>24 or not class_id in CLASSES or not avatar in range(6) or not budget_mode in MODES:return {"ok":false,"error":"Проверьте имя, класс, портрет и режим бюджета."}
	for a in [player]+npcs+peer_actors:
		if str(a.get("nick","")).to_lower()==clean.to_lower():return {"ok":false,"error":"Этот ник уже занят в мире."}
	var old_seed:int=rng.seed;var old_state:int=rng.state
	var actor:=make_actor(clean,class_id,avatar,budget_mode,id)
	actor["online"]=false
	peer_actors.append(actor)
	coop_accounts[id]={"actor_id":id,"token_hash":token_hash,"created_ms":ActivityScheduler.now_ms(self),"jobs":{},"receipt":{},"market_events":[]}
	_rebuild_actor_index()
	if not save_game():
		# Failed registration is never presented as a durable identity.
		peer_actors.clear();coop_accounts.erase(id);_rebuild_actor_index()
		rng.seed=old_seed;rng.state=old_state
		return {"ok":false,"error":"Не удалось сохранить нового героя."}
	changed.emit()
	return {"ok":true,"actor_id":id}

func coop_set_controlled_actor(id:String)->void:
	# Persistent human heroes remain real and never become autonomous NPCs.
	if not id.is_empty() and (not coop_real_human(id) or get_actor(id).is_empty()):return
	var old:String=_coop_controlled_actor_id
	if old==id:return
	if coop_real_human(old):
		var a:=get_actor(old);a["online"]=false
		if activity_physiology_enabled():ActivityScheduler.transition_presence(self,old,false)
	_coop_controlled_actor_id=id;_coop_dispatch_actor_id=""
	if coop_real_human(id):
		var a:=get_actor(id);a["online"]=true
		if activity_physiology_enabled():ActivityScheduler.transition_presence(self,id,true)

func coop_set_dispatch_actor(id:String)->void:
	_coop_dispatch_actor_id=id if coop_real_human(id) and id==_coop_controlled_actor_id else ""

func coop_controls_actor(id:String)->bool:
	return coop_real_human(id) and id==_coop_controlled_actor_id

func coop_battle_prepare_scope(kind:String,aid:String,candidates:Array)->void:
	_coop_battle_scope={"phase":"prepare","kind":kind,"actor":aid,"candidates":candidates.duplicate()} if _coop_v5 and kind in CoopBattle.KINDS else {}
func coop_battle_preparing(kind:String,aid:String)->bool:
	return _coop_v5 and _coop_battle_scope.get("phase")=="prepare" and _coop_battle_scope.get("kind")==kind and _coop_battle_scope.get("actor")==aid
func coop_battle_candidate(aid:String)->bool:
	return _coop_v5 and _coop_battle_scope.get("phase")=="prepare" and aid in _coop_battle_scope.get("candidates",[])
func coop_battle_reserve_scope(seal:Dictionary)->void:
	_coop_battle_scope={"phase":"reserve","seal":seal.duplicate(true)} if _coop_v5 and seal.get("world")==world_nonce else {}
func coop_battle_clear_scope()->void:_coop_battle_scope.clear()

func coop_battle_render_authority(job_id:String,recipient:String)->Dictionary:
	# Actual host-only settling raw job authority for separate render attachment.
	var j:Dictionary=ActivityScheduler.job(self,job_id)
	if not _coop_v5 or not coop_real_human(recipient) or j.get("status")!="settling" or not CoopBattle.valid_job(j) or j.get("digest")!=CoopBattle.Worker.digest(j.get("result",{})):return {"ok":false}
	var binding:Dictionary=CoopBattle.binding(j,recipient)
	if binding.is_empty() or coop_account(recipient).get("jobs",{}).get(job_id)!=binding:return {"ok":false}
	var roster:Array=[];var index:int=0
	for side in [0,1]:
		for a in (j["left"] if side==0 else j["right"]):
			roster.append({"id":str(a["id"]),"index":index,"side":side,"public_identity_art_hp":true,"public_gear_score":a["id"]==recipient,"public_frame":true})
			index+=1
	return {"ok":true,"job_id":job_id,"recipient_id":recipient,"request_seq":binding["request_seq"],"source_digest":j["digest"],"ordered_public_roster":roster}

func coop_allows_reservation(ids:Array,passive:Array=[],kind:String="",context:Dictionary={})->bool:
	if _coop_trade_indeterminate:return false
	if context.has(CoopBattle.KEY):
		var seal:Variant=context[CoopBattle.KEY]
		return _coop_v5 and _coop_battle_scope.get("phase")=="reserve" and seal is Dictionary and seal==_coop_battle_scope.get("seal") and seal.get("world")==world_nonce and seal.get("kind")==kind and seal.get("humans")==CoopBattle.human_ids(ids) and passive.is_empty()
	# One explicit exception to individual guest custody: the real party
	# leader accepts the exact applicant\u0027s already-submitted request.
	# No auto human consent, no shared combat or passive enrollment here.
	for id in ids+passive:
		if not coop_real_human(str(id)):continue
		if id in passive:return false
		if ids==[id] and _coop_dispatch_actor_id==id and _coop_controlled_actor_id==id:continue
		if not CoopSocial.explicit_party_accept(self,kind,context,ids):return false
		if ids[0]==id and (_coop_dispatch_actor_id!=id or _coop_controlled_actor_id!=id):return false
	return true

# Dynamically loaded only by the Visual QA feature. Production exports omit
# the QA fixture script; normal game and user saves never enter this path.
func _visual_qa(mode: String) -> void:
	if not OS.has_feature("rubezh_qa"): return
	var qa: Variant = load("res://scripts/game_visual_qa.gd").new(self)
	await qa.run(mode)

# Existing source-only test hook; preserve public QA behavior.
func _qa_find_team_match(manual: bool) -> Dictionary:
	var qa: Variant = load("res://scripts/game_visual_qa.gd").new(self)
	return qa._qa_find_team_match(manual)

func _process(_delta: float) -> void:
	_poll_autosave()
	if _coop_trade_indeterminate:return
	var now_ms := Time.get_ticks_msec()
	var real_seconds := maxf(0.0, float(now_ms - _last_tick_ms) / 1000.0)
	_last_tick_ms = now_ms
	if player.is_empty():
		return
	if offline_catchup_active:
		_process_offline()
		return
	_save_elapsed += real_seconds
	if _save_elapsed >= 25.0:
		_save_elapsed = 0.0
		request_save()
	if time_scale == 0:
		return
	if _sleep_fast_forward:
		_process_sleep_forward()
		return
	# x1: one real hour equals one game hour, not one minute per second.
	# Monotonic time avoids FPS-dependent sim progress, and chunks avoid UI stalls.
	_carry += real_seconds * float(time_scale) / 60.0
	if _carry >= 0.05:
		var step := minf(1.0, floorf(_carry / 0.05) * 0.05)
		_carry -= step
		_advance_world(step, true)
		changed.emit()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		# A mid-catch-up close deliberately keeps the previous durable save.
		# The real elapsed time will be replayed deterministically on next load.
		save_game()
		_drain_autosave(false)
	elif what == NOTIFICATION_PREDELETE:
		# Fresh Game objects used by headless tests need cleanup even when
		# they were never added to a SceneTree.
		_drain_autosave(true)
		if _save_lease!=null:_save_lease.release()

func _exit_tree() -> void:
	# A Thread must always be joined; no writer survives this autoload.
	_drain_autosave(true)
	_save_lease.release()

func _advance_world(minutes: float, allow_farm: bool) -> void:
	if _coop_trade_indeterminate:return
	if activity_scheduler_enabled():
		if not _activity_clock_error.is_empty():return
		var advanced := ActivityGameClock.advance_world(self,minutes,allow_farm)
		if not bool(advanced.get("ok",false)) or not _activity_clock_error.is_empty():
			_activity_clock_error=str(advanced.get("error",_activity_clock_error))
			time_scale = 0
			push_error("Canonical world clock: "+str(advanced))
			notice.emit("Мир приостановлен: не удалось подтвердить следующее действие.")
		return
	time_min += minutes
	World.tick(self, minutes)
	if not guilds.is_empty():
		Guild.tick(self, minutes)
	var party: Variant = _party_script()
	if party != null:
		party.tick(self, minutes)
	var auction: Variant = _auction_script()
	if auction != null:
		auction.tick(self, minutes)
	TeamArena.tick(self, minutes)
	_boss_clock()
	if allow_farm and farm_enabled and manual_pending.is_empty() and time_min >= _next_farm:
		_run_farm()

func _activity_service_boundary(allow_farm: bool) -> void:
	# A fixed one-game-minute epoch, independent of x1/x20/offline chunks.
	# Auction expiry/credits already use their own exact due clock.
	var social_before:Dictionary=CoopSocial.capture(self) if _coop_v5 else {}
	TournamentAdapter.tick(self)
	if not guilds.is_empty(): Guild.tick(self,1.0)
	var party: Variant = _party_script()
	if party != null: party.tick(self,1.0)
	TeamArena.tick(self,1.0)
	if not social_before.is_empty():_coop_after_social_service(social_before)
	_boss_clock()
	if allow_farm and farm_enabled and not activity_busy("player") and time_min >= _next_farm: _run_farm()

func advance_minutes(minutes: int, allow_farm: bool = true) -> void:
	# Same API used by offline catch-up and deterministic headless integration.
	if player.is_empty() or minutes <= 0:
		return
	for _i in range(minutes):
		if activity_scheduler_enabled() and not _activity_clock_error.is_empty():break
		_advance_world(1.0, allow_farm)

func calendar_minutes() -> float:
	return clock_origin_min + time_min

func display_time_minutes() -> float:
	return calendar_minutes() + _carry

func _energy_value(actor: Dictionary) -> float:
	var start := clampf(float(actor.get("energy", ENERGY_MAX)), 0.0, ENERGY_MAX)
	var last := float(actor.get("energy_time", time_min))
	return minf(ENERGY_MAX, start + maxf(0.0, time_min - last) * ENERGY_REGEN)

func energy_of(actor: Dictionary = {}) -> int:
	var target := player if actor.is_empty() else actor
	return 0 if target.is_empty() else floori(_energy_value(target) + 0.00001)

func _consume_energy(actor: Dictionary, kind: String) -> bool:
	var cost := float(ENERGY_COST.get(kind, 0))
	var energy := _energy_value(actor)
	if energy + 0.00001 < cost:
		return false
	actor["energy"] = maxf(0.0, energy - cost)
	actor["energy_time"] = time_min
	return true

func rest_player(minutes: int = 15) -> Dictionary:
	if activity_scheduler_enabled(): return activity_start_rest(player,"rest",minutes)
	if offline_catchup_active:
		return _reject("Подождите, мир догоняет реальное время.")
	if not manual_pending.is_empty():
		return _reject("Сначала завершите текущий ручной бой.")
	if player.is_empty():
		return _reject("Сначала создайте героя.")
	var before := energy_of()
	if before >= int(ENERGY_MAX):
		return _reject("Герой уже отдохнул.")
	var duration := clampi(minutes, 5, 15)
	farm_enabled = false
	player_resting = true
	advance_minutes(duration, false)
	player_resting = false
	var restored := energy_of() - before
	add_event("Отдых", "%s отдыхал %d мин. Мир продолжал жить. Энергия +%d." % [player.get("nick", ""), duration, restored])
	notice.emit("Отдых завершён: +%d энергии, мир продвинулся на %d мин." % [restored, duration])
	changed.emit()
	save_game()
	return {"ok": true, "minutes": duration, "restored": restored, "energy": energy_of()}

func coop_speed_choices()->Array:return COOP_SPEEDS.duplicate() if _coop_v5 else SPEEDS.duplicate()

func set_speed(mult: int) -> void:
	var coop:Node=get_node_or_null("/root/CoopSession")
	if coop!=null and coop.has_method("local_world_actions_allowed") and not coop.local_world_actions_allowed():return
	if mult in coop_speed_choices() and not offline_catchup_active:
		if mult!=0 and not _activity_clock_error.is_empty():
			notice.emit("Мир приостановлен. Требуется восстановить сохранение.");return
		_sleep_fast_forward = false
		if not _coop_v5 and activity_scheduler_enabled() and mult != 0:
			var id := ActivityScheduler.busy_job(self, "player")
			if not id.is_empty() and bool(ActivityScheduler.job(self, id).get("manual", false)): mult = 1
		time_scale = mult
		changed.emit()

func make_actor(nick: String, class_id: String, avatar: int, mode: String, id: String) -> Dictionary:
	var actor: Dictionary = {
		"id": id, "nick": nick, "name": nick,
		"class_id": class_id if class_id in CLASSES else "warrior",
		"avatar": avatar, "level": 1, "xp": 0, "rating": 1000,
		"wins": 0, "losses": 0, "history": [], "progress": {}, "tower": 0,
		"memory": [], "boss_cycle_attempted": -1,
		"energy": ENERGY_MAX, "energy_time": time_min,
		"guild_id": "", "guild_rank": "", "guild_contrib": 0, "guild_joined_at": -1.0,
		"party_id": "", "party_next_at": -1.0, "activity_receipt_seq": 0, "combat_formation": "auto"
	}
	Economy.init_player(actor, mode, rng)
	if _coop_v5 and (id=="player" or CoopAccounts.peer_id(id)):actor["party_tenure"]=0
	return actor

func create_character(nick: String, avatar: int, class_id: String, server: String, mode: String = "f2p", requested_seed: int = 0) -> Dictionary:
	var coop:Node=get_node_or_null("/root/CoopSession")
	if coop!=null and coop.has_method("local_world_actions_allowed") and not coop.local_world_actions_allowed():return _reject("Сначала выберите локальный мир. Гость использует мир хоста.")
	if not player.is_empty():
		return _reject("Сервер уже создан.")
	if save_enabled and FileAccess.file_exists(save_path):
		return _reject("Сохранение уже существует. Создавать новый мир поверх него нельзя.")
	var clean_nick := nick.strip_edges().left(24)
	var clean_server := server.strip_edges().left(32)
	if clean_nick.is_empty() or clean_server.is_empty():
		return _reject("Введите никнейм и название сервера.")
	if not class_id in CLASSES:
		return _reject("Выберите класс.")
	if not mode in MODES:
		return _reject("Выберите режим виртуального бюджета.")
	if save_enabled:
		if not _prepare_save_write():return _reject(save_load_error)
		if FileAccess.file_exists(save_path):return _reject("Сохранение уже существует. Создавать новый мир поверх него нельзя.")
	time_min = 0.0
	time_scale = 1
	_activity_unsaved.clear();_sleep_fast_forward=false;_activity_clock_error=""
	var local_clock := Time.get_datetime_dict_from_system(false)
	clock_origin_min = 1080.0 if requested_seed != 0 else float(int(local_clock.get("hour", 0)) * 60 + int(local_clock.get("minute", 0)))
	offline_catchup_active = false
	player_resting = false
	manual_pending.clear()
	manual_sequence = 0
	world_nonce = "world_%d_%d" % [int(Time.get_unix_time_from_system() * 1000.0), Time.get_ticks_usec()]
	offline_summary.clear()
	_last_tick_ms = Time.get_ticks_msec()
	_carry = 0.0
	_save_elapsed = 0.0
	_next_farm = 0.0
	_last_boss_announced = -1
	_last_boss_warning = -1
	farm_enabled = false
	events.clear()
	chat.clear()
	rare_drops.clear()
	last_action.clear()
	last_battle.clear()
	if requested_seed == 0:
		rng.randomize()
	else:
		rng.seed = requested_seed
	server_name = clean_server
	player = make_actor(clean_nick, class_id, avatar, mode, "player")
	peer_actors.clear();coop_accounts.clear();coop_trade=PeerTrade.fresh_state()
	npcs.assign(World.make_npcs(self, NPC_COUNT))
	_rebuild_actor_index()
	guilds.clear()
	parties.clear()
	guilds.assign(Guild.make_guilds(self))
	season_state.clear()
	season_tournaments=SeasonTournament.fresh()
	_ensure_season()
	auction_state.clear()
	_ensure_auction()
	team_arena_data = TeamArena.new_state(int(rng.seed))
	activity_data = ActivityScheduler.new_state(int(rng.seed)) if activity_scheduler_enabled() else {}
	_battle_reports.reset(world_nonce)
	_provenance.reset(world_nonce)
	save_load_error = ""
	add_event("Сервер", "Сервер «%s» открыт! В мир вступили %s и %d виртуальных игроков." % [server_name, clean_nick, npcs.size()])
	add_chat("Система", "Добро пожаловать в Рубеж! Все игроки начинают с первого уровня.", "Система", {"context": "welcome"})
	_boss_clock()
	var saved := save_game() if save_enabled else false
	if save_enabled and not saved:
		notice.emit("Мир создан, но не удалось записать сохранение. Проверьте доступ к диску.")
	session_created.emit()
	changed.emit()
	return {"ok": true, "saved": saved}

func add_event(category: String, message: String, details: Dictionary = {}) -> void:
	var record: Dictionary = {"time": time_min, "category": category, "text": message}
	for key in ["important", "count", "items", "batch_id", "actor_id", "context"]:
		if details.has(key):
			var value: Variant = details[key]
			record[key] = value.duplicate(true) if value is Array or value is Dictionary else value
	events.append(record)
	if events.size() > MAX_EVENTS:
		events.pop_front()
	# System chat carries only meaningful schedule/milestone information, not
	# every pack opening or ordinary fight. Chronicle is the complete feed.
	var context_key := str(details.get("context", ""))
	if context_key in ["season", "heroic_completion"] or (context_key == "arena" and message.contains("вызвал вас")) or (category == "Босс" and message.begins_with("Древний дракон пробудился!")) or (category == "Война" and message.contains("30×30")):
		var system_details := {"context": context_key if not context_key.is_empty() else category}
		if details.has("actor_id"):
			system_details["actor_id"] = details["actor_id"]
		add_chat("Система", message, "Система", system_details)

func add_chat(nick: String, message: String, channel: String = "Мир", details: Dictionary = {}) -> void:
	# A factual system announcement may name a real peer; NPC-authored
	# text must never use that peer as its speaker in this scoped beta.
	if coop_real_human(str(details.get("actor_id",""))) and (channel!="Система" or nick!="Система"):return
	if message.strip_edges().is_empty():
		return
	var record: Dictionary = {"time": time_min, "nick": nick, "text": message.left(250), "channel": channel}
	for key in ["actor_id", "context", "thread_id", "guild_id"]:
		if details.has(key):
			var value: Variant = details[key]
			record[key] = value.duplicate(true) if value is Array or value is Dictionary else value
	if channel=="Гильдия":
		var audience:Dictionary=WorldChatPolicy.capture_guild_audience(self,str(record.get("guild_id","")),str(record.get("actor_id","")))
		if audience.is_empty():return # no private message without actual source membership
		record["guild_audience_tenure"]=audience
	chat.append(record)
	if chat.size() > MAX_CHAT:
		# Protect the newest 20 system messages from busy public chatter.
		# Old system messages beyond the limit are eligible for eviction.
		var system_count := 0
		for old in chat:
			if str(old.get("channel", "Мир")) == "Система":
				system_count += 1
		var removed := false
		for i in range(chat.size()):
			if str(chat[i].get("channel", "Мир")) != "Система" or system_count > 20:
				chat.remove_at(i)
				removed = true
				break
		if not removed:
			chat.pop_front()

func chat_entry_visible(entry: Dictionary, channel: String) -> bool:
	return WorldChatPolicy.legacy_visible(self,entry,"player",channel)

func _coop_npc_reply_has_peer(context:Dictionary,accounts:Dictionary)->bool:
	# A real peer is not an NPC dialogue target. This read-only guard also
	# works on the staged v5 account map before replacing the live world.
	if accounts.is_empty():return false
	for field in ["actor_id","target_id","target","speaker"]:
		if accounts.has(str(context.get(field,""))):return true
	for field in ["intent","context"]:
		var nested:Variant=context.get(field,{})
		if not nested is Dictionary:continue
		for key in ["actor_id","target_id","target","speaker"]:
			if accounts.has(str(nested.get(key,""))):return true
		var source:Variant=nested.get("context",{})
		if source is Dictionary and accounts.has(str(source.get("actor_id",""))):return true
	return false

func chat_replies(channel: String = "Мир", target_id: String = "", context: Dictionary = {}) -> Array:
	if coop_real_human(target_id) or _coop_npc_reply_has_peer(context,coop_accounts):return []
	var module: Variant = World
	if player.is_empty() or not module.has_method("chat_replies"):
		return []
	if channel=="Гильдия":
		var own:Dictionary=Guild.guild_of(self,player)
		if own.is_empty():return []
		if not target_id.is_empty() and Guild.guild_of(self,get_actor(target_id))!=own:return []
	if context.has("dialogue_receipt"):
		var found:bool=false
		for row in _provenance.dialogue_messages(self):
			if row==context and row.get("channel")==channel:found=true;break
		if not found:return []
	elif not WorldChatPolicy.context_access(self,context,channel):return []
	var existing: Array = module.chat_replies(self, channel, target_id, context)
	if not activity_scheduler_enabled() or not _activity_unsaved.is_empty(): return existing
	var typed: Array = _provenance.dialogue_options(self,channel,target_id,context)
	if typed.is_empty():return existing
	# A sourced actual reply supersedes its older generic equivalent, never
	# adds a duplicate automated conversation. Legal group/application actions
	# keep their own existing scheduler adapters.
	var covered: Dictionary = {}
	for option in typed:
		var old_id: String = {"typed:ask_lot":"trade","typed:recognize_loot":"loot","typed:review_battle":"combat_report","typed:ask_guild_plan":"raid"}.get(option["id"],"")
		if not old_id.is_empty():covered[old_id]=true
	for option in existing:
		if not covered.has(option.get("id","")):typed.append(option)
	return typed

func contextual_dialogue_preview(target_id: String, intent_id: String, source_id: String, scope: String = "direct") -> Dictionary:
	# Exact read-only current legal option. This is not a reservation or
	# automatic consent; UI can show cooldown/stale source honestly.
	if not _activity_clock_error.is_empty():return {"ok":false,"error":"Игровые часы остановлены из-за ошибки."}
	if not activity_scheduler_enabled() or player.is_empty() or offline_catchup_active or not _activity_unsaved.is_empty() or activity_busy("player"):
		return {"ok":false,"error":"Реплика пока недоступна."}
	return _provenance.prepare_dialogue(self,target_id,intent_id,source_id,scope)

func contextual_dialogue(target_id: String, intent_id: String, source_id: String, scope: String = "direct", expected: Dictionary = {}) -> Dictionary:
	if not _activity_clock_error.is_empty():return _reject("Игровые часы остановлены из-за ошибки.")
	if not activity_scheduler_enabled() or player.is_empty() or offline_catchup_active or not _activity_unsaved.is_empty():return _reject("Реплика пока недоступна.")
	var prepared: Dictionary = _provenance.prepare_dialogue(self,target_id,intent_id,source_id,scope)
	if not prepared.get("ok",false):return _reject(str(prepared.get("error","Реплика недоступна.")))
	if not expected.is_empty() and expected!=prepared["context"]:return _reject("Контекст изменился. Выберите реплику заново.")
	return activity_start_simple(player,"chat_reply",prepared["context"])

func dialogue_messages() -> Array:
	return _provenance.dialogue_messages(self)

func market_observation(item_id: String, minutes: float = 10080.0) -> Dictionary:
	if offline_catchup_active or not _activity_unsaved.is_empty():return {"ok":false,"error":"Результат ожидает сохранения."}
	return {"ok":false,"error":"Рынок недоступен."} if player.is_empty() else _provenance.market_view(self,item_id,minutes)

func item_provenance(item_id: String) -> Dictionary:
	if offline_catchup_active or not _activity_unsaved.is_empty():return {"ok":false,"error":"Результат ожидает сохранения."}
	return {"ok":false,"error":"Предмет недоступен."} if player.is_empty() else _provenance.item_origin(self,item_id)

func material_status() -> Dictionary:
	return _provenance.material_status(self)

func chat_reply(reply_id: String, target_id: String = "", channel: String = "Мир", context: Dictionary = {}) -> Dictionary:
	if offline_catchup_active or player.is_empty():
		return _reject("Чат пока недоступен.")
	if activity_scheduler_enabled():
		if reply_id.begins_with("typed:"):
			var intent: Variant = context.get("intent")
			if not intent is Dictionary or context.get("adapter")!="world_dialogue_v1" or intent.get("id")!=reply_id.trim_prefix("typed:") or intent.get("target")!=target_id or not intent.get("source_id") is String or not intent.get("audience") is Dictionary:
				return _reject("Некорректная контекстная реплика.")
			return contextual_dialogue(target_id,str(intent["id"]),intent["source_id"],str(intent["audience"].get("kind","")),context)
		var selected: Dictionary = {}
		for option in chat_replies(channel,target_id,context):
			if str(option.get("id",""))==reply_id and bool(option.get("enabled",false)): selected=option;break
		if selected.is_empty(): return _reject("Реплика больше не подходит.")
		var actual_target := str(selected.get("target_id",target_id))
		if reply_id == "party_help": return group_start_scheduled(player,"party_offer_help",{"target_id":actual_target})
		if reply_id == "apply":
			var guild := Guild.guild_of(self,get_actor(actual_target))
			if guild.is_empty(): return _reject("Гильдия недоступна.")
			return guild_apply(str(guild["id"]))
		return activity_start_simple(player,"chat_reply",{"kind":"chat_reply","reply_id":reply_id,"target_id":actual_target,"channel":channel,"context":selected.get("context",{})})
	var module: Variant = World
	if not module.has_method("chat_reply"):
		return _reject("Реплики пока недоступны.")
	var result: Dictionary = module.chat_reply(self, reply_id, target_id, channel, context)
	if bool(result.get("ok", false)):
		request_save()
		changed.emit()
	else:
		notice.emit(str(result.get("error", "Реплика недоступна.")))
	return result

func chat_send(_message: String, _channel: String = "Мир") -> void:
	# User messages are deliberately limited to contextual local quick replies.
	notice.emit("Выберите готовую реплику.")

func notify_reward(actor: Dictionary, reward: Dictionary) -> void:
	var nick := str(actor.get("nick", "Герой"))
	var items: Array = reward.get("items", [])
	var rare_items: Array[Dictionary] = []
	for entry in items:
		if entry is Dictionary and int(entry.get("rarity", 0)) >= 4:
			rare_items.append(entry)
	if not rare_items.is_empty():
		rare_items.sort_custom(func(a, b): return int(a.get("rarity", 0)) > int(b.get("rarity", 0)))
		var best: Dictionary = rare_items[0]
		var rarity := int(best.get("rarity", 4))
		var item_name := str(best.get("name", "предмет"))
		var suffix := " и ещё %d редких трофеев" % (rare_items.size() - 1) if rare_items.size() > 1 else ""
		add_event("Мир", "%s получил %s предмет «%s»%s!" % [nick, "МИФИЧЕСКИЙ" if rarity == 5 else "легендарный", item_name, suffix], {"important": true, "count": rare_items.size(), "items": rare_items.slice(0, mini(40, rare_items.size())).duplicate(true), "actor_id": actor.get("id", ""), "context": "loot"})
		# One record per actual opening/reward transaction prevents bulk spam.
		rare_drops.append({"time": time_min, "nick": nick, "actor_id": str(actor.get("id", "")), "item": best.duplicate(true), "items": rare_items.slice(0, mini(40, rare_items.size())).duplicate(true), "rarity": rarity, "count": rare_items.size()})
		if rare_drops.size() > 80:
			rare_drops.pop_front()
		_remember(actor, "Получен редкий предмет «%s»%s." % [item_name, suffix])
	if bool(reward.get("level_up", false)) or int(reward.get("levels_gained", 0)) > 0:
		var level := int(actor.get("level", 1))
		if actor.get("id") == "player" or level % 5 == 0:
			add_event("Мир", "%s достиг %d уровня!" % [nick, level])
			_remember(actor, "Достигнут %d уровень." % level)

func _remember(actor: Dictionary, message: String) -> void:
	var memory: Array = actor.get("memory", [])
	memory.append({"time": time_min, "text": message})
	while memory.size() > 60:
		memory.pop_front()
	actor["memory"] = memory

func _reject(message: String, visible: bool = true) -> Dictionary:
	if visible:
		notice.emit(message)
	return {"ok": false, "error": message}

func _actor_error(actor: Dictionary, message: String) -> Dictionary:
	return _reject(message, actor.get("id") == "player")

func _record_pve(actor: Dictionary, kind: String, rival: String, won: bool) -> void:
	var history: Array = actor.get("history", [])
	history.append({"time": time_min, "kind": kind, "opponent": rival, "won": won, "result": "Победа" if won else "Поражение"})
	while history.size() > 120:
		history.pop_front()
	actor["history"] = history

func _reward(actor: Dictionary, gold: int, xp: int, loot: Dictionary, reward_seed: Variant = null) -> Dictionary:
	var before := int(actor.get("level", 1))
	var reward_rng: RandomNumberGenerator = rng
	if reward_seed is int:
		reward_rng = RandomNumberGenerator.new()
		reward_rng.seed = int(reward_seed)
	var result: Dictionary = Economy.grant_rewards(actor, gold, xp, loot, reward_rng)
	# Make the level-up flag canonical even if economy reports another key.
	result["level_up"] = maxi(0, int(actor.get("level", 1)) - before)
	notify_reward(actor, result)
	return result

const COMBAT_STAT_FIELDS := ["damage", "damage_taken", "shield_absorbed", "shield_damage", "shield_granted", "armor_prevented", "overkill", "healing", "lifesteal_healed", "heals", "attacks", "hits", "misses", "dodges", "crits", "crit_damage", "cc_applied", "cc_turns", "cc_received", "bleeds", "burns", "withers", "turns", "turns_skipped", "kills", "deaths", "rage_gained", "rage_spent", "cleave_hits", "cleave_damage", "marks_applied", "marks_consumed", "volley_hits", "volley_damage"]

func record_battle_stats(result: Dictionary, kind: String, receipt_id: String = "") -> void:
	# True resolution counters are present even on silent NPC combats. History
	# is bounded; all-career totals remain exact. No counter is inferred from
	# animation or event text, and settlement already validates the receipt.
	if bool(result.get("stats_recorded", false)) or not bool(result.get("ok", false)) or not int(result.get("winner", -1)) in [0, 1]:
		return
	var contributions: Dictionary = result.get("contributions", {})
	if contributions.is_empty():
		return
	var rows: Array[Dictionary] = []
	for unit in result.get("initial_units", []):
		var id := str(unit.get("id", ""))
		var report: Dictionary = contributions.get(id, {})
		if report.is_empty() or not report.has("damage_taken") or not report.has("shield_absorbed") or not report.has("turns"):
			continue
		var row := report.duplicate(true)
		row["id"] = id
		row["index"] = int(unit.get("index", rows.size()))
		row["side"] = int(unit.get("side", 0))
		row["nick"] = str(unit.get("nick", report.get("nick", id)))
		row["won"] = int(row["side"]) == int(result["winner"])
		row["result"] = "Победа" if bool(row["won"]) else "Поражение"
		row["damage_received"] = int(row["damage_taken"])
		row["absorbed"] = int(row["shield_absorbed"])
		row["crit_hits"] = int(row.get("crits", 0))
		rows.append(row)
	if rows.is_empty():
		return
	var receipt := receipt_id if not receipt_id.is_empty() else str(result.get("receipt", ""))
	var title := str(result.get("title", result.get("summary", kind)))
	var player_recorded := false
	for row in rows:
		var actor := get_actor(str(row["id"]))
		if actor.is_empty():
			continue
		var history: Array = actor.get("combat_stats_history", [])
		var duplicate := false
		if not receipt.is_empty():
			for old in history:
				if str(old.get("receipt", "")) == receipt:
					duplicate = true
					break
		if duplicate:
			continue
		var opponents: Array[String] = []
		var opposite_count := 0
		for other in rows:
			if int(other["side"]) != int(row["side"]):
				opposite_count += 1
				if opponents.size() < 3:
					opponents.append(str(other["nick"]))
		var opponent_label := ", ".join(opponents)
		if opposite_count > opponents.size():
			opponent_label += " +%d" % (opposite_count - opponents.size())
		var entry := {"receipt": receipt, "time": time_min, "kind": kind, "won": bool(row["won"]), "opponent": opponent_label, "title": title, "forfeit": bool(result.get("forfeit", false))}
		if str(row["id"]) in result.get("passive_ids", []):
			entry["passive_defense"] = true;row["passive_defense"] = true
		var totals: Dictionary = actor.get("combat_stats_totals", {})
		totals["battles"] = int(totals.get("battles", 0)) + 1
		var outcome := "wins" if bool(row["won"]) else "losses"
		totals[outcome] = int(totals.get(outcome, 0)) + 1
		for field in COMBAT_STAT_FIELDS:
			if row.has(field):
				entry[field] = int(row[field])
				totals[field] = int(totals.get(field, 0)) + int(row[field])
		# Max HP is a property of the battle, not a cumulative amount.
		entry["final_hp"] = int(row.get("final_hp", 0))
		entry["max_hp"] = int(row.get("max_hp", 0))
		if activity_scheduler_enabled(): ActiveCareer.record(actor,history,entry)
		history.append(entry)
		var player_row := str(row["id"]) == "player"
		var limit := 100 if player_row else 24
		while history.size() > limit:
			history.pop_front()
		actor["combat_stats_history"] = history
		actor["combat_stats_totals"] = totals
		var mode_totals:Dictionary=actor.get("combat_stats_kind_totals",{})
		mode_totals[kind]=int(mode_totals.get(kind,0))+1
		actor["combat_stats_kind_totals"]=mode_totals
		if activity_scheduler_enabled():
			# Active-work/load evidence is not the same as all actual battle stats.
			# Old actors acquire this new basis only at a real receipt; no
			# retroactive inference from their clipped historical participation.
			var active_totals:Dictionary=actor.get("active_combat_totals",{"version":1,"battles":0,"losses":0})
			if not bool(entry.get("passive_defense",false)):
				active_totals["battles"]=int(active_totals.get("battles",0))+1
				if not bool(row["won"]):active_totals["losses"]=int(active_totals.get("losses",0))+1
			actor["active_combat_totals"]=active_totals
		player_recorded = player_recorded or player_row
	result["scoreboard"] = rows
	result["stats_recorded"] = true
	if player_recorded:
		var boards: Array = player.get("combat_scoreboards", [])
		boards.append({"receipt": receipt, "time": time_min, "kind": kind, "title": title, "winner": int(result["winner"]), "rows": rows.duplicate(true), "mvp": result.get("mvp", {}).duplicate(true)})
		while boards.size() > 8:
			boards.pop_front()
		player["combat_scoreboards"] = boards
	if kind in ["guild_raid", "guild_war", "guild_mass_war", "party_dungeon"]:
		var module: Variant = World
		if module.has_method("discuss_battle"):
			module.discuss_battle(self, result, kind, receipt)

func _new_activity_receipt(actor: Dictionary, kind: String) -> String:
	var sequence := int(actor.get("activity_receipt_seq", 0)) + 1
	actor["activity_receipt_seq"] = sequence
	return "activity:%s:%d:%s" % [str(actor.get("id", "")), sequence, kind]

func _grant_activity_bonus(actor: Dictionary, kind: String, ctx: Dictionary, reward: Dictionary) -> void:
	var module: Variant = Economy
	if not module.has_method("grant_activity_crystals"):
		return
	var receipt := str(ctx.get("activity_receipt_id", ""))
	if receipt.is_empty():
		receipt = _new_activity_receipt(actor, kind)
		ctx["activity_receipt_id"] = receipt
	var grant: Dictionary = module.grant_activity_crystals(actor, calendar_minutes(), kind, receipt)
	if bool(grant.get("ok", false)):
		var amount := int(grant.get("crystals", 0))
		reward["crystals"] = int(reward.get("crystals", 0)) + amount
		reward["activity_crystals"] = amount
		reward["activity_crystal_receipt"] = receipt

func _dungeon_context(actor: Dictionary, dungeon_id: int, stage: int, difficulty: String = "normal", progress_field: String = "progress") -> Dictionary:
	var combat_module: Variant = Combat
	if not difficulty in ["normal", "elite", "heroic"]:
		return _actor_error(actor, "Неизвестная сложность.")
	var mode_api: bool = combat_module.has_method("mode_unlocked")
	if difficulty != "normal" and not mode_api:
		return _actor_error(actor, "Сложность пока недоступна.")
	if mode_api and not bool(combat_module.mode_unlocked(actor, difficulty)):
		return _actor_error(actor, str(combat_module.mode_restriction(actor, difficulty)))
	var data: Array = combat_module.dungeons(difficulty) if mode_api else Combat.dungeons()
	if dungeon_id < 0 or dungeon_id >= data.size():
		return _actor_error(actor, "Неизвестное подземелье.")
	var dungeon: Dictionary = data[dungeon_id]
	var stages: Array = dungeon.get("stages", [])
	if stage < 1 or stage > stages.size():
		return _actor_error(actor, "Неизвестный этап.")
	var entry: Dictionary = stages[stage - 1]
	var progress_key := str(combat_module.progress_key(difficulty, dungeon_id)) if mode_api else str(dungeon_id)
	var cleared := int(actor.get(progress_field, {}).get(progress_key, 0))
	if stage > cleared + 1:
		return _actor_error(actor, "Сначала пройдите предыдущий этап.")
	var min_level := maxi(int(dungeon.get("min_level", 1)), int(entry.get("min_level", 1)))
	if int(actor.get("level", 1)) < min_level:
		return _actor_error(actor, "Требуется %d уровень." % min_level)
	var set_family := str(entry.get("set_family", ""))
	# New class can deliberately farm its set; existing classes keep their
	# original fixed Arcanum target. Group context is built per actual member.
	var member_class := str(actor.get("class_id", ""))
	if member_class in ["berserker", "archer"] and member_class in entry.get("set_families", []):
		set_family = member_class
	return {
		"ok": true, "kind": "dungeon", "dungeon_id": dungeon_id, "stage": stage, "difficulty": difficulty, "progress_key": progress_key, "progress_field": progress_field,
		"title": "%s · %sэтап %d" % [dungeon.get("name", ""), "Элитный · " if difficulty == "elite" else ("Героический · " if difficulty == "heroic" else ""), stage],
		"dungeon_name": str(dungeon.get("name", "")), "max_stage": stages.size(),
		"enemy": combat_module.enemy(dungeon_id, stage, difficulty) if mode_api else Combat.enemy(dungeon_id, stage), "gold": int(entry.get("gold", 20)), "xp": int(entry.get("xp", 12)),
		"loot": {"chance": float(entry.get("loot_chance", 0.6)), "tier": int(entry.get("loot_tier", int(actor.get("level", 1)))),
			"weights": entry.get("loot_weights", []), "source": str(entry.get("source", dungeon.get("name", "Подземелье"))),
			"unique_item": str(entry.get("unique_item", "")), "set_chance": float(entry.get("set_chance", 0.0)), "set_family": set_family, "set_id": str(entry.get("set_id", ""))}
	}

func _complete_dungeon(actor: Dictionary, ctx: Dictionary, result: Dictionary) -> Dictionary:
	var won := int(result.get("winner", 1)) == 0
	var stage := int(ctx["stage"])
	var dungeon_id := int(ctx["dungeon_id"])
	var progress_field := str(ctx.get("progress_field", "progress"))
	var progress: Dictionary = actor.get(progress_field, {})
	var key := str(ctx.get("progress_key", str(dungeon_id)))
	var cleared := int(progress.get(key, 0))
	result["ok"] = true
	result["kind"] = "dungeon"
	result["dungeon_id"] = dungeon_id
	result["stage"] = stage
	result["difficulty"] = str(ctx.get("difficulty", "normal"))
	result["progress_key"] = key
	result["title"] = ctx["title"]
	var reward: Dictionary = {}
	if won:
		reward = _reward(actor, int(ctx["gold"]), int(ctx["xp"]), ctx["loot"], ctx.get("reward_seed", null))
		_grant_activity_bonus(actor, "party_dungeon" if str(ctx.get("activity_receipt_id", "")).ends_with(":party_dungeon") else "dungeon", ctx, reward)
		if stage > cleared:
			progress[key] = stage
			actor[progress_field] = progress
			if stage == int(ctx["max_stage"]):
				add_event("Подземелья", "%s полностью прошёл «%s» (%s)!" % [actor.get("nick", ""), ctx["dungeon_name"], {"normal": "обычный", "elite": "элитный", "heroic": "героический"}.get(ctx.get("difficulty", "normal"), "обычный")])
				_remember(actor, "Покорено «%s»." % ctx["dungeon_name"])
		if progress_field == "progress" and str(ctx.get("difficulty", "normal")) == "heroic" and not bool(actor.get("heroic_completion_announced", false)):
			var all_heroic := true
			for i in range(5):
				if int(progress.get("heroic_%d" % i, 0)) < 4:
					all_heroic = false
					break
			if all_heroic:
				actor["heroic_completion_announced"] = true
				add_event("Мир", "%s покорил все пять героических подземелий!" % actor.get("nick", ""), {"important": true, "actor_id": actor.get("id", ""), "context": "heroic_completion"})
				_remember(actor, "Покорены все героические подземелья.")
	_record_pve(actor, "dungeon", str(ctx["enemy"].get("nick", "")), won)
	result["reward"] = reward
	if not bool(ctx.get("skip_battle_stats", false)) and not str(ctx.get("activity_receipt_id", "")).ends_with(":party_dungeon"):
		record_battle_stats(result, "dungeon", str(ctx.get("activity_receipt_id", "")))
	return result

func do_dungeon(actor: Dictionary, dungeon_id: int, stage: int, detailed: bool = false, difficulty: String = "normal") -> Dictionary:
	if activity_scheduler_enabled(): return activity_start_solo(actor,"dungeon",{"dungeon_id":dungeon_id,"stage":stage,"difficulty":difficulty},detailed,false)
	if actor_in_manual_battle(str(actor.get("id", ""))):
		return _actor_error(actor, "Герой уже участвует в незавершённом бою.")
	var ctx := _dungeon_context(actor, dungeon_id, stage, difficulty)
	if not bool(ctx.get("ok", false)):
		return ctx
	if not _consume_energy(actor, "dungeon"):
		return _actor_error(actor, "Усталость: нужно 12 энергии. Отдохните или ускорьте время.")
	ctx["activity_receipt_id"] = _new_activity_receipt(actor, "dungeon")
	return _complete_dungeon(actor, ctx, Combat.fight(actor, ctx["enemy"], rng, detailed))

func _tower_context(actor: Dictionary, floor: int) -> Dictionary:
	if floor < 1 or floor > 100 or floor > int(actor.get("tower", 0)) + 1:
		return _actor_error(actor, "Сначала пройдите предыдущий этаж.")
	return {"ok": true, "kind": "tower", "floor": floor, "title": "Башня испытаний · этаж %d" % floor, "enemy": Combat.tower_enemy(floor)}

func _complete_tower(actor: Dictionary, ctx: Dictionary, battle: Dictionary) -> Dictionary:
	var floor := int(ctx["floor"])
	var won := int(battle.get("winner", 1)) == 0
	battle["ok"] = true
	battle["kind"] = "tower"
	battle["floor"] = floor
	battle["title"] = ctx["title"]
	var reward: Dictionary = {}
	if won:
		var new_floor := floor > int(actor.get("tower", 0))
		var rules: Dictionary = Combat.tower_reward(floor)
		var gold := int(rules.get("gold", 30))
		var xp := int(rules.get("xp", 15))
		reward = _reward(actor, gold if new_floor else roundi(gold * 0.5), xp if new_floor else roundi(xp * 0.5), {"chance": float(rules.get("loot_chance", 0.7)) if new_floor else 0.35, "tier": int(rules.get("loot_tier", maxi(1, floor))), "source": "Башня испытаний", "weights": rules.get("loot_weights", [65, 27, 7.5, 0.45, 0.049, 0.001])}, ctx.get("reward_seed", null))
		_grant_activity_bonus(actor, "tower", ctx, reward)
		actor["tower"] = maxi(int(actor.get("tower", 0)), floor)
		if new_floor and floor % 10 == 0:
			var economy_module: Variant = Economy
			if economy_module.has_method("award_tower_milestone"):
				var milestone: Dictionary = economy_module.award_tower_milestone(actor, floor)
				if bool(milestone.get("ok", false)):
					reward["milestone"] = milestone
					reward["gold"] = int(reward.get("gold", 0)) + int(milestone.get("gold", 0))
					reward["crystals"] = int(reward.get("crystals", 0)) + int(milestone.get("crystals", 0))
					var keys: Dictionary = reward.get("keys", {})
					for key in milestone.get("keys", {}):
						keys[key] = int(keys.get(key, 0)) + int(milestone["keys"][key])
					reward["keys"] = keys
					add_event("Башня", "%s получил награду за %d этаж!" % [actor.get("nick", ""), floor], {"important": true, "actor_id": actor.get("id", ""), "context": "tower"})
		elif new_floor and floor % 5 == 0:
			add_event("Башня", "%s покорил %d этаж Башни!" % [actor.get("nick", ""), floor])
	_record_pve(actor, "tower", str(ctx["enemy"].get("nick", "")), won)
	battle["reward"] = reward
	record_battle_stats(battle, "tower", str(ctx.get("activity_receipt_id", "")))
	return battle

func do_tower(actor: Dictionary, floor: int, detailed: bool = false) -> Dictionary:
	if activity_scheduler_enabled(): return activity_start_solo(actor,"tower",{"floor":floor},detailed,false)
	if actor_in_manual_battle(str(actor.get("id", ""))):
		return _actor_error(actor, "Герой уже участвует в незавершённом бою.")
	var ctx := _tower_context(actor, floor)
	if not bool(ctx.get("ok", false)):
		return ctx
	if not _consume_energy(actor, "tower"):
		return _actor_error(actor, "Усталость: нужно 15 энергии. Отдохните или ускорьте время.")
	ctx["activity_receipt_id"] = _new_activity_receipt(actor, "tower")
	return _complete_tower(actor, ctx, Combat.fight(actor, ctx["enemy"], rng, detailed))

func boss_status() -> Dictionary:
	# Boss available for 25 minutes in each two-hour world cycle.
	var cycle := floori(time_min / float(BOSS_INTERVAL))
	var phase := int(time_min) % BOSS_INTERVAL
	return {"cycle": cycle, "active": phase < BOSS_OPEN, "remaining": BOSS_OPEN - phase if phase < BOSS_OPEN else BOSS_INTERVAL - phase, "level": 5}

func _boss_clock() -> void:
	var status := boss_status()
	var cycle := int(status["cycle"])
	if bool(status["active"]) and cycle != _last_boss_announced:
		_last_boss_announced = cycle
		add_event("Босс", "Древний дракон пробудился! До конца охоты 25 минут.")
	elif not bool(status["active"]) and int(status["remaining"]) == 5 and cycle != _last_boss_warning:
		_last_boss_warning = cycle
		add_event("Босс", "Древний дракон пробудится через 5 минут.")

func _boss_context(actor: Dictionary) -> Dictionary:
	var status := boss_status()
	if not bool(status["active"]):
		return _actor_error(actor, "Мировой босс спит. Следующее пробуждение через %d мин." % int(status["remaining"]))
	if int(actor.get("boss_cycle_attempted", -1)) == int(status["cycle"]):
		return _actor_error(actor, "Охота уже завершена для вас в этом цикле.")
	if int(actor.get("level", 1)) < 3:
		return _actor_error(actor, "Для охоты на босса нужен 3 уровень.")
	return {"ok": true, "kind": "boss", "cycle": int(status["cycle"]), "title": "Мировой босс · Древний дракон", "enemy": Combat.world_boss(int(status["level"]))}

func _complete_boss(actor: Dictionary, ctx: Dictionary, result: Dictionary) -> Dictionary:
	var won := int(result.get("winner", 1)) == 0
	result["ok"] = true
	result["kind"] = "boss"
	result["title"] = ctx["title"]
	var reward: Dictionary = {}
	if won:
		reward = _reward(actor, 500, 140, {"chance": 1.0, "tier": maxi(5, int(actor.get("level", 1))), "weights": [10, 35, 42, 11.5, 1.45, 0.05], "source": "Древний дракон"}, ctx.get("reward_seed", null))
		_grant_activity_bonus(actor, "boss", ctx, reward)
		add_event("Босс", "%s одолел Древнего дракона!" % actor.get("nick", ""))
	_record_pve(actor, "boss", str(ctx["enemy"].get("nick", "Дракон")), won)
	result["reward"] = reward
	record_battle_stats(result, "boss", str(ctx.get("activity_receipt_id", "")))
	return result

func do_boss(actor: Dictionary, detailed: bool = false) -> Dictionary:
	if activity_scheduler_enabled(): return activity_start_solo(actor,"boss",{},detailed,false)
	if actor_in_manual_battle(str(actor.get("id", ""))):
		return _actor_error(actor, "Герой уже участвует в незавершённом бою.")
	var ctx := _boss_context(actor)
	if not bool(ctx.get("ok", false)):
		return ctx
	if not _consume_energy(actor, "boss"):
		return _actor_error(actor, "Усталость: нужно 20 энергии. Отдохните или ускорьте время.")
	actor["boss_cycle_attempted"] = int(ctx["cycle"])
	ctx["activity_receipt_id"] = _new_activity_receipt(actor, "boss")
	return _complete_boss(actor, ctx, Combat.fight(actor, ctx["enemy"], rng, detailed))

func do_arena(a: Dictionary, b: Dictionary, detailed: bool = false) -> Dictionary:
	if activity_scheduler_enabled(): return activity_start_solo(a,"arena",{"npc_id":str(b.get("id",""))},detailed,false)
	if actor_in_manual_battle(str(a.get("id", ""))) or actor_in_manual_battle(str(b.get("id", ""))):
		return _actor_error(a, "Герой уже участвует в незавершённом бою.")
	if a.is_empty() or b.is_empty() or a.get("id") == b.get("id"):
		return _actor_error(a, "Нет такого соперника.")
	if (offline_catchup_active or player_resting or not manual_pending.is_empty()) and (a.get("id") == "player" or b.get("id") == "player"):
		return _actor_error(a, "Игрок сейчас не в сети.")
	if not _consume_energy(a, "arena"):
		return _actor_error(a, "Усталость: нужно 10 энергии. Отдохните или ускорьте время.")
	return World.arena_fight(self, a, b, detailed)

func activity_scheduler_enabled() -> bool:
	return activity_timing_test_enabled or (ACTIVITY_TIMING_READY and not _legacy_immediate_qa)

func activity_physiology_enabled() -> bool:
	return activity_scheduler_enabled()

func _activity_job_summary(data:Dictionary,job_id:String) -> Dictionary:
	if job_id.is_empty():return {}
	var job:Dictionary=data.get("jobs",{}).get(job_id,{})
	if job.is_empty():return {}
	var now:=ActivityScheduler.now_ms(self)
	# No worker request, immutable actor gear, seed, result or reward is exposed.
	return {"job_id":job_id,"kind":str(job.get("kind","")),"category":str(job.get("category","")),"status":str(job.get("status","")),"start_ms":int(job.get("start_ms",now)),"due_ms":int(job.get("due_ms",now)),"remaining_ms":maxi(0,int(job.get("due_ms",now))-now),"manual":bool(job.get("manual",false)),"deadline_ms":int(job.get("deadline_ms",-1)),"manual_wait_ms":int(job.get("manual_wait_ms",0))}

func activity_status(actor_id:String="player") -> Dictionary:
	if not activity_scheduler_enabled() or get_actor(actor_id).is_empty():return {"ok":false,"disabled":true}
	var data:=ActivityScheduler.ensure_data(self)
	var active:=_activity_job_summary(data,str(data.get("busy",{}).get(actor_id,"")))
	var defense:=_activity_job_summary(data,str(data.get("defense_busy",{}).get(actor_id,"")))
	var pending_save:=actor_id=="player" and not _activity_unsaved.is_empty()
	return {"ok":true,"busy":not active.is_empty() or not defense.is_empty() or pending_save,"active":active,"defense":defense,"pending_save":pending_save,"fast_forward":actor_id=="player" and _sleep_fast_forward,"now_ms":ActivityScheduler.now_ms(self),"clock_error":_activity_clock_error}

func activity_group_status(group_key:String) -> Dictionary:
	if not activity_scheduler_enabled() or group_key.is_empty():return {}
	var data:=ActivityScheduler.ensure_data(self)
	var id:=str(data.get("group_locks",{}).get(group_key,""))
	if id.is_empty() and group_key.begins_with("party:"):
		var group_id:=group_key.trim_prefix("party:")
		for party in parties:
			if str(party.get("id",""))==group_id:id=str(party.get("pending_activity",""));break
	elif id.is_empty() and group_key.begins_with("guild:"):
		var guild:=Guild.get_guild(self,group_key.trim_prefix("guild:"))
		id=str(guild.get("pending_activity",""))
		if id.is_empty():id=str(guild.get("pending_action",""))
	elif id.is_empty() and group_key.begins_with("team:"):
		var group_id:=group_key.trim_prefix("team:")
		for mode in ["2","5"]:
			var team:Dictionary=team_arena_data.get("teams",{}).get(mode,{}).get(group_id,{})
			if not team.is_empty():
				id=str(team_arena_data.get("pending",{}).get(str(team.get("pending_match","")),{}).get("job_id",""));break
	return _activity_job_summary(data,id)

func activity_physiology_view(actor_id: String = "player") -> Dictionary:
	if not activity_physiology_enabled(): return {"ok":false,"disabled":true}
	return ActivityScheduler.physiology_view(self, actor_id)

func activity_start_rest(actor: Dictionary, kind: String, minutes: int) -> Dictionary:
	if not activity_physiology_enabled() or actor.is_empty() or not kind in ["rest","sleep"]:
		return _actor_error(actor,"Отдых недоступен.")
	var id := str(actor.get("id", ""))
	if not is_same(actor,get_actor(id)) or ActivityScheduler.active_busy(self,id) or (actor_in_manual_battle(id) and not ActivityScheduler.is_defense_busy(self,id)):
		return _actor_error(actor,"Герой уже занят активным действием.")
	if id == "player" and (offline_catchup_active or not _activity_unsaved.is_empty()): return _reject("Сначала завершите сохранение или загрузку.")
	if (kind == "rest" and not minutes in range(5,16)) or (kind == "sleep" and not minutes in range(360,481)):
		return _actor_error(actor,"Короткий отдых 5–15 минут, сон 6–8 игровых часов.")
	var ctx := {"actor_id":id,"kind":kind,"minutes":minutes,"energy_before":energy_of(actor)}
	var started := ActivityScheduler.reserve_activity(self,kind,ctx,[id],{},minutes)
	if not bool(started.get("ok",false)): return _actor_error(actor,str(started.get("error","Отдых недоступен.")))
	var old_farm := farm_enabled
	if id == "player":
		farm_enabled = false;player_resting = true
		if save_enabled and not offline_catchup_active and not save_game():
			ActivityScheduler.rollback_start(self,str(started["job_id"]))
			player_resting = false;farm_enabled = old_farm
			return _reject("Не удалось записать начало отдыха.")
		changed.emit()
	started["pending"] = true
	return started

func sleep_player(minutes: int = 420, advance_until_wake: bool = false) -> Dictionary:
	var result := activity_start_rest(player,"sleep",minutes)
	if bool(result.get("ok",false)) and advance_until_wake: activity_advance_until_wake()
	return result

func activity_advance_until_wake() -> Dictionary:
	if _coop_v5:return _reject("В совместном мире сон идёт по общим часам хоста.")
	var active:Dictionary=activity_status().get("active",{})
	if str(active.get("kind",""))!="sleep" or offline_catchup_active or not _activity_unsaved.is_empty():return _reject("Нет начатого сна, который можно промотать.")
	if not _sleep_fast_forward:
		_sleep_restore_speed=time_scale;_sleep_fast_forward=true
		# Fast-forward is an explicit user choice, including from paused world.
		if time_scale==0:time_scale=1
		changed.emit()
	return {"ok":true,"pending":true,"job_id":active["job_id"]}

func activity_cancel_fast_forward() -> void:
	if not _sleep_fast_forward:return
	_sleep_fast_forward=false;time_scale=_sleep_restore_speed;changed.emit()

func _process_sleep_forward() -> void:
	# Real canonical world advances in small chunks; no multi-hour UI freeze
	# or fabricated skip. The same scheduler processes every intervening job.
	var frame_started:=Time.get_ticks_usec()
	for _i in range(20):
		var active:Dictionary=activity_status().get("active",{})
		if str(active.get("kind",""))!="sleep" or not _activity_unsaved.is_empty():
			activity_cancel_fast_forward();return
		var left:=int(active.get("remaining_ms",0))
		if left<=0:
			ActivityGameClock.process_until(self,ActivityScheduler.now_ms(self))
			break
		_advance_world(ActivityScheduler.to_minutes(mini(3000,left)),false)
		if Time.get_ticks_usec()-frame_started>=16000:break
	changed.emit()

func reserved_group_energy(actor: Dictionary) -> int:
	return Guild.reserved_energy(self,actor)+TeamArena.reserved_energy(self,actor)

func activity_busy(id: String) -> bool:
	if _coop_trade_indeterminate:return true
	if id.is_empty(): return false
	if id=="player" and activity_scheduler_enabled() and not _activity_unsaved.is_empty():return true
	if activity_scheduler_enabled() and ActivityScheduler.is_busy(self, id): return true
	return actor_in_manual_battle(id)

func activity_process_due_until(target_ms: int) -> Dictionary:
	if _coop_trade_indeterminate:return _reject("Обмен ожидает проверки сохранения. Перезапустите хост.")
	if not activity_scheduler_enabled(): return _reject("Единый планировщик ещё не активирован.")
	var response:=ActivityGameClock.process_until(self,target_ms)
	if not bool(response.get("ok",false)):_activity_clock_error=str(response.get("error","Некорректная очередь мира."))
	return response

# First real mode adapter. No combat, reward, XP or rating at submission;
# Scheduler owns the one energy reservation and every occupied actor.
func activity_start_solo(actor: Dictionary, kind: String, parameters: Dictionary = {}, detailed: bool = false, manual: bool = false) -> Dictionary:
	if not activity_scheduler_enabled(): return _actor_error(actor, "Единый планировщик ещё не активирован.")
	if actor.is_empty() or not is_same(actor,get_actor(str(actor.get("id","")))) or activity_busy(str(actor.get("id", ""))): return _actor_error(actor, "Герой недоступен или уже занят другим действием.")
	var ctx: Dictionary = {}
	var enemy: Dictionary = {}
	match kind:
		"dungeon": ctx = _dungeon_context(actor, int(parameters.get("dungeon_id", 0)), int(parameters.get("stage", 1)), str(parameters.get("difficulty", "normal")))
		"tower": ctx = _tower_context(actor, int(parameters.get("floor", 1)))
		"boss": ctx = _boss_context(actor)
		"arena":
			enemy = get_actor(str(parameters.get("npc_id", "")))
			if coop_real_human(str(enemy.get("id",""))):return _actor_error(actor,"Арена с реальным гостем пока недоступна.")
			if enemy.is_empty() or enemy.get("id") == actor.get("id") or not ActivityScheduler.can_passive_defend(self,str(enemy.get("id", ""))) or actor_in_manual_battle(str(enemy.get("id", ""))): return _actor_error(actor, "Соперник недоступен.")
			ctx = {"ok": true, "kind": "arena", "passive_defense": true, "npc_id": str(enemy["id"]), "title": "Арена · %s" % enemy.get("nick", ""), "a_power_before": Combat.power(actor), "b_power_before": Combat.power(enemy)}
		_: return _actor_error(actor, "Неизвестное одиночное действие.")
	if not bool(ctx.get("ok", false)): return ctx
	if kind != "arena": enemy = ctx.get("enemy", {})
	if enemy.is_empty(): return _actor_error(actor, "Не удалось подготовить реальный бой.")
	var id := str(actor["id"])
	if manual and id != "player": return _actor_error(actor, "Ручной бой доступен игроку.")
	var cost := int(ENERGY_COST[kind])
	# Preserve actual guild attendance energy reservations as separate committed
	# promises; do not steal them for a new incompatible personal activity.
	if energy_of(actor) - reserved_group_energy(actor) < cost: return _actor_error(actor, "Не хватает свободной энергии.")
	ctx["actor_id"] = id;ctx["kind"] = kind
	ctx["auto_farm"] = bool(parameters.get("auto_farm",false)) and kind == "dungeon" and id == "player" and not manual
	var opts := {"detailed": detailed or manual, "controlled_ids": ["player"] if manual else [], "previous_speed": time_scale}
	if kind == "arena": opts["passive_ids"] = [str(enemy["id"])]
	var started := ActivityScheduler.reserve_combat(self, kind, ctx, [actor], [enemy], {id: cost}, opts)
	if not bool(started.get("ok", false)): return _actor_error(actor, str(started.get("error", "Действие недоступно.")))
	var old_cycle: int = int(actor.get("boss_cycle_attempted", -1))
	var old_speed := time_scale
	var old_farm := farm_enabled
	if kind == "boss": actor["boss_cycle_attempted"] = int(ctx["cycle"])
	if manual and not _coop_v5 and time_scale != 0: time_scale = 1
	if id == "player":
		if not bool(ctx["auto_farm"]): farm_enabled = false
		if save_enabled and not offline_catchup_active and not save_game():
			ActivityScheduler.rollback_start(self, str(started["job_id"]))
			actor["boss_cycle_attempted"] = old_cycle;time_scale = old_speed;farm_enabled = old_farm
			return _actor_error(actor, "Не удалось сохранить резерв действия.")
		changed.emit()
	started["pending"] = true
	return started

func _activity_sync_manual(job_id: String, waiting: bool) -> void:
	var job := ActivityScheduler.job(self, job_id)
	if waiting and job.get("status", "") == "manual_wait":
		# Existing UI reads a mirror, not a second mutable authoritative session.
		var revision := int(manual_pending.get("revision", 0)) if manual_pending.get("activity_job_id", "") == job_id else 0
		if manual_pending.get("activity_job_id", "") != job_id: manual_sequence += 1
		manual_pending = {"activity_job_id": job_id, "nonce": job_id, "revision": revision, "context": job["context"], "session": job["session"], "started_at": ActivityScheduler.to_minutes(int(job["start_ms"]))}
		manual_updated.emit(manual_state())
	elif str(manual_pending.get("activity_job_id", "")) == job_id:
		manual_pending.clear()
	changed.emit()

func activity_manual_action(job_id: String, action: String, target_index: int = -1, skill_id: String = "") -> Dictionary:
	if not activity_scheduler_enabled(): return _reject("Единый планировщик ещё не активирован.")
	var old_jobs: Dictionary = activity_data.duplicate(true)
	var old_manual: Dictionary = manual_pending.duplicate(true)
	var old_sequence := manual_sequence
	var result: Dictionary = {}
	match action:
		"step": result = ActivityScheduler.manual_step(self, job_id, target_index, skill_id)
		"auto": result = ActivityScheduler.manual_auto(self, job_id)
		"forfeit": result = ActivityScheduler.manual_forfeit(self, job_id)
		_: return _reject("Неизвестное решение.")
	if not bool(result.get("ok", false)): return result
	_activity_sync_manual(job_id, false)
	# Full atomic snapshot is the correctness-first path for new timed manual
	# decisions; an old session-only journal cannot encode elapsed world time.
	if save_enabled and not offline_catchup_active and not save_game():
		activity_data = old_jobs;manual_pending = old_manual;manual_sequence = old_sequence
		manual_updated.emit(manual_state());changed.emit()
		return _reject("Не удалось записать ручное решение. Ход не изменён.")
	return result

func _activity_settle(packet: Dictionary) -> Dictionary:
	# Called only by validated ActivityScheduler.complete in exact time order.
	# No saving, yield or second energy consumption here. The scheduler removes
	# locks and records the receipt before the outer layer emits/persists.
	var ctx: Dictionary = packet.get("context", {}).duplicate(true)
	var kind := str(packet.get("kind", ""))
	# Pre-scheduler manual journals are always player-initiated. Their exact
	# original stored context need not contain the new explicit actor_id.
	var actor_id := str(ctx.get("actor_id", ""))
	if actor_id.is_empty() and bool(packet.get("legacy",false)) and "player" in packet.get("real_ids",[]): actor_id = "player"
	var actor := get_actor(actor_id)
	var result: Dictionary = packet.get("result", {}).duplicate(true)
	if actor.is_empty(): return {"ok":false,"error":"Нет подтверждённого участника."}
	if TimedEconomy.supported(kind):
		var prior := {"vip":int(actor.get("vip",0)),"donated":int(actor.get("donated",0))}
		var market_before:Dictionary=CoopEconomy.capture_active(self,packet) if _coop_v5 else {}
		var economy_result := TimedEconomy.settle_scheduled(self,packet)
		if bool(economy_result.get("ok",false)):
			economy_result["prior"] = prior
			economy_result["category"] = "economy"
			var origin: Dictionary = _provenance.capture_reward(self,packet,economy_result.get("result",{}),actor_id)
			if not origin.is_empty():economy_result["_origin_capture"]=origin
			if _coop_v5 and kind in TimedEconomy.MARKET_KINDS:
				economy_result["_coop_market_before"]=market_before
				economy_result["_coop_market_changed"]=true
		return economy_result
	if kind in Guild.ACTION_KINDS:
		var social_before:Dictionary=CoopSocial.capture(self) if _coop_v5 else {}
		var guild_action_result := Guild.settle_scheduled_action(self,packet)
		if bool(guild_action_result.get("ok",false)):
			guild_action_result["category"]="action"
			if not social_before.is_empty():guild_action_result["_coop_social_before"]=social_before
		return guild_action_result
	if kind in ["rest","sleep"]:
		var duration := int(ctx.get("minutes",ctx.get("planned_minutes",0)))
		if int(result.get("interaction_units",0)) != duration or not str(actor["id"]) in packet.get("real_ids",[]):
			return {"ok":false,"error":"Некорректный резерв отдыха."}
		if str(actor["id"]) == "player": player_resting = false
		else:
			var world_module: Variant = World
			if kind == "sleep" and not coop_real_human(str(actor["id"])) and world_module.has_method("on_sleep_completed"):
				world_module.on_sleep_completed(self,actor,ctx,result)
		return {"ok":true,"category":"rest","actor_id":str(actor["id"]),"action":ctx,"result":{"ok":true,"minutes":duration,"energy":energy_of(actor),"restored":maxi(0,energy_of(actor)-int(ctx.get("energy_before",0)))}}
	if kind == "chat_reply":
		if ctx.get("adapter")=="world_dialogue_v1":
			var typed: Dictionary = _provenance.capture_dialogue(self,packet)
			if not typed.get("ok",false):return typed
			var response: Dictionary = {"ok":typed["action_ok"],"error":typed.get("error",""),"message":"Контекстная реплика завершена." if typed["action_ok"] else ""}
			return {"ok":true,"category":"action","actor_id":actor_id,"action":ctx,"result":response,"_dialogue_capture":typed["capture"]}
		var reply := World.chat_reply(self,str(ctx.get("reply_id","")),str(ctx.get("target_id","")),str(ctx.get("channel","Мир")),ctx.get("context",{}))
		return {"ok":true,"category":"action","actor_id":str(actor["id"]),"action":ctx,"result":reply}
	if kind == "formation":
		if not str(ctx.get("value","")) in ["auto","front","back"]: return {"ok":false,"error":"Недопустимый резерв позиции."}
		actor["combat_formation"] = str(ctx["value"])
		return {"ok":true,"category":"action","actor_id":str(actor["id"]),"action":ctx,"result":{"ok":true,"formation":ctx["value"],"message":"Личное предпочтение строя сохранено. На командной арене согласованная расстановка имеет приоритет; фактический ряд зависит от состава."}}
	if GroupTiming.handles(kind):
		var social_before:Dictionary=CoopSocial.capture(self) if _coop_v5 and kind.begins_with("party_") else {}
		var group_outcome := GroupTiming.settle_scheduled(self,packet)
		if not bool(group_outcome.get("ok",false)): return group_outcome
		var inner: Dictionary = group_outcome.get("action",{})
		var wrapped:Dictionary={"ok":true,"category":"action","actor_id":str(actor["id"]),"action":{"kind":kind,"args":ctx.get("args",{})},"result":inner}
		if not social_before.is_empty():wrapped["_coop_social_before"]=social_before
		return wrapped
	if not bool(result.get("ok", false)) or not int(result.get("winner", -1)) in [0, 1]: return {"ok":false,"error":"Нет подтверждённого результата боя."}
	var tournament_proof:Dictionary=TournamentAdapter.completion_evidence(self,packet)
	if not bool(tournament_proof.get("ok",false)):return tournament_proof
	var captured_report:Dictionary=_battle_reports.capture(self,packet)
	var combat_social_before:Dictionary=CoopSocial.capture(self) if _coop_v5 and kind in ["party_dungeon","guild_raid","guild_war","guild_mass_war"] else {}
	var prior := {"level":int(actor.get("level",1)),"progress":actor.get("progress",{}).duplicate(true),"heroic_completion_announced":bool(actor.get("heroic_completion_announced",false))}
	ctx["reward_seed"] = int(packet["reward_seed"])
	ctx["activity_receipt_id"] = str(packet["receipt"]) + ":" + kind
	match kind:
		"team_arena_2v2", "team_arena_5v5": result = TeamArena.settle_scheduled(self, packet)
		"guild_raid", "guild_war", "guild_mass_war": result = Guild.settle_scheduled(self,packet)
		"party_dungeon":
			var module: Variant = _party_script()
			if module == null: return {"ok":false,"error":"Не найден обработчик пати."}
			result = module.settle_scheduled(self, packet)
		"dungeon": result = _complete_dungeon(actor, ctx, result)
		"tower": result = _complete_tower(actor, ctx, result)
		"boss": result = _complete_boss(actor, ctx, result)
		"arena":
			var rival := get_actor(str(ctx.get("npc_id", "")))
			if rival.is_empty(): return {"ok":false,"error":"Соперник исчез."}
			result["a_power_before"] = ctx["a_power_before"];result["b_power_before"] = ctx["b_power_before"]
			result["reward_seed"] = ctx["reward_seed"]
			result["passive_ids"] = packet.get("passive_ids",[]).duplicate()
			result["passive_defense"] = not result["passive_ids"].is_empty()
			result = World.apply_arena_result(self, actor, rival, result)
			if ctx.has(CoopBattle.KEY) and result.get("ok",false):result["individual_rewards"]={str(actor["id"]):result.get("reward",{}),str(rival["id"]):result.get("opponent_reward",{})}
			result["kind"] = "arena"; result["title"] = ctx["title"]
		_: return {"ok":false,"error":"Обработчик режима ещё не подключён."}
	if not bool(result.get("ok", false)): return result
	TournamentAdapter.record(self,ctx,tournament_proof["evidence"])
	result["kind"] = kind
	result["canonical_job_id"] = str(packet["job_id"]);result["start_ms"] = int(packet["start_ms"]);result["ended_ms"] = int(packet["ended_ms"])
	result["canonical_duration_ms"] = int(packet["duration_ms"]);result["manual_wait_ms"] = int(packet["manual_wait_ms"])
	var completed: Dictionary = {"ok":true,"category":"combat","result":result,"actor_id":str(actor["id"]),"action":ctx,"prior":prior,"_report_capture":captured_report}
	if not combat_social_before.is_empty():completed["_coop_social_before"]=combat_social_before
	var origin: Dictionary = _provenance.capture_reward(self,packet,result,actor_id)
	if not origin.is_empty():completed["_origin_capture"]=origin
	return completed

func _activity_positive_npc_tactic_award(completion:Dictionary,action:Dictionary,result:Dictionary)->bool:
	if not str(action.get("kind","")) in Guild.COMBAT_KINDS or Tactics.has_tournament_metadata(action) or not action.get("tactic_plan") is Dictionary:return false
	var plan:Dictionary=action["tactic_plan"]
	if plan.get("mode")!="npc" or plan.get("issuer_id")=="player":return false
	var summary:Variant=result.get("tactic_command")
	var award:Variant=result.get("tactics_receipt")
	if not summary is Dictionary or not award is Dictionary or not award.get("xp") is int or int(award["xp"])<=0 or not award.get("awards") is Array or award["awards"].is_empty():return false
	var receipts:Array=activity_data.get("receipts",[])
	if receipts.is_empty():return false
	var receipt:Dictionary=receipts[-1]
	var id:String=str(completion.get("job_id",""))
	if receipt.size()!=6 or receipt.get("id")!=id or receipt.get("kind")!=action.get("kind") or receipt.get("end_ms")!=completion.get("ended_ms") or result.get("canonical_job_id")!=id:return false
	var canonical:Variant=receipt.get("tactics")
	if not canonical is Dictionary or canonical.size()!=8 or canonical.get("source")!="npc" or canonical.get("reason")!="earned" or canonical.get("xp")!=award["xp"]:return false
	if summary.get("receipt_id")!=id or award.get("id")!=id or summary.get("result_digest")!=receipt.get("digest") or award.get("result_digest")!=receipt.get("digest"):return false
	if not (award.get("time") is int or award.get("time") is float) or not is_finite(float(award["time"])) or roundi(float(award["time"])*60000.0)!=receipt["end_ms"]:return false
	for key in ["issuer_id","seal","source","xp","target_key"]:
		if canonical.get(key)!=summary.get(key) or canonical.get(key)!=award.get(key):return false
	for key in ["reason","executed_count","ended_by"]:
		if canonical.get(key)!=summary.get(key):return false
	if canonical.get("issuer_id")!=plan.get("issuer_id") or canonical.get("seal")!=plan.get("seal"):return false
	var issuer:=get_actor(str(canonical.get("issuer_id","")))
	if issuer.is_empty() or issuer.get("id")=="player" or not Tactics.valid_state(issuer):return false
	var actual:Array=issuer.get("tactics_experience",{}).get("receipts",[])
	return not actual.is_empty() and actual[-1]==award

func _activity_after_complete(completion: Dictionary) -> void:
	# At this point job receipt committed and all actors released. Presentation
	# must never change completion time, cost, result or reward.
	var outcome: Dictionary = completion.get("outcome", {})
	# Scheduler has committed the actual receipt; append before the same
	# durable snapshot, then discard the temporary presentation evidence.
	_battle_reports.append(self,outcome.get("_report_capture",{}))
	outcome.erase("_report_capture")
	_provenance.append_reward(self,outcome.get("_origin_capture",{}))
	outcome.erase("_origin_capture")
	if outcome.has("_dialogue_capture"):
		if not _provenance.append_dialogue(self,outcome["_dialogue_capture"]):
			# Defensive: structurally prevalidated inside the actual callback.
			# Never present an undurable or unavailable reply as successful.
			outcome["result"]={"ok":false,"error":"Не удалось записать контекстную реплику."}
		outcome.erase("_dialogue_capture")
	var id := str(completion.get("job_id", ""))
	if bool(completion.get("manual", false)):
		_activity_sync_manual(id, false)
		if not _coop_v5 and time_scale != 0: time_scale = int(completion.get("restore_speed", 1))
	var actor := get_actor(str(outcome.get("actor_id","")))
	var category := str(outcome.get("category","combat"))
	var action: Dictionary = outcome.get("action",{})
	var result: Dictionary = outcome.get("result",{})
	var action_kind := str(action.get("kind",""))
	var world_module: Variant = World
	if not actor.is_empty() and str(actor["id"]) != "player" and not coop_real_human(str(actor["id"])):
		if category == "combat" and action_kind in ["dungeon","tower","boss","arena"] and world_module.has_method("on_solo_completed"):
			world_module.on_solo_completed(self,actor,action_kind,action,result,outcome.get("prior",{}))
		elif category == "economy" and world_module.has_method("on_economy_completed"):
			world_module.on_economy_completed(self,actor,action_kind,action.get("args",{}),result,outcome.get("prior",{}))
		elif action_kind == "team_attendance":
			world_module.on_team_attendance_completed(self,actor,result)
	var human := str(outcome.get("actor_id","")) == "player"
	var shared_host:bool=category=="combat" and action.has(CoopBattle.KEY) and "player" in action[CoopBattle.KEY].get("humans",[])
	var present_human:bool=human or shared_host
	if human and category == "economy":
		if action_kind in ["pack_open","daily","collection_claim","tower_claim"]: notify_reward(player,result)
		if action_kind == "buy_crystals" and int(player.get("vip",0)) > int(outcome.get("prior",{}).get("vip",0)):
			add_event("VIP","%s повысил VIP до %d!" % [player.get("nick",""),player.get("vip",0)])
	if human and category == "rest":
		add_event("Отдых","%s отдыхал %d мин. Энергия +%d." % [player.get("nick",""),int(result.get("minutes",0)),int(result.get("restored",0))])
	if shared_host:last_action={} # a repeat requires new explicit human consent
	if human and not shared_host and category=="combat" and not bool(action.get("auto_farm",false)):
		# Durable snapshot must contain current repeat/farm context; do not
		# wait until presentation after the atomic write to assign it.
		last_action={"kind":action.get("kind",""),"dungeon_id":action.get("dungeon_id",0),"stage":action.get("stage",1),"difficulty":action.get("difficulty","normal"),"progress_key":action.get("progress_key","0"),"floor":action.get("floor",1),"npc_id":action.get("npc_id",""),"member_ids":action.get("left_ids",[]),"size":action.get("size",0),"target_team_id":action.get("right_team_id",""),"asynchronous":action.get("asynchronous",false)}
	if human and category=="combat" and bool(action.get("auto_farm",false)):
		var reward:Dictionary=result.get("reward",{})
		add_event("Автофарм","%s: %s · +%s золота, +%s опыта" % [result.get("title","Подземелье"),"победа" if bool(result.get("won",false)) else "поражение",reward.get("gold",0),reward.get("xp",0)])
	outcome["job_id"]=id
	var affects_human:bool="player" in completion.get("restored_actor_ids",[]) or "player" in completion.get("released_defense_ids",[])
	var coop:Node=get_node_or_null("/root/CoopSession")
	var market_before:Dictionary=outcome.get("_coop_market_before",{})
	var market_changed:bool=bool(outcome.get("_coop_market_changed",false))
	outcome.erase("_coop_market_before");outcome.erase("_coop_market_changed")
	var market_completion:bool=false
	if _coop_v5 and market_changed and coop!=null:
		coop.note_market_change()
		market_completion=bool(coop.observe_market_completion(completion,market_before))
	var social_before:Dictionary=outcome.get("_coop_social_before",{})
	outcome.erase("_coop_social_before")
	var social_completion:bool=_coop_v5 and coop!=null and not social_before.is_empty() and bool(coop.observe_social_completion(completion,social_before))
	var guest_completion:bool=coop!=null and coop.has_method("observe_guest_completion") and bool(coop.observe_guest_completion(completion))
	var positive_npc:bool=not human and not affects_human and category=="combat" and _activity_positive_npc_tactic_award(completion,action,result)
	var deputy_change:bool=category=="action" and bool(result.get("deputy_changed",false))
	var external_due:bool=positive_npc or guest_completion or market_completion or social_completion or deputy_change
	var presented:Dictionary=outcome
	if shared_host:
		# Detached local viewer projection only. Never change canonical side,
		# winner/source digest or another participant\u0027s actual reward.
		presented=outcome.duplicate(true)
		var local_result:Dictionary=presented["result"]
		var contribution:Dictionary=result.get("contributions",{}).get("player",{})
		local_result["viewer_side"]=int(contribution.get("side",-1));local_result["viewer_won"]=local_result["viewer_side"]==int(result.get("winner",-2))
		local_result["reward"]=result.get("individual_rewards",{}).get("player",{}).duplicate(true)
	if external_due and save_enabled and not offline_catchup_active and not _activity_unsaved.is_empty():
		# Another real award, peer receipt, market/social event or deputy change belongs in the
		# newest frozen generation. Never let an older async write clear it.
		_activity_unsaved["generation"]=maxi(int(_activity_unsaved.get("generation",0)),_save_generation+1)
		if _coop_v5 and (guest_completion or market_completion or social_completion) and not affects_human and not action.has("tournament"):
			changed.emit();return
	if (affects_human or action.has("tournament") or (external_due and _activity_unsaved.is_empty())) and save_enabled and not offline_catchup_active:
		if not save_game():
			var buffer:Array=_activity_unsaved.get("presentations",[])
			if present_human:buffer.append(presented.duplicate(true))
			_activity_unsaved={"generation":_save_generation+1,"presentations":buffer}
			notice.emit((save_load_error+" " if not save_load_error.is_empty() else "")+"Результат ожидает сохранения. Новые действия недоступны до успешной записи.")
			changed.emit()
			return
	if present_human and not offline_catchup_active:
		# save_enabled=false is only an explicit in-memory QA mode; production
		# completion signals always follow the successful atomic write.
		_activity_present_outcome(presented,save_enabled)

func _coop_after_social_service(before:Dictionary)->void:
	var coop:Node=get_node_or_null("/root/CoopSession")
	if coop==null or not coop.observe_social_service(before):return
	# Actual expiry/removal at the existing service boundary has no job;
	# persist its factual membership/consent delta, no synthetic receipt.
	if not save_enabled or offline_catchup_active:return
	if not _activity_unsaved.is_empty():
		_activity_unsaved["generation"]=maxi(int(_activity_unsaved.get("generation",0)),_save_generation+1)
		changed.emit();return
	if not save_game():
		_activity_unsaved={"generation":_save_generation+1,"presentations":[]}
		notice.emit("Изменение состава ожидает сохранения совместного мира.")
		changed.emit()

func coop_market_passive_before(at_ms:int)->Dictionary:
	return CoopEconomy.capture_passive(self,at_ms) if _coop_v5 else {}

func coop_after_market_passive(before:Dictionary,at_ms:int)->void:
	if not _coop_v5:return
	var coop:Node=get_node_or_null("/root/CoopSession")
	if coop==null:return
	coop.note_market_change()
	if not coop.observe_market_passive(before,at_ms):return
	# Actual passive claim/expiry has no Scheduler receipt. Persist the
	# separate peer market event in the same verified host generation.
	if not save_enabled or offline_catchup_active:return
	if not _activity_unsaved.is_empty():
		_activity_unsaved["generation"]=maxi(int(_activity_unsaved.get("generation",0)),_save_generation+1)
		changed.emit();return
	if not save_game():
		_activity_unsaved={"generation":_save_generation+1,"presentations":[]}
		notice.emit("Изменение рынка ожидает сохранения совместного мира.")
		changed.emit()

func _activity_flush_pending(generation:int) -> void:
	if _activity_unsaved.is_empty() or generation<int(_activity_unsaved.get("generation",0)):return
	var buffer:Array=_activity_unsaved.get("presentations",[])
	_activity_unsaved.clear()
	if bool(offline_summary.get("done",false)):offline_summary["saved"]=true
	for outcome in buffer:_activity_present_outcome(outcome,true)
	changed.emit()

func _activity_present_outcome(outcome:Dictionary,durable:bool) -> void:
	if offline_catchup_active:return
	var result:Dictionary=outcome.get("result",{})
	var action:Dictionary=outcome.get("action",{})
	var category:=str(outcome.get("category","combat"));var kind:=str(action.get("kind",""))
	outcome["durable"]=durable
	if category!="combat":
		if category=="economy" and kind=="pack_open":pack_opened.emit(result.get("items",[]))
		if category=="economy" and kind=="upgrade":
			notice.emit(("Заточка успешна: +%d. Потрачено %d зол." if bool(result.get("upgraded",false)) else "Заточка не удалась: +%d сохранён. Потрачено %d зол.") % [int(result.get("rank_after",0)),int(result.get("cost",0))])
		elif not bool(result.get("ok",false)):notice.emit(str(result.get("error","Действие недоступно.")))
		elif category=="rest":notice.emit("Отдых завершён: +%d энергии, мир продвинулся на %d мин." % [int(result.get("restored",0)),int(result.get("minutes",0))])
		else:notice.emit(str(result.get("reply",result.get("message","Действие завершено."))))
	elif not bool(action.get("auto_farm",false)) and not result.is_empty():
		if kind=="guild_raid":
			result["raid_presentation"]=RaidPresentation.project(int(action.get("raid_id",-1)),result)
		last_battle=result;battle_started.emit(result)
	activity_completed.emit(outcome)
	changed.emit()

func battle_report_archive() -> Dictionary:
	# No unrelated NPC archive or undurable settlement is visible.
	return _battle_reports.view(not save_enabled)

func actor_in_manual_battle(id: String) -> bool:
	if id.is_empty() or manual_pending.is_empty():
		return false
	var ctx: Dictionary = manual_pending.get("context", {})
	return id == "player" or id == str(ctx.get("npc_id", "")) or id in ctx.get("left_ids", []) or id in ctx.get("right_ids", [])

func _rebuild_actor_index() -> void:
	_actor_index.clear()
	for actor in npcs+peer_actors:
		var id := str(actor.get("id", ""))
		if not id.is_empty():
			_actor_index[id] = actor

func get_actor(id: String) -> Dictionary:
	if id == str(player.get("id", "")):
		return player
	if id.is_empty():
		return {}
	# Index references canonical actor dictionaries; it is derived, never saved.
	if _actor_index.size() != npcs.size()+peer_actors.size():
		_rebuild_actor_index()
	return _actor_index.get(id, {})

func _show_battle(result: Dictionary, action: Dictionary) -> Dictionary:
	if not bool(result.get("ok", result.has("winner"))):
		return result
	last_action = action
	last_battle = result
	if save_enabled and not save_game():
		notice.emit("Бой завершён, но не удалось сохранить прогресс.")
	changed.emit()
	battle_started.emit(result)
	return result

func _guard_battle() -> Dictionary:
	if activity_scheduler_enabled() and activity_busy("player"): return _reject("Герой уже занят другим действием.")
	if offline_catchup_active:
		return _reject("Подождите, мир догоняет реальное время.")
	if player.is_empty():
		return _reject("Сначала создайте героя.")
	if not manual_pending.is_empty():
		return _reject("Сначала завершите текущий ручной бой.")
	return {"ok": true}

func player_dungeon(id: int, stage: int, manual: bool = false, difficulty: String = "normal") -> Dictionary:
	var guard := _guard_battle()
	if not guard["ok"]: return guard
	if activity_scheduler_enabled(): return activity_start_solo(player, "dungeon", {"dungeon_id":id,"stage":stage,"difficulty":difficulty}, true, manual)
	if manual:
		return _start_manual(_dungeon_context(player, id, stage, difficulty))
	var result := do_dungeon(player, id, stage, true, difficulty)
	return _show_battle(result, {"kind": "dungeon", "dungeon_id": id, "stage": stage, "difficulty": difficulty, "progress_key": result.get("progress_key", str(id))})

func player_tower(floor: int, manual: bool = false) -> Dictionary:
	var guard := _guard_battle()
	if not guard["ok"]: return guard
	if activity_scheduler_enabled(): return activity_start_solo(player, "tower", {"floor":floor}, true, manual)
	if manual:
		return _start_manual(_tower_context(player, floor))
	return _show_battle(do_tower(player, floor, true), {"kind": "tower", "floor": floor})

func player_boss(manual: bool = false) -> Dictionary:
	var guard := _guard_battle()
	if not guard["ok"]: return guard
	if activity_scheduler_enabled(): return activity_start_solo(player, "boss", {}, true, manual)
	if manual:
		return _start_manual(_boss_context(player))
	return _show_battle(do_boss(player, true), {"kind": "boss"})

func player_arena(npc_id: String, manual: bool = false) -> Dictionary:
	var guard := _guard_battle()
	if not guard["ok"]: return guard
	if activity_scheduler_enabled(): return activity_start_solo(player, "arena", {"npc_id":npc_id}, true, manual)
	var opponent := get_actor(npc_id)
	if opponent.is_empty() or npc_id == str(player.get("id", "")):
		return _reject("Соперник не найден.")
	if manual:
		return _start_manual({"ok": true, "kind": "arena", "npc_id": npc_id, "title": "Арена · %s" % opponent.get("nick", ""), "enemy": opponent.duplicate(true), "a_power_before": Combat.power(player), "b_power_before": Combat.power(opponent)})
	var result := do_arena(player, opponent, true)
	result["kind"] = "arena"
	result["title"] = "Арена · %s" % opponent.get("nick", "")
	return _show_battle(result, {"kind": "arena", "npc_id": npc_id})

# Ranked team arena has its own persistent ladder, rosters and receipts. Both
# auto and manual paths use the same validated Combat session/settlement.
func team_arena_state(size: int) -> Dictionary:
	if player.is_empty(): return {"ok": false, "error": "Сначала создайте героя."}
	return TeamArena.view(self, player, size)

func _team_arena_action(method: String, args: Array, success: String = "") -> Dictionary:
	if offline_catchup_active or player.is_empty() or not manual_pending.is_empty():
		return _reject("Действие недоступно во время загрузки или ручного боя.")
	var module: Variant = TeamArena
	var full_args: Array = [self, player]
	full_args.append_array(args)
	var result:Dictionary=module.callv(method,full_args)
	if activity_scheduler_enabled() and bool(result.get("pending",false)) and result.has("job_id"): return result
	return _finish_economy(result,success)

func team_arena_create(size: int, name: String) -> Dictionary:
	return _team_arena_action("create", [size, name], "Рейтинговая команда создана.")

func team_arena_recruit(size: int, actor_id: String) -> Dictionary:
	return _team_arena_action("recruit", [size, actor_id], "Приглашение обработано.")

func team_arena_apply(size: int, target_team_id: String) -> Dictionary:
	return _team_arena_action("apply", [size, target_team_id], "Заявка на вступление отправлена.")

func team_arena_decide_application(size: int, actor_id: String, accept: bool) -> Dictionary:
	return _team_arena_action("decide_application", [size, actor_id, accept], "Решение принято.")

func team_arena_leave(size: int) -> Dictionary:
	return _team_arena_action("leave", [size], "Вы покинули команду.")

func team_arena_disband(size: int) -> Dictionary:
	return _team_arena_action("disband", [size], "Команда распущена.")

func team_arena_schedule(size: int, start_hour: int, end_hour: int) -> Dictionary:
	return _team_arena_action("schedule", [size, start_hour, end_hour], "Предложение времени записано.")

func team_arena_approve_defense(size: int, member_ids: Array, formation: Array = []) -> Dictionary:
	return _team_arena_action("approve_defense", [size, member_ids, formation], "Предложение состава защиты записано.")

func team_arena_match(size: int, target_team_id: String = "", manual: bool = false, asynchronous: bool = false) -> Dictionary:
	var guard := _guard_battle()
	if not guard["ok"]: return guard
	var kind := TeamArena.kind(size)
	if kind.is_empty(): return _reject("Доступны только арены 2×2 и 5×5.")
	if activity_scheduler_enabled():
		return _activity_accept_group(TeamArena, TeamArena.start_scheduled(self,player,size,target_team_id,asynchronous,manual), manual)
	if manual:
		return _start_group_manual(TeamArena.begin_manual(self, player, size, target_team_id, asynchronous), kind)
	var result := TeamArena.run_match(self, player, size, target_team_id, asynchronous)
	if not bool(result.get("ok", false)):
		return _reject(str(result.get("error", "Матч недоступен.")))
	farm_enabled = false
	return _show_battle(result, {"kind": kind, "size": size, "target_team_id": str(result.get("team_arena", {}).get("right_id", "")), "asynchronous": asynchronous})

func _set_manual_pending(ctx: Dictionary, session: Dictionary) -> void:
	manual_sequence += 1
	manual_pending = {
		"context": ctx, "session": session, "started_at": time_min,
		"nonce": "manual_%d" % manual_sequence, "revision": 0
	}

func _start_manual(ctx: Dictionary) -> Dictionary:
	if not bool(ctx.get("ok", false)):
		return ctx
	var engine: Variant = Combat
	if not engine.has_method("begin_battle"):
		return _reject("Ручной режим пока недоступен.")
	var kind := str(ctx["kind"])
	var old_energy := _energy_value(player)
	var old_boss_cycle := int(player.get("boss_cycle_attempted", -1))
	if not _consume_energy(player, kind):
		return _reject("Не хватает энергии. Отдохните или ускорьте время.")
	if kind == "boss":
		player["boss_cycle_attempted"] = int(ctx["cycle"])
	if kind in ["dungeon", "tower", "boss"]:
		ctx["activity_receipt_id"] = _new_activity_receipt(player, kind)
	farm_enabled = false
	# Combat owns a serializable RNG state; independent world events cannot reroll
	# a waiting player's tactical decision.
	var old_rng_state := rng.state
	var battle_rng := RandomNumberGenerator.new()
	battle_rng.seed = rng.randi()
	var session: Dictionary = engine.begin_battle([player], [ctx["enemy"]], battle_rng, [str(player["id"])], true)
	if session.is_empty() or not bool(session.get("ok", false)):
		rng.state = old_rng_state
		player["energy"] = old_energy
		player["energy_time"] = time_min
		player["boss_cycle_attempted"] = old_boss_cycle
		return _reject("Не удалось начать бой.")
	_set_manual_pending(ctx, session)
	var snapshot := manual_state()
	if bool(snapshot.get("finished", false)):
		return _finish_manual(engine.battle_result(session))
	if save_enabled and not save_game():
		notice.emit("Бой начат, но не удалось записать его состояние.")
	changed.emit()
	manual_updated.emit(snapshot)
	return {"ok": true, "manual": true, "snapshot": snapshot}

func manual_state() -> Dictionary:
	if manual_pending.is_empty():
		return {}
	var engine: Variant = Combat
	var session: Dictionary = manual_pending.get("session", {})
	var snapshot: Dictionary = engine.battle_snapshot(session)
	snapshot["context"] = manual_pending.get("context", {}).duplicate(true)
	if snapshot["context"].get("kind")=="guild_raid":
		snapshot["raid_presentation"]=RaidPresentation.project(int(snapshot["context"].get("raid_id",-1)),snapshot)
	snapshot["choice"] = engine.battle_choice(session)
	if manual_pending.has("activity_job_id") and activity_scheduler_enabled():
		snapshot["choice"] = ActivityScheduler.manual_choice(self, str(manual_pending["activity_job_id"]))
	return snapshot

func manual_step(target_index: int, skill_id: String) -> Dictionary:
	if activity_scheduler_enabled() and manual_pending.has("activity_job_id"):
		return activity_manual_action(str(manual_pending["activity_job_id"]), "step", target_index, skill_id)
	if offline_catchup_active:
		return _reject("Подождите, мир догоняет реальное время.")
	if manual_pending.is_empty():
		return _reject("Нет активного ручного боя.")
	var engine: Variant = Combat
	var session: Dictionary = manual_pending["session"]
	var step: Dictionary = engine.battle_step(session, target_index, skill_id)
	if not bool(step.get("ok", false)):
		return _reject(str(step.get("error", "Неверное действие.")))
	if bool(step.get("finished", false)):
		return _finish_manual(engine.battle_result(session))
	manual_pending["revision"] = int(manual_pending.get("revision", 0)) + 1
	var snapshot := manual_state()
	if save_enabled and not _save_manual_journal() and not save_game():
		notice.emit("Ход выполнен, но сохранение решения не удалось.")
	changed.emit()
	manual_updated.emit(snapshot)
	return {"ok": true, "manual": true, "snapshot": snapshot}

func manual_auto() -> Dictionary:
	if activity_scheduler_enabled() and manual_pending.has("activity_job_id"):
		return activity_manual_action(str(manual_pending["activity_job_id"]), "auto")
	if offline_catchup_active or manual_pending.is_empty():
		return _reject("Нет доступного ручного боя.")
	var engine: Variant = Combat
	var result: Dictionary = engine.battle_auto(manual_pending["session"])
	return _finish_manual(result)

func manual_forfeit() -> Dictionary:
	if activity_scheduler_enabled() and manual_pending.has("activity_job_id"):
		return activity_manual_action(str(manual_pending["activity_job_id"]), "forfeit")
	if offline_catchup_active or manual_pending.is_empty():
		return _reject("Нет доступного ручного боя.")
	var engine: Variant = Combat
	if not engine.has_method("battle_forfeit"):
		return _reject("Завершите бой вручную или включите авто.")
	var result: Dictionary = engine.battle_forfeit(manual_pending["session"])
	return _finish_manual(result)

func _finish_manual(result: Dictionary) -> Dictionary:
	if manual_pending.is_empty() or not result.has("winner"):
		return _reject("Бой ещё не завершён.")
	var ctx: Dictionary = manual_pending["context"]
	var kind := str(ctx["kind"])
	var action := {"kind": kind}
	match kind:
		"dungeon":
			result = _complete_dungeon(player, ctx, result)
			action["dungeon_id"] = int(ctx["dungeon_id"])
			action["stage"] = int(ctx["stage"])
			action["difficulty"] = str(ctx.get("difficulty", "normal"))
			action["progress_key"] = str(ctx.get("progress_key", str(ctx["dungeon_id"])))
		"tower":
			result = _complete_tower(player, ctx, result)
			action["floor"] = int(ctx["floor"])
		"boss":
			result = _complete_boss(player, ctx, result)
		"arena":
			var opponent := get_actor(str(ctx["npc_id"]))
			if opponent.is_empty():
				return _reject("Соперник не найден.")
			result["a_power_before"] = ctx["a_power_before"]
			result["b_power_before"] = ctx["b_power_before"]
			var world_module: Variant = World
			result = world_module.apply_arena_result(self, player, opponent, result)
			result["kind"] = "arena"
			result["title"] = ctx["title"]
			action["npc_id"] = str(ctx["npc_id"])
		"team_arena_2v2", "team_arena_5v5":
			result = TeamArena.finish_manual(self, ctx, result)
			action["size"] = int(ctx.get("size", 0))
			action["target_team_id"] = str(ctx.get("right_team_id", ""))
			action["asynchronous"] = bool(ctx.get("asynchronous", false))
		"party_dungeon":
			var module: Variant = _party_script()
			if module == null:
				return _reject("Отряд не найден.")
			result = module.finish_manual(self, ctx, result)
			result["kind"] = "party_dungeon"
			action["dungeon_id"] = int(ctx.get("dungeon_id", 0))
			action["stage"] = int(ctx.get("stage", 1))
			action["difficulty"] = str(ctx.get("difficulty", "normal"))
			action["member_ids"] = ctx.get("left_ids", []).duplicate()
		"guild_raid", "guild_war", "guild_mass_war":
			var module: Variant = Guild
			result = module.finish_manual(self, ctx, result)
			result["kind"] = kind
			action["member_ids"] = ctx.get("left_ids", []).duplicate()
			if kind == "guild_raid":
				action["raid_id"] = int(ctx.get("raid_id", 0))
			else:
				action["target_guild_id"] = str(ctx.get("enemy_guild_id", ""))
		_:
			return _reject("Неизвестный тип боя.")
	if not bool(result.get("ok", true)):
		return result
	manual_pending.clear()
	result["manual_completed"] = true
	return _show_battle(result, action)

func repeat_battle() -> Dictionary:
	match str(last_action.get("kind", "")):
		"dungeon":
			return player_dungeon(int(last_action.get("dungeon_id", 0)), int(last_action.get("stage", 1)), false, str(last_action.get("difficulty", "normal")))
		"tower":
			return player_tower(int(last_action.get("floor", 1)))
		"arena":
			return player_arena(str(last_action.get("npc_id", "")))
		"boss":
			return player_boss()
		"team_arena_2v2", "team_arena_5v5":
			return team_arena_match(int(last_action.get("size", 0)), str(last_action.get("target_team_id", "")), false, bool(last_action.get("asynchronous", false)))
		"guild_raid":
			return guild_raid(int(last_action.get("raid_id", 0)), last_action.get("member_ids", []))
		"guild_war":
			return guild_war(str(last_action.get("target_guild_id", "")), last_action.get("member_ids", []))
		"guild_mass_war":
			return guild_mass_war(str(last_action.get("target_guild_id", "")), last_action.get("member_ids", []))
		"party_dungeon":
			return party_dungeon(int(last_action.get("dungeon_id", 0)), int(last_action.get("stage", 1)), false, str(last_action.get("difficulty", "normal")), last_action.get("member_ids", []))
	return _reject("Сначала проведите бой.")

func set_auto_farm(on: bool) -> void:
	if offline_catchup_active or not manual_pending.is_empty():
		return
	if not on:
		farm_enabled = false
		changed.emit()
		return
	if str(last_action.get("kind", "")) != "dungeon":
		_reject("Автофарм доступен только для пройденных этапов подземелий.")
		return
	var cleared := int(player.get("progress", {}).get(str(last_action.get("progress_key", str(last_action.get("dungeon_id", 0)))), 0))
	if int(last_action.get("stage", 1)) > cleared:
		_reject("Сначала пройдите этап вручную.")
		return
	farm_enabled = true
	_next_farm = time_min + _farm_interval()
	changed.emit()

func _farm_interval() -> float:
	return maxf(2.0, 6.0 - float(player.get("vip", 0)) * 0.35)

func _run_farm() -> void:
	_next_farm = time_min + _farm_interval()
	if last_action.get("kind") != "dungeon":
		farm_enabled = false
		return
	if energy_of() < int(ENERGY_COST["dungeon"]):
		# Auto farm automatically waits for genuine energy recovery. No free loot.
		return
	if activity_scheduler_enabled():
		if not activity_busy("player"):
			activity_start_solo(player,"dungeon",{"dungeon_id":int(last_action.get("dungeon_id",0)),"stage":int(last_action.get("stage",1)),"difficulty":str(last_action.get("difficulty","normal")),"auto_farm":true},false,false)
		return
	var result := do_dungeon(player, int(last_action.get("dungeon_id", 0)), int(last_action.get("stage", 1)), false, str(last_action.get("difficulty", "normal")))
	if not bool(result.get("ok", false)):
		farm_enabled = false
		return
	var reward: Dictionary = result.get("reward", {})
	add_event("Автофарм", "%s: %s%s" % [result.get("title", "Подземелье"), "победа" if int(result.get("winner", 1)) == 0 else "поражение", " · +%s золота, +%s опыта" % [reward.get("gold", 0), reward.get("xp", 0)] if int(result.get("winner", 1)) == 0 else ""])

func arena_opponents() -> Array:
	return [] if player.is_empty() else World.arena_opponents(self, player, 5)

func leaderboard(by: String = "rating", limit: int = 20) -> Array:
	return [] if player.is_empty() else World.leaderboard(self, by, limit)

func online_count() -> int:
	return 0 if player.is_empty() else World.online_count(self)

func league(rating: int) -> String:
	return World.league(rating)

# Every real economy request uses the same timed escrow path for player/NPC.
# Immediate legacy path below remains for old core tests while staged gate false.
func activity_start_economy(actor: Dictionary, kind: String, args: Dictionary = {}) -> Dictionary:
	if not activity_scheduler_enabled() or actor.is_empty(): return _actor_error(actor,"Экономическое действие недоступно.")
	var id := str(actor.get("id",""))
	if id == "player" and (offline_catchup_active or not _activity_unsaved.is_empty()): return _reject("Сначала завершите сохранение или загрузку.")
	var started := TimedEconomy.start_scheduled(self,actor,kind,args)
	if not bool(started.get("ok",false)): return _actor_error(actor,str(started.get("error","Действие недоступно.")))
	if not bool(started.get("pending",false)): return started
	if id == "player":
		if save_enabled and not offline_catchup_active and not save_game():
			if not TimedEconomy.rollback_scheduled_start(self,str(started["job_id"])): push_error("Не удалось вернуть резерв экономики.")
			return _reject("Не удалось записать резерв операции. Повторите после сохранения.")
		notice.emit("Действие начато.");changed.emit()
	return started

func group_start_scheduled(actor: Dictionary,kind: String,args: Dictionary) -> Dictionary:
	if not activity_scheduler_enabled() or actor.is_empty(): return _actor_error(actor,"Групповое действие недоступно.")
	var id := str(actor.get("id",""))
	if id == "player" and (offline_catchup_active or not _activity_unsaved.is_empty()): return _reject("Сначала завершите сохранение или загрузку.")
	var started := GroupTiming.start_scheduled(self,actor,kind,args)
	if not bool(started.get("ok",false)): return _actor_error(actor,str(started.get("error","Групповое действие недоступно.")))
	if id == "player":
		if save_enabled and not offline_catchup_active and not save_game():
			if not GroupTiming.rollback_scheduled_start(self,str(started["job_id"])): push_error("Не удалось вернуть групповой резерв.")
			return _reject("Не удалось записать резерв группового действия.")
		changed.emit()
	started["pending"]=true
	return started

func activity_start_simple(actor: Dictionary,kind: String,ctx: Dictionary) -> Dictionary:
	if not activity_scheduler_enabled() or actor.is_empty() or not kind in ["formation","chat_reply"]: return _actor_error(actor,"Действие недоступно.")
	if ctx.get("adapter")=="world_dialogue_v1" and not _activity_clock_error.is_empty():return _actor_error(actor,"Игровые часы остановлены из-за ошибки.")
	if kind=="chat_reply" and _coop_npc_reply_has_peer(ctx,coop_accounts):return _actor_error(actor,"Реплики от имени реального игрока недоступны.")
	var id := str(actor.get("id",""))
	if id == "player" and (offline_catchup_active or not _activity_unsaved.is_empty()): return _reject("Сначала завершите сохранение или загрузку.")
	if activity_busy(id) or not is_same(actor,get_actor(id)): return _actor_error(actor,"Герой уже занят другим действием.")
	var context := ctx.duplicate(true);context["actor_id"] = id
	if context.get("adapter")=="world_dialogue_v1":
		var intent: Variant = context.get("intent")
		if kind!="chat_reply" or id!="player" or not intent is Dictionary or not intent.get("audience") is Dictionary:return _reject("Некорректный резерв реплики.")
		var prepared: Dictionary = _provenance.prepare_dialogue(self,str(intent.get("target","")),str(intent.get("id","")),str(intent.get("source_id","")),str(intent["audience"].get("kind","")))
		if not prepared.get("ok",false) or prepared["context"]!=context:return _reject("Контекст реплики уже недоступен.")
	var started := ActivityScheduler.reserve_activity(self,kind,context,[id])
	if not bool(started.get("ok",false)): return started
	if id == "player":
		if save_enabled and not offline_catchup_active and not save_game():
			ActivityScheduler.rollback_start(self,str(started["job_id"]))
			return _reject("Не удалось записать резерв действия.")
		changed.emit()
	started["pending"] = true
	return started

func team_arena_set_attendance(window_key: String,attend: bool) -> Dictionary:
	if activity_scheduler_enabled(): return group_start_scheduled(player,"team_attendance",{"window_key":window_key,"attend":attend})
	return _finish_economy(TeamArena.set_attendance(self,player,window_key,attend))

func _finish_economy(result: Dictionary, success_text: String = "", durable: bool = true) -> Dictionary:
	if not bool(result.get("ok", false)):
		notice.emit(str(result.get("error", "Действие недоступно.")))
	else:
		if save_enabled and not (save_game() if durable else request_save()):
			notice.emit("Действие выполнено, но сохранение не удалось.")
		elif not success_text.is_empty():
			notice.emit(success_text)
		changed.emit()
	return result

# Durable player economy actions are synchronous. Capture only the state the
# operation can mutate, not the whole NPC world. Keep canonical actor/guild
# Dictionary identities (the actor index and live UI refer to those objects).
func _economy_checkpoint(actor_ids: Array = [], affected_guilds: Array = [], include_guilds: bool = false, include_auction: bool = false) -> Dictionary:
	if not save_enabled:
		return {}
	var actors: Array = []
	var seen := {}
	for id in ["player"] + actor_ids:
		if seen.has(id):
			continue
		seen[id] = true
		var actor := get_actor(str(id))
		if not actor.is_empty():
			actors.append({"target": actor, "state": actor.duplicate(true)})
	var before := {"actors": actors, "rng_state": rng.state, "events": events.duplicate(), "chat": chat.duplicate(), "rare_drops": rare_drops.duplicate()}
	if include_guilds:
		before["guild_refs"] = guilds.duplicate()
		var records: Array = []
		for guild in affected_guilds:
			if not guild.is_empty():
				records.append({"target": guild, "state": guild.duplicate(true)})
		before["guild_records"] = records
	if include_auction:
		before["auction"] = auction_state.duplicate(true)
	return before

func _rollback_economy(before: Dictionary) -> void:
	for record in before["actors"]:
		var actor: Dictionary = record["target"]
		actor.clear()
		actor.merge(record["state"], true)
	if before.has("guild_refs"):
		for record in before["guild_records"]:
			var guild: Dictionary = record["target"]
			guild.clear()
			guild.merge(record["state"], true)
		guilds.assign(before["guild_refs"])
	if before.has("auction"):
		auction_state.clear()
		auction_state.merge(before["auction"], true)
	# Log/reward helpers append/remove records, rather than editing old entries.
	events.assign(before["events"])
	chat.assign(before["chat"])
	rare_drops.assign(before["rare_drops"])
	rng.state = int(before["rng_state"])

func _finish_durable_economy(result: Dictionary, before: Dictionary, success_text: String = "", reveal_pack: bool = false) -> Dictionary:
	if not bool(result.get("ok", false)):
		return _finish_economy(result)
	if save_enabled and not save_game():
		_rollback_economy(before)
		changed.emit()
		return _reject("Не удалось сохранить действие. Изменения отменены.")
	# Publish the successful result only after the actual atomic commit. QA
	# sessions with persistence explicitly disabled keep their previous behavior.
	if reveal_pack:
		pack_opened.emit(result.get("items", []))
	if not success_text.is_empty():
		notice.emit(success_text)
	changed.emit()
	return result

func set_combat_formation(value: String) -> Dictionary:
	if offline_catchup_active or player.is_empty() or not manual_pending.is_empty():
		return _reject("Расстановку нельзя изменить в незавершённом бою или во время загрузки.")
	if not value in ["auto", "front", "back"]:
		return _reject("Неизвестная позиция в строю.")
	if activity_scheduler_enabled(): return activity_start_simple(player,"formation",{"kind":"formation","value":value})
	player["combat_formation"] = value
	return _finish_economy({"ok": true, "formation": value}, "Личное предпочтение строя сохранено. На командной арене согласованная расстановка имеет приоритет; фактический ряд зависит от состава.", false)

func equip(item_id: String) -> Dictionary:
	if activity_scheduler_enabled(): return activity_start_economy(player,"equip",{"item_id":item_id})
	if offline_catchup_active or player.is_empty() or not manual_pending.is_empty():
		return _reject("Действие недоступно во время загрузки или ручного боя.")
	return _finish_economy(Economy.equip(player, item_id), "Экипировка изменена.", false)

func quick_equip() -> Dictionary:
	if activity_scheduler_enabled(): return activity_start_economy(player,"quick_equip",{})
	if offline_catchup_active or player.is_empty() or not manual_pending.is_empty():
		return _reject("Действие недоступно во время загрузки или ручного боя.")
	return _finish_economy(Economy.quick_equip(player), "Подобрана лучшая экипировка.", false)

func sell(item_id: String) -> Dictionary:
	if activity_scheduler_enabled(): return activity_start_economy(player,"sell",{"item_id":item_id})
	if offline_catchup_active or player.is_empty() or not manual_pending.is_empty():
		return _reject("Действие недоступно во время загрузки или ручного боя.")
	var before := _economy_checkpoint()
	return _finish_durable_economy(Economy.sell(player, item_id), before, "Предмет продан.")

func sell_rarity(rarity: int) -> Dictionary:
	if activity_scheduler_enabled(): return activity_start_economy(player,"sell_rarity",{"rarity":rarity})
	if offline_catchup_active or player.is_empty() or not manual_pending.is_empty():
		return _reject("Действие недоступно во время загрузки или ручного боя.")
	var before := _economy_checkpoint()
	return _finish_durable_economy(Economy.sell_rarity(player, rarity), before, "Продажа завершена.")

func upgrade(item_id: String) -> Dictionary:
	if activity_scheduler_enabled(): return activity_start_economy(player,"upgrade",{"item_id":item_id})
	if offline_catchup_active or player.is_empty() or not manual_pending.is_empty():
		return _reject("Действие недоступно во время загрузки или ручного боя.")
	# A failed paid attempt is also a real completed transaction. Persist both
	# the actual world RNG and debit, or roll back the in-memory actor and RNG
	# if the atomic save cannot be committed. No free reroll after reload.
	var before: Dictionary = player.duplicate(true)
	var rng_before: int = rng.state
	var result: Dictionary = Economy.upgrade(player, item_id, rng)
	if not bool(result.get("ok", false)):
		return _finish_economy(result)
	if save_enabled and not save_game():
		player.clear(); player.merge(before, true)
		rng.state = rng_before
		changed.emit()
		return _reject("Не удалось записать заточку. Золото, предмет и результат попытки не изменены.")
	if bool(result.get("upgraded", false)):
		notice.emit("Заточка успешна: +%d. Потрачено %d зол." % [int(result["rank_after"]), int(result["cost"])])
	else:
		notice.emit("Заточка не удалась: +%d сохранён. Потрачено %d зол." % [int(result["rank_after"]), int(result["cost"])])
	changed.emit()
	return result

func open_pack(pack_id: String, count: int = 1) -> Dictionary:
	if activity_scheduler_enabled(): return activity_start_economy(player,"pack_open",{"pack_id":pack_id,"count":count})
	if offline_catchup_active or player.is_empty() or not manual_pending.is_empty():
		return _reject("Действие недоступно во время загрузки или ручного боя.")
	var before := _economy_checkpoint()
	var result: Dictionary = Economy.open_pack(player, pack_id, count, calendar_minutes(), rng)
	if bool(result.get("ok", false)):
		notify_reward(player, result)
	return _finish_durable_economy(result, before, "", true)

func buy_pack(pack_id: String, count: int = 1) -> Dictionary:
	if activity_scheduler_enabled(): return activity_start_economy(player,"pack_buy",{"pack_id":pack_id,"count":count})
	if offline_catchup_active or player.is_empty() or not manual_pending.is_empty():
		return _reject("Действие недоступно во время загрузки или ручного боя.")
	var before := _economy_checkpoint()
	return _finish_durable_economy(Economy.purchase_pack(player, pack_id, count), before, "Ключи приобретены.")

func buy_gear(slot: String) -> Dictionary:
	if activity_scheduler_enabled(): return activity_start_economy(player,"buy_gear",{"slot":slot})
	if offline_catchup_active or player.is_empty() or not manual_pending.is_empty():
		return _reject("Действие недоступно во время загрузки или ручного боя.")
	var before := _economy_checkpoint()
	return _finish_durable_economy(Economy.buy_gear(player, slot, rng), before, "Предмет куплен.")

func unequip(slot: String) -> Dictionary:
	if activity_scheduler_enabled(): return activity_start_economy(player,"unequip",{"slot":slot})
	if offline_catchup_active or player.is_empty() or not manual_pending.is_empty():
		return _reject("Действие недоступно во время загрузки или ручного боя.")
	return _finish_economy(Economy.unequip(player, slot), "Предмет снят.", false)

func buy_crystals(offer_id: String, count: int = 1) -> Dictionary:
	if activity_scheduler_enabled(): return activity_start_economy(player,"buy_crystals",{"offer_id":offer_id,"count":count})
	if offline_catchup_active or player.is_empty() or not manual_pending.is_empty():
		return _reject("Действие недоступно во время загрузки или ручного боя.")
	var before := _economy_checkpoint()
	var old_vip := int(player.get("vip", 0))
	var result: Dictionary = Economy.buy_crystals(player, offer_id, count)
	if bool(result.get("ok", false)) and int(player.get("vip", 0)) > old_vip:
		add_event("VIP", "%s повысил VIP до %d!" % [player.get("nick", ""), player.get("vip", 0)])
	return _finish_durable_economy(result, before, "Виртуальная покупка завершена. Реальных платежей нет.")

func claim_daily() -> Dictionary:
	if activity_scheduler_enabled(): return activity_start_economy(player,"daily",{})
	if offline_catchup_active or player.is_empty() or not manual_pending.is_empty():
		return _reject("Действие недоступно во время загрузки или ручного боя.")
	var before := _economy_checkpoint()
	var reward: Dictionary = Economy.claim_daily(player, calendar_minutes())
	if bool(reward.get("ok", false)):
		notify_reward(player, reward)
	return _finish_durable_economy(reward, before, "Ежедневный подарок получен.")

func cosmetics_catalog() -> Array:
	var module: Variant = Economy
	if player.is_empty() or not module.has_method("cosmetics_catalog"):
		return []
	return module.cosmetics_catalog(player)

func equip_cosmetic(slot: String, cosmetic_id: String) -> Dictionary:
	if activity_scheduler_enabled(): return activity_start_economy(player,"cosmetic_equip",{"slot":slot,"cosmetic_id":cosmetic_id})
	if offline_catchup_active or player.is_empty() or not manual_pending.is_empty():
		return _reject("Действие недоступно во время загрузки или ручного боя.")
	var module: Variant = Economy
	if not module.has_method("equip_cosmetic"):
		return _reject("Облики пока недоступны.")
	return _finish_economy(module.equip_cosmetic(player, slot, cosmetic_id), "Облик изменён.", false)

func select_title(title: String) -> Dictionary:
	if activity_scheduler_enabled(): return activity_start_economy(player,"title_equip",{"title":title})
	if offline_catchup_active or player.is_empty() or not manual_pending.is_empty():
		return _reject("Действие недоступно во время загрузки или ручного боя.")
	if not title.is_empty() and not title in player.get("titles", []):
		return _reject("Это звание ещё не получено.")
	player["active_title"] = title
	return _finish_economy({"ok": true}, "Звание изменено.", false)

func tower_milestone_catalog() -> Array:
	var module: Variant = Economy
	if player.is_empty() or not module.has_method("tower_milestone_catalog"):
		return []
	return module.tower_milestone_catalog(player)

func claim_tower_milestone(floor: int) -> Dictionary:
	if activity_scheduler_enabled(): return activity_start_economy(player,"tower_claim",{"floor":floor})
	if offline_catchup_active or player.is_empty() or not manual_pending.is_empty():
		return _reject("Действие недоступно во время загрузки или ручного боя.")
	var module: Variant = Economy
	if not module.has_method("award_tower_milestone"):
		return _reject("Награды башни пока недоступны.")
	var before := _economy_checkpoint()
	return _finish_durable_economy(module.award_tower_milestone(player, floor), before, "Награда этапа башни получена.")

func collection_catalog() -> Array:
	var module: Variant = Economy
	if player.is_empty() or not module.has_method("collection_catalog"):
		return []
	return module.collection_catalog(player)

func claim_collection(collection_id: String) -> Dictionary:
	if activity_scheduler_enabled(): return activity_start_economy(player,"collection_claim",{"collection_id":collection_id})
	if offline_catchup_active or player.is_empty() or not manual_pending.is_empty():
		return _reject("Действие недоступно во время загрузки или ручного боя.")
	var module: Variant = Economy
	if not module.has_method("claim_collection"):
		return _reject("Коллекции пока недоступны.")
	var before := _economy_checkpoint()
	var result: Dictionary = module.claim_collection(player, collection_id)
	if bool(result.get("ok", false)):
		notify_reward(player, result)
	return _finish_durable_economy(result, before, "Награда коллекции получена.")

func _ensure_season() -> void:
	var module: Variant = World
	if module.has_method("ensure_season"):
		module.ensure_season(self)

func tournament_register(kind:String)->Dictionary:
	return TournamentAdapter.register_player(self,kind)

func tournament_rsvp(kind:String,match_id:String,yes:bool)->Dictionary:
	return TournamentAdapter.rsvp_player(self,kind,match_id,yes)

func tournament_view()->Dictionary:
	return TournamentAdapter.view(self)

func tournament_status(kind:String,epoch_id:String="")->Dictionary:
	return TournamentAdapter.status(self,kind,epoch_id)

# Internal bridge invoked by Guild before any reservation and while the
# exact canonical start/rollback owns all actors. No UI calls these methods.
func tournament_authorize_reservation(actor:Dictionary,kind:String,parameters:Dictionary)->Dictionary:
	return TournamentAdapter.authorize(self,actor,kind,parameters)

func tournament_bind_reservation(id:String)->bool:
	return TournamentAdapter.bind(self,id)

func tournament_can_unbind_reservation(id:String,ctx:Dictionary)->bool:
	return TournamentAdapter.can_unbind(self,id,ctx)

func tournament_unbind_reservation(id:String,ctx:Dictionary)->bool:
	return TournamentAdapter.unbind(self,id,ctx)

func raid_presentation_view(raid_id:int,combat:Dictionary,visible_events:int=-1)->Dictionary:
	return RaidPresentation.project(raid_id,combat,visible_events)

func raid_replay_cue(raid_id:int,combat:Dictionary,event_index:int)->Dictionary:
	return RaidPresentation.replay_cue(raid_id,combat,event_index)

func _guild_script() -> Variant:
	return Guild

func _guild_action(method: String, args: Array, success: String = "") -> Dictionary:
	if activity_scheduler_enabled() and not _activity_unsaved.is_empty():return _reject("Сначала завершите сохранение.")
	if offline_catchup_active or player.is_empty() or not manual_pending.is_empty():
		return _reject("Действие недоступно во время загрузки или ручного боя.")
	var module: Variant = _guild_script()
	if module == null:
		return _reject("Гильдии пока недоступны.")
	var full_args: Array = [self, player]
	full_args.append_array(args)
	# Founding/dissolution, treasury and physical loot have immediate
	# economic consequences. Founding also removes pending requests across
	# guilds; grants/allocation/leave may change other members and relations.
	var local_guild:Dictionary=Guild.guild_of(self,player)
	var deputy_sensitive:bool=not str(local_guild.get("deputy_id","")).is_empty() and method in ["kick","set_rank","accept_invite"]
	if not activity_scheduler_enabled() and (method in ["create", "leave", "contribute", "invest", "grant_treasury", "allocate_loot", "set_deputy"] or deputy_sensitive):
		var own: Dictionary = Guild.guild_of(self, player)
		var affected: Array = guilds if method in ["create","accept_invite"] else [own]
		var actor_ids: Array = own.get("members", []) if method in ["leave", "grant_treasury", "allocate_loot", "kick", "set_rank", "accept_invite"] else []
		var before := _economy_checkpoint(actor_ids, affected, true)
		return _finish_durable_economy(module.callv(method, full_args), before, success)
	if method in ["tactics_offer","tactics_revoke"]:
		if not _activity_clock_error.is_empty():return _reject("Игровые часы остановлены из-за ошибки.")
		var own:Dictionary=Guild.guild_of(self,player)
		var before:=_economy_checkpoint([],[own],true)
		return _finish_durable_economy(module.callv(method,full_args),before,success)
	var result: Dictionary = module.callv(method, full_args)
	if activity_scheduler_enabled() and bool(result.get("pending",false)) and result.has("job_id"):
		if save_enabled and not offline_catchup_active and not save_game():
			if not Guild.rollback_scheduled_action_start(self,str(result["job_id"])): push_error("Не удалось вернуть резерв гильдии.")
			return _reject("Не удалось записать резерв гильдейского действия.")
		changed.emit()
		return result
	return _finish_economy(result, success)

func guild_create(guild_name: String, open: bool = true) -> Dictionary:
	return _guild_action("create", [guild_name, open], "Гильдия основана.")

func guild_apply(guild_id: String) -> Dictionary:
	return _guild_action("apply", [guild_id], "Заявка отправлена.")

func guild_leave() -> Dictionary:
	return _guild_action("leave", [], "Вы покинули гильдию.")

func guild_invite(target_id: String) -> Dictionary:
	return _guild_action("invite", [target_id], "Приглашение отправлено.")

func guild_accept_invite(guild_id: String) -> Dictionary:
	return _guild_action("accept_invite", [guild_id], "Приглашение принято.")

func guild_decide_application(applicant_id: String, accept: bool) -> Dictionary:
	return _guild_action("decide_application", [applicant_id, accept], "Решение принято.")

func guild_kick(target_id: String) -> Dictionary:
	return _guild_action("kick", [target_id], "Участник исключён из состава.")

func guild_set_rank(target_id: String, rank: String) -> Dictionary:
	return _guild_action("set_rank", [target_id, rank], "Ранг обновлён.")

func guild_set_deputy(target_id:String,appoint:bool)->Dictionary:
	if not _activity_clock_error.is_empty():return _reject("Игровые часы остановлены из-за ошибки.")
	return _guild_action("set_deputy",[target_id,appoint],"Заместитель назначен." if appoint else "Полномочия заместителя отозваны.")

func guild_contribute(gold: int) -> Dictionary:
	return _guild_action("contribute", [gold], "Золото внесено в казну.")

func guild_invest(amount: int) -> Dictionary:
	return _guild_action("invest", [amount], "Казна вложена в развитие гильдии.")

func guild_grant_treasury(target_id: String, amount: int) -> Dictionary:
	return _guild_action("grant_treasury", [target_id, amount], "Золото выдано из казны.")

func guild_allocate_loot(item_id: String, target_id: String) -> Dictionary:
	return _guild_action("allocate_loot", [item_id, target_id], "Трофей выдан участнику.")

func guild_set_recruit_policy(target: int, strategy: String, open_guild: Variant = null, min_level: int = -1) -> Dictionary:
	return _guild_action("set_recruit_policy", [target, strategy, open_guild, min_level], "Политика набора обновлена.")

func guild_set_attendance(plan_id: String, attend: bool) -> Dictionary:
	return _guild_action("set_attendance", [plan_id, attend], "Участие в календаре обновлено.")

func guild_set_loot_policy(policy: String) -> Dictionary:
	return _guild_action("set_loot_policy", [policy], "Правила распределения трофеев обновлены.")

func guild_tactics_offer(target_id:String)->Dictionary:
	return _guild_action("tactics_offer",[target_id],"Предложение командования отправлено NPC.")
func guild_tactics_revoke()->Dictionary:
	return _guild_action("tactics_revoke",[],"Назначение отозвано для будущих боёв.")
func guild_tactics_preview(kind:String,target:Variant,member_ids:Array=[],manual:bool=false)->Dictionary:
	if not _activity_clock_error.is_empty():return _reject("Игровые часы остановлены из-за ошибки.")
	var guard:=_guard_battle()
	if not guard["ok"]:return guard
	if not activity_scheduler_enabled() or not kind in Guild.COMBAT_KINDS:return _reject("Канонический план недоступен.")
	var parameters:Dictionary={"member_ids":member_ids.duplicate(),"attend_human":true}
	if kind=="guild_raid":
		if not target is int:return _reject("Неизвестный рейд.")
		parameters["raid_id"]=target
	else:
		if not target is String:return _reject("Неизвестная гильдия.")
		parameters["target_guild_id"]=target
	return Guild.tactics_preview(self,player,kind,parameters,manual)

func guild_tactics_book(kind:String,target:Variant,member_ids:Array,manual:bool,seal:String)->Dictionary:
	if not _activity_clock_error.is_empty():return _reject("Игровые часы остановлены из-за ошибки.")
	var guard:=_guard_battle()
	if not guard["ok"]:return guard
	if not activity_scheduler_enabled() or not kind in Guild.COMBAT_KINDS:return _reject("Канонический план недоступен.")
	var parameters:Dictionary={"member_ids":member_ids.duplicate(),"attend_human":true,"tactic_seal":seal}
	if kind=="guild_raid":
		if not target is int:return _reject("Неизвестный рейд.")
		parameters["raid_id"]=target
	else:
		if not target is String:return _reject("Неизвестная гильдия.")
		parameters["target_guild_id"]=target
	return _activity_accept_group(Guild,Guild.start_scheduled(self,player,kind,parameters,manual),manual)

func _activity_accept_group(module: Variant, started: Dictionary, manual: bool) -> Dictionary:
	if not bool(started.get("ok", false)): return _reject(str(started.get("error", "Действие недоступно.")))
	var old_speed := time_scale;var old_farm := farm_enabled
	if manual and not _coop_v5 and time_scale != 0: time_scale = 1
	farm_enabled = false
	if save_enabled and not offline_catchup_active and not save_game():
		if not module.rollback_scheduled_start(self, str(started["job_id"])): push_error("Не удалось восстановить резерв группы после ошибки сохранения.")
		time_scale = old_speed;farm_enabled = old_farm
		return _reject("Не удалось сохранить резерв группы.")
	started["pending"] = true
	changed.emit()
	return started

func _start_group_manual(prepared: Dictionary, kind: String) -> Dictionary:
	if not bool(prepared.get("ok", false)):
		return _reject(str(prepared.get("error", "Групповой бой недоступен.")))
	var ctx: Dictionary = prepared.get("context", {})
	var session: Dictionary = prepared.get("session", {})
	if ctx.is_empty() or session.is_empty() or not bool(session.get("ok", false)):
		return _reject("Не удалось собрать отряд.")
	ctx["kind"] = kind
	if not ctx.has("title"):
		if kind == "guild_raid":
			var catalog: Array = Guild.raid_catalog()
			var raid_id := int(ctx.get("raid_id", 0))
			ctx["title"] = "Рейд · %s" % catalog[raid_id].get("name", "") if raid_id >= 0 and raid_id < catalog.size() else "Рейд гильдии"
		elif kind == "party_dungeon":
			ctx["title"] = "Совместное подземелье"
		else:
			ctx["title"] = "Война гильдий"
	farm_enabled = false
	_set_manual_pending(ctx, session)
	var snapshot := manual_state()
	if bool(snapshot.get("finished", false)):
		var engine: Variant = Combat
		return _finish_manual(engine.battle_result(session))
	if save_enabled and not save_game():
		notice.emit("Отряд собран, но не удалось записать его состояние.")
	changed.emit()
	manual_updated.emit(snapshot)
	return {"ok": true, "manual": true, "snapshot": snapshot}

func guild_raid(raid_id: int, member_ids: Array = [], manual: bool = false) -> Dictionary:
	var guard := _guard_battle()
	if not guard["ok"]: return guard
	if activity_scheduler_enabled(): return _activity_accept_group(Guild,Guild.start_scheduled(self,player,"guild_raid",{"raid_id":raid_id,"member_ids":member_ids,"attend_human":true},manual),manual)
	if manual:
		var module: Variant = Guild
		if not module.has_method("begin_manual_raid"):
			return _reject("Ручной рейд пока недоступен.")
		return _start_group_manual(module.begin_manual_raid(self, player, raid_id, member_ids), "guild_raid")
	var result: Dictionary = Guild.raid(self, player, raid_id, member_ids)
	if not bool(result.get("ok", false)):
		return _reject(str(result.get("error", "Рейд недоступен.")))
	result["kind"] = "guild_raid"
	return _show_battle(result, {"kind": "guild_raid", "raid_id": raid_id, "member_ids": member_ids.duplicate()})

func guild_war(target_guild_id: String, member_ids: Array = [], manual: bool = false) -> Dictionary:
	var guard := _guard_battle()
	if not guard["ok"]: return guard
	if activity_scheduler_enabled(): return _activity_accept_group(Guild,Guild.start_scheduled(self,player,"guild_war",{"target_guild_id":target_guild_id,"member_ids":member_ids,"attend_human":true},manual),manual)
	if manual:
		var module: Variant = Guild
		if not module.has_method("begin_manual_war"):
			return _reject("Ручная война пока недоступна.")
		return _start_group_manual(module.begin_manual_war(self, player, target_guild_id, member_ids), "guild_war")
	var result: Dictionary = Guild.war(self, player, target_guild_id, member_ids)
	if not bool(result.get("ok", false)):
		return _reject(str(result.get("error", "Война недоступна.")))
	result["kind"] = "guild_war"
	return _show_battle(result, {"kind": "guild_war", "target_guild_id": target_guild_id, "member_ids": member_ids.duplicate()})

func guild_mass_war(target_guild_id: String, member_ids: Array = [], manual: bool = false) -> Dictionary:
	var guard := _guard_battle()
	if not guard["ok"]: return guard
	if activity_scheduler_enabled(): return _activity_accept_group(Guild,Guild.start_scheduled(self,player,"guild_mass_war",{"target_guild_id":target_guild_id,"member_ids":member_ids,"attend_human":true},manual),manual)
	var module: Variant = Guild
	if not module.has_method("mass_war") or not module.has_method("begin_manual_mass_war"):
		return _reject("Массовая война пока недоступна.")
	if manual:
		return _start_group_manual(module.begin_manual_mass_war(self, player, target_guild_id, member_ids), "guild_mass_war")
	var result: Dictionary = module.mass_war(self, player, target_guild_id, member_ids)
	if not bool(result.get("ok", false)):
		return _reject(str(result.get("error", "Массовая война недоступна.")))
	result["kind"] = "guild_mass_war"
	return _show_battle(result, {"kind": "guild_mass_war", "target_guild_id": target_guild_id, "member_ids": member_ids.duplicate()})

func _party_script() -> Variant:
	if _party_module == null and ResourceLoader.exists("res://scripts/parties.gd"):
		_party_module = load("res://scripts/parties.gd")
	return _party_module

func _party_action(method: String, args: Array, success: String = "") -> Dictionary:
	if offline_catchup_active or player.is_empty() or not manual_pending.is_empty():
		return _reject("Действие недоступно во время загрузки или ручного боя.")
	var module: Variant = _party_script()
	if module == null:
		return _reject("Отряды пока недоступны.")
	var full_args: Array = [self, player]
	full_args.append_array(args)
	var result: Dictionary = module.callv(method, full_args)
	if activity_scheduler_enabled() and bool(result.get("pending",false)) and result.has("job_id"): return result
	return _finish_economy(result, success)

func party_lfg_candidates(difficulty: String = "normal", dungeon_id: int = 0, stage: int = 1, count: int = 10) -> Array:
	var module: Variant = _party_script()
	return [] if module == null or player.is_empty() else module.lfg_candidates(self, player, difficulty, dungeon_id, stage, count)

func party_create(party_name: String, open_party: bool = true, target_size: int = 3) -> Dictionary:
	return _party_action("create", [party_name, open_party, target_size], "Отряд создан.")

func party_set_goal(dungeon_id: int, stage: int, difficulty: String = "normal", target_size: int = 3, open_party: bool = true) -> Dictionary:
	return _party_action("set_goal", [dungeon_id, stage, difficulty, target_size, open_party], "Цель отряда обновлена.")

func party_join(party_id: String) -> Dictionary:
	return _party_action("join", [party_id], "Заявка на вступление обработана.")

func party_invite(target_id: String) -> Dictionary:
	return _party_action("invite", [target_id], "Приглашение в отряд отправлено.")

func party_respond_invite(party_id: String, accept: bool) -> Dictionary:
	return _party_action("respond_invite", [party_id, accept], "Решение принято.")

func party_decide_application(applicant_id: String, accept: bool) -> Dictionary:
	return _party_action("decide_application", [applicant_id, accept], "Решение принято.")

func party_leave() -> Dictionary:
	return _party_action("leave", [], "Вы покинули отряд.")

func party_kick(target_id: String) -> Dictionary:
	return _party_action("kick", [target_id], "Участник исключён из отряда.")

func party_disband() -> Dictionary:
	return _party_action("disband", [], "Отряд распущен.")

func party_dungeon(id: int, stage: int, manual: bool = false, difficulty: String = "normal", member_ids: Array = []) -> Dictionary:
	var guard := _guard_battle()
	if not guard["ok"]: return guard
	var module: Variant = _party_script()
	if module == null:
		return _reject("Отряды пока недоступны.")
	if activity_scheduler_enabled():
		return _activity_accept_group(module, module.start_scheduled(self,player,id,stage,difficulty,member_ids,manual), manual)
	if manual:
		return _start_group_manual(module.begin_manual(self, player, id, stage, difficulty, member_ids), "party_dungeon")
	var result: Dictionary = module.run_dungeon(self, player, id, stage, difficulty, member_ids)
	if not bool(result.get("ok", false)):
		return _reject(str(result.get("error", "Совместное подземелье недоступно.")))
	result["kind"] = "party_dungeon"
	return _show_battle(result, {"kind": "party_dungeon", "dungeon_id": id, "stage": stage, "difficulty": difficulty, "member_ids": member_ids.duplicate()})

func _auction_script() -> Variant:
	if _auction_module == null and ResourceLoader.exists("res://scripts/auction.gd"):
		_auction_module = load("res://scripts/auction.gd")
	return _auction_module

func _ensure_auction() -> void:
	var module: Variant = _auction_script()
	if module != null:
		module.ensure_state(self)

func _auction_action(method: String, args: Array, success: String = "") -> Dictionary:
	if offline_catchup_active or player.is_empty() or not manual_pending.is_empty():
		return _reject("Действие недоступно во время загрузки или ручного боя.")
	var module: Variant = _auction_script()
	if module == null:
		return _reject("Аукцион пока недоступен.")
	var full_args: Array = [self, player]
	full_args.append_array(args)
	# A bid/settlement may refund the old bidder and credit the seller;
	# save their canonical wallets too, not just the initiating player.
	var actor_ids: Array = []
	if method in ["bid", "buy_now", "cancel"] and not args.is_empty():
		var listings: Variant = auction_state.get("listings", [])
		if listings is Array:
			for listing in listings:
				if listing is Dictionary and str(listing.get("id", "")) == str(args[0]):
					actor_ids = [str(listing.get("seller_id", "")), str(listing.get("bidder_id", ""))]
					break
	var before := _economy_checkpoint(actor_ids, [], false, true)
	var result: Dictionary = module.callv(method, full_args)
	return _finish_durable_economy(result, before, success)

func auction_list(item_id: String, start_price: int, buy_now: int = 0, duration: int = 180) -> Dictionary:
	if activity_scheduler_enabled(): return activity_start_economy(player,"auction_list",{"item_id":item_id,"start_price":start_price,"buy_now":buy_now,"duration":duration})
	return _auction_action("list_item", [item_id, start_price, buy_now, duration], "Лот выставлен.")

func auction_buy(listing_id: String) -> Dictionary:
	if activity_scheduler_enabled(): return activity_start_economy(player,"auction_buy",{"listing_id":listing_id})
	return _auction_action("buy_now", [listing_id], "Лот приобретён.")

func auction_bid(listing_id: String, amount: int) -> Dictionary:
	if activity_scheduler_enabled(): return activity_start_economy(player,"auction_bid",{"listing_id":listing_id,"amount":amount})
	return _auction_action("bid", [listing_id, amount], "Ставка размещена.")

func auction_cancel(listing_id: String) -> Dictionary:
	if activity_scheduler_enabled(): return activity_start_economy(player,"auction_cancel",{"listing_id":listing_id})
	return _auction_action("cancel", [listing_id], "Лот снят.")

func auction_claim_pending() -> Dictionary:
	if activity_scheduler_enabled(): return activity_start_economy(player,"auction_claim",{})
	return _auction_action("claim_pending", [], "Возвраты получены.")

func auction_catalog() -> Array:
	var module: Variant = _auction_script()
	return [] if module == null else module.catalog(self)

func auction_history(actor_id: String = "", limit: int = 100) -> Array:
	var module: Variant = _auction_script()
	return [] if module == null else module.history(self, actor_id, limit)

func _save_absolute() -> String:
	return SaveLease.canonical(save_path)

func _file_identity(path: String) -> String:
	return FileAccess.get_sha256(path) if FileAccess.file_exists(path) else "missing"

func _file_stamp(path:String)->Array:
	if not FileAccess.file_exists(path):return [-1,0]
	var file:=FileAccess.open(path,FileAccess.READ)
	if file==null:return []
	return [file.get_length(),FileAccess.get_modified_time(path)]

func _save_problem(message: String) -> bool:
	save_load_error = message
	push_warning(message)
	return false

func _prepare_save_write() -> bool:
	if _coop_trade_indeterminate:return _save_problem("Обмен ожидает проверки сохранения. Запись запрещена до перезапуска.")
	if _coop_v5 and not PeerTrade.valid_state(coop_trade,CoopTrade.registered_ids(coop_accounts),ActivityScheduler.now_ms(self)):return _save_problem("Некорректный журнал прямого обмена. Запись запрещена.")
	var destination := _save_absolute()
	if _save_conflict_path==destination:return _save_problem("Сохранение изменено вне этого сеанса. Запись запрещена; перезапустите игру.")
	# A live world may be exported to a new (unused) test slot, but may never
	# overwrite an existing slot it has not successfully loaded.
	if _save_expected_path!=destination and FileAccess.file_exists(destination):
		return _save_problem("Сохранение не было успешно открыто. Запись запрещена.")
	if not _save_lease.acquire(destination):return _save_problem(_save_lease.last_error)
	if _save_expected_path!=destination:
		_save_expected_path=destination
		_save_expected_hash="missing"
		_save_expected_stamp=[-1,0]
		_journal_expected_hash=_file_identity(destination+".manual")
	return _save_identity_matches(destination,false)

func _save_identity_matches(destination: String, full_world_hash: bool = true) -> bool:
	# The exclusive lease serializes cooperating clients. Exact on-disk
	# identity additionally prevents stale overwrite after an external edit.
	if destination!=_save_expected_path or not _save_lease.held(destination):
		_save_conflict_path=destination
		return _save_problem("Право записи сохранения утрачено. Файл защищён.")
	# The manual journal is small, and a cooperating writer cannot change
	# the full checkpoint during our lease. Avoid rereading the entire
	# compressed world on every tactical click. If its file metadata has
	# changed, use the same exact hash guard as a full world commit.
	var stamp:=_file_stamp(destination)
	var check_base:=full_world_hash or stamp.is_empty() or stamp!=_save_expected_stamp
	if _save_expected_hash.is_empty() or _journal_expected_hash.is_empty() or (check_base and _file_identity(destination)!=_save_expected_hash) or _file_identity(destination+".manual")!=_journal_expected_hash:
		_save_conflict_path=destination
		return _save_problem("Сохранение изменено вне этого сеанса. Запись запрещена; перезапустите игру.")
	if check_base:_save_expected_stamp=stamp
	return true

func _capture_save_state(timestamp_override: float = -1.0) -> Dictionary:
	var snapshot:Dictionary={
		"version": COOP_SAVE_VERSION if _coop_v5 else SAVE_VERSION,
		"server_name": server_name, "player": player, "npcs": npcs, "guilds": guilds, "parties": parties,
		"manual_pending": manual_pending, "manual_sequence": manual_sequence, "world_nonce": world_nonce,
		"season_state": season_state, "season_days": season_days, "season_tournaments":season_tournaments,
		"auction_state": auction_state, "team_arena_data": team_arena_data, "activity_data": activity_data,
		"battle_reports": _battle_reports.archive_for_save(),
		"provenance": _provenance.archive_for_save(),
		"time_min": time_min, "time_scale": time_scale, "clock_origin_min": clock_origin_min,
		"carry": _carry, "saved_at_unix": Time.get_unix_time_from_system() if timestamp_override < 0.0 else timestamp_override,
		"events": events, "chat": chat, "rare_drops": rare_drops,
		"rng_state": rng.state, "rng_seed": rng.seed,
		"last_action": last_action,
		"last_boss_announced": _last_boss_announced, "last_boss_warning": _last_boss_warning
	}
	if _coop_v5:
		var stored_peers:Array=peer_actors.duplicate(true)
		for a in stored_peers:a["online"]=false # presence is an actual session state, never a saved login
		snapshot["peer_actors"]=stored_peers
		snapshot["coop_accounts"]=coop_accounts
		snapshot["coop_trade"]=coop_trade
	return snapshot

func _coop_save_proof(snapshot:Dictionary)->Dictionary:
	var coop:Node=get_node_or_null("/root/CoopSession")
	if coop==null or str(coop.mode)!="host":return {}
	# Read exact bytes represented by this capture, not a later live ring.
	var activity:Dictionary=snapshot.get("activity_data",{})
	var accounts:Dictionary=snapshot.get("coop_accounts",{}).duplicate(true)
	var jobs:Dictionary={};var peer_ids:Array=[]
	for a in snapshot.get("peer_actors",[]):peer_ids.append(a.get("id",""))
	for acc in accounts.values():
		for id in acc.get("jobs",{}):
			jobs[id]=activity.get("jobs",{}).get(id,{}).duplicate(true)
	var views:Dictionary=CoopEconomy.frozen_views(snapshot)
	var social:Dictionary=CoopSocial.frozen(snapshot)
	for aid in social:
		if views.has(aid):views[aid].merge(social[aid],true)
	return {"world_nonce":snapshot.get("world_nonce",""),"receipts":activity.get("receipts",[]).duplicate(true),"activity_seq":int(activity.get("seq",0)),"accounts":accounts,"peer_ids":peer_ids,"jobs":jobs,"views":views,"trade":CoopTrade.frozen_proof(snapshot)}

func _commit_save_blob(temp_absolute: String, destination_absolute: String, generation: int, clear_journal: bool = false, verified_hash: String = "", report_snapshot: Dictionary = {}, provenance_snapshot: Dictionary = {}, coop_snapshot:Dictionary={}) -> bool:
	# Neither an old background snapshot nor a new write may replace an
	# indeterminate trade's exact on-disk recovery checkpoint.
	if _coop_trade_indeterminate or generation <= _save_committed_generation or destination_absolute != _save_absolute():
		if FileAccess.file_exists(temp_absolute):DirAccess.remove_absolute(temp_absolute)
		return false
	if not _save_identity_matches(destination_absolute):
		if FileAccess.file_exists(temp_absolute):DirAccess.remove_absolute(temp_absolute)
		return false
	var written_hash:=verified_hash if not verified_hash.is_empty() else _file_identity(temp_absolute)
	if written_hash.is_empty() or written_hash=="missing":
		if FileAccess.file_exists(temp_absolute):DirAccess.remove_absolute(temp_absolute)
		return _save_problem("Не удалось подтвердить временное сохранение.")
	var result := DirAccess.rename_absolute(temp_absolute, destination_absolute)
	if result != OK:
		push_warning("Не удалось заменить сохранение: %s" % result)
		if FileAccess.file_exists(temp_absolute):DirAccess.remove_absolute(temp_absolute)
		return false
	_save_expected_hash=written_hash
	_save_expected_stamp=_file_stamp(destination_absolute)
	_save_committed_generation = generation
	save_load_error="" # confirmed identity and successful atomic rename
	if clear_journal:_clear_manual_journal()
	if not report_snapshot.is_empty():_battle_reports.confirm(report_snapshot)
	if not provenance_snapshot.is_empty():_provenance.confirm(provenance_snapshot)
	# Only after the verified atomic rename and matching journal cleanup may
	# a previously failed canonical transaction publish its durable outcome.
	_activity_flush_pending(generation)
	var coop:Node=get_node_or_null("/root/CoopSession")
	if coop!=null and coop.has_method("host_saved"):coop.host_saved(generation,coop_snapshot)
	return true

func save_game(timestamp_override: float = -1.0) -> bool:
	# Explicit saves, combat decisions/settlement, escrow and all irreversible
	# economy operations are synchronous transactions. Background autosave
	# cannot supersede their generations.
	if not save_enabled or player.is_empty() or offline_catchup_active:
		return false
	if not _prepare_save_write():return false
	_save_generation += 1
	var generation := _save_generation
	var destination := _save_absolute()
	var temp := destination + ".sync_%s_%d.tmp" % [_save_lease.token,generation]
	var captured := _capture_save_state(timestamp_override)
	var coop_proof:Dictionary=_coop_save_proof(captured)
	var result := SaveWorker.write_blob(captured, temp)
	if not bool(result.get("ok", false)):
		push_warning(str(result.get("error", "Не удалось сохранить игру.")))
		if FileAccess.file_exists(temp):DirAccess.remove_absolute(temp)
		return false
	_autosave_queued = false
	return _commit_save_blob(temp, destination, generation, manual_pending.is_empty(), str(result.get("sha256","")), captured["battle_reports"],captured["provenance"],coop_proof)

func request_save() -> bool:
	# Coalesced, non-critical autosave: one immutable snapshot per worker;
	# all file compression/IO occurs off the UI/render thread.
	if not save_enabled or player.is_empty() or offline_catchup_active:
		return false
	if not _prepare_save_write():return false
	_save_generation += 1
	if _autosave_thread != null:
		_autosave_queued = true
		return true
	return _start_autosave()

func _start_autosave() -> bool:
	if not save_enabled or player.is_empty() or offline_catchup_active or not _prepare_save_write():
		_autosave_queued = false
		return false
	_autosave_generation = _save_generation
	_autosave_destination = _save_absolute()
	_autosave_temp = _autosave_destination + ".async_%s_%d.tmp" % [_save_lease.token,_autosave_generation]
	# Duplicate on the game thread: no background read of a changing actor,
	# auction escrow, manual combat, or guild roster.
	var frozen := _capture_save_state().duplicate(true)
	_autosave_report_snapshot=frozen["battle_reports"]
	_autosave_provenance_snapshot=frozen["provenance"]
	_autosave_coop_snapshot=_coop_save_proof(frozen)
	var target := _autosave_temp
	_autosave_queued = false
	_autosave_thread = Thread.new()
	var error := _autosave_thread.start(func(): return SaveWorker.write_blob(frozen, target))
	if error != OK:
		_autosave_thread = null
		push_warning("Не удалось запустить фоновое сохранение: %s" % error)
		return false
	return true

func _poll_autosave() -> void:
	if _autosave_thread == null or _autosave_thread.is_alive():
		return
	var result: Variant = _autosave_thread.wait_to_finish()
	_autosave_thread = null
	if result is Dictionary and bool(result.get("ok", false)):
		_commit_save_blob(_autosave_temp, _autosave_destination, _autosave_generation,false,str(result.get("sha256","")),_autosave_report_snapshot,_autosave_provenance_snapshot,_autosave_coop_snapshot)
	else:
		push_warning("Фоновое сохранение не удалось.")
		if FileAccess.file_exists(_autosave_temp):
			DirAccess.remove_absolute(_autosave_temp)
	if _autosave_queued:
		_start_autosave()

func _drain_autosave(commit_latest: bool) -> void:
	# Never leave a worker holding old world data after a load or explicit reset.
	_autosave_queued = false
	if _autosave_thread == null:
		return
	var result: Variant = _autosave_thread.wait_to_finish()
	_autosave_thread = null
	if commit_latest and result is Dictionary and bool(result.get("ok", false)):
		_commit_save_blob(_autosave_temp, _autosave_destination, _autosave_generation,false,str(result.get("sha256","")),_autosave_report_snapshot,_autosave_provenance_snapshot,_autosave_coop_snapshot)
	elif FileAccess.file_exists(_autosave_temp):
		DirAccess.remove_absolute(_autosave_temp)

func _manual_journal_path() -> String:
	return save_path + ".manual"

func _clear_manual_journal() -> void:
	var destination:=_save_absolute()
	var path := destination+".manual"
	if not _save_lease.held(destination) or _save_expected_path!=destination or _file_identity(path)!=_journal_expected_hash:return
	if FileAccess.file_exists(path):DirAccess.remove_absolute(path)
	_journal_expected_hash=_file_identity(path)

func _save_manual_journal() -> bool:
	# The full world/energy reservation was committed at encounter start.
	# During a waiting turn, only the genuine combat session changes. Persist
	# that tiny session atomically without serializing the entire 1000-NPC world.
	if not save_enabled or manual_pending.is_empty() or str(manual_pending.get("nonce", "")).is_empty():
		return false
	var revision := int(manual_pending.get("revision", 0))
	if revision <= 0 or not _prepare_save_write():
		return false
	var payload := {
		"version": SAVE_VERSION, "world_nonce": world_nonce, "nonce": manual_pending["nonce"],
		"revision": revision, "context": manual_pending["context"], "session": manual_pending["session"]
	}
	var destination:=_save_absolute()
	var path := destination+".manual"
	var temp := path + ".%s.tmp"%_save_lease.token
	var large_battle := str(manual_pending.get("context", {}).get("kind", "")) == "guild_mass_war"
	var file := FileAccess.open_compressed(temp, FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD) if large_battle else FileAccess.open(temp, FileAccess.WRITE)
	if file == null:
		return false
	file.store_var(payload, false)
	file.flush()
	var error := file.get_error()
	file = null
	if error != OK:
		DirAccess.remove_absolute(temp)
		return false
	var saved: Variant = _read_save_data(temp)
	if not saved is Dictionary or saved != payload or not _save_identity_matches(destination,false):
		DirAccess.remove_absolute(temp)
		return false
	var written_hash:=_file_identity(temp)
	if written_hash.is_empty() or written_hash=="missing":
		DirAccess.remove_absolute(temp);return false
	if DirAccess.rename_absolute(temp,path)!=OK:
		DirAccess.remove_absolute(temp);return false
	_journal_expected_hash=written_hash
	return true

func _apply_manual_journal() -> void:
	# Ignore stale or foreign journals, including one left after a successfully
	# settled battle. Only the exact reserved pending encounter may resume.
	if manual_pending.is_empty() or manual_pending.has("activity_job_id") or str(manual_pending.get("nonce", "")).is_empty():
		return
	var path := _manual_journal_path()
	if not FileAccess.file_exists(path):
		return
	var raw: Variant = _read_save_data(path)
	if not raw is Dictionary:
		return
	var data: Dictionary = raw
	var revision := int(data.get("revision", 0))
	if int(data.get("version", 0)) != SAVE_VERSION or str(data.get("world_nonce", "")) != world_nonce or str(data.get("nonce", "")) != str(manual_pending["nonce"]) or revision <= int(manual_pending.get("revision", 0)) or revision > 100000:
		return
	if data.get("context", {}) != manual_pending.get("context", {}) or not data.get("session") is Dictionary:
		return
	var session: Dictionary = data["session"]
	if Tactics.has_mode_metadata(data) or not Tactics.valid_legacy_manual(manual_pending["context"],session):return
	var baseline: Dictionary = manual_pending.get("session", {})
	if bool(session.get("finished", false)) or not session.get("fighters") is Array or session.get("initial_units", []) != baseline.get("initial_units", []) or session.get("fighters", []).size() != baseline.get("fighters", []).size():
		return
	if session.get("rng_seed", 0) != baseline.get("rng_seed", 0):
		return
	manual_pending["session"] = session
	manual_pending["revision"] = revision

func _read_save_data(path: String) -> Variant:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return null
	var magic := file.get_buffer(4).get_string_from_ascii()
	file = null
	if magic == "GCPF":
		file = FileAccess.open_compressed(path, FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
	else:
		# Backward-compatible with uncompressed FileAccess variant saves.
		file = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return null
	return file.get_var(false)

func load_game(apply_offline: bool = true, async_catchup: bool = false) -> bool:
	if _coop_trade_indeterminate:return _save_problem("Обмен ожидает проверки сохранения. Перезапустите хост.")
	var coop:Node=get_node_or_null("/root/CoopSession")
	if coop!=null and coop.has_method("world_replacement_allowed") and not coop.world_replacement_allowed():return _save_problem("Сначала завершите сетевую сессию и сохраните действия гостя.")
	_drain_autosave(false)
	var destination:=_save_absolute()
	if not FileAccess.file_exists(destination):return false
	if save_enabled and not _save_lease.acquire(destination):return _save_problem(_save_lease.last_error)
	var base_hash:=_file_identity(destination)
	var journal_hash:=_file_identity(destination+".manual")
	var loaded:=not base_hash.is_empty() and base_hash!="missing" and not journal_hash.is_empty() and _load_game_checked(apply_offline,async_catchup,destination,base_hash,journal_hash)
	if not loaded:
		# Do not leave a failed load path authorized for a later autosave.
		_save_expected_path=""; _save_expected_hash=""; _journal_expected_hash=""; _save_expected_stamp=[]
		_save_lease.release()
		if save_load_error.is_empty():save_load_error="Не удалось открыть сохранение. Файл защищён от перезаписи."
	return loaded

func _load_game_checked(apply_offline: bool, async_catchup: bool, destination:String, base_hash:String, journal_hash:String, migration_seed:Variant=null) -> bool:
	if migration_seed!=null and (not _coop_v5 or base_hash!="missing" or journal_hash!="missing" or not _save_lease.held(destination)):return false
	var raw: Variant = _read_save_data(destination) if migration_seed==null else migration_seed
	if not raw is Dictionary:
		return false
	var data: Dictionary = raw
	if int(data.get("version", 0)) != (COOP_SAVE_VERSION if _coop_v5 else SAVE_VERSION) or not data.get("player") is Dictionary or not data.get("npcs") is Array:
		return false
	var loaded_player: Dictionary = data["player"]
	var loaded_npcs: Array = data["npcs"]
	var loaded_peers:Variant=data.get("peer_actors",[])
	var loaded_accounts:Variant=data.get("coop_accounts",{})
	var loaded_trade:Variant=data.get("coop_trade",PeerTrade.fresh_state())
	if _coop_v5:
		if not is_finite(float(data.get("time_min",0.0))) or float(data.get("time_min",0.0))<0.0:return false
		if not data.has("peer_actors") or not data.has("coop_accounts") or not CoopAccounts.validate(loaded_peers,loaded_accounts,data.get("activity_data",{}),ActivityScheduler.to_ms(float(data.get("time_min",0.0))),str(data.get("world_nonce",""))):return _save_problem("Некорректные записи героев совместного мира.")
		if not data.has("coop_trade") or not PeerTrade.valid_state(loaded_trade,CoopTrade.registered_ids(loaded_accounts),ActivityScheduler.to_ms(float(data.get("time_min",0.0)))):return _save_problem("Некорректная запись прямого обмена.")
		for a in [loaded_player]+loaded_peers:
			if not a.get("party_tenure") is int or int(a["party_tenure"])<0 or (not str(a.get("party_id","")).is_empty() and int(a["party_tenure"])<1):return _save_problem("Некорректное поколение участия реального героя в пати.")
	elif data.has("peer_actors") or data.has("coop_accounts") or data.has("coop_trade"):return _save_problem("Совместный мир нельзя открывать как одиночный.")
	if loaded_player.is_empty() or loaded_npcs.size() != NPC_COUNT:
		push_warning("Сохранение неполное: ожидалось %d постоянных виртуальных игроков." % NPC_COUNT)
		return false
	if str(loaded_player.get("id", "")) != "player":
		return false
	var seen_ids := {"player": true}
	for npc in loaded_npcs:
		if not npc is Dictionary:
			return false
		var id := str(npc.get("id", ""))
		if id.is_empty() or seen_ids.has(id):
			push_warning("В сохранении обнаружены повторяющиеся или пустые идентификаторы NPC.")
			return false
		seen_ids[id] = true
	for peer in loaded_peers:
		if seen_ids.has(peer["id"]):return false
		seen_ids[peer["id"]]=true
	# Reject a damaged snapshot before replacing any live state.
	var integrity_error:=SaveIntegrity.validate(data)
	if not integrity_error.is_empty():return _save_problem(integrity_error+" Исходный файл защищён.")
	for key in ["guilds", "parties", "events", "chat", "rare_drops"]:
		if not data.get(key, []) is Array:
			return false
	for key in ["manual_pending", "season_state", "auction_state", "last_action"]:
		if not data.get(key, {}) is Dictionary:
			return false
	var seen_guilds := {}
	var staged_guild_members:Dictionary={}
	for record in data.get("guilds", []):
		if not record is Dictionary:
			return false
		var guild_id := str(record.get("id", ""))
		if guild_id.is_empty() or seen_guilds.has(guild_id):
			return false
		if not seen_ids.has(str(record.get("leader_id", ""))) or not record.get("members", []) is Array:
			return false
		if not str(record["leader_id"]) in record["members"]:return _save_problem("Некорректный состав гильдии.")
		for member_id in record.get("members", []):
			if not member_id is String or not seen_ids.has(member_id) or staged_guild_members.has(member_id):
				return false
			staged_guild_members[member_id]=guild_id
		seen_guilds[guild_id] = true
	for actor_data in [loaded_player]+loaded_npcs+loaded_peers:
		if str(actor_data.get("guild_id",""))!=str(staged_guild_members.get(str(actor_data["id"]),"")):
			return _save_problem("Некорректное членство в гильдии.")
	var seen_parties := {}
	var party_members := {}
	for record in data.get("parties", []):
		if not record is Dictionary:
			return false
		var party_id := str(record.get("id", ""))
		if party_id.is_empty() or seen_parties.has(party_id) or not record.get("members") is Array:
			return false
		var roster: Array = record["members"]
		if roster.is_empty() or roster.size() > 5 or not str(record.get("leader_id", "")) in roster:
			return false
		for member_id in roster:
			var aid := str(member_id)
			if not seen_ids.has(aid) or party_members.has(aid):
				return false
			party_members[aid] = party_id
		seen_parties[party_id] = record
	for actor_data in [loaded_player] + loaded_npcs + loaded_peers:
		if str(actor_data.get("party_id", "")) != str(party_members.get(str(actor_data["id"]), "")):
			return false
	var pending: Dictionary = data.get("manual_pending", {})
	if not pending.is_empty() and (not pending.get("context") is Dictionary or not pending.get("session") is Dictionary):
		return false
	if not pending.is_empty() and str(pending["context"].get("kind", "")) == "party_dungeon":
		var party_context: Dictionary = pending["context"]
		var party_record: Dictionary = seen_parties.get(str(party_context.get("party_id", "")), {})
		if party_record.is_empty() or str(party_record.get("pending_battle", "")) != str(party_context.get("nonce", "")):
			return false
		for member_id in party_context.get("left_ids", []):
			if not member_id in party_record["members"]:
				return false
	if not is_finite(float(data.get("time_min", 0.0))) or float(data.get("time_min", 0.0)) < 0.0:
		return false
	var loaded_actor_map: Dictionary = {"player":loaded_player}
	for a in loaded_npcs+loaded_peers: loaded_actor_map[str(a["id"])] = a
	# V5 adds physical peer custody. The read-only market audit includes
	# actual blocked escrow as well as actor bags/equipment and guild banks.
	# Solo v4 keeps its historical validation contract unchanged.
	if _coop_v5 and not CoopBattle.validate_loaded(data.get("activity_data",{}),loaded_actor_map,loaded_accounts,str(data.get("world_nonce",""))):return _save_problem("Некорректное согласие участников совместного боя.")
	if _coop_v5 and not MarketCustody.custody(loaded_actor_map,data.get("guilds",[]),data.get("auction_state",{})).get("ok",false):
		return _save_problem("Некорректное владение предметами совместного мира.")
	if not WorldChatPolicy.validate_guild_chat_rows(data.get("chat",[]),seen_ids,float(data.get("time_min",0.0)),loaded_actor_map):
		return _save_problem("Некорректная аудитория личных записей гильдии.")
	if not ActivityScheduler.validate_loaded(data.get("activity_data", {}), seen_ids, pending, ActivityScheduler.to_ms(float(data.get("time_min",0.0))),_coop_v5):
		return false
	var loaded_tournaments:Variant=data.get("season_tournaments",SeasonTournament.fresh())
	if not SeasonTournament.validate_loaded(loaded_tournaments,seen_ids,data.get("activity_data",{}),ActivityScheduler.to_ms(float(data.get("time_min",0.0))),loaded_actor_map) or not SeasonTournament.valid_calendar(loaded_tournaments,data.get("season_state",{}),ActivityScheduler.to_ms(float(data.get("time_min",0.0)))):
		return _save_problem("Некорректная запись турнирной сетки.")
	var loaded_world_id:=str(data.get("world_nonce", "legacy_%s" % data.get("rng_seed", 0)))
	var loaded_reports:Variant=data.get("battle_reports",GameBattleReports.empty_archive(loaded_world_id))
	if not GameBattleReports.validate_loaded(loaded_reports,data.get("activity_data",{}),seen_ids,ActivityScheduler.to_ms(float(data.get("time_min",0.0))),loaded_world_id):
		return _save_problem("Некорректный архив боёв в сохранении.")
	var loaded_provenance: Variant = data.get("provenance",GameProvenance.empty_state(loaded_world_id))
	if not GameProvenance.validate_loaded(loaded_provenance,data.get("activity_data",{}),loaded_actor_map,data.get("guilds",[]),data.get("auction_state",{}),loaded_world_id):
		return _save_problem("Некорректная запись происхождения или контекстных реплик в сохранении.")
	if _coop_v5:
		# This scoped co-op does not implement peer chat. No stored NPC
		# dialogue may impersonate a registered real peer, even on reload.
		for row in data.get("chat",[]):
			if loaded_accounts.has(str(row.get("actor_id",""))) and (row.get("channel")!="Система" or row.get("nick")!="Система"):return _save_problem("Неподтверждённая реплика реального игрока.")
		for row in loaded_provenance["dialogue"]["entries"]:
			if _coop_npc_reply_has_peer(row["intent"],loaded_accounts):return _save_problem("Некорректная контекстная реплика реального игрока.")
		for job in data.get("activity_data",{}).get("jobs",{}).values():
			if job.get("kind")=="chat_reply" and _coop_npc_reply_has_peer(job["context"],loaded_accounts):return _save_problem("Некорректный резерв реплики реального игрока.")
	if not ActivityGameClock.validate_loaded(data.get("activity_data",{}),ActivityScheduler.to_ms(float(data.get("time_min",0.0)))):
		return false
	if not GroupTiming.validate_loaded(data.get("activity_data",{}),data.get("parties",[]),data.get("team_arena_data",{}),seen_ids):
		return false
	if not Guild.validate_scheduled(data.get("guilds",[]),data.get("activity_data",{}),seen_ids,pending,loaded_actor_map,loaded_accounts):
		return false
	if not TimedEconomy.validate_loaded(data.get("activity_data",{}),loaded_actor_map,data.get("auction_state",{})):
		return false
	if not activity_scheduler_enabled() and not data.get("activity_data", {}).is_empty():
		return false # never silently ignore a scheduled world on an incomplete build
	if not TeamArena.validate_loaded(data.get("team_arena_data", {}), seen_ids, pending, data.get("activity_data", {})):
		push_warning("Некорректная запись командной арены в сохранении.")
		return false
	var party_validator: Variant = _party_script()
	if party_validator != null and party_validator.has_method("validate_scheduled") and not party_validator.validate_scheduled(data.get("parties", []), data.get("activity_data", {}), seen_ids, pending):
		push_warning("Сохранение содержит неверный состав или незавершённый матч командной арены.")
		return false
	if not is_finite(float(data.get("time_min", 0.0))) or float(data.get("time_min", 0.0)) < 0.0:
		return false
	if _file_identity(destination)!=base_hash or _file_identity(destination+".manual")!=journal_hash:
		return _save_problem("Сохранение изменилось при чтении. Повторите запуск.")
	_save_expected_path=destination; _save_expected_hash=base_hash; _journal_expected_hash=journal_hash; _save_expected_stamp=_file_stamp(destination)
	if _save_conflict_path==destination:_save_conflict_path=""
	# Capture only the verified original v6 bytes, before loader normalization or
	# presence/computation recovery. Staged v5 data is never a durable proof.
	var loaded_coop_proof:Dictionary=_coop_save_proof(data) if _coop_v5 and migration_seed==null else {}
	_activity_unsaved.clear();_sleep_fast_forward=false;_activity_clock_error=""
	player = loaded_player
	npcs.assign(loaded_npcs)
	peer_actors.assign(loaded_peers);coop_accounts=loaded_accounts;coop_trade=loaded_trade
	# StageA v5 had no market event ledger; an empty additive field is not a backfilled transaction.
	for account in coop_accounts.values():
		if not account.has("market_events"):account["market_events"]=[]
	_coop_controlled_actor_id="";_coop_dispatch_actor_id="";_coop_battle_scope.clear()
	_rebuild_actor_index()
	guilds.assign(data.get("guilds", []))
	parties.assign(data.get("parties", []))
	manual_pending = data.get("manual_pending", {})
	manual_sequence = int(data.get("manual_sequence", 0))
	world_nonce = str(data.get("world_nonce", "legacy_%s" % data.get("rng_seed", 0)))
	season_state = data.get("season_state", {})
	season_days = int(data.get("season_days", 7))
	season_tournaments=loaded_tournaments
	# Existing seven-day ledger closes at its original boundary. Historical
	# summaries and actor career/equipment are not rewritten. Then 30-day
	# epochs begin at that exact boundary rather than world day zero.
	if not season_state.is_empty() and not season_state.has("calendar_epoch"):
		var previous_days:int=int(season_state.get("days",season_days))
		season_state["calendar_epoch"]="legacy7" if previous_days==7 else ("season30" if previous_days==30 else "custom")
		for history_row in season_state.get("history",[]):
			if history_row is Dictionary and not history_row.has("calendar_epoch"):history_row["calendar_epoch"]="legacy7" if absf(float(history_row.get("end",0))-float(history_row.get("start",0))-7*1440.0)<0.001 else "legacy"
		if previous_days==7:season_days=30
	auction_state = data.get("auction_state", {})
	team_arena_data = data.get("team_arena_data", {})
	activity_data = data.get("activity_data", {})
	_battle_reports.restore(loaded_reports)
	_provenance.restore(loaded_provenance)
	server_name = str(data.get("server_name", "Рубеж"))
	time_min = float(data.get("time_min", 0.0))
	clock_origin_min = float(data.get("clock_origin_min", 0.0))
	time_scale = int(data.get("time_scale", 1))
	if not time_scale in coop_speed_choices():
		time_scale = 1
	events.assign(data.get("events", []))
	chat.assign(data.get("chat", []))
	rare_drops.assign(data.get("rare_drops", []))
	last_action = data.get("last_action", {})
	rng.seed = int(data.get("rng_seed", 0))
	rng.state = int(data.get("rng_state", rng.state))
	_last_boss_announced = int(data.get("last_boss_announced", -1))
	_last_boss_warning = int(data.get("last_boss_warning", -1))
	farm_enabled = false
	last_battle.clear()
	_carry = clampf(float(data.get("carry", 0.0)), 0.0, 60.0)
	_save_elapsed = 0.0
	_last_tick_ms = Time.get_ticks_msec()
	offline_summary.clear()
	offline_catchup_active = false
	player_resting = false
	_ensure_season()
	_ensure_auction()
	_apply_manual_journal()
	if activity_scheduler_enabled():
		ActivityScheduler.recover_computations(self)
		for a in peer_actors:
			if activity_physiology_enabled():ActivityScheduler.transition_presence(self,str(a["id"]),false)
		var player_job := ActivityScheduler.job(self, ActivityScheduler.busy_job(self,"player"))
		player_resting = str(player_job.get("kind","")) in ["rest","sleep"]
		if not manual_pending.is_empty() and not manual_pending.has("activity_job_id"):
			var ctx: Dictionary = manual_pending.get("context", {})
			var old_session: Dictionary = manual_pending.get("session", {})
			var adopted := ActivityScheduler.adopt_legacy_manual(self, str(ctx.get("kind", "")), ctx, old_session)
			if bool(adopted.get("ok", false)):
				manual_pending["activity_job_id"] = str(adopted["job_id"])
				if not _coop_v5 and time_scale != 0: time_scale = 1
			else: push_warning("Ожидающий старый бой пока не перенесён: %s"%adopted.get("error", ""))
	save_load_error = ""
	if not loaded_coop_proof.is_empty():
		var co:Node=get_node_or_null("/root/CoopSession")
		if co!=null and co.has_method("host_loaded"):co.host_loaded(loaded_coop_proof)
	if apply_offline:
		var elapsed_seconds := maxf(0.0, Time.get_unix_time_from_system() - float(data.get("saved_at_unix", Time.get_unix_time_from_system())))
		_prepare_offline(elapsed_seconds, async_catchup)
	changed.emit()
	return true

func _world_metrics() -> Dictionary:
	var totals := {"donated":0,"packs":0,"fights":0,"levels":0,"combat_by_mode":{}}
	for npc in npcs:
		totals["donated"]+=int(npc.get("donated",0));totals["packs"]+=int(npc.get("total_packs",0))
		# Authoritative monotonically recorded *participations*, not unique
		# battles or unrelated mode counters. A 2v2 produces four receipts
		# from distinct actors; passive defenders are actual participants too.
		totals["fights"]+=int(npc.get("combat_stats_totals",{}).get("battles",0))
		for kind in npc.get("combat_stats_kind_totals",{}):
			totals["combat_by_mode"][kind]=int(totals["combat_by_mode"].get(kind,0))+int(npc["combat_stats_kind_totals"][kind])
		totals["levels"]+=int(npc.get("level",1))
	return totals

func _prepare_offline(elapsed_seconds: float, async_catchup: bool) -> void:
	var elapsed_minutes := floori(elapsed_seconds / 60.0)
	var total := minf(elapsed_seconds / 60.0 + _carry, float(OFFLINE_CAP_MINUTES))
	var simulated := floori(total)
	_carry = total - simulated
	if simulated <= 0:
		return
	offline_catchup_active = true
	if activity_physiology_enabled(): ActivityScheduler.transition_presence(self,"player",false)
	_offline_before = _world_metrics()
	_offline_started_at = time_min
	_offline_player_gold = int(player.get("gold", 0))
	_offline_refresh = 0
	offline_summary = {
		"elapsed_minutes": elapsed_minutes, "simulated_minutes": simulated,
		"remaining_minutes": simulated, "completed_minutes": 0, "done": false,
		"capped": elapsed_seconds / 60.0 > float(OFFLINE_CAP_MINUTES),
		"npc_spent": 0, "npc_packs": 0, "npc_fights": 0, "npc_team_fights":0, "npc_combat_by_mode":{}, "npc_levels": 0,
		"player_market_sales": 0, "player_market_wins": 0, "player_market_returns": 0, "player_market_events": [], "player_gold_delta": 0,
	}
	if not async_catchup:
		advance_minutes(simulated,false)
		var actual:=clampi(floori(time_min-_offline_started_at+0.000001),0,simulated)
		offline_summary["completed_minutes"]=actual;offline_summary["remaining_minutes"]=simulated-actual
		if actual==simulated and _activity_clock_error.is_empty():_finish_offline()
		else:offline_summary["error"]="Не удалось подтвердить дальнейшую офлайн-симуляцию. Предыдущее сохранение защищено."

func _process_offline() -> void:
	# 1–3 minutes per frame, up to 22 ms before yielding to the UI.
	if not _activity_clock_error.is_empty() or offline_summary.has("error"):return
	var start := Time.get_ticks_usec()
	var remaining := int(offline_summary.get("remaining_minutes", 0))
	var count := 0
	while remaining > 0 and count < 3:
		var old_time:=time_min
		advance_minutes(1,false)
		if not _activity_clock_error.is_empty() or time_min<old_time+0.999999:
			offline_summary["error"]="Не удалось подтвердить дальнейшую офлайн-симуляцию. Предыдущее сохранение защищено."
			changed.emit();break
		remaining-=1;count+=1
		if Time.get_ticks_usec() - start > 22000:
			break
	offline_summary["remaining_minutes"] = remaining
	offline_summary["completed_minutes"] = int(offline_summary.get("simulated_minutes", 0)) - remaining
	_offline_refresh += count
	if remaining<=0 and not offline_summary.has("error"):
		_finish_offline()
	elif _offline_refresh >= 10:
		_offline_refresh = 0
		changed.emit()

func _finish_offline() -> void:
	var after := _world_metrics()
	offline_summary["npc_spent"] = int(after["donated"]) - int(_offline_before.get("donated", 0))
	offline_summary["npc_packs"] = int(after["packs"]) - int(_offline_before.get("packs", 0))
	offline_summary["npc_fights"] = int(after["fights"]) - int(_offline_before.get("fights", 0))
	var by_mode:Dictionary={};var team_count:int=0
	for kind in after.get("combat_by_mode",{}):
		var count:int=int(after["combat_by_mode"][kind])-int(_offline_before.get("combat_by_mode",{}).get(kind,0))
		if count<=0:continue
		by_mode[kind]=count
		if str(kind) in ["team_arena_2v2","team_arena_5v5","party_dungeon","guild_raid","guild_war","guild_mass_war"]:team_count+=count
	offline_summary["npc_combat_by_mode"]=by_mode;offline_summary["npc_team_fights"]=team_count
	offline_summary["npc_levels"] = int(after["levels"]) - int(_offline_before.get("levels", 0))
	# Offline characters never receive fabricated combat rewards. Real pending
	# auction orders can, however, settle legitimately while the human is away.
	offline_summary["player_gold_delta"] = int(player.get("gold", 0)) - _offline_player_gold
	var market: Variant = _auction_script()
	if market != null:
		var rows: Array = market.history(self, str(player.get("id", "player")), 100)
		var actual_events: Array = []
		for row: Dictionary in rows:
			if float(row.get("time", 0.0)) <= _offline_started_at + 0.00001: continue
			if actual_events.size() < 12:
				actual_events.append(row.duplicate(true))
			var status := str(row.get("status", ""))
			if status == "sold":
				if str(row.get("seller_id", "")) == str(player.get("id", "player")):
					offline_summary["player_market_sales"] += 1
				elif str(row.get("buyer_id", "")) == str(player.get("id", "player")):
					offline_summary["player_market_wins"] += 1
			elif status in ["expired", "cancelled", "unsold"] and str(row.get("seller_id", "")) == str(player.get("id", "player")):
				offline_summary["player_market_returns"] += 1
		offline_summary["player_market_events"] = actual_events
	offline_summary["done"] = true
	offline_catchup_active = false
	if activity_physiology_enabled(): ActivityScheduler.transition_presence(self,"player",true)
	_last_tick_ms = Time.get_ticks_msec()
	add_event("Сервер", "Пока вас не было (%d мин): NPC открыли %d паков, потратили %d виртуальных ₽ и набрали %d уровней.%s" % [
		int(offline_summary["simulated_minutes"]), int(offline_summary["npc_packs"]), int(offline_summary["npc_spent"]),
		int(offline_summary["npc_levels"]), " Применён лимит восстановления 12 часов." if offline_summary["capped"] else ""
	])
	if not offline_summary.get("player_market_events", []).is_empty():
		add_event("Аукцион", "Пока вас не было: продано %d ваших лотов, получено %d покупок, возвращено %d лотов." % [int(offline_summary["player_market_sales"]), int(offline_summary["player_market_wins"]), int(offline_summary["player_market_returns"])], {"important": true, "actor_id": str(player.get("id", "player")), "context": "offline_market"})
	if save_enabled:
		offline_summary["saved"]=save_game()
		if not bool(offline_summary["saved"]) and activity_scheduler_enabled():
			_activity_unsaved={"generation":_save_generation+1,"presentations":[]}
			notice.emit("Офлайн-симуляция завершена в памяти, но результат ожидает сохранения.")
	changed.emit()
	if not manual_pending.is_empty():
		manual_updated.emit(manual_state())

func reset_game(confirmation: String = "") -> void:
	if _coop_trade_indeterminate:
		notice.emit("Обмен ожидает проверки сохранения. Перезапустите хост.");return
	var coop:Node=get_node_or_null("/root/CoopSession")
	if coop!=null and coop.has_method("world_replacement_allowed") and not coop.world_replacement_allowed():
		notice.emit("Сначала завершите сетевую сессию и сохраните действия гостя.");return
	if offline_catchup_active:
		return
	var destination:=_save_absolute()
	if _coop_v5 and not coop_accounts.is_empty():
		notice.emit("Совместный мир содержит героя другого игрока. Его данные защищены от сброса.");return
	if (_coop_v5 or destination in [SaveLease.canonical(DEFAULT_SAVE),SaveLease.canonical("user://rubezh_beta_v4.save")]) and (not player.is_empty() or FileAccess.file_exists(destination)) and confirmation != server_name:
		notice.emit("Для удаления единственного сервера введите его точное название.")
		return
	# UI owns explicit typed confirmation. No unrelated files are touched.
	_drain_autosave(false)
	if _save_conflict_path==destination:
		notice.emit("Сохранение изменено вне этого сеанса. Перезапустите игру перед удалением.");return
	if not _save_lease.acquire(destination):
		notice.emit(_save_lease.last_error);return
	if _save_expected_path!=destination:
		# An explicit reset is permitted to remove a protected/damaged slot,
		# but only while no other running session owns it.
		_save_expected_path=destination
		_save_expected_hash=_file_identity(destination)
		_save_expected_stamp=_file_stamp(destination)
		_journal_expected_hash=_file_identity(destination+".manual")
	if not _save_identity_matches(destination):
		notice.emit(save_load_error);return
	_save_generation += 1
	_save_committed_generation = _save_generation
	if FileAccess.file_exists(save_path):
		var error := DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path))
		if error != OK:
			notice.emit("Не удалось удалить сохранение.")
			return
	_activity_unsaved.clear();_sleep_fast_forward=false;_activity_clock_error=""
	player = {}
	npcs.clear()
	peer_actors.clear();coop_accounts.clear();coop_trade=PeerTrade.fresh_state();_coop_controlled_actor_id="";_coop_dispatch_actor_id=""
	_actor_index.clear()
	guilds.clear()
	parties.clear()
	manual_pending.clear()
	manual_sequence = 0
	world_nonce = ""
	_clear_manual_journal()
	_save_expected_path=""; _save_expected_hash=""; _journal_expected_hash=""; _save_expected_stamp=[]
	_save_lease.release()
	season_state.clear()
	season_tournaments=SeasonTournament.fresh()
	season_days=30
	auction_state.clear()
	team_arena_data.clear()
	activity_data.clear()
	_battle_reports.reset()
	_provenance.reset()
	save_load_error = ""
	events.clear()
	chat.clear()
	rare_drops.clear()
	last_action.clear()
	last_battle.clear()
	farm_enabled = false
	time_min = 0.0
	clock_origin_min = 0.0
	time_scale = 1
	offline_summary.clear()
	player_resting = false
	_carry = 0.0
	changed.emit()
