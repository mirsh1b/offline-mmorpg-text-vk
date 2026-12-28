extends "res://tests/post_beta_provenance_pointer_qa.gd"
## Focused actual Main guild UI journey. Selection setup uses real Control
## values and signals; review, cancel and confirm use real viewport pointers.
## Synthetic available NPCs and one controlled owned bank item are fixtures,
## not a claimed raid victory. All memberships, delegations and treasury
## reservations, transfers and receipts are produced by current Game/Guild.
const G=preload("res://scripts/guilds.gd")
const E=preload("res://scripts/economy.gd")
var gid:String=""
var ids:Array=[]
func _finish()->void:
	if game!=null:game.save_enabled=false
	print("BETA9_GUILD_TREASURY ",checks-failures,"/",checks," checks pointer_dispatches=",clicks," failures=",failures," renderer=",DisplayServer.get_name())
	quit(failures)
func tagged(node:Node,key:String,value:Variant)->Node:
	if node.has_meta(key) and node.get_meta(key)==value:return node
	for child in node.get_children():
		var found:Node=tagged(child,key,value)
		if found!=null:return found
	return null
func _picker(key:String)->OptionButton:return tagged(ui.center,"treasury_recipient_key",key) as OptionButton
func _picked(key:String)->String:
	var p:OptionButton=_picker(key)
	return str(p.get_item_metadata(p.selected)) if is_instance_valid(p) and p.selected>=0 else ""
func _select(key:String,id:String)->bool:
	var p:OptionButton=_picker(key)
	if not check(is_instance_valid(p),"rendered recipient picker "+key):return false
	for i in range(p.item_count):
		if p.get_item_metadata(i)==id:
			p.select(i);p.item_selected.emit(i)
			return check(_picked(key)==id,"actual Control selected canonical recipient "+id)
	return check(false,"recipient not found "+id)
func _amount(key:String)->SpinBox:return tagged(ui.center,"treasury_draft_key",key) as SpinBox
func _button(kind:String,item_id:String="")->Button:
	if kind=="guild_allocate_loot":return tagged(ui.center,"treasury_item_id",item_id) as Button
	return tagged(ui.center,"treasury_operation",kind) as Button
func _dialog(args:Dictionary)->ConfirmationDialog:return tagged(ui,"treasury_review",args) as ConfirmationDialog
func _dialog_pointer(dialog:ConfirmationDialog,accept:bool)->bool:
	if not check(is_instance_valid(dialog) and dialog.visible,"actual visible treasury review"):return false
	var b:Button=dialog.get_ok_button() if accept else dialog.get_cancel_button()
	var p:Vector2=b.get_global_rect().get_center()+Vector2(dialog.position)
	print("TREASURY_DIALOG_GEOMETRY position=",dialog.position," size=",dialog.size," button=",b.get_global_rect()," root=",root.size)
	if not check(dialog.size.x>=565 and Rect2(Vector2.ZERO,Vector2(root.size)).has_point(p),"review fits viewport and actual pointer position"):return false
	var events:=[0]
	if accept:dialog.confirmed.connect(func():events[0]+=1,CONNECT_ONE_SHOT)
	else:dialog.canceled.connect(func():events[0]+=1,CONNECT_ONE_SHOT)
	var motion:=InputEventMouseMotion.new();motion.position=p;motion.global_position=p;root.push_input(motion,true)
	await frames(1)
	for down in [true,false]:
		var click:=InputEventMouseButton.new();click.button_index=MOUSE_BUTTON_LEFT;click.pressed=down;click.position=p;click.global_position=p
		root.push_input(click,true);await frames(1)
	await frames(2)
	if events[0]==1:clicks+=1
	print("TREASURY_DIALOG ",accept," bounds=",dialog.position if is_instance_valid(dialog) else p," signal=",events[0])
	return check(events[0]==1,"one real treasury modal pointer")
func _guild()->Dictionary:return G.get_guild(game,gid)
func _digest()->String:return W.digest([game.player,game.guilds,game.npcs,game.activity_data,game.rng.state,game.time_min])
func _ticket(kind:String,args:Dictionary)->String:
	var id:String=S.busy_job(game,"player");var job:Dictionary=S.job(game,id)
	if not check(job.get("kind")==kind and job.get("context",{}).get("args")==args,"exact canonical UI reservation "+kind):return ""
	if not _advance(int(job["end_ms"])):return ""
	await frames(2)
	return id if check(_receipt(game.activity_data,id,kind),"exactly one real receipt "+kind) else ""
func _receipt(data:Dictionary,id:String,kind:String)->bool:
	return data.get("receipts",[]).filter(func(r):return r.get("id")==id and r.get("kind")==kind).size()==1
func _npc_ready(a:Dictionary)->void:
	a["online"]=true;a["energy"]=100.0;a["energy_time"]=game.time_min;a["session_end"]=game.time_min+120.0;a["break_until"]=0.0
	a["next_action"]=game.time_min+60.0
	S.transition_presence(game,str(a["id"]),true)
func _profile_role(id:String,expected:String)->bool:
	ui._profile(id);await frames(3)
	if not check(contains_text(ui.center,"Гильдия · "+expected),"actual profile overview role "+expected):return false
	if not await press(find_button(ui.center,"Карьера и бюджет"),"actual profile career"):return false
	return check(contains_text(ui.center,"Братство · "+expected),"actual profile career role "+expected)
func _run()->void:
	label="Beta9 guild treasury"
	var xdg:String=OS.get_environment("XDG_DATA_HOME").simplify_path()
	var expected:String=OS.get_environment("RUBEZH_SOLO_QA_XDG").simplify_path()
	game=root.get_node("Game");game.set_process(false);game.activity_worker_count=1
	game.save_path="user://solo_beta9_guild_treasury_%d.save"%OS.get_process_id()
	if not check(expected.is_absolute_path() and expected==xdg and ProjectSettings.globalize_path("user://").simplify_path().begins_with(expected.trim_suffix("/")+"/") and not FileAccess.file_exists(game.save_path) and game.player.is_empty(),"isolated fresh real save namespace"):_finish();return
	if not check(game.create_character("QA Казна",0,"warrior","QA Frontier","f2p",928137).get("ok",false) and game.npcs.size()==1000 and FileAccess.file_exists(game.save_path),"actual 1000 NPC F2P world saved"):_finish();return
	game.set_speed(0);game.player["gold"]=10000
	if not _settle(game.guild_create("QA Казна",true)):_finish();return
	gid=str(G.guild_of(game,game.player).get("id",""))
	if not check(not gid.is_empty(),"actual player founded guild"):_finish();return
	for npc in game.npcs:
		if not G.guild_of(game,npc).is_empty() or S.is_busy(game,str(npc["id"])):continue
		_npc_ready(npc)
		if not _settle(G.apply(game,npc,gid)):_finish();return
		ids.append(str(npc["id"]))
		if ids.size()==2:break
	if not check(ids.size()==2 and _guild()["members"].size()==3,"two actual independent NPC members joined"):_finish();return
	for id in ids:
		if not _settle(game.guild_set_rank(id,"officer")):_finish();return
	if not _settle(game.guild_set_deputy(str(ids[0]),true)) or not _settle(game.guild_contribute(1000)):_finish();return
	if not check(G.member_role(_guild(),game.get_actor(str(ids[0])))=="deputy" and game.get_actor(str(ids[0]))["guild_rank"]=="officer" and G.member_role(_guild(),game.get_actor(str(ids[1])))=="officer","one real deputy and separate officer career"):_finish();return
	# Actual controlled ownership and recorded contribution fixture, independent
	# of the real transfer receipt. No new or faked battle history.
	var item:Dictionary=E.generate_item(1,[0,0,100,0,0,0],game.rng,"QA controlled bank","ring")
	item["guild_source"]=gid;item["guild_loot_policy"]="need_contribution"
	item["guild_contributors"]={"player":{"damage":50,"turns":2},str(ids[0]):{"damage":100,"turns":2}}
	var owner:Dictionary=G._bank_owner(_guild())
	if not check(E.assign_reward_item(owner,item).get("ok",false),"actual physical controlled guild bank item"):_finish();return
	_guild()["bank"]=owner["inventory"];_guild()["item_seq"]=owner["item_seq"];_guild()["reward_receipts"]=owner["reward_receipts"]
	var item_id:String=str(item["id"]);var target_id:String=str(ids[1]);var deputy_id:String=str(ids[0])
	if not check(game.save_game(),"controlled initial state durably saved"):_finish();return
	root.size=Vector2i(1920,1080);ui=load("res://scenes/main.tscn").instantiate();root.add_child(ui);await frames(5);ui._close_modal()
	if not await press(ui.nav_buttons.get("guilds"),"actual guild page") or not await press(find_button(ui.center,"Казна и трофеи"),"actual treasury workspace"):_finish();return
	if not check(_picked("grant_target")=="" and _button("guild_grant_treasury").disabled,"no implicit default recipient"):_finish();return
	if not _select("grant_target",target_id) or not _select("loot:"+item_id,deputy_id):_finish();return
	_amount("grant_amount").value=137;_amount("invest_amount").value=144
	var no_mutation:String=_digest()
	ui._render_center();await frames(3)
	if not check(_picked("grant_target")==target_id and int(_amount("grant_amount").value)==137 and _picked("loot:"+item_id)==deputy_id and int(_amount("invest_amount").value)==144 and _digest()==no_mutation,"real redraw keeps all exact drafts without canonical mutation"):_finish();return
	var grant_args:Dictionary={"target_id":target_id,"gold":137}
	if not await press(_button("guild_grant_treasury"),"review exact nondefault grant"):_finish();return
	var d:ConfirmationDialog=_dialog(grant_args)
	if not check(d!=null and d.dialog_text.contains(game.get_actor(target_id)["nick"]) and d.dialog_text.contains("137") and _digest()==no_mutation,"real review shows chosen recipient/sum before any reservation"):_finish();return
	if not await _dialog_pointer(d,false) or not check(_digest()==no_mutation and not S.is_busy(game,"player"),"actual cancellation unchanged treasury and scheduler"):_finish();return
	var old_gold:int=int(game.get_actor(target_id)["gold"]);var old_treasury:int=int(_guild()["treasury"])
	if not await press(_button("guild_grant_treasury"),"review nondefault grant again") or not await _dialog_pointer(_dialog(grant_args),true):_finish();return
	var grant_receipt:String=await _ticket("guild_grant_treasury",grant_args)
	if not check(not grant_receipt.is_empty() and int(game.get_actor(target_id)["gold"])==old_gold+137 and int(_guild()["treasury"])==old_treasury-137 and _guild()["treasury_ledger"].back().get("target_id")==target_id and _guild()["treasury_ledger"].back().get("amount")==137,"actual exact NPC grant ledger and gold transfer"):_finish();return
	ui._render_center();await frames(3)
	var invest_args:Dictionary={"amount":144}
	old_treasury=int(_guild()["treasury"]);var previous_invest:int=int(_guild().get("investment_total",0))
	if not await press(_button("guild_invest"),"actual investment review") or not check(_dialog(invest_args)!=null and _dialog(invest_args).dialog_text.contains("144") and _dialog(invest_args).dialog_text.contains("+18"),"exact investment and XP preview") or not await _dialog_pointer(_dialog(invest_args),true):_finish();return
	var invest_receipt:String=await _ticket("guild_invest",invest_args)
	if not check(not invest_receipt.is_empty() and int(_guild()["treasury"])==old_treasury-144 and int(_guild().get("investment_total",0))==previous_invest+144,"real irreversible invest uses exact amount"):_finish();return
	ui._render_center();await frames(3)
	var loot_args:Dictionary={"item_id":item_id,"target_id":deputy_id}
	if not await press(_button("guild_allocate_loot",item_id),"actual reviewed exact trophy"):_finish();return
	d=_dialog(loot_args)
	if not check(d!=null and d.dialog_text.contains(item["name"]) and d.dialog_text.contains(game.get_actor(deputy_id)["nick"]) and d.dialog_text.contains("Подтверждённый вклад"),"actual reviewed current trophy identity and recipient contribution") or not await _dialog_pointer(d,true):_finish();return
	var loot_receipt:String=await _ticket("guild_allocate_loot",loot_args)
	if not check(not loot_receipt.is_empty() and G._find_bank_item(_guild(),item_id).is_empty() and E.find_item(game.get_actor(deputy_id),item_id).get("owner_id")==deputy_id and E.find_item(game.get_actor(target_id),item_id).is_empty(),"real exact owned item moved to chosen deputy, no duplicate"):_finish();return
	var persisted:Dictionary=game._read_save_data(game._save_absolute())
	if not check(_receipt(persisted.get("activity_data",{}),grant_receipt,"guild_grant_treasury") and _receipt(persisted.get("activity_data",{}),invest_receipt,"guild_invest") and _receipt(persisted.get("activity_data",{}),loot_receipt,"guild_allocate_loot") and game.load_game(false),"three exact durable receipts on disk and reload"):_finish();return
	if not check(E.find_item(game.get_actor(deputy_id),item_id).get("owner_id")==deputy_id and G._find_bank_item(_guild(),item_id).is_empty(),"exact custody after reload"):_finish();return
	# Self-profile routes to Hero by design. Inspect a genuine leader of
	# another seeded guild through the same actual public profile screen.
	var other_chief:String=""
	for other in game.guilds:
		if other.get("id")==gid:continue
		var candidate:Dictionary=game.get_actor(str(other.get("leader_id","")))
		if candidate.get("id")!="player" and G.member_role(other,candidate)=="leader":
			other_chief=str(candidate["id"]);break
	if not check(not other_chief.is_empty(),"real independent NPC chief for public profile route"):_finish();return
	if not await _profile_role(deputy_id,"Заместитель · звание: "+G.rank_name("officer")) or not await _profile_role(target_id,G.rank_name("officer")) or not await _profile_role(other_chief,G.rank_name("leader")):_finish();return
	ui._go("guilds");await frames(3)
	ui.guild_ui.section="treasury";ui._render_center();await frames(3)
	if not _select("grant_target",target_id):_finish();return
	_amount("grant_amount").value=137
	if not await press(_button("guild_grant_treasury"),"actual review before recipient departure"):_finish();return
	d=_dialog(grant_args)
	if not check(d!=null,"stale review exists") or not _settle(G.leave(game,game.get_actor(target_id))):_finish();return
	no_mutation=_digest()
	if not await _dialog_pointer(d,true) or not check(_digest()==no_mutation and not S.is_busy(game,"player") and not target_id in _guild()["members"],"departed exact recipient refuses reviewed grant without canonical mutation"):_finish();return
	ui._render_center();await frames(3)
	check(_picked("grant_target")=="" and _button("guild_grant_treasury").disabled and int(_amount("grant_amount").value)==137,"departed selection cleared, no fallback recipient or lost amount")
	_finish()
