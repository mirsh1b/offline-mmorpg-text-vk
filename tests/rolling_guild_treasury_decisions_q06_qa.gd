extends "res://tests/beta9_party_ui_c02_qa.gd"
## Actual guild raid reward, bank ownership, reviewed player allocation and
## NPC deputy allocation. Levels/availability are fixture only; no generated
## reward, battle outcome, distribution record or complaint is fabricated.
const Guild=preload("res://scripts/guilds.gd")
const Economy=preload("res://scripts/economy.gd")
const Worker=preload("res://scripts/activity_combat_worker.gd")
var surface_size:=Vector2i(1920,1080)
var output_dir:String=""
func _initialize()->void:
	for arg in OS.get_cmdline_user_args():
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
func _run()->void:
	var xdg:String=OS.get_environment("XDG_DATA_HOME").simplify_path()
	if not ck(xdg.is_absolute_path() and ProjectSettings.globalize_path("user://").simplify_path().begins_with(xdg.trim_suffix("/")+"/"),"isolated native save"):stop();return
	root.size=surface_size;game=root.get_node("Game");game.set_process(false);game.activity_worker_count=1;game.save_path="user://q06_treasury_decisions.save"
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
	# Test fixture removes only the initial wait; a real canonical fight
	# decides the outcome and actually awards owned loot to the guild bank.
	g["next_raid_at"]=float(game.time_min)
	var raid:Dictionary=game.guild_raid(0,[str(deputy.id),str(fighter.id)],false)
	var raid_id:String=str(raid.get("job_id",""))
	if not ck(raid.get("ok",false) and await settle(raid_id) and saved_receipt(raid_id,"guild_raid") and g.last_raid.get("won",false),"actual canonical raid victory and saved receipt"):stop();return
	if not ck(g.bank.size()>=2 and g.bank[0].guild_loot_policy=="contribution" and g.bank[0].guild_source==gid and g.bank[0].guild_contributors.has("player"),"two genuine physical raid bank items with actual battle evidence"):stop();return
	var first:Dictionary=g.bank[0].duplicate(true);var second:Dictionary=g.bank[1].duplicate(true);var item_id:String=str(first.id);var second_id:String=str(second.id)
	if not await action(game.guild_set_loot_policy("need")):stop();return
	if not ck(g.loot_policy=="need" and first.guild_loot_policy=="contribution","actual later policy change must not rewrite earned item rule"):stop();return
	if not ck(change_scene_to_file("res://scenes/main.tscn")==OK,"actual Main entry"):stop();return
	await frames(8);ui=current_scene
	# The world is deliberately paused. Use explicit refreshes and real game
	# changed signals without the wall-clock cosmetic periodic rerender racing a
	# synthetic viewport pointer between its geometry read and dispatch.
	ui.refresh_timer.stop()
	if not await pointer(ui.nav_buttons.get("guilds")) or not await pointer(button_with(ui.center,"Казна и трофеи")):stop();return
	var before:String=world_digest();var candidates:Array=Guild.loot_candidates(game,gid,item_id)
	if not ck(not candidates.is_empty() and candidates.all(func(row):return first.guild_contributors.has(row.actor_id)),"canonical candidate rows from actual raid participants"):stop();return
	if not await pointer(meta(ui.center,"guild_loot_candidate_button",item_id)):stop();return
	var dialog:AcceptDialog=dialog_with(ui,"guild_loot_candidate_dialog",item_id)
	if not ck(dialog!=null and meta(dialog,"guild_loot_policy_at_drop",item_id).text.contains(Guild.loot_policy_name("contribution")) and world_digest()==before,"fresh candidate dialog exact historical policy, no state/RNG/receipt mutation"):stop();return
	for c in candidates:
		var condition:Control=meta(dialog,"guild_loot_candidate_condition",c.actor_id)
		if not ck(condition!=null and condition.text==("Подходит" if c.available else c.reason),"exact current eligibility "+str(c.actor_id)):stop();return
	if candidates[0].available:
		if not ck(meta(dialog,"guild_loot_recommendation",candidates[0].actor_id)!=null,"recommendation bound to actual canonical top available candidate"):stop();return
	if not await capture("candidate-evidence") or not await dialog_press(dialog):stop();return
	var picker:OptionButton=meta(ui.center,"treasury_recipient_key","loot:"+item_id)
	for idx in range(picker.item_count):
		if picker.get_item_metadata(idx)==outsider.id:picker.select(idx);picker.item_selected.emit(idx);break
	if not ck(picker.get_item_metadata(picker.selected)==outsider.id,"chosen real member who did not fight; permitted manual authority, no fake contribution"):stop();return
	if not await pointer(meta(ui.center,"treasury_item_id",item_id)):stop();return
	var review:Dictionary={"item_id":item_id,"target_id":str(outsider.id)};dialog=dialog_with(ui,"treasury_review",review)
	if not ck(dialog!=null and dialog.dialog_text.contains("нет сохранённого вклада") and dialog.dialog_text.contains(Guild.loot_policy_name("contribution")),"real review honest about noncontributor and historical policy"):stop();return
	if not await dialog_press(dialog):stop();return
	var id:String=active_id()
	if not ck(await settle(id) and saved_receipt(id,"guild_allocate_loot") and Guild._find_bank_item(g,item_id).is_empty() and Economy.find_item(outsider,item_id).get("owner_id")==outsider.id,"actual reviewed leader allocation physically moves exact raid item and persists receipt"):stop();return
	if not ck(Guild.member_role(g,deputy)=="deputy" and deputy.guild_rank=="officer","actual separate deputy permission retained"):stop();return
	var ticket:Dictionary=Guild.allocate_loot(game,deputy,second_id,str(fighter.id));id=str(ticket.get("job_id",""))
	if not ck(ticket.get("ok",false) and await settle(id),"actual NPC deputy allocation settles canonical job: "+str(ticket.get("error",""))):stop();return
	if not ck(Guild._find_bank_item(g,second_id).is_empty() and Economy.find_item(fighter,second_id).get("owner_id")==fighter.id,"actual NPC deputy allocation exact physical custody"):stop();return
	# NPC-only transactions need not force a player save immediately. Persist
	# the actual current world using its normal save API, then verify receipt.
	if not ck(game.save_game() and saved_receipt(id,"guild_allocate_loot"),"actual NPC deputy receipt durably saved by normal save"):stop();return
	await refresh()
	if not await pointer(button_with(ui.center,"Выдачи и споры")):stop();return
	before=world_digest();var records:Array=ui.guild_ui._recorded_decisions(g)
	var saw_player:bool=false;var saw_deputy:bool=false;var dispute_count:int=0
	for r in records:
		var text:String=str(r.event.text)
		if text.contains(str(first.name)) and text.contains(str(outsider.nick)) and text.contains(str(game.player.nick)):saw_player=true
		if text.contains(str(second.name)) and text.contains(str(fighter.nick)) and text.contains(str(deputy.nick)):saw_deputy=true
		if r.event.category in ["Спор о трофеях","Спор о казне"]:dispute_count+=1
		if not ck(meta(ui.center,"guild_decision_text",int(r.index))!=null and meta(ui.center,"guild_decision_text",int(r.index)).text==text,"actual saved private chronology text, no retrospective invention"):stop();return
	if not ck(saw_player and saw_deputy and world_digest()==before,"both exact real allocation logs visible after items leave bank; read-only view"):stop();return
	ck(ui.center.get_combined_minimum_size().x<=ui.center_scroll.size.x+4,"native private decision history width")
	if not await capture("private-decisions"):stop();return
	if not await pointer(meta(ui.center,"guild_decision_filter","disputes")):stop();return
	var rendered:int=0
	for r in records:
		if meta(ui.center,"guild_decision_text",int(r.index))!=null:
			rendered+=1
			if not ck(r.event.category in ["Спор о трофеях","Спор о казне"],"disputes filter exact actual announced grievance only"):stop();return
	if not ck(rendered==dispute_count,"actual dispute count (including honest zero), no fabricated drama"):stop();return
	if not await capture("private-disputes"):stop();return
	if not await pointer(button_with(ui.center,"Реестр")):stop();return
	var q:=line_with(ui.center,"Поиск: гильдия или глава");q.text=str(g.name)
	if not await pointer(button_with(ui.center,"Найти")) or not await pointer(meta(ui.center,"guild_profile_id",gid)):stop();return
	if not ck(button_with(ui.center,"Выдачи и споры")==null and meta(ui.center,"guild_decision_filter","all")==null,"public inspection never exposes private treasury decisions"):stop();return
	stop()
