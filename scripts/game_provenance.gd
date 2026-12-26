extends RefCounted
## Post-beta runtime controller; only observed actual player item sources and
## typed local replies. No material catalog/rate is approved or enabled.
## All views of the new archive follow the same atomic save confirmation as
## battle reports. State is replaced functionally, safe for frozen autosave.
const Receipt=preload("res://scripts/receipt_provenance.gd")
const Worker=preload("res://scripts/activity_combat_worker.gd")
const Scheduler=preload("res://scripts/activity_scheduler.gd")
const Economy=preload("res://scripts/economy.gd")
const MaterialLedger=preload("res://scripts/material_ledger.gd")
const Market=preload("res://scripts/market_provenance.gd")
const Dialogue=preload("res://scripts/world_dialogue.gd")
const ITEM_REWARD_KINDS=["pack_open","buy_gear","daily","collection_claim","tower_claim"]
const REWARD_ROWS:=96
const REWARD_ITEMS_PER_ROW:=32
var _state:Dictionary=empty_state("")
var _confirmed:Dictionary=_state
var _dialogue_cache_key:String=""
var _dialogue_cache:Array=[]

static func empty_state(world_id:String)->Dictionary:
	return {"version":1,"world_nonce":world_id,"materials":MaterialLedger.new_state(),"dialogue":Dialogue.new_state(),"reward_rows":[],"evicted_reward_rows":0}
func reset(world_id:String="")->void:
	_state=empty_state(world_id);_confirmed=_state
func archive_for_save()->Dictionary:return _state
func confirm(snapshot:Dictionary)->void:_confirmed=snapshot
func restore(snapshot:Dictionary)->void:
	_state=snapshot;_confirmed=snapshot
func _visible_state(game)->Dictionary:return _state if not game.save_enabled else _confirmed
static func _bad(message:String)->Dictionary:return {"ok":false,"error":message}
static func _text(v:Variant)->bool:return v is String and not v.is_empty() and v.length()<=256
static func _actor_map(game)->Dictionary:
	var actors:Dictionary={"player":game.player}
	for actor in game.npcs:actors[str(actor["id"])]=actor
	# Co-op physical peers are part of global custody, not extra viewers.
	# Existing host-only origin/dialogue visibility remains unchanged.
	if game.has_method("coop_real_human"):
		for actor in game.peer_actors:actors[str(actor["id"])]=actor
	return actors

static func _item_origin(item:Dictionary)->Dictionary:
	# Projection from the actual physical item, not a reconstruction of loot.
	if not _text(item.get("id")) or not _text(item.get("origin_raw_id")) or item.get("origin_owner")!="player" or item.get("owner_id")!="player" or not bool(item.get("ownership_assigned",false)):return {}
	if not _text(item.get("name")) or not item.get("source","") is String or not item.get("rarity") is int or int(item["rarity"])<0 or int(item["rarity"])>5 or not item.get("level") is int or int(item["level"])<1 or int(item["level"])>Economy.MAX_LEVEL:return {}
	return {"id":item["id"],"raw_id":item["origin_raw_id"],"origin_owner":"player","name":item["name"],"source":item.get("source",""),"rarity":item["rarity"],"level":item["level"]}
static func _reward_for_player(packet:Dictionary,actual:Dictionary,actor_id:String)->Dictionary:
	if not "player" in packet.get("real_ids",[]) or "player" in packet.get("passive_ids",[]) or bool(packet.get("legacy",false)) or bool(packet.get("result",{}).get("forfeit",false)) or not actual.get("ok",false):return {}
	if packet["kind"] in ITEM_REWARD_KINDS:return actual if actor_id=="player" else {}
	if not packet["kind"] in Scheduler.MODES:return {}
	if actual.get("individual_rewards") is Dictionary and actual["individual_rewards"].get("player") is Dictionary:return actual["individual_rewards"]["player"]
	return actual.get("reward",{}) if actor_id=="player" and actual.get("reward",{}) is Dictionary else {}
func capture_reward(game,packet:Dictionary,actual:Dictionary,actor_id:String)->Dictionary:
	# Called *after* the real source reward operation succeeded, while its
	# exact Scheduler packet is still in settling state. No new grants.
	var reward:Dictionary=_reward_for_player(packet,actual,actor_id)
	var items:Variant=reward.get("items",[])
	if not items is Array or items.is_empty():return {}
	var proof:Dictionary=Receipt.capture(game,packet)
	if not proof["ok"]:return {}
	var selected:Array=items.slice(maxi(0,items.size()-REWARD_ITEMS_PER_ROW))
	var candidate_ids:Dictionary={};var projections:Array=[]
	for item in selected:
		if not item is Dictionary:return {}
		var origin:Dictionary=_item_origin(item)
		if origin.is_empty() or candidate_ids.has(origin["id"]):return {}
		candidate_ids[origin["id"]]=item
		projections.append(origin)
	# Receipted acquisition must be present in actual player custody at this
	# boundary. Do not infer a grant from an inventory snapshot or RNG.
	var actual_count:int=0
	for item in game.player.get("inventory",[])+game.player.get("equipment",{}).values():
		if not item is Dictionary:continue
		var id:String=str(item.get("id",""))
		if candidate_ids.has(id) and item==candidate_ids[id]:actual_count+=1
	if actual_count!=selected.size():return {}
	var row:Dictionary={"proof":proof["proof"],"total_items":items.size(),"retained_items":projections,"omitted_items":items.size()-projections.size()}
	row["seal"]=Receipt.seal(row,"seal")
	return row
static func _valid_origin(v:Variant)->bool:
	if not v is Dictionary or v.size()!=7 or not _text(v.get("id")) or not _text(v.get("raw_id")) or v.get("origin_owner")!="player" or not _text(v.get("name")) or not v.get("source") is String or not v.get("rarity") is int or int(v["rarity"])<0 or int(v["rarity"])>5 or not v.get("level") is int or int(v["level"])<1 or int(v["level"])>Economy.MAX_LEVEL:return false
	var id:String=v["id"]
	if not id.begins_with("player:") or not id.ends_with(":"+str(v["raw_id"])):return false
	var serial:String=id.trim_prefix("player:").trim_suffix(":"+str(v["raw_id"]))
	return serial.is_valid_int() and serial.to_int()>0 and str(serial.to_int())==serial
static func _valid_row(row:Variant)->bool:
	if not row is Dictionary or row.size()!=5 or not Receipt.valid(row.get("proof")) or not Receipt.sha(row.get("seal")) or row["seal"]!=Receipt.seal(row,"seal"):return false
	var proof:Dictionary=row["proof"]
	if not "player" in proof["real_ids"] or "player" in proof["passive_ids"] or proof["legacy"] or proof["forfeit"] or not proof["kind"] in ITEM_REWARD_KINDS+Scheduler.MODES:return false
	if not row.get("total_items") is int or not row.get("omitted_items") is int or not row.get("retained_items") is Array or row["retained_items"].is_empty() or row["retained_items"].size()>REWARD_ITEMS_PER_ROW or int(row["omitted_items"])<0 or int(row["total_items"])!=int(row["omitted_items"])+row["retained_items"].size():return false
	var seen:Dictionary={}
	for item in row["retained_items"]:
		if not _valid_origin(item) or seen.has(item["id"]):return false
		seen[item["id"]]=true
	return true
func append_reward(game,row:Dictionary)->void:
	if row.is_empty():return
	if not _valid_row(row) or not Receipt.latest_committed(game,row["proof"]):return
	var rows:Array=_state["reward_rows"].duplicate()
	var existing:Dictionary={}
	for old in rows:
		if old["proof"]["receipt"]==row["proof"]["receipt"]:return
		for item in old["retained_items"]:existing[item["id"]]=true
	for item in row["retained_items"]:
		if existing.has(item["id"]):return
	var next:Dictionary=_state.duplicate()
	rows.append(row.duplicate(true))
	next["reward_rows"]=rows
	while rows.size()>REWARD_ROWS:
		rows.pop_front();next["evicted_reward_rows"]+=1
	_state=next

func material_status(game)->Dictionary:
	# No source of new material rewards today. The versioned additive state
	# exists in the same save boundary; a policy and adapter require approval.
	return {"enabled":false,"reason":"no_approved_material_policies","ledger":MaterialLedger.view(_visible_state(game)["materials"])}
func market_view(game,item_id:String,minutes:float=10080.0)->Dictionary:
	var actors:Dictionary=_actor_map(game)
	var current:Dictionary=Market.current_item(actors,game.guilds,game.auction_state,"player",item_id,game.time_min)
	if not current["ok"]:return current
	var item:Dictionary=Economy.find_item(game.player,item_id)
	if item.is_empty():
		for lot in game.auction_state.get("listings",[]):
			if lot.get("item",{}).get("id")==item_id and lot.get("status","active")=="active" and float(lot.get("expires_at",0))>float(game.time_min):
				item=lot["item"];break
	if item.is_empty():return _bad("Нет текущего предмета.")
	var observed:Dictionary=Market.observe(actors,game.guilds,game.auction_state,item,game.time_min,minutes)
	if observed.get("ok",false):observed["custody"]=current
	return observed
func item_origin(game,item_id:String)->Dictionary:
	# A historical player acquisition remains our own record after sale. For
	# another actor, only current public escrow or own item is inspectable.
	var state:Dictionary=_visible_state(game)
	for i in range(state["reward_rows"].size()-1,-1,-1):
		var row:Dictionary=state["reward_rows"][i]
		for item in row["retained_items"]:
			if item["id"]==item_id:return {"ok":true,"status":"confirmed_acquisition","item":item.duplicate(true),"receipt":row["proof"]["receipt"],"kind":row["proof"]["kind"],"end_ms":row["proof"]["ended_ms"],"total_items":row["total_items"],"omitted_items":row["omitted_items"]}
	var current:Dictionary=Market.current_item(_actor_map(game),game.guilds,game.auction_state,"player",item_id,game.time_min)
	return current if not current["ok"] else {"ok":true,"status":"no_retained_acquisition_receipt","custody":current}

func prepare_dialogue(game,target:String,id:String,source_id:String,scope:String)->Dictionary:
	return Dialogue.prepare(game,_state["dialogue"],target,id,source_id,scope)
func capture_dialogue(game,packet:Dictionary)->Dictionary:
	var captured:Dictionary=Dialogue.capture_settlement(game,_state["dialogue"],packet)
	if not captured["ok"]:return captured
	if not Dialogue.preview_commit(_state["dialogue"],captured["capture"])["ok"]:return _bad("Не удалось подтвердить запись реплики.")
	return captured
func append_dialogue(game,capture:Dictionary)->bool:
	var committed:Dictionary=Dialogue.append_completed(game,_state["dialogue"],capture)
	if not committed.get("ok",false):return false
	var next:Dictionary=_state.duplicate();next["dialogue"]=committed["state"];_state=next
	return true
func dialogue_messages(game)->Array:
	var state:Dictionary=_visible_state(game)
	var entries:Array=state["dialogue"]["entries"]
	var guild_id:String=str(game.player.get("guild_id",""))
	# Current membership is part of the read-cache key. Leaving or joining
	# a guild invalidates visibility immediately, even without a new receipt.
	var membership:Array=[]
	for guild in game.guilds:
		if guild.get("id")==guild_id:
			for id in guild.get("members",[]):membership.append([id,game.get_actor(str(id)).get("guild_id",""),game.get_actor(str(id)).get("guild_joined_at",-1.0)])
			break
	var tip:String=str(entries.back()["seal"]) if not entries.is_empty() else ""
	var key:String=Worker.digest([state["world_nonce"],tip,guild_id,game.player.get("guild_joined_at",-1.0),membership])
	if key==_dialogue_cache_key:return _dialogue_cache.duplicate(true)
	var rows:Array=[]
	var visible:Array=Dialogue.visible(game,state["dialogue"],"player")
	for row:Dictionary in visible:
		var channel:String={"world":"Мир","trade":"Торговля","guild":"Гильдия","direct":"Личное"}[row["audience"]]
		var at:float=Scheduler.to_minutes(row["ended_ms"])
		for pair in [[row["speaker"],"question"],[row["target"],"reply"]]:
			var actor:Dictionary=game.get_actor(pair[0])
			# No private audience or raw context is sent into the global chat.
			rows.append({"time":at,"nick":str(actor.get("nick",pair[0])),"actor_id":pair[0],"text":row["message"][pair[1]],"channel":channel,"context":{"kind":"typed_dialogue"},"dialogue_receipt":row["receipt"]})
	_dialogue_cache_key=key;_dialogue_cache=rows
	return rows.duplicate(true)
func dialogue_options(game,channel:String,target:String,entry:Dictionary)->Array:
	var out:Array=[]
	if target.is_empty() or target=="player" or (game.has_method("coop_real_human") and game.coop_real_human(target)):return out
	var context:Variant=entry.get("context",{})
	var source:Dictionary=context if context is Dictionary else {"kind":str(context)}
	var intents:Array=[]
	if channel=="Торговля" or channel=="Личное":
		for lot in game.auction_state.get("listings",[]):
			if lot.get("seller_id")==target and lot.get("status","active")=="active" and float(lot.get("expires_at",0))>float(game.time_min):
				intents.append(["ask_lot",str(lot["id"]),"direct" if channel=="Личное" else "trade"]);break
	if str(source.get("kind",""))=="combat_report" and _text(source.get("receipt")):
		intents.append(["review_battle",source["receipt"],"direct"])
	if channel=="Мир" or channel=="Личное":
		if str(source.get("kind",""))=="loot" and entry.get("items") is Array:
			for item in entry["items"]:
				if item is Dictionary and _text(item.get("id")):
					intents.append(["recognize_loot",item["id"],"direct" if channel=="Личное" else "world"]);break
	if channel=="Гильдия":
		for guild in game.guilds:
			if guild.get("id")==game.player.get("guild_id") and target in guild.get("members",[]):
				var plan:Dictionary=guild.get("activity_plan",{})
				if _text(plan.get("id")):intents.append(["ask_guild_plan",plan["id"],"guild"])
				break
	for spec in intents:
		# Keep the disabled exact typed option (and therefore suppress its old
		# generic equivalent), rather than bypassing a stopped canonical clock.
		var clock_error:Variant=game.get("_activity_clock_error")
		var prepared:Dictionary=_bad("Игровые часы остановлены из-за ошибки.") if clock_error is String and not clock_error.is_empty() else prepare_dialogue(game,target,spec[0],spec[1],spec[2])
		var typed_id:String="typed:"+str(spec[0])
		if prepared.get("ok",false):
			out.append({"id":typed_id,"label":prepared["label"],"target_id":target,"channel":channel,"context":prepared["context"],"enabled":true,"cooldown_remaining":0.0})
		else:
			var wait_ms:int=int(prepared.get("cooldown_remaining_ms",0))
			var label:String={"ask_lot":"Спросить об условиях лота","recognize_loot":"Поздравить с находкой","review_battle":"Обсудить подтверждённый бой","ask_guild_plan":"Узнать окно гильдии"}.get(spec[0],"Контекстная реплика")
			out.append({"id":typed_id,"label":label,"target_id":target,"channel":channel,"context":{},"enabled":false,"cooldown_remaining":float(wait_ms)/60000.0,"cooldown_remaining_ms":wait_ms,"error":prepared.get("error","Реплика недоступна.")})
	return out
static func validate_loaded(state:Variant,activity:Dictionary,actors:Dictionary,guilds:Array,auction:Dictionary,world_id:String)->bool:
	if not state is Dictionary or state.size()!=6 or state.get("version")!=1 or state.get("world_nonce")!=world_id or not Worker.plain(state) or not state.get("materials") is Dictionary or not state.get("dialogue") is Dictionary or not state.get("reward_rows") is Array or state["reward_rows"].size()>REWARD_ROWS or not state.get("evicted_reward_rows") is int or int(state["evicted_reward_rows"])<0:return false
	if not MaterialLedger.validate_loaded(state["materials"],activity,actors) or not Dialogue.validate_loaded(state["dialogue"],activity,actors):return false
	var wanted:Dictionary={};var seen_receipts:Dictionary={};var last:int=-1
	for row in state["reward_rows"]:
		if not _valid_row(row) or not Receipt.valid_retained(activity,row["proof"]) or seen_receipts.has(row["proof"]["receipt"]) or int(row["proof"]["ended_ms"])<last:return false
		last=row["proof"]["ended_ms"];seen_receipts[row["proof"]["receipt"]]=true
		for item in row["retained_items"]:
			if wanted.has(item["id"]):return false
			var serial:String=str(item["id"]).trim_prefix("player:").trim_suffix(":"+str(item["raw_id"]))
			if int(serial)>int(actors.get("player",{}).get("item_seq",0)):return false
			wanted[item["id"]]=item
	# Staged receipt pending validation; a stale source is legitimate and
	# settles as a refusal, while a corrupt typed reservation is rejected.
	for job in activity.get("jobs",{}).values():
		var ctx:Dictionary=job.get("context",{})
		if ctx.get("adapter")=="world_dialogue_v1" and (job.get("kind")!="chat_reply" or job.get("real_ids")!=["player"] or not Dialogue.validate_pending_context(ctx,actors,int(job.get("start_ms",-1)))):return false
	if wanted.is_empty():return true
	# Existing SaveIntegrity already checks global duplicate physical IDs.
	# Here cross-check immutable origin for any retained item still in custody;
	# a genuinely sold/destroyed item may have no live custody record.
	var held:Array=[]
	for actor in actors.values():held.append_array(actor.get("inventory",[]));held.append_array(actor.get("equipment",{}).values())
	for guild in guilds:held.append_array(guild.get("bank",[]))
	for lot in auction.get("listings",[]):held.append(lot.get("item",{}))
	for item in held:
		if not item is Dictionary or not wanted.has(item.get("id","")):continue
		var origin:Dictionary=wanted[item["id"]]
		if item.get("origin_owner")!=origin["origin_owner"] or item.get("origin_raw_id")!=origin["raw_id"]:return false
	return true
