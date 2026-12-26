extends "res://tests/coop_v2_account_restart_qa.gd"
## StageB actual Main UI: host-confirmed own view, real gold-shop purchase,
## equip/unequip/re-equip, exact paid state through a separate host process.
## No auction/party/guild UI or local mirrored Game.player is fabricated.
func stop()->void:
	print("COOP_STAGEB_UI_QA role=",role," checks=",checks," failures=",failures," actual_pointer_clicks=",clicks)
	quit(0 if failures==0 else 1)

func account_shape(a:Dictionary,id:String)->bool:
	return a.size() in [5,6] and (a.size()==5 or a.get("market_events") is Array) and a.get("actor_id","")==id and a.get("token_hash","") is String and str(a.get("token_hash","")).length()==64 and a.has("created_ms") and a.get("jobs") is Dictionary and a.get("receipt") is Dictionary

func press(meta:String)->bool:
	if not await wait_for(func():
		var b:=control(ui,"coop_control",meta) as Button
		return is_instance_valid(b) and b.is_visible_in_tree() and not b.disabled,"actual ready StageB Control "+meta,7000):return false
	var button:=control(ui,"coop_control",meta) as Button
	var sc:=control(ui,"coop_economy_scroll",true) as ScrollContainer
	if is_instance_valid(sc) and sc.is_ancestor_of(button):
		sc.ensure_control_visible(button);await frames(2)
	return await click(control(ui,"coop_control",meta) as Button,meta)

func own_view()->Dictionary:
	var s:=state();var v:Variant=s.get("views",{}).get("economy",{})
	if not v is Dictionary or v.get("actor_id")!=s.get("actor_id") or int(s.get("economy_revision",-1))<0 or int(s.get("view_revisions",{}).get("economy",-2))!=int(s.get("economy_revision",-1)):return {}
	return v
func bag_ids(v:Dictionary)->Array:
	var ids:Array=[]
	for i in v.get("inventory",[]):
		if i is Dictionary:ids.append(i.get("id",""))
	return ids
func physical_count(v:Dictionary,id:String)->int:
	var count:int=0
	for i in v.get("inventory",[])+v.get("equipment",{}).values():
		if i is Dictionary and i.get("id")==id:count+=1
	return count
func wallet_view(v:Dictionary)->Dictionary:
	return {"gold":v.get("gold"),"crystals":v.get("crystals"),"budget":v.get("budget"),"inventory":v.get("inventory",[]).duplicate(true),"equipment":v.get("equipment",{}).duplicate(true)}
func has_item(v:Dictionary,id:String)->bool:
	return bag_ids(v).has(id)
func shop_product(v:Dictionary,slot:String)->Dictionary:
	for p in v.get("shop_catalog",[]):
		if p.get("slot")==slot:return p
	return {}
func wait_view(label:String)->bool:
	return await wait_for(func():return not own_view().is_empty(),label,10000)

func run_host()->void:
	var solo_path:String=game.save_path
	if not await open_host(true) or not check(game.save_path!=solo_path and not FileAccess.file_exists(solo_path) and no_saved_peer(),"fresh v5 host separate from solo with no prior paid inventory"):stop();return
	if not mark("b_host_ready",{"code":state()["invite_code"],"nonce":game.world_nonce}) or not await await_mark("b_registered"):stop();return
	var m:=read_mark("b_registered");var id:String=str(m.get("actor_id",""));var disk:=host_disk();var actor:Dictionary=saved_actor(disk,id);var a:=account(disk,id)
	if not check(account_shape(a,id) and a["token_hash"]==m.get("token_hash") and identity(actor)==m.get("identity") and game.npcs.size()==1000 and peers(disk).size()==1 and int(game.time_scale)==0,"actual custom authenticated guest on canonical host, exact account/identity"):stop();return
	var before:=wallet_view(actor);var host_before:=wallet_view(game.player)
	if not mark("b_initial",{"wallet":before}) or not await await_mark("b_buy_reserved"):stop();return
	var buy:=read_mark("b_buy_reserved");var buy_id:String=str(buy.get("job_id",""));var buy_job:Dictionary=S.job(game,buy_id)
	if not v5_pending(buy,"buy_gear",id) or not check(buy_job.get("context",{}).get("args",{}).get("slot")=="weapon" and int(game.time_scale)==0,"actual guest GOLD shop buy reservation; slot canonical, host global pause"):stop();return
	if not await await_mark("b_buy_button_pending"):stop();return
	if not host_speed(20) or not await host_confirm(buy_id,id,"buy_gear","b_buy_done"):stop();return
	disk=host_disk();actor=saved_actor(disk,id);var paid:Dictionary=state()["last_receipt"];var price:int=int(paid.get("result",{}).get("cost",-1))
	var prior_ids:Array=bag_ids(before);var added:Array=[]
	for item in actor.get("inventory",[]):
		if not item.get("id") in prior_ids:added.append(item)
	if not check(price>0 and int(actor.get("gold",-1))==int(before["gold"])-price and added.size()==1 and added[0].get("owner_id")==id and added[0].get("slot")=="weapon" and wallet_view(game.player)==host_before,"actual one paid guest item, exact debit and host own wallet/inventory unchanged"):stop();return
	var item_id:String=str(added[0]["id"])
	if not mark("b_paid_item",{"item_id":item_id,"price":price,"wallet":wallet_view(actor),"receipt":paid}):stop();return
	for spec in [["equip","b_equip_reserved","b_equip_done"],["unequip","b_unequip_reserved","b_unequip_done"],["equip","b_requip_reserved","b_requip_done"]]:
		var kind:String=spec[0];var reserved:String=spec[1];var done:String=spec[2]
		if not await await_mark(reserved):stop();return
		var m2:=read_mark(reserved);var action_id:String=str(m2.get("job_id",""));var job:Dictionary=S.job(game,action_id);var ctx:Dictionary=job.get("context",{});var args:Dictionary=ctx.get("args",{})
		# TimedEconomy normalizes one requested item_id to the immutable
		# item_ids list, and unequip keeps slot plus the exact held ref.
		# Check the actual physical item and frozen fingerprint as well.
		var held:Dictionary={}
		if kind=="equip":
			for candidate in actor.get("inventory",[]):
				if candidate.get("id")==item_id:held=candidate;break
		else:held=actor.get("equipment",{}).get("weapon",{})
		var refs:Array=ctx.get("items",[]).filter(func(ref):return ref.get("id")==item_id)
		var normalized:bool=(args=={"item_ids":[item_id]} if kind=="equip" else args=={"slot":"weapon"})
		var old_slot_id:String=str(actor.get("equipment",{}).get("weapon",{}).get("id",""))
		if not v5_pending(m2,kind,id) or not check(normalized and held.get("id")==item_id and held.get("owner_id")==id and refs.size()==1 and refs[0].get("where")==("inventory" if kind=="equip" else "equipment:weapon") and refs[0].get("digest")==W.digest(held) and ctx.get("slots",{}).get("weapon")==old_slot_id,"actual exact normalized own-item/slot, physical-owner fingerprint and slot guard in immutable canonical job"):stop();return
		if not host_speed(20) or not await host_confirm(action_id,id,kind,done):stop();return
		disk=host_disk();actor=saved_actor(disk,id)
		if not check(physical_count(actor,item_id)==1 and (actor.get("equipment",{}).get("weapon",{}).get("id")==item_id if kind=="equip" else has_item(actor,item_id)) and int(actor.get("gold",-1))==int(before["gold"])-price and wallet_view(game.player)==host_before,"actual "+kind+" moves one same physical item only, no duplicate or extra gold debit"):stop();return
		if not mark(done+"_wallet",{"wallet":wallet_view(actor),"item_id":item_id}):stop();return
	if not await await_mark("b_guest_final_before_restart"):stop();return
	if not host_speed(0) or not check(game.save_game(),"actual host persists paid/equipped state and global pause before process exit"):stop();return
	disk=host_disk()
	if not mark("b_restart_expected",{"nonce":game.world_nonce,"identity":identity(saved_actor(disk,id)),"account":account(disk,id),"wallet":wallet_view(saved_actor(disk,id)),"receipt":state()["last_receipt"],"item_id":item_id,"old_code_hash":str(state()["invite_code"]).sha256_text()}):stop();return
	session.disconnect_session();stop()

func run_host_restart()->void:
	if not await await_mark("b_restart_expected"):stop();return
	var e:=read_mark("b_restart_expected");var id:String=str(e.get("identity",{}).get("id",""));var item_id:String=str(e.get("item_id",""))
	if not await open_host(false):stop();return
	var disk:=host_disk();var actor:=saved_actor(disk,id)
	if not check(game.world_nonce==e.get("nonce") and identity(actor)==e.get("identity") and account(disk,id)==e.get("account") and wallet_view(actor)==e.get("wallet") and wallet_view(game.get_actor(id))==e.get("wallet") and physical_count(actor,item_id)==1 and actor.get("equipment",{}).get("weapon",{}).get("id")==item_id and str(state()["invite_code"]).sha256_text()!=e.get("old_code_hash"),"new actual host process loads identical paid/equipped own physical item, wallet/account and fresh invitation"):stop();return
	if not mark("b_reopened",{"code":state()["invite_code"]}) or not await await_mark("b_rejoined"):stop();return
	if not check(state().get("connected",false) and state().get("guest_actor",{}).get("id")==id and state().get("last_receipt")==e.get("receipt") and account(host_disk(),id)==e.get("account"),"same authenticated peer and previous real paid action receipt after new host OS process"):stop();return
	if not mark("b_restart_confirm",{"wallet":wallet_view(saved_actor(host_disk(),id)),"receipt":state()["last_receipt"],"actor":state()["guest_actor"],"world":state()["world"]}) or not await await_mark("b_guest_finished"):stop();return
	session.disconnect_session();stop()

func run_guest()->void:
	if not await await_mark("b_host_ready"):stop();return
	var ready:=read_mark("b_host_ready");var code:String=str(ready["code"])
	if not await press("join_form") or not fill("join_address","127.0.0.1") or not fill("port",str(port)) or not fill("code",code) or not await press("join_start"):stop();return
	if not await wait_for(func():return state().get("mode")=="registering" and control(ui,"coop_field","guest_nick")!=null,"real StageB custom hero registration"):stop();return
	if not fill("guest_nick","QA Shop Mage") or not await press("guest_class_mage") or not await press("guest_create"):stop();return
	if not await wait_for(func():return state().get("mode")=="guest" and state().get("world_ready",false) and valid_pair(token_pair(state()),str(state().get("actor_id",""))),"actual confirmed custom guest and own credential"):stop();return
	var s:=state();var id:String=str(s["actor_id"]);var cred:=token_pair(s);var token:String=str(cred["reconnect_token"])
	if not check(local_empty() and not id.is_empty() and s["actor"].get("nick")=="QA Shop Mage","actual independent guest, no own local Game/save"):stop();return
	if not mark("b_registered",{"actor_id":id,"identity":identity(s["actor"]),"token_hash":salt_hash(str(ready["nonce"]),token)}) or not await await_mark("b_initial"):stop();return
	if not await press("guest_tab_shop") or not await wait_view("actual confirmed own shop/wallet view revision"):stop();return
	var view:=own_view();var initial:=read_mark("b_initial")
	var product:=shop_product(view,"weapon")
	if not check(view.get("actor_id")==id and wallet_view(view)==initial.get("wallet") and not product.is_empty() and product.get("price")==view.get("shop_gear_price") and int(view.get("gold",0))>=int(product.get("price",0)),"actual frozen own wallet and host-confirmed gear catalog/price, no host inventory leak"):stop();return
	var price:int=int(product["price"]);var start_gold:int=int(view["gold"])
	# Reception of a valid view and its .65s actual Control refresh are
	# separate boundaries. Wait for the real current quoted button; no
	# second action or forced UI state.
	if not await wait_for(func():
		var p:=own_view();var b:=control(ui,"coop_control","shop_buy:weapon") as Button
		return not p.is_empty() and shop_product(p,"weapon").get("price")==price and is_instance_valid(b) and b.is_visible_in_tree() and not b.disabled and b.text.contains(str(ui._fmt(price))),"actual visible enabled host-confirmed price Control rendered from the fresh view",7000):stop();return
	if not await guest_reserve("shop_buy:weapon","buy_gear",id,"b_buy_reserved"):stop();return
	if not await wait_for(func():
		var b:=control(ui,"coop_control","shop_buy:weapon") as Button
		return is_instance_valid(b) and b.disabled and state().get("activity",{}).get("active",{}).get("kind")=="buy_gear","actual purchase pending disables repeat button; no false completed result"):stop();return
	if not mark("b_buy_button_pending",{}) or not await guest_confirm("b_buy_done",id,"buy_gear") or not await await_mark("b_paid_item"):stop();return
	var paid:=read_mark("b_paid_item");var item_id:String=str(paid["item_id"])
	if not await wait_for(func():
		var p:=own_view()
		return not p.is_empty() and wallet_view(p)==paid.get("wallet") and has_item(p,item_id),"actual new confirmed owned item and updated wallet after paid receipt"):stop();return
	if not check(int(own_view().get("gold",-1))==start_gold-price and physical_count(own_view(),item_id)==1 and state()["last_receipt"].get("result",{}).get("cost")==price and local_empty(),"actual one purchase and debit, no double item or client-local credit"):stop();return
	if not await wait_for(func():
		var p:=own_view();var b:=control(ui,"coop_control","shop_buy:weapon") as Button;var wallet:=control(ui,"coop_economy_wallet",true) as Label;var info:=control(ui,"coop_economy_status",true) as Label
		return not p.is_empty() and not state().get("pending_save",false) and not state().get("pending_command",false) and state().get("activity",{}).get("active",{}).is_empty() and is_instance_valid(b) and b.disabled and int(p.get("gold",999999))<price and is_instance_valid(wallet) and wallet.text.contains(str(ui._fmt(p["gold"]))+" зол.") and is_instance_valid(info) and info.text.contains("Подтверждённое имущество"),"actual refreshed visible wallet and genuinely insufficient gold disables another purchase",7000):stop();return
	if not await press("guest_tab_inventory") or not await wait_view("actual fresh owned inventory UI"):stop();return
	if not await wait_for(func():
		var b:=control(ui,"coop_control","equip:"+item_id) as Button
		return is_instance_valid(b) and b.is_visible_in_tree() and not b.disabled and b.get_meta("coop_physical_item_id","")==item_id,"actual newly rendered physical owned item equip Control",7000):stop();return
	var prior:=str(state()["last_receipt"]["id"])
	for spec in [["equip:"+item_id,"equip","b_equip_reserved","b_equip_done"],["unequip:weapon","unequip","b_unequip_reserved","b_unequip_done"],["equip:"+item_id,"equip","b_requip_reserved","b_requip_done"]]:
		var meta:String=spec[0];var kind:String=spec[1];var reserved:String=spec[2];var done:String=spec[3]
		if not await guest_reserve(meta,kind,id,reserved,prior) or not await guest_confirm(done,id,kind) or not await await_mark(done+"_wallet"):stop();return
		var expected:=read_mark(done+"_wallet")
		if not await wait_for(func():
			var p:=own_view()
			return not p.is_empty() and wallet_view(p)==expected.get("wallet") and physical_count(p,item_id)==1 and (p.get("equipment",{}).get("weapon",{}).get("id")==item_id if kind=="equip" else has_item(p,item_id)),"actual refreshed owned inventory after "+kind+" exact canonical receipt"):stop();return
		var visible_meta:String="unequip:weapon" if kind=="equip" else "equip:"+item_id
		if not await wait_for(func():
			var b:=control(ui,"coop_control",visible_meta) as Button;var p:=own_view();var wallet:=control(ui,"coop_economy_wallet",true) as Label
			return not p.is_empty() and is_instance_valid(b) and b.is_visible_in_tree() and not b.disabled and b.get_meta("coop_physical_item_id","")==item_id and is_instance_valid(wallet) and wallet.text.contains(str(ui._fmt(p["gold"]))+" зол."),"actual rendered current physical item/slot and confirmed wallet after "+kind,7000):stop();return
		prior=str(state()["last_receipt"]["id"])
	var confirmed_receipt:Dictionary=state()["last_receipt"].duplicate(true);var final_wallet:=wallet_view(own_view())
	if not mark("b_guest_final_before_restart",{}) or not await wait_for(func():return state().get("mode")=="choose" and not state().get("connected",false),"actual host process exit/disconnect",30000):stop();return
	if not check(token_pair(state())==cred and local_empty(),"local private credential retained without local world"):stop();return
	if not await await_mark("b_reopened"):stop();return
	var fresh_code:String=str(read_mark("b_reopened")["code"])
	if not await wait_for(func():return control(ui,"coop_field","account_id")!=null and control(ui,"coop_field","reconnect_token")!=null,"actual reconnect form for same private identity"):stop();return
	if not fill("code",fresh_code) or not fill("account_id",id) or not fill("reconnect_token",token) or not await press("join_start"):stop();return
	if not await wait_for(func():return state().get("mode")=="guest" and state().get("actor_id")==id and state().get("world_ready",false) and state().get("last_receipt",{}).get("id")==confirmed_receipt.get("id"),"actual StageB account reconnected to new host process with original paid receipt"):stop();return
	if not check(token_pair(state())==cred and state()["last_receipt"]==confirmed_receipt and local_empty(),"identical actual private credential/receipt after restart"):stop();return
	if not mark("b_rejoined",{}) or not await await_mark("b_restart_confirm") or not await press("guest_tab_inventory"):stop();return
	var final_expected:=read_mark("b_restart_confirm")
	if not await wait_for(func():
		var p:=own_view()
		return not p.is_empty() and wallet_view(p)==final_wallet and wallet_view(p)==final_expected.get("wallet") and physical_count(p,item_id)==1 and p.get("equipment",{}).get("weapon",{}).get("id")==item_id,"actual newly requested confirmed paid equipment/wallet from restarted host, no duplicate"):stop();return
	if not await wait_for(func():
		var p:=own_view();var b:=control(ui,"coop_control","unequip:weapon") as Button;var wallet:=control(ui,"coop_economy_wallet",true) as Label
		return not p.is_empty() and is_instance_valid(b) and b.is_visible_in_tree() and not b.disabled and b.get_meta("coop_physical_item_id","")==item_id and is_instance_valid(wallet) and wallet.text.contains(str(ui._fmt(p["gold"]))+" зол."),"actual rendered paid item and wallet on restarted guest inventory",7000):stop();return
	if not check(state()["last_receipt"]==final_expected.get("receipt") and local_empty(),"same durable prior receipt and exact physical custody after restart"):stop();return
	if not mark("b_guest_finished",{}):stop();return
	stop()
