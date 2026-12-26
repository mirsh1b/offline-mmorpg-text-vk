extends SceneTree
## Focused actual Control/geometry proof on a detached deterministic Game.
## Headless checks do not claim raster legibility. Optional captures are raw
## native root viewport PNGs at the two requested 16:9 sizes, never mockups.
const Guild=preload("res://scripts/guilds.gd")
var game
var ui
var failures:int=0
var checks:int=0
var capture_dir:String=""
var resolution:Vector2i=Vector2i(1920,1080)
var screens:int=0

func _initialize()->void:_run.call_deferred()
func check(ok:bool,msg:String)->void:
	checks+=1
	if not ok:failures+=1;printerr("TYPOGRAPHY_FAIL ",msg)
func frames(n:int=3)->void:
	for i in n:await process_frame
func matching(node:Node,key:String)->Array:
	var out:Array=[]
	if node.has_meta(key):out.append(node)
	for child in node.get_children():out.append_array(matching(child,key))
	return out
func labels(node:Node)->Array:
	var out:Array=[]
	if node is Label or node is Button:out.append(node)
	for child in node.get_children():out.append_array(labels(child))
	return out
func find_text(node:Node,value:String)->Control:
	for label in labels(node):
		if label.text==value and label.is_visible_in_tree():return label
	return null
func screen_scale(c:Control)->float:
	return absf(c.get_screen_transform().get_scale().x)*absf(root.get_stretch_transform().get_scale().x)
func width_available(c:Control)->float:
	var w:float=c.size.x
	if c is Button:
		var box:StyleBox=c.get_theme_stylebox("normal")
		if box!=null:w-=box.get_margin(SIDE_LEFT)+box.get_margin(SIDE_RIGHT)
		if c.icon!=null:w-=c.icon.get_width()+c.get_theme_constant("h_separation")
	return maxf(0.0,w)
func text_metrics(c:Control)->Dictionary:
	var font:Font=c.get_theme_font("font")
	var sz:int=c.get_theme_font_size("font_size")
	var factor:float=screen_scale(c)
	var w:float=font.get_string_size(str(c.text),HORIZONTAL_ALIGNMENT_LEFT,-1,sz).x
	var h:float=font.get_height(sz)
	return {"em_px":sz*factor,"scale":factor,"need":w,"width":width_available(c),"line":h,"height":c.size.y,"logical_size":sz}
func verify_text(c:Control,minimum:int,context:String,may_ellipsis:bool=false)->void:
	check(c!=null,context+" exists");if c==null:return
	var m:Dictionary=text_metrics(c)
	var expected:float=float(resolution.x)/1920.0
	check(absf(float(m.scale)-expected)<.025,context+" physical screen transform "+str(m.scale))
	check(float(m.em_px)>=minimum*expected-.10,context+" min physical em "+str(m))
	check(float(m.height)+2>=float(m.line),context+" line height fits "+str(m))
	if float(m.need)>float(m.width)+2.0:
		check(may_ellipsis and not c.tooltip_text.is_empty() and c.mouse_filter!=Control.MOUSE_FILTER_IGNORE,context+" no hidden value "+str(c.text)+" "+str(m))
	print("TYPOGRAPHY_TEXT ",resolution," ",context," ",c.text," ",m)
func check_shell(screen:String)->void:
	var cap:Vector2=ui.center_scroll.size
	var need:Vector2=ui.center.get_combined_minimum_size()
	check(need.x<=cap.x+4,screen+" center horizontal min/viewport "+str([need,cap]))
	for panel in [ui.shell_top,ui.shell_nav,ui.shell_chat]:
		if panel.visible:
			var r:Rect2=panel.get_global_rect()
			check(r.position.x>=-1 and r.end.x<=ui.size.x+1 and r.end.y<=ui.size.y+1,screen+" shell horizontal/vertical clip "+str(r))
	print("TYPOGRAPHY_SCREEN ",resolution," ",screen," min=",need," available=",cap," scale=",root.get_stretch_transform().get_scale()," UI=",ui.size)
func visible_rows(rows:Array)->int:
	var count:int=0
	var clip:Rect2=ui.center_scroll.get_global_rect()
	for row in rows:
		var r:Rect2=row.get_global_rect()
		if r.position.y>=clip.position.y-2 and r.end.y<=clip.end.y+2 and r.position.x>=clip.position.x-2 and r.end.x<=clip.end.x+2:count+=1
	return count
func capture(screen:String)->void:
	screens+=1
	if capture_dir.is_empty():return
	check(DisplayServer.get_name()!="headless",screen+" native renderer only")
	if DisplayServer.get_name()=="headless":return
	await RenderingServer.frame_post_draw
	var img:Image=root.get_texture().get_image()
	check(img!=null and not img.is_empty(),screen+" viewport image")
	if img==null or img.is_empty():return
	check(img.get_size()==resolution,screen+" exact native resolution "+str(img.get_size()))
	var path:String=capture_dir.path_join("rubezh_type_%dx%d_%s.png"%[resolution.x,resolution.y,screen])
	check(img.save_png(path)==OK,screen+" native PNG")
	print("TYPOGRAPHY_RAW_FRAME ",path," ",img.get_size())
func directory(expanded:bool)->void:
	ui.chat_expanded=expanded;ui._go("guilds");await frames()
	var name:String="guild_directory_compact_chat" if expanded else "guild_directory"
	check_shell(name)
	var rows:Array=matching(ui.center,"guild_directory_row")
	var wanted:int=mini(13 if expanded else 16,game.guilds.size())
	check(rows.size()==wanted,name+" actual page rows "+str(rows.size())+" wanted "+str(wanted))
	check(visible_rows(rows)==wanted,name+" all visible rows "+str(visible_rows(rows))+" / "+str(wanted))
	for key in ["ГЛАВА · УР./ГС","СОСТАВ · УР./ГС","РЕЙТИНГ","СР. ELO"]:verify_text(find_text(ui.center,key),14,name+" column "+key)
	for row in rows:
		var g:Dictionary=Guild.get_guild(game,str(row.get_meta("guild_directory_row")))
		var leader:Dictionary=game.get_actor(str(g.get("leader_id","")))
		verify_text(find_text(row,str(g.get("name",""))),16,name+" actual guild name",true)
		verify_text(find_text(row,str(leader.get("nick","?"))),16,name+" actual leader",true)
		var count_text:String="%d/%d"%[Guild.members(game,str(g["id"])).size(),Guild.capacity(g)]
		verify_text(find_text(row,count_text),16,name+" actual roster count")
	print("TYPOGRAPHY_GUILD_ROWS ",resolution," ",name," actual=",rows.size()," visible=",visible_rows(rows)," world=",game.guilds.size())
	await capture(name)
func public_roster()->void:
	ui.chat_expanded=false;ui._go("guilds");await frames()
	var largest:Dictionary={}
	for g in game.guilds:
		if largest.is_empty() or Guild.members(game,str(g["id"])).size()>Guild.members(game,str(largest["id"])).size():largest=g
	check(not largest.is_empty(),"largest actual guild exists")
	if largest.is_empty():return
	ui.guild_ui._open_public(str(largest["id"]));await frames()
	check_shell("guild_public_roster")
	var rows:Array=matching(ui.center,"guild_public_member_row")
	check(rows.size()==mini(16,Guild.members(game,str(largest["id"])).size()),"actual public roster count")
	verify_text(find_text(ui.center,"БОЕВАЯ РОЛЬ · ПРЕДПОЧТЕНИЕ"),14,"actual public roster header")
	for row in rows:
		var a:Dictionary=game.get_actor(str(row.get_meta("guild_public_member_row")))
		verify_text(find_text(row,str(a.get("nick","?"))),16,"actual public roster nick",true)
		verify_text(find_text(row,ui._fmt(ui._gear_score(a))),16,"actual public roster GS")
	await capture("guild_public_roster")
	ui.guild_ui.public_guild_id="";ui.guild_ui.browse_mode=false
func profile()->void:
	var chosen:Dictionary=game.npcs.front()
	for a in game.npcs:
		if str(a.get("nick","")).length()>str(chosen.get("nick","")).length():chosen=a
	ui._profile(str(chosen["id"]));ui.profile_section="overview";ui._render_center();await frames()
	check_shell("profile_overview")
	verify_text(find_text(ui.center,"Профиль · "+str(chosen["nick"])),27,"actual long nickname profile",true)
	verify_text(find_text(ui.center,"УРОВЕНЬ"),14,"profile level label")
	verify_text(find_text(ui.center,"ГС"),14,"profile GS label")
	for slot in ui.SLOT_KEYS:verify_text(find_text(ui.center,ui.SLOT_NAMES[slot]),14,"profile exact slot "+str(slot))
	await capture("profile_overview")
	ui.profile_section="gear";ui._render_center();await frames();check_shell("profile_gear")
	for slot in ui.SLOT_KEYS:verify_text(find_text(ui.center,ui.SLOT_NAMES[slot]),14,"detail exact slot "+str(slot))
	await capture("profile_gear")
func chat()->void:
	ui._go("chat");ui.chat_ui._switch("Мир");await frames()
	var entries:Array=ui.chat_ui._entries()
	if entries.is_empty():ui.chat_ui._switch("Система");await frames();entries=ui.chat_ui._entries()
	check(not entries.is_empty(),"actual canonical chat message available")
	check_shell("chat")
	if not entries.is_empty():
		var msg:Dictionary=entries.back()
		verify_text(find_text(ui.center,str(msg.get("nick","Мир"))),16,"actual distinct chat sender",true)
		verify_text(find_text(ui.center,ui._short_time(float(msg.get("time",0)))),14,"actual separate chat timestamp")
		var body:Control=find_text(ui.center,str(msg.get("text","")))
		check(body!=null,"actual full message unchanged")
		if body!=null:check(body.get_theme_font_size("font_size")>=16,"actual readable chat body")
	await capture("chat")
	ui.chat_expanded=true;ui._go("guilds");await frames()
	var rich:RichTextLabel=ui.chat_ui.rich
	check(rich.get_theme_font_size("normal_font_size")==16,"compact message font 16")
	check(rich.size.y+1>=46,"compact message area at least 46")
	check(rich.get_line_count()>=1,"actual compact messages")
	print("TYPOGRAPHY_CHAT ",resolution," channel=",ui.chat_ui.channel," entries=",entries.size()," font_px=",16*screen_scale(rich)," area=",rich.size," lines=",rich.get_line_count())
	ui.chat_expanded=false;ui._sync_compact_chat()
func ranking()->void:
	ui._go("ranking");await frames();check_shell("ranking")
	verify_text(find_text(ui.center,"ГЕРОЙ"),14,"ranking header")
	var rows:Array=matching(ui.center,"rank_actor_id")
	check(rows.size()==16,"actual ranking has 16 rows")
	for row in rows:
		var a:Dictionary=game.get_actor(str(row.get_meta("rank_actor_id")))
		verify_text(find_text(row,str(a.get("nick","?"))+(" · вы" if a.get("id")=="player" else "")),16,"actual ranking nick",true)
	await capture("ranking")
func _run()->void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):capture_dir=arg.trim_prefix("--capture-dir=")
	if not capture_dir.is_empty() and DisplayServer.get_name()=="headless":printerr("Native capture needs live renderer");quit(2);return
	root.borderless=not capture_dir.is_empty();root.position=Vector2i.ZERO;root.size=resolution
	game=root.get_node("Game");game.save_enabled=false;game.set_process(false);game.save_path="user://typography_qa_isolated.save"
	ui=load("res://scenes/main.tscn").instantiate();root.add_child(ui);await frames()
	check(game.create_character("Герой_Длинный_Никнейм",0,"mage","Рубеж — QA чтения","f2p",5193781).get("ok",false),"actual deterministic Game fixture")
	game.set_speed(0)
	ui.refresh_timer.stop();ui.manual_timer.stop()
	check(game.npcs.size()==1000,"actual world 1000 NPC")
	check(game.guilds.size()>=16,"actual 16+ guilds")
	# Initial system message is real. Let the real world produce public chat
	# once if available; no fabricated messages or foreign user saves.
	game.advance_minutes(15,false)
	await frames()
	var before:int=hash([game.player,game.npcs,game.guilds,game.chat,game.rng.state,game.time_min])
	check(ui._text_contrast(ui._legible_accent(Color("ff6b92"),Color("373a32")),Color("373a32"))>=4.5,"VIP selected contrast corrected display only")
	check(ui._legible_accent(Color("e4c28a"),Color("202a32"))==Color("e4c28a"),"already-legible canonical accent unchanged")
	for target in [Vector2i(1920,1080),Vector2i(2560,1440)]:
		resolution=target;root.size=target;await frames(5)
		check(str(ui.header_labels["hero_caption"].text).begins_with("УР."),"actual live level/xp header label")
		verify_text(ui.header_labels["hero_caption"],14,"global header role")
		await directory(false);await directory(true);await public_roster();await ranking();await profile();await chat()
	check(hash([game.player,game.npcs,game.guilds,game.chat,game.rng.state,game.time_min])==before,"read-only UI leaves actual canonical data and RNG intact")
	print("TYPOGRAPHY_QA ","PASS" if failures==0 else "FAIL"," checks=",checks," failures=",failures," screens=",screens," renderer=",DisplayServer.get_name()," save_enabled=",game.save_enabled)
	quit(0 if failures==0 else 1)
