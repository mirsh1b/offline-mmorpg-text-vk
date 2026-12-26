extends SceneTree
## Actual two-process ENet StageB core gate. Typed commands use real Session,
## existing Game/TimedEconomy and canonical world. No UI claim, fake reward,
## changed timers or user files. One predeclared synthetic world.
const S=preload("res://scripts/activity_scheduler.gd")
const W=preload("res://scripts/activity_combat_worker.gd")
const E=preload("res://scripts/economy.gd")
const C=preload("res://scripts/coop_economy.gd")
const Accounts=preload("res://scripts/coop_accounts.gd")
const A=preload("res://scripts/auction.gd")
var role:String=""
var sync_dir:String=""
var port:int=7000
var session:Node
var game:Node
var checks:int=0
var failures:int=0
func _initialize()->void:_run.call_deferred()
func check(ok:bool,msg:String)->bool:
	checks+=1
	if not ok:failures+=1;push_error("FAIL "+role+" "+msg)
	return ok
func stop()->void:
	print("COOP_STAGEB_CORE_QA role=",role," checks=",checks," failures=",failures)
	quit(0 if failures==0 else 1)
func wait_for(predicate:Callable,label:String,limit:int=30000)->bool:
	var deadline:int=Time.get_ticks_msec()+limit
	while Time.get_ticks_msec()<deadline:
		if bool(predicate.call()):return check(true,label)
		await process_frame
	return check(false,label+" timed out")
func state()->Dictionary:return session.status()
func path(name:String)->String:return sync_dir.path_join(name+".bin")
func mark(name:String,value:Dictionary)->bool:
	var dst:String=path(name);var tmp:String=dst+".tmp"
	if FileAccess.file_exists(dst) or FileAccess.file_exists(tmp):return check(false,"duplicate marker "+name)
	var f:=FileAccess.open(tmp,FileAccess.WRITE)
	if f==null:return check(false,"cannot write synthetic marker "+name)
	f.store_var(value,false);f.close()
	return check(DirAccess.rename_absolute(tmp,dst)==OK,"actual rendezvous "+name)
func read(name:String)->Dictionary:
	var f:=FileAccess.open(path(name),FileAccess.READ)
	if f==null:return {}
	var v:Variant=f.get_var(false);f.close()
	return v if v is Dictionary else {}
func await_mark(name:String,limit:int=60000)->bool:
	return await wait_for(func():return FileAccess.file_exists(path(name)),"peer reached "+name,limit)
func disk()->Dictionary:
	var v:Variant=game._read_save_data(game._save_absolute())
	return v if v is Dictionary else {}
func peer_on_disk(data:Dictionary,id:String)->Dictionary:
	for a in data.get("peer_actors",[]):
		if a.get("id")==id:return a
	return {}
func row(id:String,rows:Array)->Dictionary:
	var found:Array=rows.filter(func(r):return r.get("id")==id)
	return found[0] if found.size()==1 else {}
func canonical(r:Dictionary)->Dictionary:
	var out:Dictionary={}
	for k in ["id","seq","kind","end_ms","digest"]:
		if r.has(k):out[k]=r[k]
	return out
func own(id:String)->Dictionary:return state().get("views",{}).get("economy",{}) if role=="guest" else C.own_view(game,id)
func local_empty()->bool:return game.player.is_empty() and game.npcs.is_empty() and game.peer_actors.is_empty() and not game.save_enabled and not game.is_processing() and not FileAccess.file_exists(game.save_path)
func speed(mult:int)->bool:
	var r:Dictionary=session.host_set_speed(mult)
	return check(r.get("ok",false) and int(game.time_scale)==mult,"actual host canonical speed "+str(mult))
func guest_view(id:String)->bool:
	if not check(session.request_view("economy").get("ok",false),"actual authenticated own view requested"):return false
	return await wait_for(func():return own(id).get("actor_id")==id and own(id).get("inventory") is Array and own(id).get("equipment") is Dictionary,"actual own economy view")
func guest_match_view(id:String,digest:String)->bool:
	if not check(session.request_view("economy").get("ok",false),"refresh actual own view"):return false
	return await wait_for(func():return W.digest(own(id))==digest,"guest own view equals exact verified host projection")
func guest_reserve(kind:String,args:Dictionary,name:String)->bool:
	var before:Dictionary=state().get("last_ack",{})
	if not check(session.submit(kind,args).get("ok",false),"actual authenticated typed "+kind):return false
	if not await wait_for(func():
		var a:Dictionary=state().get("last_ack",{})
		return a!=before and a.get("ok",false) and a.get("durable_reservation",false) and not str(a.get("job_id","")).is_empty(),"actual durable reserve ack "+kind):return false
	return mark(name,{"job_id":state()["last_ack"]["job_id"],"request_seq":state()["last_ack"]["request_seq"]})
func guest_reject(kind:String,args:Dictionary,name:String)->bool:
	var before:Dictionary=state().get("last_ack",{})
	if not check(session.submit(kind,args).get("ok",false),"actual remote rejection request submitted "+kind):return false
	if not await wait_for(func():
		var a:Dictionary=state().get("last_ack",{})
		return a!=before and not a.get("ok",true) and not a.get("durable_reservation",true) and str(a.get("job_id","")).is_empty(),"actual authoritative rejection "+kind):return false
	return mark(name,{})
func guest_done(name:String,id:String)->bool:
	if not await await_mark(name):return false
	var proof:=read(name);var expected:Dictionary=proof["receipt"]
	if not await wait_for(func():return state().get("last_receipt",{})==expected,"actual durable guest receipt matches host"):return false
	return check(local_empty(),"guest has no local world/save") and await guest_match_view(id,str(proof["own_digest"]))
func verify_job(name:String,kind:String,actor_id:String)->String:
	var m:=read(name);var id:String=str(m.get("job_id",""));var j:Dictionary=S.job(game,id);var saved:=disk()
	var account:Dictionary=saved.get("coop_accounts",{}).get(actor_id,{})
	if not check(not id.is_empty() and j.get("kind")==kind and j.get("real_ids")==[actor_id] and j.get("context",{}).get("actor_id")==actor_id and saved.get("activity_data",{}).get("jobs",{}).get(id)==j and account.get("jobs",{}).has(id),"actual exact persisted guest reservation "+kind):return ""
	return id
func host_done(id:String,actor_id:String,kind:String,name:String)->bool:
	if not speed(20):return false
	if not await wait_for(func():return state().get("last_receipt",{}).get("id")==id and state()["last_receipt"].get("durable",false),"actual guest completion committed "+kind):return false
	if not speed(0):return false
	var r:Dictionary=state()["last_receipt"];var saved:=disk();var exact:=row(id,game.activity_data["receipts"])
	var account:Dictionary=saved.get("coop_accounts",{}).get(actor_id,{})
	var projection:Dictionary=C.frozen_views(saved).get(actor_id,{}).get("economy",{})
	if not check(canonical(r)==exact and row(id,saved.get("activity_data",{}).get("receipts",[]))==exact and account.get("receipt")==r and account.get("jobs",{}).is_empty() and S.job(game,id).is_empty() and not projection.is_empty() and W.digest(projection)==W.digest(C.own_view(game,actor_id)) and Accounts.validate(saved.get("peer_actors",[]),saved.get("coop_accounts",{}),saved.get("activity_data",{}),S.to_ms(float(saved.get("time_min",0)))),"actual canonical receipt and exact committed own projection "+kind):return false
	return mark(name,{"receipt":r,"own_digest":W.digest(projection)})
func host_job(kind:String,args:Dictionary)->String:
	var r:Dictionary=game.activity_start_economy(game.player,kind,args)
	if not check(r.get("ok",false) and r.get("pending",false),"actual host economy "+kind):return ""
	var id:String=str(r["job_id"])
	if not speed(20) or not await wait_for(func():return not row(id,game.activity_data["receipts"]).is_empty(),"actual host canonical completion "+kind):return ""
	if not speed(0):return ""
	return id
func run_host()->void:
	var solo_path:String=game.save_path
	if not check(session.host(port,"127.0.0.1").get("ok",false),"actual LAN host") or not check(game.create_character("QA Shop Host",0,"warrior","QA StageB Economy","f2p",20261226).get("saved",false),"actual fixed synthetic world created") or not speed(0):stop();return
	if not mark("ready",{"code":state()["invite_code"]}) or not await await_mark("registered"):stop();return
	var id:String=str(read("registered")["actor_id"]);var a:Dictionary=game.get_actor(id);var saved:=disk()
	if not check(game.coop_real_human(id) and game.coop_controls_actor(id) and game.peer_actors.size()==1 and game.npcs.size()==1000 and not peer_on_disk(saved,id).is_empty() and not FileAccess.file_exists(solo_path),"distinct durable created peer and unchanged solo slot"):stop();return
	var host_before:String=W.digest([game.player,game.rng.state])
	var peer_before:String=W.digest([a,game.activity_data])
	var old_hash:String=FileAccess.get_sha256(game._save_absolute());var old_gen:int=game._save_committed_generation
	var wrong_item:String=str(game.player["equipment"]["helmet"]["id"])
	if not mark("wrong_owner",{"item_id":wrong_item,"own_digest":W.digest(C.frozen_views(saved)[id]["economy"])}) or not await await_mark("wrong_denied"):stop();return
	if not check(W.digest([game.player,game.rng.state])==host_before and W.digest([a,game.activity_data])==peer_before and FileAccess.get_sha256(game._save_absolute())==old_hash and game._save_committed_generation==old_gen,"wrong-owner actual rejection: no actor/RNG/seq/save mutation"):stop();return
	var original_gold:int=int(a["gold"]);var price:int=E.shop_gear_price(a)
	var original_helmet:String=str(a["equipment"]["helmet"]["id"])
	if not mark("buy_go",{}) or not await await_mark("buy_reserved"):stop();return
	var buy_id:=verify_job("buy_reserved","buy_gear",id)
	if buy_id.is_empty() or not check(int(a["gold"])==original_gold-price and a.has("activity_economy_hold") and W.digest([game.player,game.rng.state])==host_before,"actual prepaid peer wallet only"):stop();return
	if not await host_done(buy_id,id,"buy_gear","buy_done"):stop();return
	var bought:Dictionary=a["inventory"][-1]
	if not check(bought.get("owner_id")==id and bought.get("slot")=="helmet" and state()["last_receipt"]["result"].get("gold")==-price and state()["last_receipt"]["result"].get("cost")==price and int(a["gold"])==original_gold-price,"actual paid gear receipt signed exact cost and owned item"):stop();return
	var bought_id:String=str(bought["id"])
	if not mark("equip_go",{"item_id":bought_id}) or not await await_mark("equip_reserved"):stop();return
	var equip_id:=verify_job("equip_reserved","equip",id)
	if equip_id.is_empty() or not await host_done(equip_id,id,"equip","equip_done"):stop();return
	if not check(a["equipment"]["helmet"].get("id")==bought_id and not E.find_item(a,original_helmet).is_empty() and a["inventory"].any(func(x):return x.get("id")==original_helmet),"actual legal equip moved item and old gear, no fake grant"):stop();return
	game._drain_autosave(false)
	var good:String=game.save_path;var abs_good:String=game._save_absolute();var reserve_hash:String=FileAccess.get_sha256(abs_good);var reserve_gen:int=game._save_committed_generation
	var digest_before:String=W.digest([a,game.activity_data,game.rng.state,game.time_min])
	var bad:String="user://missing_stageB_%d/world.save"%OS.get_process_id()
	if not check(E.upgrade_cost(E.find_item(a,original_helmet))<=int(a["gold"]) and E.upgrade_cost(E.find_item(a,original_helmet))>0 and not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(bad).get_base_dir()),"actual affordable upgrade before synthetic write fault"):stop();return
	game.save_path=bad
	if not mark("fault_go",{"item_id":original_helmet}) or not await await_mark("fault_denied"):game.save_path=good;stop();return
	if not check(W.digest([a,game.activity_data,game.rng.state,game.time_min])==digest_before and not a.has("activity_economy_hold") and game._save_committed_generation==reserve_gen and FileAccess.get_sha256(abs_good)==reserve_hash and not FileAccess.file_exists(bad),"actual failed paid reservation returned escrow/marker/job/RNG, disk unchanged"):game.save_path=good;stop();return
	game.save_path=good
	if not mark("fault_restored",{"own_digest":W.digest(C.frozen_views(disk())[id]["economy"])}) or not await await_mark("fault_view_seen"):stop();return
	# Two genuine listings, no buy-now. At least the peer seller's lot
	# reaches the real passive expiry even if NPCs legitimately outbid.
	var host_buy_id:=await host_job("buy_gear",{"slot":"boots"})
	if host_buy_id.is_empty():stop();return
	var host_item:Dictionary=game.player["inventory"][-1]
	var host_list_id:=await host_job("auction_list",{"item_id":host_item["id"],"start_price":10,"duration":A.MIN_DURATION})
	if host_list_id.is_empty():stop();return
	var host_lot:Dictionary={}
	for lot in game.auction_state["listings"]:
		if lot.get("seller_id")=="player" and lot.get("item",{}).get("id")==host_item["id"]:host_lot=lot;break
	if not check(not host_lot.is_empty(),"actual host physical auction listing"):stop();return
	if not mark("market_go",{"host_lot":host_lot["id"],"peer_item":original_helmet}) or not await await_mark("peer_list_reserved"):stop();return
	var list_id:=verify_job("peer_list_reserved","auction_list",id)
	if list_id.is_empty() or not await host_done(list_id,id,"auction_list","peer_list_done"):stop();return
	var peer_lot:Dictionary={}
	for lot in game.auction_state["listings"]:
		if lot.get("seller_id")==id and lot.get("item",{}).get("id")==original_helmet:peer_lot=lot;break
	if not check(not peer_lot.is_empty(),"actual peer physical auction escrow owns item"):stop();return
	if not mark("bid_go",{"host_lot":host_lot["id"]}) or not await await_mark("guest_bid_reserved"):stop();return
	var bid_id:=verify_job("guest_bid_reserved","auction_bid",id)
	if bid_id.is_empty() or not await host_done(bid_id,id,"auction_bid","guest_bid_done"):stop();return
	var lawful_bid:int=A._next_bid(peer_lot)
	if not check(lawful_bid<=int(game.player["gold"]),"actual host current legal bid affordable"):stop();return
	var host_bid_id:=await host_job("auction_bid",{"listing_id":peer_lot["id"],"amount":lawful_bid})
	if host_bid_id.is_empty():stop();return
	if not mark("expiry_go",{}) or not await await_mark("expiry_ready"):stop();return
	var end_min:float=maxf(float(host_lot["expires_at"]),float(peer_lot["expires_at"]))
	# Real canonical world advancement, normal NPC actions/market expiry,
	# no changed duration, no invented result; fixed original lot deadline.
	game._advance_world(maxf(0.001,end_min-float(game.time_min)),false)
	var events:Array=game.coop_accounts[id].get("market_events",[])
	var passive:Array=events.filter(func(e):return e.get("source")=="passive")
	var final_disk:=disk();var persisted:Array=final_disk.get("coop_accounts",{}).get(id,{}).get("market_events",[])
	var terminal:Array=game.auction_state.get("history",[]).filter(func(h):return h.get("id") in [host_lot["id"],peer_lot["id"]])
	if not check(terminal.size()==2 and not passive.is_empty() and persisted==events and game._activity_unsaved.is_empty() and game._activity_clock_error.is_empty() and Accounts.validate(final_disk.get("peer_actors",[]),final_disk.get("coop_accounts",{}),final_disk.get("activity_data",{}),S.to_ms(float(final_disk.get("time_min",0)))),"actual both expiry terminals, at least one peer passive market custody event durably saved"):stop();return
	for e in passive:
		if not check(e.get("canonical",{}).is_empty() and e["before"]!=e["after"],"actual passive event without fabricated Scheduler receipt"):stop();return
	if not mark("expiry_done",{"events":C.event_views(persisted,id),"terminal":terminal.size(),"own_digest":W.digest(C.frozen_views(final_disk)[id]["economy"])}) or not await await_mark("finished"):stop();return
	check(not FileAccess.file_exists(solo_path),"solo file never touched")
	session.disconnect_session();stop()
func run_guest()->void:
	if not await await_mark("ready"):stop();return
	if not check(session.join("127.0.0.1",port,str(read("ready")["code"])).get("ok",false),"actual network join") or not await wait_for(func():return state().get("mode")=="registering","actual authenticated registration"):stop();return
	if not check(session.create_guest_character("QA Economy Peer","mage",2,"f2p").get("ok",false),"actual custom hero registration") or not await wait_for(func():return state().get("mode")=="guest" and state().get("world_ready",false),"actual durable own identity"):stop();return
	var id:String=str(state()["actor_id"])
	if not await guest_view(id) or not mark("registered",{"actor_id":id}) or not await await_mark("wrong_owner"):stop();return
	var wrong:=read("wrong_owner")
	if not await guest_match_view(id,str(wrong["own_digest"])) or not await guest_reject("equip",{"item_id":wrong["item_id"]},"wrong_denied"):stop();return
	if not await await_mark("buy_go") or not await guest_reserve("buy_gear",{"slot":"helmet"},"buy_reserved") or not await guest_done("buy_done",id):stop();return
	if not await await_mark("equip_go"):stop();return
	var bought_id:String=str(read("equip_go")["item_id"])
	if not check(own(id)["inventory"].any(func(x):return x.get("id")==bought_id and x.get("owner_id")==id),"actual own view contains bought physical item") or not await guest_reserve("equip",{"item_id":bought_id},"equip_reserved") or not await guest_done("equip_done",id):stop();return
	if not await await_mark("fault_go") or not await guest_reject("upgrade",{"item_id":read("fault_go")["item_id"]},"fault_denied") or not await await_mark("fault_restored"):stop();return
	if not await guest_match_view(id,str(read("fault_restored")["own_digest"])) or not mark("fault_view_seen",{}):stop();return
	if not await await_mark("market_go"):stop();return
	var market:=read("market_go")
	if not check(session.request_view("market").get("ok",false),"actual market view requested") or not await wait_for(func():return state().get("views",{}).get("market",{}).get("lots",[]).any(func(l):return l.get("id")==market["host_lot"] and not l.get("item",{}).has("id")),"public real listing without private physical origin ID"):stop();return
	if not await guest_reserve("auction_list",{"item_id":market["peer_item"],"start_price":10,"duration":A.MIN_DURATION},"peer_list_reserved") or not await guest_done("peer_list_done",id):stop();return
	if not await await_mark("bid_go"):stop();return
	var listing_id:String=str(read("bid_go")["host_lot"])
	if not check(session.request_view("market").get("ok",false),"actual refresh public lot before bid") or not await wait_for(func():return state().get("views",{}).get("market",{}).get("lots",[]).any(func(l):return l.get("id")==listing_id),"actual public host lot available"):stop();return
	var listed:Array=state()["views"]["market"]["lots"].filter(func(l):return l.get("id")==listing_id)
	var amount:int=int(listed[0]["next_bid"])
	if not check(amount>0 and amount<=int(own(id).get("gold",0)),"actual guest current legal bid affordable") or not await guest_reserve("auction_bid",{"listing_id":listing_id,"amount":amount},"guest_bid_reserved") or not await guest_done("guest_bid_done",id):stop();return
	if not await await_mark("expiry_go") or not mark("expiry_ready",{}) or not await await_mark("expiry_done",120000):stop();return
	var final:=read("expiry_done")
	if not await guest_match_view(id,str(final["own_digest"])) or not check(session.request_view("market").get("ok",false),"actual confirmed market event view requested") or not await wait_for(func():return state().get("views",{}).get("market",{}).get("events",[])==final["events"],"actual peer market events exactly match committed redacted projection"):stop();return
	check(local_empty(),"guest owns no local world or save")
	mark("finished",{});stop()
func _run()->void:
	Engine.max_fps=60
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--role="):role=arg.trim_prefix("--role=")
		if arg.begins_with("--sync-dir="):sync_dir=arg.trim_prefix("--sync-dir=")
		if arg.begins_with("--port="):port=int(arg.trim_prefix("--port="))
	var xdg:String=OS.get_environment("XDG_DATA_HOME").simplify_path()
	var expected:String=OS.get_environment("C06_STAGEB_QA_XDG").simplify_path()
	var user_root:String=ProjectSettings.globalize_path("user://").simplify_path()
	if not check(role in ["host","guest"] and expected.is_absolute_path() and expected==xdg and user_root.begins_with(expected.trim_suffix("/")+"/") and sync_dir.is_absolute_path() and DirAccess.dir_exists_absolute(sync_dir) and "--coop-test-mode" in OS.get_cmdline_user_args(),"explicit isolated synthetic profile"):stop();return
	session=root.get_node_or_null("CoopSession");game=root.get_node_or_null("Game")
	if not check(session!=null and game!=null and state().get("mode")=="choose" and game.player.is_empty(),"actual integrated core without existing world"):stop();return
	if role=="host":await run_host()
	else:await run_guest()
