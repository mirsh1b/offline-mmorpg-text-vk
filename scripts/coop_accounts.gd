extends RefCounted
## Dedicated co-op v5 ownership. Solo v4 does not carry these fields.
const Worker=preload("res://scripts/activity_combat_worker.gd")
const CoopEconomy=preload("res://scripts/coop_economy.gd")
const Economy=preload("res://scripts/economy.gd")
const CoopSocial=preload("res://scripts/coop_social.gd")
const ACTIONS=["rest","sleep","dungeon","tower","pack_open","pack_buy","equip","quick_equip","unequip","upgrade","sell","sell_rarity","buy_gear","buy_crystals","daily","collection_claim","tower_claim","auction_list","auction_buy","auction_bid","auction_cancel","auction_claim","cosmetic_equip","title_equip"]+CoopSocial.ACTIONS
const CLASSES=["warrior","assassin","mage","berserker","archer"]
const MAX_PEERS=1
static func hex(value:Variant,length:int)->bool:
	if not value is String or value.length()!=length:return false
	for c in value:
		if not c in "0123456789abcdef":return false
	return true
static func peer_id(value:Variant)->bool:
	return value is String and value.begins_with("peer_") and hex(value.trim_prefix("peer_"),32)
static func token_hash(world_nonce:String,token:String)->String:
	return (world_nonce+":"+token).sha256_text()
static func row(receipt:Dictionary)->Dictionary:
	var out:Dictionary={}
	for k in ["id","seq","kind","end_ms","digest"]:
		if receipt.has(k):out[k]=receipt[k]
	return out
static func _receipt_valid(r:Variant,actor_id:String,activity:Dictionary,clock_ms:int)->bool:
	if not r is Dictionary:return false
	if r.is_empty():return true
	if r.size()!=9 or r.get("actor_id")!=actor_id or not r.get("request_seq") is int or int(r["request_seq"])<1 or r.get("durable")!=true or not r.get("result") is Dictionary or not Worker.plain(r["result"]):return false
	if not r.get("seq") is int or int(r["seq"])<1 or r.get("id")!="activity_job:%d"%int(r["seq"]) or not r.get("kind") in ACTIONS or not r.get("end_ms") is int or int(r["end_ms"])<0 or int(r["end_ms"])>clock_ms or not hex(r.get("digest"),64):return false
	var result:Dictionary=r["result"]
	# Only the explicit guest result projection may survive a restart.
	for key in result:
		if not key in ["ok","won","winner","rounds","minutes","restored","canonical_job_id","canonical_duration_ms","ended_ms","title","reward","event_count","events","events_digest","events_omitted","count","gold","crystals","budget","remaining","fee","price","cost","rank_after","upgraded","item_count","listing_id","message","error","joined","pending","accepted","disbanded"]:return false
		if key in ["message","error","joined","pending","accepted","disbanded"] and not r["kind"] in CoopSocial.ACTIONS:return false
	for key in ["ok","won","upgraded","joined","pending","accepted","disbanded"]:
		if result.has(key) and not result[key] is bool:return false
	for key in ["winner","rounds","minutes","restored","canonical_duration_ms","ended_ms","event_count","count","gold","crystals","budget","remaining","fee","price","cost","rank_after","item_count"]:
		if result.has(key) and not result[key] is int:return false
	if result.has("title") and not result["title"] is String:return false
	for key in ["message","error"]:
		if result.has(key) and (not result[key] is String or str(result[key]).length()>500):return false
	if result.has("listing_id") and not result["listing_id"] is String:return false
	for key in ["count","crystals","remaining","fee","price","cost","rank_after","item_count"]:
		if result.has(key) and int(result[key])<0:return false
	if result.has("gold"):
		var gold:int=int(result["gold"])
		if gold>Economy.MAX_BALANCE or gold< -Economy.MAX_BALANCE:return false
		if gold<0 and (not r["kind"] in ["buy_gear","upgrade"] or not result.get("cost") is int or int(result["cost"])!= -gold):return false
	if result.has("budget") and int(result["budget"])< -1:return false
	if not r["kind"] in CoopEconomy.COMMANDS:
		for key in ["count","gold","crystals","budget","remaining","fee","price","cost","rank_after","upgraded","item_count","listing_id"]:
			if result.has(key):return false
	if result.has("canonical_job_id") and result["canonical_job_id"]!=r["id"]:return false
	if result.has("ended_ms") and result["ended_ms"]!=r["end_ms"]:return false
	if result.has("reward"):
		if not result["reward"] is Dictionary:return false
		for key in result["reward"]:
			if not key in ["gold","xp","item_count"] or not result["reward"][key] is int or int(result["reward"][key])<0:return false
	if not result.get("event_count") is int or int(result["event_count"])<0:return false
	if r["kind"] in CoopSocial.ACTIONS and (result.get("event_count")!=0 or not result.get("ok") is bool or result.has("reward") or result.has("won") or result.has("winner") or result.has("rounds") or result.has("title")):return false
	if result.has("events"):
		if not result["events"] is Array or result["events"].size()>256 or result["events"].size()!=int(result["event_count"]) or result.get("events_digest")!=Worker.digest(result["events"]) or result.has("events_omitted"):return false
	elif result.get("events_omitted")!=true or result.has("events_digest"):return false
	var rows:Variant=activity.get("receipts",[])
	if not rows is Array:return false
	var matches:Array=[]
	for actual in rows:
		if actual is Dictionary and actual.get("id")==r["id"]:matches.append(actual)
	if not matches.is_empty():return matches==[row(r)]
	# A retained own result can outlive the global bounded ring; this is
	# consistency with historical eviction, not proof against wholesale edits.
	if rows.size()!=1024 or not rows[0] is Dictionary or not activity.get("seq") is int or int(r["seq"])>int(activity["seq"]) or activity.get("jobs",{}).has(r["id"]):return false
	var oldest:Dictionary=rows[0]
	return int(r["end_ms"])<int(oldest.get("end_ms",-1)) or (int(r["end_ms"])==int(oldest.get("end_ms",-1)) and int(r["seq"])<int(oldest.get("seq",-1)))
static func validate(peers:Variant,accounts:Variant,activity:Variant,clock_ms:int)->bool:
	if not peers is Array or not accounts is Dictionary or not activity is Dictionary or not activity.get("jobs") is Dictionary or not activity.get("receipts") is Array or peers.size()>MAX_PEERS or accounts.size()!=peers.size():return false
	var ids:Dictionary={}
	for actor in peers:
		if not actor is Dictionary or not peer_id(actor.get("id")) or ids.has(actor["id"]) or not actor.get("nick") is String or actor["nick"].strip_edges()!=actor["nick"] or actor["nick"].is_empty() or actor["nick"].length()>24 or not actor.get("class_id") in CLASSES or not actor.get("avatar") is int or not int(actor["avatar"]) in range(6) or actor.get("online")!=false or actor.get("economy_initialized")!=true or not actor.get("budget_mode") in ["f2p","small","medium","whale","sandbox"]:return false
		for k in ["level","xp","gold"]:
			if not actor.get(k) is int or int(actor[k])< (1 if k=="level" else 0):return false
		if not actor.get("inventory") is Array or not actor.get("equipment") is Dictionary:return false
		ids[actor["id"]]=true
		var acc:Variant=accounts.get(actor["id"])
		if not acc is Dictionary or not acc.size() in [5,6] or (acc.size()==6 and not acc.has("market_events")) or acc.get("actor_id")!=actor["id"] or not hex(acc.get("token_hash"),64) or not acc.get("created_ms") is int or int(acc["created_ms"])<0 or int(acc["created_ms"])>clock_ms or not acc.get("jobs") is Dictionary or acc["jobs"].size()>1 or not acc.get("receipt") is Dictionary:return false
		if not _receipt_valid(acc["receipt"],actor["id"],activity,clock_ms):return false
		if acc.has("market_events") and not CoopEconomy.valid_ledger(acc["market_events"],actor["id"],activity,clock_ms):return false
		for id in acc["jobs"]:
			var bind:Variant=acc["jobs"][id]
			var job:Variant=activity.get("jobs",{}).get(id)
			if not id is String or not bind is Dictionary or bind.size()!=3 or bind.get("actor_id")!=actor["id"] or not bind.get("request_seq") is int or int(bind["request_seq"])<1 or not bind.get("kind") in ACTIONS or not job is Dictionary or job.get("kind")!=bind["kind"] or not CoopSocial.owned_job(job,str(actor["id"])):return false
			if acc["receipt"].get("id")==id:return false
	for id in activity.get("jobs",{}):
		var job:Variant=activity["jobs"][id]
		if not job is Dictionary or not job.get("real_ids") is Array or not job.get("passive_ids",[]) is Array:return false
		for aid in job.get("real_ids",[])+job.get("passive_ids",[]):
			if ids.has(aid) and not accounts[aid]["jobs"].has(id) and not CoopSocial.external_party_job(job,str(aid)):return false
	return true
