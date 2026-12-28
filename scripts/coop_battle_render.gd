extends RefCounted
## Host-owned, optional render attachment for a real completed guest combat.
## Pure projection/validation only: never reserves, advances time, runs Combat,
## grants rewards, writes saves, sends RPCs, or reads a guest's live inventory.
## Capture during the authenticated settler; bind to the actual receipt before
## save, then publish ONLY from CoopSession's verified frozen host_saved record.
## The receipt may survive without a render attachment. Legacy/missing/too-large
## history is unavailable, not reconstructed or partially played.
const Worker=preload("res://scripts/activity_combat_worker.gd")
const Scheduler=preload("res://scripts/activity_scheduler.gd")
const VERSION:=2 # v6 packet / explicit exact contribution counters; v1 draft never shipped
const ART_REVISION:="09b43242a3fc480ef8f43c69781d875450579485" # exact beta.3 painted asset tree; update only with reviewed compatible art
const MAX_UNITS:=60
const MAX_EVENTS:=10000
const MAX_BYTES:=3*1024*1024 # one bounded on-demand attachment; never heartbeat payload
const MAX_ROUNDS:=2160
const MAX_VALUE:=1000000000000
const CLASSES:=["warrior","assassin","mage","berserker","archer"]
const ENEMY_ART:=["goblin","goblin_archer","goblin_shaman","goblin_boss","mine_rat","miner","golem","mine_boss","skeleton","lich","necromancer","ghoul","fire_hound","fire_imp","sentinel","fire_boss","drake","dragon_guard","dragon_mage","dragon_boss","world_boss","tower_guard"]
const KINDS:=["attack","miss","dot","reflect","heal","shield","status","stun","forfeit"]
const DAMAGE_KINDS:=["attack","dot","reflect"]
const SKILLS:=["Удар","Щитовой удар","Стальная стойка","Быстрый клинок","Скрытый клинок","Шаг в тень","Магический снаряд","Огненная волна","Чародейский щит","Размашистый удар","Рассекающий удар","Кровавый натиск","Выстрел из лука","Прицельный выстрел","Град стрел","Стойка завершена","Выход из тени","Уязвимость прошла","Прицел","Оглушение","Кровотечение","Горение","Угли","Ослабление","Ослабление спало","Щит рассеялся","Шипы","Шипастый доспех","Вторая фаза","Вампиризм","Ударная волна","Сдача"]
const EFFECTS:=["Щит","Стальная стойка","Тень","Кровотечение","Горение","Оглушение","Ослабление","Ярость","Каменная кожа","Ярость 1/3","Ярость 2/3","Ярость 3/3","Уязвимость"]
# A copy of the public, rendered catalogue style/color pairs in beta.3 Art.
# Intentionally no item IDs, entitlement rules, prices, achievement details,
# VIP tier, inventory, or raw equipment. Frame style/color is separately
# permission-gated because the small-team nameplate really draws its edge.
const PALETTE:={
	"wing":{"crimson":"#f36964","sunfire":"#ffcb64","void":"#bd70f9","storm":"#76c5ff","frost":"#88eef5","celestial":"#e7e7ff","sovereign":"#f4b154","astral":"#e6a3ff"},
	"aura":{"ember":"#f18a5d","sunfire":"#ffd261","arcane":"#b58dff","frost":"#6edcee","relic":"#ffad77","sovereign":"#e6c286","astral":"#dea3ff"},
	"weapon_skin":{"flame":"#ff9461","abyss":"#c879ff","relic":"#f7b76f","frost":"#83efff","astral":"#ea94ff"},
	"frame":{"bronze":"#d99d72","gold":"#ffd169","storm":"#75c2ff","frost":"#8ee9f0","sovereign":"#f9ce79","astral":"#f1a7ff"},
}
const ROSTER:=["index","side","nick","class_id","level","avatar","art_variant","is_enemy","boss","group_size","gear_visual_tier","cosmetic_visuals","weapon_glow"]
const STATE:=["index","side","formation_row","formation_col","hp","max_hp","shield","alive","alive_count","effects"]
const STATE_EXTRA:=["rage","rage_max","exposed","aim_active","aim_actions_left","aim_target_index"]
const TOTALS:=["a_start_hp","b_start_hp","a_max_hp","b_max_hp","a_hp","b_hp","a_shield","b_shield","a_damage","b_damage","a_healing","b_healing","left_size","right_size","left_remaining","right_remaining"]
const SCORE_FIELDS:=["damage","healing","damage_taken","shield_absorbed","shield_damage","shield_granted","armor_prevented","overkill","lifesteal_healed","heals","attacks","hits","misses","dodges","crits","crit_damage","cc_applied","cc_turns","cc_received","bleeds","burns","withers","turns","turns_skipped","kills","deaths","tanking"]
const EVENT:=["round","time","actor","target","actor_side","target_side","kind","skill","amount","damage","absorbed","crit","a_hp","b_hp","a_shield","b_shield","a_effects","b_effects","a_alive","b_alive","full_snapshot","compact","units"]
const PACKET:=["version","art_revision","receipt_id","seq","request_seq","kind","source_digest","start_ms","end_ms","duration_ms","manual_wait_ms","initiative_duration","recipient_index","team_mode","mass_mode","formation_enabled","winner","forfeit","rounds","totals","initial_units","units","scoreboard","events","event_count","events_digest"]

static func _bad(reason:String)->Dictionary:return {"ok":false,"unavailable":true,"error":reason}
static func _keys(value:Variant,required:Array,optional:Array=[])->bool:
	if not value is Dictionary:return false
	for key in required:
		if not value.has(key):return false
	for key in value:
		if not key is String or (not key in required and not key in optional):return false
	return true
static func _count(v:Variant,maximum:int=MAX_VALUE)->bool:return v is int and int(v)>=0 and int(v)<=maximum
static func _num(v:Variant,maximum:float=1000000.0)->bool:return (v is int or v is float) and is_finite(float(v)) and float(v)>=0.0 and float(v)<=maximum
static func _hex(v:Variant,length:int)->bool:
	if not v is String or v.length()!=length:return false
	for c in v:
		if not c in "0123456789abcdef":return false
	return true
static func _guest_id(v:Variant)->bool:return v is String and v.begins_with("peer_") and _hex(v.trim_prefix("peer_"),32)
static func _name(v:Variant)->bool:
	if not v is String or v.is_empty() or v.length()>128:return false
	for i in v.length():
		if v.unicode_at(i)<32 or v.unicode_at(i)==127:return false
	return true
# Rebuild dictionary key order deterministically before hashing a projection.
# The raw canonical job hash stays the engine's exact Worker.digest(raw),
# independent from the redacted projection. No private raw bytes cross RPC.
static func _ordered(v:Variant)->Variant:
	if v is Dictionary:
		var keys:Array=v.keys();keys.sort();var ordered_map:Dictionary={}
		for key in keys:ordered_map[key]=_ordered(v[key])
		return ordered_map
	if v is Array:
		var ordered_array:Array=[]
		for item in v:ordered_array.append(_ordered(item))
		return ordered_array
	return v
static func _digest(v:Variant)->String:return Worker.digest(_ordered(v))
static func _effects(v:Variant,names:Dictionary)->bool:
	if not v is Array or v.size()>32:return false
	for status in v:
		if not status is String or status.length()>160:return false
		if status in EFFECTS:continue
		if status.begins_with("Прицел: ") and (names.has(status.trim_prefix("Прицел: ")) or status=="Прицел: Цель"):continue
		return false
	return true

static func _cosmetics(raw:Variant,public_frame:bool)->Dictionary:
	if not raw is Dictionary:return _bad("Нет реального снимка видимых украшений.")
	var visible:Dictionary={}
	for slot in raw:
		if not slot in ["wing","aura","weapon_skin","frame"] or not raw[slot] is Dictionary:return _bad("Неизвестный видимый слот.")
		if slot=="frame" and not public_frame:continue # omitted by disclosure policy, never inferred
		var item:Dictionary=raw[slot]
		if not item.get("style") is String or not item.get("color") is String:return _bad("Нет корректного видимого стиля.")
		if item["style"]=="none":continue
		if PALETTE[slot].get(item["style"])!=item["color"]:return _bad("Неизвестный локальный стиль изображения.")
		visible[slot]={"style":item["style"],"color":item["color"]}
	return {"ok":true,"value":visible}
static func _visible_cosmetics(v:Variant)->bool:
	if not v is Dictionary or v.size()>4:return false
	for slot in v:
		if not PALETTE.has(slot) or not _keys(v[slot],["style","color"]):return false
		if not v[slot]["style"] is String or not v[slot]["color"] is String or PALETTE[slot].get(v[slot]["style"])!=v[slot]["color"]:return false
	return true
static func _identity_valid(r:Dictionary)->bool:
	if not _count(r.get("index"),MAX_UNITS-1) or not _count(r.get("side"),1) or not _name(r.get("nick")) or not r.get("class_id") in CLASSES:return false
	if not _count(r.get("level"),10000) or int(r["level"])<1 or not _count(r.get("avatar"),5) or not r.get("is_enemy") is bool or not r.get("boss") is bool:return false
	if not r.get("art_variant") is String:return false
	if r["is_enemy"]:
		if not r["art_variant"] in ENEMY_ART:return false
	elif not r["art_variant"] in ["",r["class_id"]]:return false
	if not _count(r.get("group_size"),30) or int(r["group_size"])<1 or not _count(r.get("gear_visual_tier"),6):return false
	if not _count(r.get("weapon_glow"),10) or (int(r["weapon_glow"])!=0 and int(r["weapon_glow"])<4) or not _visible_cosmetics(r.get("cosmetic_visuals")):return false
	return not r.has("gear_score") or _count(r["gear_score"])
static func _state_valid(row:Dictionary,roster:Array,names:Dictionary)->bool:
	if not _count(row.get("index"),roster.size()-1):return false
	var ident:Dictionary=roster[int(row["index"])]
	if not _count(row.get("side"),1) or row["side"]!=ident["side"] or not _count(row.get("formation_row"),2) or not _count(row.get("formation_col"),29):return false
	if not _count(row.get("hp")) or not _count(row.get("max_hp")) or int(row["max_hp"])<1 or int(row["hp"])>int(row["max_hp"]) or not _count(row.get("shield")):return false
	if ident.has("max_hp") and row["max_hp"]!=ident["max_hp"]:return false
	if not row.get("alive") is bool or row["alive"]!=(int(row["hp"])>0) or not _count(row.get("alive_count"),int(ident["group_size"])):return false
	if (int(row["alive_count"])>0)!=bool(row["alive"]) or not _effects(row.get("effects"),names):return false
	if row.has("rage") or row.has("rage_max") or row.has("exposed"):
		if ident["class_id"]!="berserker" or not _count(row.get("rage"),3) or row.get("rage_max")!=3 or not row.get("exposed") is bool:return false
	if row.has("aim_active") or row.has("aim_actions_left") or row.has("aim_target_index"):
		if ident["class_id"]!="archer" or not row.get("aim_active") is bool or not _count(row.get("aim_actions_left"),2):return false
		if row["aim_active"]:
			if int(row["aim_actions_left"])<1 or not _count(row.get("aim_target_index"),roster.size()-1) or roster[int(row["aim_target_index"])]["side"]==row["side"]:return false
		elif row.get("aim_target_index")!=-1 or int(row["aim_actions_left"])!=0:return false
	return true
static func _project_state(raw:Variant,roster:Array,ids:Dictionary,names:Dictionary)->Dictionary:
	if not raw is Dictionary or not _count(raw.get("index"),roster.size()-1):return {}
	var ident:Dictionary=roster[int(raw["index"])]
	if raw.has("id") and (not ids.has(raw["id"]) or ids[raw["id"]]!=raw["index"]):return {}
	var out:Dictionary={}
	for key in STATE:
		if not raw.has(key):return {}
		out[key]=raw[key].duplicate(true) if raw[key] is Array else raw[key]
	for key in ["rage","rage_max","exposed","aim_active","aim_actions_left"]:
		if raw.has(key):out[key]=raw[key]
	# Actor/account IDs never leave the host. An actual aim refers to the exact
	# wire roster index of its recorded target; no guessed mark or future target.
	if raw.get("aim_active",false)==true:
		if not raw.get("aim_target_id") is String or not ids.has(raw["aim_target_id"]):return {}
		var target:int=ids[raw["aim_target_id"]]
		if raw.get("aim_target_name")!=roster[target]["nick"]:return {}
		out["aim_target_index"]=target
	elif raw.has("aim_active") and raw["aim_active"]==false:
		# Empty actual canonical target maps to the explicit local no-target
		# sentinel. A partial-row merge must not retain an earlier real mark.
		if raw.get("aim_target_id")!="" or raw.get("aim_target_name")!="" or raw.get("aim_actions_left")!=0:return {}
		out["aim_target_index"]=-1
	return out if _state_valid(out,roster,names) and out["side"]==ident["side"] else {}

static func _account_binding(game,recipient:String,id:String,kind:String)->Dictionary:
	if not _guest_id(recipient) or not is_instance_valid(game) or not game.has_method("coop_real_human") or not game.coop_real_human(recipient) or not game.has_method("coop_account"):return {}
	var account:Dictionary=game.coop_account(recipient)
	if account.get("actor_id")!=recipient or not account.get("jobs") is Dictionary:return {}
	var held:Variant=account["jobs"].get(id,{})
	if not held is Dictionary or held.get("actor_id")!=recipient or held.get("kind")!=kind or not _count(held.get("request_seq"),1000000000) or int(held["request_seq"])<1:return {}
	return held.duplicate(true)
# No client-authored permit, visibility flags or actor IDs can authorize a
# shared battle. Current own-only PvE may show its actual encounter. For a
# future real co-op group the host's sanctioned StageD backend must recheck
# exact canonical admission/consent/tenure, actual roster/target and actor
# control. Missing authority or any denied unit => no full replay.
static func _public_scope(game,job:Dictionary,recipient:String,held:Dictionary,initial:Array)->Array:
	var permissions:Array=[]
	# Individual PvE / NPC duel: exact own active job and immutable stored
	# lane order, not a reconstruction from current actor/world data. Boss
	# or arena may include actual NPC participants/defenders, never a human.
	var context:Variant=job.get("context")
	if job.get("kind") in ["dungeon","tower","boss","arena"] and context is Dictionary and not context.has("coop_battle") and context.get("actor_id")==recipient:
		if job.get("legacy")!=false or not job.get("left") is Array or not job.get("right") is Array or not job.get("real_ids") is Array or not job.get("passive_ids") is Array:return []
		for aid in job["real_ids"]+job["passive_ids"]:
			if aid!=recipient and (aid=="player" or _guest_id(aid) or game.coop_real_human(aid)):return []
		var i:int=0;var seen_own:bool=false
		for side in [0,1]:
			for actor in (job["left"] if side==0 else job["right"]):
				if not actor is Dictionary or i>=initial.size():return []
				var row:Variant=initial[i]
				var aid:Variant=actor.get("id")
				if not aid is String or not row is Dictionary or row.get("id")!=aid or row.get("side")!=side or row.get("index")!=i or not row.get("is_enemy") is bool:return []
				if aid==recipient:
					if seen_own or row["is_enemy"]:return []
					seen_own=true;permissions.append({"gear_score":true,"frame":true})
				elif aid=="player" or _guest_id(aid) or game.coop_real_human(aid):return []
				else:permissions.append({"gear_score":false,"frame":false})
				i+=1
		return permissions if seen_own and i==initial.size() else []
	if not game.has_method("coop_battle_render_authority"):return []
	var proof:Variant=game.call("coop_battle_render_authority",job["id"],recipient)
	if not _keys(proof,["ok","job_id","recipient_id","request_seq","source_digest","ordered_public_roster"]) or proof["ok"]!=true or proof["job_id"]!=job["id"] or proof["recipient_id"]!=recipient or proof["request_seq"]!=held["request_seq"] or proof["source_digest"]!=job["digest"]:return []
	if not proof["ordered_public_roster"] is Array or proof["ordered_public_roster"].size()!=initial.size():return []
	for i in initial.size():
		var permitted:Variant=proof["ordered_public_roster"][i];var row:Dictionary=initial[i]
		if not _keys(permitted,["id","index","side","public_identity_art_hp","public_gear_score"],["public_frame"]) or permitted["id"]!=row.get("id") or permitted["index"]!=i or permitted["side"]!=row.get("side") or permitted["public_identity_art_hp"]!=true or not permitted["public_gear_score"] is bool:return []
		# A later StageD admission must explicitly authorize the actual frame.
		# Existing proof without this field reveals no personal frame style.
		if permitted.has("public_frame") and not permitted["public_frame"] is bool:return []
		permissions.append({"gear_score":permitted["public_gear_score"],"frame":permitted.get("public_frame",false)})
	return permissions

static func _project_roster(raw:Array,permissions:Array)->Dictionary:
	if raw.size()<2 or raw.size()>MAX_UNITS or permissions.size()!=raw.size():return {}
	var rows:Array=[];var ids:Dictionary={};var names:Dictionary={};var sides:Array=[0,0]
	for i in raw.size():
		var r:Variant=raw[i]
		if not r is Dictionary or r.get("index")!=i or not r.get("id") is String or r["id"].is_empty() or ids.has(r["id"]) or not _count(r.get("weapon_upgrade"),10):return {}
		var permit:Dictionary=permissions[i]
		if not _keys(permit,["gear_score","frame"]) or not permit["gear_score"] is bool or not permit["frame"] is bool:return {}
		var art:Dictionary=_cosmetics(r.get("cosmetic_visuals"),permit["frame"])
		if not art.get("ok",false):return {}
		var row:Dictionary={}
		for key in ROSTER:
			if key in ["cosmetic_visuals","weapon_glow"]:continue
			if not r.has(key):return {}
			row[key]=r[key]
		row["cosmetic_visuals"]=art["value"];row["weapon_glow"]=int(r["weapon_upgrade"]) if int(r["weapon_upgrade"])>=4 else 0
		if permit["gear_score"] and r.has("gear_score"):row["gear_score"]=r["gear_score"]
		if not _identity_valid(row):return {}
		ids[r["id"]]=i;names[row["nick"]]=true;sides[int(row["side"])]+=1;rows.append(row)
	if sides[0]<1 or sides[1]<1 or sides[0]>30 or sides[1]>30:return {}
	for i in rows.size():
		var state:Dictionary=_project_state(raw[i],rows,ids,names)
		if state.is_empty():return {}
		rows[i].merge(state,true)
	return {"rows":rows,"ids":ids,"names":names}
static func _project_events(raw:Array,roster:Array,ids:Dictionary,names:Dictionary)->Array:
	if raw.is_empty() or raw.size()>MAX_EVENTS:return []
	var out:Array=[];var bytes:int=0
	for actual in raw:
		if not actual is Dictionary or not actual.get("units") is Array or actual["units"].size()>roster.size():return []
		var ev:Dictionary={}
		for key in EVENT:
			if not actual.has(key):return []
			if key!="units":ev[key]=actual[key].duplicate(true) if actual[key] is Array else actual[key]
		var units:Array=[]
		for row in actual["units"]:
			var state:Dictionary=_project_state(row,roster,ids,names)
			if state.is_empty():return []
			units.append(state)
		ev["units"]=units
		# Never copy raw `text` or repeated identity/gear/trait fields. This is
		# one ordered projection per actual event, exact mechanics and HP.
		bytes+=var_to_bytes(ev).size()
		if bytes>MAX_BYTES:return []
		out.append(ev)
	return out
# Only exact, public in-battle contribution counters, from the canonical
# finished fighter report. No raw ID, trait, skill profile, equipment or
# private report. Nick/class/GS remain governed by the roster projection.
static func _project_scoreboard(raw:Variant,roster:Array,ids:Dictionary)->Array:
	if not raw is Array or raw.size()!=roster.size():return []
	var out:Array=[]
	for i in roster.size():
		var r:Variant=raw[i]
		if not r is Dictionary or r.get("index")!=i or r.get("side")!=roster[i]["side"] or not ids.has(r.get("id")) or ids[r["id"]]!=i or r.get("nick")!=roster[i]["nick"] or r.get("class_id")!=roster[i]["class_id"]:return []
		var row:Dictionary={"index":i}
		for key in SCORE_FIELDS:
			if not _count(r.get(key)):return []
			row[key]=r[key]
		out.append(row)
	return out
static func _scoreboard_valid(raw:Variant,roster:Array,totals:Dictionary)->bool:
	if not raw is Array or raw.size()!=roster.size():return false
	var dmg:Array=[0,0];var heals:Array=[0,0]
	for i in roster.size():
		var r:Variant=raw[i]
		if not _keys(r,["index"]+SCORE_FIELDS) or r.get("index")!=i:return false
		for key in SCORE_FIELDS:
			if not _count(r.get(key)):return false
		if r["tanking"]!=int(r["damage_taken"])+int(r["shield_absorbed"]):return false
		var side:int=int(roster[i]["side"])
		dmg[side]+=int(r["damage"]);heals[side]+=int(r["healing"])
	return dmg==[totals["a_damage"],totals["b_damage"]] and heals==[totals["a_healing"],totals["b_healing"]]

static func _sums(rows:Array)->Array:
	var out:Array=[{"hp":0,"max_hp":0,"shield":0,"alive":0,"remaining":0,"size":0},{"hp":0,"max_hp":0,"shield":0,"alive":0,"remaining":0,"size":0}]
	for row in rows:
		var side:Dictionary=out[int(row["side"])]
		for key in ["hp","max_hp","shield"]:side[key]+=int(row[key])
		side["alive"]+=int(row["alive_count"]);side["remaining"]+=1 if row["alive"] else 0;side["size"]+=1
	return out
static func _event_valid(ev:Variant,roster:Array,names:Dictionary,mass:bool,rounds:int,duration:float)->bool:
	if not _keys(ev,EVENT) or not _count(ev["round"],rounds) or not _num(ev["time"],duration) or not _count(ev["actor"],roster.size()-1) or not _count(ev["target"],roster.size()-1):return false
	if not _count(ev["actor_side"],1) or not _count(ev["target_side"],1) or ev["actor_side"]!=roster[int(ev["actor"])]["side"] or ev["target_side"]!=roster[int(ev["target"])]["side"] or not ev["kind"] in KINDS or not ev["skill"] in SKILLS or not ev["crit"] is bool:return false
	for key in ["amount","damage","absorbed","a_hp","b_hp","a_shield","b_shield","a_alive","b_alive"]:
		if not _count(ev[key]):return false
	if ev["damage"]!=(ev["amount"] if ev["kind"] in DAMAGE_KINDS else 0) or (not ev["kind"] in DAMAGE_KINDS and int(ev["absorbed"])!=0):return false
	if ev["kind"] in ["miss","forfeit"] and (int(ev["amount"])!=0 or ev["crit"]):return false
	if not _effects(ev["a_effects"],names) or not _effects(ev["b_effects"],names) or not ev["full_snapshot"] is bool or not ev["compact"] is bool or ev["compact"]!=mass or (not mass and not ev["full_snapshot"]):return false
	if not ev["units"] is Array or ev["units"].is_empty() or ev["units"].size()>roster.size():return false
	var seen:Dictionary={}
	for row in ev["units"]:
		if not _keys(row,STATE,STATE_EXTRA) or not _state_valid(row,roster,names) or seen.has(row["index"]):return false
		seen[row["index"]]=true
	if not seen.has(ev["actor"]) or not seen.has(ev["target"]):return false
	if ev["full_snapshot"]:
		if seen.size()!=roster.size():return false
		var sums:Array=_sums(ev["units"])
		if sums[0]["hp"]!=ev["a_hp"] or sums[1]["hp"]!=ev["b_hp"] or sums[0]["shield"]!=ev["a_shield"] or sums[1]["shield"]!=ev["b_shield"] or sums[0]["alive"]!=ev["a_alive"] or sums[1]["alive"]!=ev["b_alive"]:return false
	elif seen.size()!=(1 if ev["actor"]==ev["target"] else 2):return false
	return true
static func _packet_valid(p:Variant)->bool:
	if not _keys(p,PACKET) or not p["version"] is int or p["version"]!=VERSION or p["art_revision"]!=ART_REVISION or not _count(p["seq"]) or int(p["seq"])<1 or not _count(p["request_seq"],1000000000) or int(p["request_seq"])<1 or p["receipt_id"]!="activity_job:%d"%int(p["seq"]) or not p["kind"] in Scheduler.MODES or not _hex(p["source_digest"],64):return false
	for key in ["start_ms","end_ms","duration_ms","manual_wait_ms"]:
		if not _count(p[key],9223372036854775807):return false
	if int(p["end_ms"])<int(p["start_ms"]) or not _num(p["initiative_duration"]) or not _count(p["rounds"],MAX_ROUNDS) or not _count(p["winner"],1):return false
	for key in ["team_mode","mass_mode","formation_enabled","forfeit"]:
		if not p[key] is bool:return false
	if not p["initial_units"] is Array or p["initial_units"].size()<2 or p["initial_units"].size()>MAX_UNITS or not p["units"] is Array or p["units"].size()!=p["initial_units"].size() or not _count(p["recipient_index"],p["initial_units"].size()-1):return false
	var roster:Array=p["initial_units"];var names:Dictionary={}
	for i in roster.size():
		var row:Variant=roster[i]
		if not _keys(row,ROSTER+STATE,STATE_EXTRA+["gear_score"]) or row["index"]!=i or not _identity_valid(row):return false
		names[row["nick"]]=true
	if roster[int(p["recipient_index"])]["is_enemy"]:return false
	for i in roster.size():
		if not _state_valid(roster[i],roster,names) or not _keys(p["units"][i],STATE,STATE_EXTRA) or p["units"][i]["index"]!=i or not _state_valid(p["units"][i],roster,names):return false
	if not _keys(p["totals"],TOTALS):return false
	for key in TOTALS:
		if not _count(p["totals"][key]):return false
	var initial:Array=_sums(roster);var final:Array=_sums(p["units"]);var totals:Dictionary=p["totals"]
	for side in 2:
		var prefix:String="a" if side==0 else "b";var lane:String="left" if side==0 else "right"
		if initial[side]["size"]<1 or initial[side]["size"]>30 or initial[side]["size"]!=totals[lane+"_size"] or final[side]["remaining"]!=totals[lane+"_remaining"]:return false
		if initial[side]["hp"]!=totals[prefix+"_start_hp"] or initial[side]["max_hp"]!=totals[prefix+"_max_hp"] or final[side]["hp"]!=totals[prefix+"_hp"] or final[side]["shield"]!=totals[prefix+"_shield"]:return false
	if not _scoreboard_valid(p["scoreboard"],roster,totals):return false
	if not p["events"] is Array or not _count(p["event_count"],MAX_EVENTS) or p["event_count"]<1 or p["events"].size()!=p["event_count"] or not _hex(p["events_digest"],64):return false
	var last_round:int=-1;var last_time:float=-1.0;var bytes:int=0
	for ev in p["events"]:
		if not _event_valid(ev,roster,names,p["mass_mode"],p["rounds"],float(p["initiative_duration"])) or int(ev["round"])<last_round or float(ev["time"])<last_time:return false
		if int(ev["a_hp"])>int(totals["a_max_hp"]) or int(ev["b_hp"])>int(totals["b_max_hp"]):return false
		last_round=int(ev["round"]);last_time=float(ev["time"]);bytes+=var_to_bytes(ev).size()
		if bytes>MAX_BYTES:return false
	return var_to_bytes(p).size()<=MAX_BYTES and _digest(p["events"])==p["events_digest"]

## Called only by the actual host settlement callback, BEFORE reward mutation.
## The returned attachment is staged, never itself a durable receipt.
static func capture_pending(game,packet:Dictionary,recipient_id:String)->Dictionary:
	if not is_instance_valid(game) or not _guest_id(recipient_id):return _bad("Нет подтверждённого гостя.")
	var data:Variant=game.get("activity_data");var id:String=str(packet.get("job_id",""))
	if not data is Dictionary or not data.get("jobs") is Dictionary:return _bad("Нет канонического боя.")
	var job:Variant=data["jobs"].get(id,{})
	if not job is Dictionary or job.get("status")!="settling" or job.get("category")!="combat" or job.get("id")!=id or not _count(job.get("seq")) or id!="activity_job:%d"%int(job["seq"]):return _bad("Не фактический момент завершения боя.")
	if not job.get("real_ids") is Array or not recipient_id in job["real_ids"] or recipient_id in job.get("passive_ids",[]):return _bad("Гость не является активным участником этого боя.")
	if packet.get("receipt")!=id or packet.get("kind")!=job.get("kind") or packet.get("context")!=job.get("context") or packet.get("real_ids")!=job.get("real_ids") or packet.get("passive_ids")!=job.get("passive_ids",[]):return _bad("Не совпадает фактический состав боя.")
	for pair in [["start_ms","start_ms"],["ended_ms","end_ms"],["duration_ms","duration_ms"],["manual_wait_ms","manual_wait_ms"]]:
		if not _count(packet.get(pair[0]),9223372036854775807) or packet[pair[0]]!=job.get(pair[1]):return _bad("Не совпадает время боя.")
	if Scheduler.now_ms(game)!=int(packet["ended_ms"]) or packet.get("manual")!=job.get("manual") or packet.get("legacy")!=job.get("legacy"):return _bad("Не совпадает момент завершения боя.")
	var held:Dictionary=_account_binding(game,recipient_id,id,str(job["kind"]))
	if held.is_empty():return _bad("Нет фактического резерва гостя.")
	var raw:Variant=job.get("result")
	if not raw is Dictionary or raw!=packet.get("result") or not _hex(job.get("digest"),64) or Worker.digest(raw)!=job["digest"] or Scheduler.duration_ms(raw)!=packet["duration_ms"]:return _bad("Не совпадает фактический результат боя.")
	if not raw.get("ok",false) or not job.get("options",{}).get("detailed",false) or not raw.get("initial_units") is Array or not raw.get("units") is Array or not raw.get("events") is Array:return _bad("Нет точного исходного состава или хода боя.")
	var permissions:Array=_public_scope(game,job,recipient_id,held,raw["initial_units"])
	var projection:Dictionary=_project_roster(raw["initial_units"],permissions)
	if projection.is_empty() or not projection["ids"].has(recipient_id):return _bad("Не разрешён полный видимый состав боя.")
	var initial:Array=projection["rows"];var final:Array=[]
	if raw["units"].size()!=initial.size():return _bad("Нет точного итогового состава.")
	for i in initial.size():
		var row:Dictionary=_project_state(raw["units"][i],initial,projection["ids"],projection["names"])
		if row.is_empty() or row["index"]!=i:return _bad("Не совпадает итоговый снимок бойца.")
		final.append(row)
	var events:Array=_project_events(raw["events"],initial,projection["ids"],projection["names"])
	if events.is_empty() or events.size()!=raw["events"].size():return _bad("Полная запись недоступна или превышает предел.")
	var scoreboard:Array=_project_scoreboard(raw.get("scoreboard"),initial,projection["ids"])
	if scoreboard.is_empty():return _bad("Нет точной таблицы вклада бойцов.")
	var totals:Dictionary={}
	for key in TOTALS:
		if not raw.has(key):return _bad("Нет фактического итогового значения.")
		totals[key]=raw[key]
	var p:Dictionary={"version":VERSION,"art_revision":ART_REVISION,"receipt_id":id,"seq":job["seq"],"request_seq":held["request_seq"],"kind":job["kind"],"source_digest":job["digest"],"start_ms":packet["start_ms"],"end_ms":packet["ended_ms"],"duration_ms":packet["duration_ms"],"manual_wait_ms":packet["manual_wait_ms"],"initiative_duration":raw.get("canonical_duration"),"recipient_index":projection["ids"][recipient_id],"team_mode":raw.get("team_mode"),"mass_mode":raw.get("mass_mode"),"formation_enabled":raw.get("formation_enabled"),"winner":raw.get("winner"),"forfeit":raw.get("forfeit"),"rounds":raw.get("rounds"),"totals":totals,"initial_units":initial,"units":final,"scoreboard":scoreboard,"events":events,"event_count":events.size(),"events_digest":_digest(events)}
	if not _packet_valid(p):return _bad("Безопасная полная запись боя не подтверждена.")
	var attachment:Dictionary={"recipient_id":recipient_id,"packet":p};attachment["digest"]=_digest(attachment)
	if var_to_bytes(_ordered(attachment)).size()>MAX_BYTES:return _bad("Запись превышает безопасный размер.")
	return {"ok":true,"pending":{"attachment":attachment,"request_seq":held["request_seq"]}}

static func _attachment_valid(attachment:Variant,receipt:Dictionary,recipient:String)->bool:
	if not _guest_id(recipient) or not _keys(attachment,["recipient_id","packet","digest"]) or attachment["recipient_id"]!=recipient or not _hex(attachment["digest"],64) or not _packet_valid(attachment["packet"]):return false
	var p:Dictionary=attachment["packet"]
	if p["receipt_id"]!=receipt.get("id") or p["seq"]!=receipt.get("seq") or p["kind"]!=receipt.get("kind") or p["end_ms"]!=receipt.get("end_ms") or p["source_digest"]!=receipt.get("digest") or (receipt.has("request_seq") and p["request_seq"]!=receipt["request_seq"]):return false
	return var_to_bytes(_ordered(attachment)).size()<=MAX_BYTES and _digest({"recipient_id":recipient,"packet":p})==attachment["digest"]
static func _manifest(attachment:Dictionary)->Dictionary:
	var p:Dictionary=attachment["packet"]
	return {"version":VERSION,"art_revision":ART_REVISION,"receipt_id":p["receipt_id"],"digest":attachment["digest"],"event_count":p["event_count"],"bytes":var_to_bytes(_ordered(attachment)).size()}

## Called after actual Scheduler receipt append and BEFORE the existing account
## reservation is removed. Caller stores attachment + manifest in the same
## atomic account receipt/backing record. This success does NOT authorize RPC.
static func bind_completed(game,pending:Dictionary,receipt:Dictionary,recipient_id:String)->Dictionary:
	if not is_instance_valid(game) or not _keys(pending,["attachment","request_seq"]) or not _attachment_valid(pending["attachment"],receipt,recipient_id):return _bad("Не подтверждена запись боя.")
	var data:Variant=game.get("activity_data")
	if not data is Dictionary or not data.get("receipts") is Array:return _bad("Нет фактической квитанции боя.")
	var matches:Array=data["receipts"].filter(func(r):return r is Dictionary and r.get("id")==receipt.get("id"))
	if matches.size()!=1 or matches[0]!=receipt:return _bad("Не совпадает фактическая квитанция боя.")
	var held:Dictionary=_account_binding(game,recipient_id,str(receipt["id"]),str(receipt["kind"]))
	if held.is_empty() or held["request_seq"]!=pending["request_seq"] or pending["attachment"]["packet"]["request_seq"]!=held["request_seq"]:return _bad("Не совпадает сохранённый резерв гостя.")
	var a:Dictionary=pending["attachment"].duplicate(true)
	return {"ok":true,"attachment":a,"render_ref":_manifest(a)}

## For the future co-op save/receive validator after bounded transport input.
## `confirmed_receipt` must be the authenticated, exact host_saved receipt,
## NOT a mutable in-progress receipt merely bearing a `durable` boolean.
## The transport owns sender/session/epoch, frozen account equality, current
## historical-visibility/revocation permission, and bounded byte/chunk limits.
static func valid_manifest(v:Variant)->bool:
	return _keys(v,["version","art_revision","receipt_id","digest","event_count","bytes"]) and v.get("version")==VERSION and v.get("art_revision")==ART_REVISION and v.get("receipt_id") is String and v["receipt_id"].begins_with("activity_job:") and v["receipt_id"].trim_prefix("activity_job:").is_valid_int() and int(v["receipt_id"].trim_prefix("activity_job:"))>0 and _hex(v.get("digest"),64) and _count(v.get("event_count"),MAX_EVENTS) and v["event_count"]>0 and _count(v.get("bytes"),MAX_BYTES) and v["bytes"]>0

static func validate_attachment(attachment:Variant,confirmed_receipt:Dictionary,recipient_id:String)->bool:
	if confirmed_receipt.get("durable")!=true or confirmed_receipt.get("actor_id")!=recipient_id or not _count(confirmed_receipt.get("request_seq"),1000000000) or int(confirmed_receipt["request_seq"])<1 or not confirmed_receipt.get("result") is Dictionary:return false
	return valid_manifest(confirmed_receipt["result"].get("render_ref")) and _attachment_valid(attachment,confirmed_receipt,recipient_id) and confirmed_receipt["result"].get("render_ref")==_manifest(attachment)

## Read-only TeamBattleView input even for 1x1 (the presentation-only wrapper
## also delegates here). No fake `a`/`b` actors, local
## Game lookup, Combat simulation, gear inference, private art or future events.
## Retain exact observed HP/rows; text is a view-only format of allowed actual
## event fields, not the discarded original potentially private raw text.
## The TeamBattleView adapter validates this actual viewer_side against the
## recipient index before rendering; physical formation/actor indices fixed.
## Future guest result/meter UI also reads viewer_won/side, never side0. Live
## shared manual is a separate host-authority contract, not this replay.
static func open_confirmed(attachment:Variant,confirmed_receipt:Dictionary,recipient_id:String)->Dictionary:
	if not validate_attachment(attachment,confirmed_receipt,recipient_id):return _bad("Подтверждённая запись боя недоступна.")
	var p:Dictionary=attachment["packet"];var initial:Array=p["initial_units"].duplicate(true);var events:Array=p["events"].duplicate(true)
	for row in initial:
		row["weapon_upgrade"]=row["weapon_glow"] # local art-only adapter, no equipment or upgrade data
		row.erase("weapon_glow")
	for ev in events:
		ev["text"]="%s · %s → %s"%[initial[int(ev["actor"])]["nick"],ev["skill"],initial[int(ev["target"])]["nick"]]
	var scoreboard:Array=[]
	for source in p["scoreboard"]:
		var row:Dictionary=source.duplicate(true);var identity:Dictionary=initial[int(row["index"])]
		row["nick"]=identity["nick"];row["side"]=identity["side"];row["class_id"]=identity["class_id"]
		if identity.has("gear_score"):row["gear_score"]=identity["gear_score"]
		scoreboard.append(row)
	var viewer_side:int=int(initial[int(p["recipient_index"])]["side"])
	var view:Dictionary={"ok":true,"viewer_side":viewer_side,"viewer_won":viewer_side==int(p["winner"]),"initial_units":initial,"units":p["units"].duplicate(true),"scoreboard":scoreboard,"events":events,"team_mode":p["team_mode"],"mass_mode":p["mass_mode"],"formation_enabled":p["formation_enabled"],"winner":p["winner"],"forfeit":p["forfeit"],"rounds":p["rounds"],"presentation_only":true,"canonical_job_id":p["receipt_id"],"canonical_duration_ms":p["duration_ms"],"ended_ms":p["end_ms"],"recipient_index":p["recipient_index"]}
	view.merge(p["totals"],true)
	return {"ok":true,"renderer":"team_battle_view","view":view}
