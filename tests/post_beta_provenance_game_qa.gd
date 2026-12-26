extends SceneTree
## Actual Game/1000 NPC canonical receipts, durable player acquisition,
## marketplace and typed dialogue. Use isolated XDG profile only. Optional
## genuine old-source fixture mode runs with a previous unmodified Game.
const S=preload("res://scripts/activity_scheduler.gd")
const E=preload("res://scripts/economy.gd")
const W=preload("res://scripts/activity_combat_worker.gd")
var game:Node
var failures:=0
var checks:=0
var completions:Array=[]
func _initialize()->void:_run.call_deferred()
func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:failures+=1;printerr("FAIL: ",label)
func _advance(ms:int)->bool:
	var result:Dictionary=game.activity_process_due_until(ms)
	check(result.get("ok",false),"actual canonical due "+str(ms)+" "+str(result.get("error","")))
	return bool(result.get("ok",false))
func _end(ticket:Dictionary)->int:return int(S.job(game,str(ticket.get("job_id",""))).get("end_ms",-1))
func _finish(ticket:Dictionary,label:String)->bool:
	check(ticket.get("ok",false) and ticket.get("pending",false),label+" reserved "+str(ticket.get("error","")))
	return ticket.get("ok",false) and _end(ticket)>=0 and _advance(_end(ticket))
func _new_world(path:String)->bool:
	game.save_enabled=false;game.save_path=path
	var made:Dictionary=game.create_character("QA источник",0,"warrior","QA провенанс","f2p",801372)
	check(made.get("ok",false) and game.npcs.size()==1000,"actual world with 1000 NPCs")
	game.set_speed(0)
	return bool(made.get("ok",false))
func _own_item(id:String)->Dictionary:return E.find_item(game.player,id)
func _npc_setup(index:int)->Dictionary:
	var actor:Dictionary=game.npcs[index]
	# Explicit controlled QA availability/wallet, no reward/drop rates changed.
	actor["online"]=true;actor["energy"]=100.0;actor["energy_time"]=game.time_min;actor["session_end"]=game.time_min+120.0;actor["break_until"]=0.0;actor["gold"]=10000
	S.transition_presence(game,str(actor["id"]),true)
	return actor
func _npc_lot(index:int,price:int)->Dictionary:
	var actor:Dictionary=_npc_setup(index);var id:String=actor["id"]
	var buy:Dictionary=game.activity_start_economy(actor,"buy_gear",{"slot":"ring"})
	if not _finish(buy,"actual NPC shop purchase"):return {}
	actor=game.get_actor(id)
	var item:Dictionary=actor["inventory"].back()
	var listed:Dictionary=game.activity_start_economy(actor,"auction_list",{"item_id":item["id"],"start_price":price,"buy_now":price,"duration":180})
	if not _finish(listed,"actual NPC auction reserve and settle"):return {}
	for lot in game.auction_state["listings"]:
		if lot["item"]["id"]==item["id"]:return {"seller":id,"lot_id":lot["id"],"item_id":item["id"]}
	return {}
func _raw(path:String,data:Dictionary)->bool:
	var file:=FileAccess.open(path,FileAccess.WRITE)
	if file==null:return false
	file.store_var(data,false);file.flush();var result:bool=file.get_error()==OK;file.close();return result
func _run_main()->void:
	var real_path:String="user://post_beta_provenance_%d.save"%OS.get_process_id()
	var fail_path:String="user://missing-provenance-%d/save.dat"%OS.get_process_id()
	if not _new_world(real_path):return
	# Explicit controlled QA wallet covers both the paid shop action and
	# subsequent real auction purchase; normal starting budgets are unchanged.
	game.player["gold"]=10000
	check(game.has_method("item_provenance") and game.has_method("contextual_dialogue"),"actual integrated runtime entry points")
	var materials:Dictionary=game.material_status()
	check(not materials["enabled"] and materials["ledger"]["lots"].is_empty(),"empty unapproved material policy, no backdated grants")
	var starter_id:String=game.player["equipment"]["weapon"]["id"]
	var starter:Dictionary=game.item_provenance(starter_id)
	check(starter.get("status")=="no_retained_acquisition_receipt","no invented receipt for pre-feature starter item")
	game.activity_completed.connect(func(outcome):completions.append({"job_id":outcome.get("job_id"),"durable":outcome.get("durable"),"result":outcome.get("result",{}).duplicate(true)}))
	game.save_enabled=true
	var t:Dictionary=game.buy_gear("ring")
	check(t.get("ok",false) and t.get("pending",false),"real player shop transaction reserved")
	if not t.get("ok",false):return
	var id:String=t["job_id"];var end:int=_end(t)
	check(_advance(end-1) and game._provenance.archive_for_save()["reward_rows"].is_empty(),"no early reward provenance")
	game.save_path=fail_path;completions.clear()
	check(_advance(end) and game.activity_status().get("pending_save",false),"real paid completion, intentionally failed durable write")
	var item:Dictionary=game.player["inventory"].back();var item_id:String=item["id"]
	check(completions.is_empty() and not game.item_provenance(item_id)["ok"] and not game.market_observation(item_id)["ok"],"undurable acquisition/market result not published")
	game.save_path=real_path
	check(game.save_game(),"actual successful retry confirms the same result")
	var proof:Dictionary=game.item_provenance(item_id)
	check(proof.get("status")=="confirmed_acquisition" and proof.get("receipt")==id and proof.get("item",{}).get("id")==item_id and completions.size()==1 and completions[0]["durable"],"one actual durably confirmed item provenance and completion")
	check(game.save_game() and game.load_game(false) and game.item_provenance(item_id)==proof and completions.size()==1,"receipt exact roundtrip and no duplicated presentation")
	# Existing actual item used for market query; no actual sale yet.
	var before_rng:int=game.rng.state
	var empty_market:Dictionary=game.market_observation(item_id)
	check(empty_market.get("ok",false) and empty_market["completed_prices"]["median"]==null and game.rng.state==before_rng,"read-only market has no manufactured sale")
	var lot:Dictionary=_npc_lot(0,200)
	check(not lot.is_empty(),"actual physical NPC escrow available")
	if lot.is_empty():return
	var observation:Dictionary=game.market_observation(lot["item_id"])
	check(observation.get("ok",false) and observation["active_asks"].size()>=1 and observation["completed_prices"]["median"]==null,"public real ask separate from completed prices")
	# Pure public UI option from actual seller; no automatic player consent.
	var actor:Dictionary=game.get_actor(lot["seller"])
	var options:Array=game.chat_replies("Торговля",lot["seller"],{"actor_id":lot["seller"]})
	var option:Dictionary={}
	for candidate in options:
		if candidate.get("id")=="typed:ask_lot":option=candidate;break
	check(not option.is_empty() and game.dialogue_messages().is_empty(),"actual typed UI option grounded in available lot")
	if option.is_empty():return
	t=game.contextual_dialogue(lot["seller"],"ask_lot",lot["lot_id"],"direct")
	check(t.get("ok",false) and t.get("pending",false),"actual Game direct reply reservation")
	if not t.get("ok",false):return
	id=t["job_id"];end=_end(t)
	check(game.dialogue_messages().is_empty() and game.load_game(false) and S.job(game,id).get("status")=="timed","actual pending typed reply reloads without early message")
	game.save_path=fail_path;completions.clear()
	check(_advance(end) and game.activity_status().get("pending_save",false) and game.dialogue_messages().is_empty() and completions.is_empty(),"failed typed reply write never publishes private/public dialogue")
	game.save_path=real_path
	check(game.load_game(false) and S.job(game,id).get("status")=="timed","durable old exact reservation restored")
	check(_advance(end),"actual typed receipt replays at exact old boundary")
	var messages:Array=game.dialogue_messages()
	check(messages.size()==2 and messages[0]["channel"]=="Личное" and messages[1]["channel"]=="Личное" and messages[0]["dialogue_receipt"]==id and messages[1]["dialogue_receipt"]==id,"one private conversation after actual durable receipt")
	check(completions.size()==1 and completions[0]["durable"] and not game.activity_busy("player"),"actual durable completion unlocks actor")
	var dialogue_module=load("res://scripts/world_dialogue.gd")
	var private_state:Dictionary=game._provenance.archive_for_save()["dialogue"]
	check(dialogue_module.visible(game,private_state,lot["seller"]).size()==1 and dialogue_module.visible(game,private_state,str(game.npcs[1]["id"])).is_empty(),"actual source and observer audience: direct seller sees, unrelated real NPC cannot read")
	var globally_copied:bool=false
	for msg in game.chat:
		var metadata:Variant=msg.get("context")
		if msg.get("dialogue_receipt")==id or (metadata is Dictionary and metadata.get("kind")=="typed_dialogue"):globally_copied=true
	check(not globally_copied,"private real reply is never copied into global legacy chat")
	check(not game.contextual_dialogue(lot["seller"],"ask_lot",lot["lot_id"],"trade").get("ok",false),"scope change cannot repeat same factual remark")
	check(game.save_game() and game.load_game(false) and game.dialogue_messages()==messages,"typed dialogue saves/reloads exactly once")
	# Actually settle the old public offer with existing auction code and gold.
	check(_finish(game.auction_buy(lot["lot_id"]),"actual player auction purchase"),"actual auction settlement")
	check(not _own_item(lot["item_id"]).is_empty(),"actual same physical item transferred")
	var sold:Dictionary=game.market_observation(lot["item_id"])
	check(sold.get("ok",false) and sold["sale_count"]==1 and sold["completed_prices"]["median"]==200.0 and sold["custody"]["custody"]["custodian"]=="player","real completed gold price and current custody from exact auction history")
	# Different source and expiry/logout during actual pending typed dialogue.
	game.time_min+=1.0
	var another:Dictionary=_npc_lot(1,400)
	if another.is_empty():return
	t=game.contextual_dialogue(another["seller"],"ask_lot",another["lot_id"],"trade")
	check(t.get("ok",false),"second actual typed option")
	if not t.get("ok",false):return
	id=t["job_id"];end=_end(t)
	var stale_job:Dictionary=S.job(game,id)
	var prior_receipts:int=game.activity_data["receipts"].size()
	check(end-int(stale_job["start_ms"])==1000,"actual typed interaction consumes one canonical second")
	game.get_actor(another["seller"])["online"]=false
	completions.clear()
	check(_advance(end) and not game.activity_busy("player") and completions.size()==1 and not completions[0]["result"]["ok"],"stale source produces durable domain refusal, not blocked Scheduler")
	check(game.dialogue_messages()==messages,"refusal has no fabricated response or global spam")
	check(game.activity_data["receipts"].size()==prior_receipts+1 and game.activity_data["receipts"].back()["id"]==id and S.job(game,id).is_empty() and S.now_ms(game)==end,"one real committed stale refusal receipt, actor released at due")
	check(_advance(end) and game.activity_data["receipts"].size()==prior_receipts+1 and completions.size()==1,"repeated due cannot add duplicate stale receipt")
	var data:Dictionary=game._read_save_data(real_path)
	check(data["provenance"]["dialogue"]["entries"].size()==2 and data["provenance"]["materials"]["entries"].is_empty(),"actual saved private receipt+refusal; no materials")
	var old:Dictionary=data.duplicate();old.erase("provenance")
	var legacy_path:String="user://post_beta_provenance_absent_%d.save"%OS.get_process_id()
	check(_raw(legacy_path,old),"structural old-field-absence fixture (not old binary)")
	game.save_path=legacy_path
	check(game.load_game(false) and game.dialogue_messages().is_empty() and game.material_status()["ledger"]["lots"].is_empty(),"missing additive field migrates safely without backfilled history")
	var bad:Dictionary=data.duplicate();bad["provenance"]=data["provenance"].duplicate(true);bad["provenance"]["reward_rows"][0]["retained_items"][0]["raw_id"]="corrupt"
	var bad_path:String="user://post_beta_provenance_bad_%d.save"%OS.get_process_id()
	check(_raw(bad_path,bad),"malformed isolated copy")
	var digest:String=FileAccess.get_sha256(bad_path);var player_before:Dictionary=game.player.duplicate(true)
	game.save_path=bad_path
	check(not game.load_game(false) and game.player==player_before and not game.save_game() and FileAccess.get_sha256(bad_path)==digest,"damaged provenance rejected before replacing live state or source bytes")
	game.save_path=real_path
	check(game.load_game(false) and game.dialogue_messages()==messages and game.item_provenance(item_id)==proof,"good actual source remains loadable")
func _domains()->Dictionary:
	# Compare the actual gameplay/save domains, not reports/provenance or
	# real wall timestamps. Both old and new use the same legal purchase.
	return {"player":game.player,"npcs":game.npcs,"guilds":game.guilds,"parties":game.parties,"auction_state":game.auction_state,"team_arena_data":game.team_arena_data,"activity_data":game.activity_data,"season_state":game.season_state,"time_min":game.time_min,"rng_seed":game.rng.seed,"rng_state":game.rng.state,"last_action":game.last_action,"events":game.events,"chat":game.chat,"rare_drops":game.rare_drops}
func _stored_domains(data:Dictionary)->Dictionary:
	var out:Dictionary={}
	for key in _domains():out[key]=data.get(key)
	return out
func _write_old(path:String)->void:
	check(not game.has_method("item_provenance") and not game.has_method("battle_report_archive"),"genuine released beta.1 source predates additive provenance/reports")
	if not _new_world(path):return
	game.save_enabled=true
	var t:Dictionary=game.player_dungeon(0,1,false)
	check(t.get("ok",false) and t.get("pending",false),"actual prior source pending PvE combat")
	if not t.get("ok",false):return
	check(_advance(S.now_ms(game)) and S.job(game,t["job_id"]).get("status")=="timed" and game.save_game(),"actual old-source computed pending battle persisted")
	var data:Dictionary=game._read_save_data(path)
	check(not data.has("provenance") and not data.has("battle_reports") and data["npcs"].size()==1000 and data["activity_data"]["jobs"].has(t["job_id"]),"genuine previous source pending save has no new fields")
	# Preserve the old durable pending checkpoint. Complete the same legal
	# command in old source memory and save its actual gameplay domain baseline.
	game.save_enabled=false
	var end:int=_end(t)
	check(_advance(end) and not game.activity_busy("player"),"actual beta1 legal combat settles once")
	check(int(game.player["xp"])!=int(data["player"]["xp"]) or int(game.player["gold"])!=int(data["player"]["gold"]) or int(game.player["level"])!=int(data["player"]["level"]),"actual old PvE result changes earned progression/balance")
	check(_raw(path+".completion",_domains()),"actual old-source completion baseline")
func _verify_old(path:String)->void:
	var prior:Dictionary=game._read_save_data(path)
	check(not prior.has("provenance") and not prior.has("battle_reports"),"actual released beta.1 checkpoint has no new fields")
	var copy_path:String="user://post_beta_genuine_old_%d.save"%OS.get_process_id()
	check(DirAccess.copy_absolute(ProjectSettings.globalize_path(path),ProjectSettings.globalize_path(copy_path))==OK,"isolated old checkpoint copy")
	game.save_path=copy_path;game.save_enabled=true
	check(game.load_game(false) and _domains()==_stored_domains(prior),"actual old source exact player/1000 NPC/guild/party/auction/team/queue/RNG preserved")
	check(game._provenance.archive_for_save()["reward_rows"].is_empty() and game.dialogue_messages().is_empty() and game.material_status()["ledger"]["lots"].is_empty(),"no old reward backfill, private historical dialogue or materials")
	var id:String=game.activity_data["busy"].get("player","")
	var pending:Dictionary=S.job(game,id)
	check(pending.get("kind")=="dungeon" and _advance(int(pending["end_ms"])),"original actual pending PvE completes at actual due")
	var baseline:Variant=game._read_save_data(path+".completion")
	check(baseline is Dictionary and _domains()==baseline,"old/new actual legal action exact XP/gold/items/NPC/RNG/receipt and world parity excluding additive archives")
	var old_items:Dictionary={}
	for item in prior["player"]["inventory"]:old_items[item["id"]]=true
	var observed:Dictionary={}
	for item in game.player["inventory"]:
		if old_items.has(item["id"]):continue
		var one:Dictionary=game.item_provenance(item["id"])
		check(one.get("receipt")==id and one.get("status")=="confirmed_acquisition","actual newly earned combat item has original real receipt")
		observed[item["id"]]=one
	check(game._provenance.archive_for_save()["reward_rows"].size()==(1 if not observed.is_empty() else 0),"no invented item origin if original actual combat gave no new loot")
	check(game.save_game() and game.load_game(false),"actual resumed combat receipt durable source reload")
	for item_id in observed:check(game.item_provenance(item_id)==observed[item_id],"one actual item receipt after reload")
	check(not game.activity_busy("player") and game.dialogue_messages().is_empty() and _domains()==baseline,"no extra old completion or private messages")
	print("OLD_BETA1_PARITY actual_new_items=",observed.size()," XP=",game.player["xp"]," gold=",game.player["gold"]," receipt=",id)
func _run()->void:
	game=root.get_node("Game");game.set_process(false);game.activity_worker_count=1
	var mode:bool=false
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--write-old="):mode=true;_write_old(arg.trim_prefix("--write-old="))
		elif arg.begins_with("--verify-old="):mode=true;_verify_old(arg.trim_prefix("--verify-old="))
	if not mode:_run_main()
	game.save_enabled=false
	print("POST_BETA_PROVENANCE_GAME ",checks-failures,"/",checks," checks; failures=",failures)
	quit(failures if checks>0 else 1)
