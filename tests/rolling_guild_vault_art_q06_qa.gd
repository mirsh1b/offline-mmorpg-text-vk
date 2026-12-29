extends "res://tests/beta9_party_ui_c02_qa.gd"
## Matched actual vault artwork, treasury accounting and physical custody.
## --baseline runs on unchanged parent; all amounts and actual raid are same.
const Guild=preload("res://scripts/guilds.gd")
const Economy=preload("res://scripts/economy.gd")
const Worker=preload("res://scripts/activity_combat_worker.gd")
var baseline:bool=false
var surface_size:=Vector2i(1920,1080)
var output_dir:String=""
func _initialize()->void:
	for arg in OS.get_cmdline_user_args():
		if arg=="--baseline":baseline=true
		if arg=="--size=1600x900":surface_size=Vector2i(1600,900)
		if arg.begins_with("--out="):output_dir=arg.trim_prefix("--out=")
	super._initialize()
func capture(name:String)->bool:
	if output_dir.is_empty():return true
	await RenderingServer.frame_post_draw
	var image:Image=root.get_texture().get_image()
	return ck(image!=null and image.get_size()==surface_size and DisplayServer.window_get_size()==surface_size and image.save_png(output_dir.path_join(name+".png"))==OK,"native PNG "+name)
func button_with(node:Node,title:String)->Button:
	if node is Button and node.is_visible_in_tree() and node.text==title:return node
	for child in node.get_children():
		var f:=button_with(child,title)
		if f!=null:return f
	return null
func line_with(node:Node,placeholder:String)->LineEdit:
	if node is LineEdit and node.is_visible_in_tree() and node.placeholder_text==placeholder:return node
	for child in node.get_children():
		var f:=line_with(child,placeholder)
		if f!=null:return f
	return null
func dialog_with(node:Node,key:String,wanted:Variant)->AcceptDialog:
	if node is AcceptDialog and node.visible and node.get_meta(key,null)==wanted:return node
	for child in node.get_children():
		var f:=dialog_with(child,key,wanted)
		if f!=null:return f
	return null
func dialog_press(dialog:AcceptDialog)->bool:
	if not ck(is_instance_valid(dialog) and dialog.visible,"actual visible dialog"):return false
	var b:Button=dialog.get_ok_button();var p:Vector2=b.get_global_rect().get_center()+Vector2(dialog.position)
	if not ck(root.get_visible_rect().has_point(p),"native dialog pointer inside viewport"):return false
	var events:=[0];dialog.confirmed.connect(func():events[0]+=1,CONNECT_ONE_SHOT)
	var motion:=InputEventMouseMotion.new();motion.position=p;motion.global_position=p;root.push_input(motion,true);await frames(1)
	for down in [true,false]:
		var ev:=InputEventMouseButton.new();ev.button_index=MOUSE_BUTTON_LEFT;ev.pressed=down;ev.position=p;ev.global_position=p;root.push_input(ev,true);await frames(1)
	await frames(2)
	if events[0]==1:clicks+=1
	return ck(events[0]==1,"actual native modal confirmation")
func saved_receipt(id:String,kind:String)->bool:
	var disk:Dictionary=game._read_save_data(game._save_absolute())
	return disk.get("activity_data",{}).get("receipts",[]).filter(func(r):return r.get("id")==id and r.get("kind")==kind).size()==1
func world_digest()->String:return Worker.digest([game.time_min,game.rng.state,game.player,game.npcs,game.guilds,game.activity_data])
func choose(key:String,actor_id:String)->bool:
	var picker:OptionButton=meta(ui.center,"treasury_recipient_key",key)
	if picker==null:return false
	for i in range(picker.item_count):
		if picker.get_item_metadata(i)==actor_id:picker.select(i);picker.item_selected.emit(i);return true
	return false
func buttons_title(node:Node,title:String)->Array:
	var found:Array=[]
	if node is Button and node.is_visible_in_tree() and node.text==title:found.append(node)
	for child in node.get_children():found.append_array(buttons_title(child,title))
	return found
func last_button(title:String)->Button:
	var found:Array=buttons_title(ui.center,title)
	return found[-1] if not found.is_empty() else null
func has_label(node:Node,caption:String)->bool:
	if node is Label and node.is_visible_in_tree() and node.text==caption:return true
	for child in node.get_children():
		if has_label(child,caption):return true
	return false
func _run()->void:
	var xdg:String=OS.get_environment("XDG_DATA_HOME").simplify_path()
	if not ck(xdg.is_absolute_path() and ProjectSettings.globalize_path("user://").simplify_path().begins_with(xdg.trim_suffix("/")+"/"),"isolated native save"):stop();return
	root.size=surface_size;game=root.get_node("Game");game.set_process(false);game.activity_worker_count=1;game.save_path="user://q06_vault_art.save"
	if not ck(game.player.is_empty() and game.create_character("QA Герой",0,"warrior","QA мир","f2p",928137).get("ok",false) and game.npcs.size()==1000,"actual isolated 1000 NPC world"):stop();return
	game.set_speed(0);fixture(game.player,30);game.player["gold"]=500
	if not await action(game.guild_create("Дозор рассвета",true)):stop();return
	var g:Dictionary=Guild.guild_of(game,game.player);var gid:String=str(g.id)
	var allies:Array=[]
	for npc in game.npcs:
		if Guild.guild_of(game,npc).is_empty():allies.append(npc)
		if allies.size()==3:break
	if not ck(allies.size()==3,"three distinct actual NPC guildmates"):stop();return
	for npc in allies:fixture(npc,30)
	for npc in allies:
		if not await action(Guild.apply(game,npc,gid)):stop();return
	var deputy:Dictionary=allies[0];var fighter:Dictionary=allies[1];var outsider:Dictionary=allies[2]
	if not await action(game.guild_set_rank(str(deputy.id),"officer")) or not await action(game.guild_set_deputy(str(deputy.id),true)) or not await action(game.guild_set_loot_policy("contribution")):stop();return
	g.next_raid_at=float(game.time_min)
	var raid:Dictionary=game.guild_raid(0,[str(deputy.id),str(fighter.id)],false);var raid_id:String=str(raid.get("job_id",""))
	if not ck(raid.get("ok",false) and await settle(raid_id) and saved_receipt(raid_id,"guild_raid") and g.last_raid.get("won",false) and g.bank.size()>=2,"actual raid result and physical trophy ownership, all real"):stop();return
	var first:Dictionary=g.bank[0].duplicate(true);var item_id:String=str(first.id)
	if not await action(game.guild_set_loot_policy("need")):stop();return
	if not ck(change_scene_to_file("res://scenes/main.tscn")==OK,"actual Main entry"):stop();return
	await frames(8);ui=current_scene;ui.refresh_timer.stop()
	if not await pointer(ui.nav_buttons.get("guilds")):stop();return
	ui.center_scroll.scroll_vertical=0;await frames(3)
	if not await capture("guild-identity"):stop();return
	if not await pointer(button_with(ui.center,"Казна и трофеи")):stop();return
	var before:String=world_digest()
	if not baseline:
		var focal:Control=meta(ui.center,"guild_vault_focal",true);var balance:Label=meta(ui.center,"guild_vault_balance",int(g.treasury));var reserve:Control=meta(ui.center,"guild_vault_reserve",300)
		if not ck(focal!=null and balance!=null and balance.text==ui._fmt(g.treasury)+" зол." and reserve!=null and meta(ui.center,"guild_vault_operations",true)!=null,"vault native artwork and actual balance/target source"):stop();return
		for item in g.bank:
			var name:Label=meta(ui.center,"guild_vault_trophy_name",str(item.id))
			if not ck(name!=null and name.text==str(item.name) and meta(ui.center,"guild_vault_trophy",str(item.id))!=null,"real physical trophy card "+str(item.id)):stop();return
	if not ck(ui.center.get_combined_minimum_size().x<=ui.center_scroll.size.x+4 and world_digest()==before,"native vault fits width and inspection is read-only"):stop();return
	ui.center_scroll.ensure_control_visible(meta(ui.center,"guild_loot_candidate_button",item_id));await frames(3)
	if not await capture("vault-bank"):stop();return
	# Actual reviewed allocation remains possible after composition changes.
	if not await pointer(meta(ui.center,"guild_loot_candidate_button",item_id)):stop();return
	var dialog:AcceptDialog=dialog_with(ui,"guild_loot_candidate_dialog",item_id)
	if not ck(dialog!=null and meta(dialog,"guild_loot_policy_at_drop",item_id).text.contains(Guild.loot_policy_name("contribution")) and world_digest()==before,"exact historical rule and read-only candidates"):stop();return
	if not await capture("vault-candidates") or not await dialog_press(dialog):stop();return
	var gold_before:int=int(game.player.gold);var balance_before:int=int(g.treasury)
	var amount:SpinBox=meta(ui.center,"treasury_draft_key","contribute_amount");amount.value=125
	if not await pointer(button_with(ui.center,"Внести в казну")):stop();return
	var jid:String=active_id()
	if not ck(await settle(jid) and saved_receipt(jid,"guild_contribute") and int(g.treasury)==balance_before+125 and int(game.player.gold)==gold_before-125,"actual native contribution debit, credit and receipt"):stop();return
	await refresh();balance_before=int(g.treasury);var target_before:int=int(outsider.gold)
	if not ck(choose("grant_target",str(outsider.id)),"actual grant recipient picker exact actor"):stop();return
	amount=meta(ui.center,"treasury_draft_key","grant_amount");amount.value=40
	if not await pointer(meta(ui.center,"treasury_operation","guild_grant_treasury")):stop();return
	dialog=dialog_with(ui,"treasury_review",{"target_id":str(outsider.id),"gold":40})
	if not await dialog_press(dialog):stop();return
	jid=active_id()
	if not ck(await settle(jid) and saved_receipt(jid,"guild_grant_treasury") and int(g.treasury)==balance_before-40 and int(outsider.gold)==target_before+40,"actual reviewed exact amount, authorized recipient and durable receipt"):stop();return
	await refresh();balance_before=int(g.treasury);var xp_before:int=int(g.xp)
	amount=meta(ui.center,"treasury_draft_key","invest_amount");amount.value=100
	if not await pointer(meta(ui.center,"treasury_operation","guild_invest")):stop();return
	dialog=dialog_with(ui,"treasury_review",{"amount":100})
	if not await dialog_press(dialog):stop();return
	jid=active_id()
	if not ck(await settle(jid) and saved_receipt(jid,"guild_invest") and int(g.treasury)==balance_before-100 and int(g.xp)==xp_before+12,"actual reviewed investment and confirmed guild XP without invented success"):stop();return
	await refresh();before=world_digest()
	if not await pointer(button_with(ui.center,"Журнал операций")):stop();return
	var audit:Dictionary=Guild.treasury_snapshot(game,gid,game.player);var in_sum:int=0;var out_sum:int=0
	for entry in audit.ledger:
		var change:int=int(entry.after)-int(entry.before)
		if change>0:in_sum+=change
		elif change<0:out_sum-=change
		if not ck(meta(ui.center,"guild_treasury_transaction",str(entry.receipt))!=null,"actual recorded ledger row "+str(entry.receipt)):stop();return
	if not baseline:
		var ledger:Control=meta(ui.center,"guild_vault_ledger",true)
		if not ck(ledger!=null and meta(ui.center,"guild_vault_ledger_balance",int(g.treasury))!=null and has_label(ledger,"+"+ui._fmt(in_sum)+" зол.") and has_label(ledger,"−"+ui._fmt(out_sum)+" зол."),"actual retained entries sum, not lifetime estimate"):stop();return
	if not ck(ui.center.get_combined_minimum_size().x<=ui.center_scroll.size.x+4 and world_digest()==before,"ledger width and no state mutation"):stop();return
	ui.center_scroll.scroll_vertical=0;await frames(3)
	if not await capture("vault-ledger"):stop();return
	if not await pointer(last_button("Казна и трофеи")):stop();return
	if not ck(choose("loot:"+item_id,str(outsider.id)),"actual trophy recipient selected"):stop();return
	if not await pointer(meta(ui.center,"treasury_item_id",item_id)):stop();return
	dialog=dialog_with(ui,"treasury_review",{"item_id":item_id,"target_id":str(outsider.id)})
	if not ck(dialog!=null and dialog.dialog_text.contains("нет сохранённого вклада") and dialog.dialog_text.contains(Guild.loot_policy_name("contribution")),"retained exact noncontributor/historical rule review"):stop();return
	if not await dialog_press(dialog):stop();return
	jid=active_id()
	if not ck(await settle(jid) and saved_receipt(jid,"guild_allocate_loot") and Guild._find_bank_item(g,item_id).is_empty() and Economy.find_item(outsider,item_id).owner_id==outsider.id,"actual approved loot transfer, exact custody and receipt"):stop();return
	await refresh()
	if not await pointer(button_with(ui.center,"Выдачи и споры")):stop();return
	var decisions:Array=ui.guild_ui._recorded_decisions(g);var saw:bool=false
	for record in decisions:
		if str(record.event.text).contains(str(first.name)) and str(record.event.text).contains(str(outsider.nick)):saw=true
		var text:Control=meta(ui.center,"guild_decision_text",int(record.index))
		if not ck(text!=null and text.text==str(record.event.text),"actual private decision text"):stop();return
	if not ck(saw and ui.center.get_combined_minimum_size().x<=ui.center_scroll.size.x+4,"actual approved item in retained decisions and native width"):stop();return
	ui.center_scroll.scroll_vertical=0;await frames(3)
	if not await capture("vault-decisions"):stop();return
	stop()
