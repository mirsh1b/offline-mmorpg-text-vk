extends SceneTree
# Current real Main + native screenshots of the non-combat presentation.
# Run only under a brand new dedicated XDG_DATA_HOME and with Xvfb/graphics.
# Synthetic items use the game's own generator and owned-id logic, are never
# written to a save and are not represented as the user's actual progress.
const E=preload("res://scripts/economy.gd")
const TAB_LIST=["city","hero","inventory","dungeon","tower","arena","boss","packs","shop","vip","ranking","guilds","auction","seasons","party","chat","calendar","collection","wardrobe"]
var ui
var game
var output_path:String=""
var source_sha:String=""
var baseline=false
var focus_layout=false
var failures:int=0
var checks:int=0
var pointer_clicks:int=0
var png_count:int=0

func _initialize()->void:_run.call_deferred()

func check(ok:bool,message:String)->bool:
	checks+=1
	if not ok:
		failures+=1
		push_error("BETA5_UI_C04_FAIL "+message)
	return ok

func frames(n:int=3)->void:
	for _i in range(n):await process_frame

func finish()->void:
	print("BETA5_UI_C04 checks=",checks," failures=",failures," pointer_clicks=",pointer_clicks," native_pngs=",png_count," baseline=",baseline," source=",source_sha," focus_layout=",focus_layout)
	quit(0 if failures==0 else 1)

func meta_nodes(node:Node,key:String,result:Array)->void:
	if node is Control and node.is_visible_in_tree() and node.has_meta(key):result.append(node)
	for child in node.get_children():meta_nodes(child,key,result)

func first_meta(node:Node,key:String)->Control:
	if node is Control and node.is_visible_in_tree() and node.has_meta(key):return node
	for child in node.get_children():
		var found:=first_meta(child,key)
		if found!=null:return found
	return null

func exact_button(node:Node,title:String)->Button:
	if node is Button and node.is_visible_in_tree() and node.text==title and not node.disabled:return node
	for child in node.get_children():
		var found:=exact_button(child,title)
		if found!=null:return found
	return null

func click(button:Button,label:String)->bool:
	if not check(is_instance_valid(button) and button.is_visible_in_tree() and not button.disabled,label+" enabled"):return false
	if ui.center_scroll.is_ancestor_of(button):
		ui.center_scroll.ensure_control_visible(button)
		await frames(2)
	if not check(is_instance_valid(button) and button.is_visible_in_tree() and not button.disabled,label+" remains enabled"):return false
	var point=button.get_global_rect().get_center()
	if not check(root.get_visible_rect().has_point(point),label+" pointer target in visible viewport"):return false
	var observed:=[0]
	button.pressed.connect(func():observed[0]+=1,CONNECT_ONE_SHOT)
	var motion=InputEventMouseMotion.new()
	motion.position=point;motion.global_position=point
	root.push_input(motion,true)
	for down in [true,false]:
		var event=InputEventMouseButton.new()
		event.button_index=MOUSE_BUTTON_LEFT;event.pressed=down;event.position=point;event.global_position=point
		root.push_input(event,true)
		await process_frame
	await frames(3)
	if observed[0]==1:pointer_clicks+=1
	return check(observed[0]==1,label+" exactly one real button dispatch")

func fits(tab:String)->void:
	var area:Rect2=ui.center_scroll.get_global_rect()
	var width:float=ui.center.get_combined_minimum_size().x
	check(width<=area.size.x+4.0,"%s center width %.1f / %.1f" % [tab,width,area.size.x])
	check(ui.shell.get_combined_minimum_size().x<=ui.size.x+3.0,"%s shell width" % tab)

func capture(name:String,expected:Vector2i)->void:
	await frames(2)
	await RenderingServer.frame_post_draw
	var image:Image=root.get_texture().get_image()
	if not check(image!=null and not image.is_empty() and image.get_size()==expected,"actual native frame "+name):return
	var path=output_path.path_join(name+".png")
	if check(image.save_png(path)==OK,"save original PNG "+name):
		png_count+=1
		print("BETA5_UI_C04_FRAME ",name," native=",image.get_size()," path=",path," renderer=",RenderingServer.get_video_adapter_name())

# Real geometry assertions for the four defects caught by visual inspection
# on f69db26. Check the rendered text itself, not just its parent's width.
func label_fits(label:Label)->bool:
	var font:Font=label.get_theme_font("font")
	var font_size:int=label.get_theme_font_size("font_size")
	if font==null:return false
	var required:Vector2=font.get_string_size(label.text,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size)
	return label.size.x+1.0>=required.x and label.size.y+1.0>=required.y

func layout_visual_checks(tab:String)->void:
	var rows:Array=[]
	match tab:
		"inventory":
			meta_nodes(ui.center,"inventory_card_status",rows)
			check(rows.size()==ui.INVENTORY_PAGE_SIZE,"all 24 cards have their GS/eligibility status")
			for status in rows:
				var enclosing:Control=status.get_parent().get_parent().get_parent() as Control
				if not check(enclosing!=null and enclosing.has_meta("inventory_item_id"),"status belongs to clipped item card"):continue
				var bounds:Rect2=enclosing.get_global_rect()
				var text_bounds:Rect2=status.get_global_rect()
				check(label_fits(status) and text_bounds.position.y>=bounds.position.y+2.0 and text_bounds.end.y<=bounds.end.y-2.0,"inventory GS/eligibility text visible within its card")
		"dungeon":
			meta_nodes(ui.center,"action_state_caption",rows)
			check(not rows.is_empty(),"mounted campaign statuses")
			for label in rows:
				check(label_fits(label) and label.get_line_count()==1,"campaign status text has native full width")
		"packs":
			meta_nodes(ui.center,"pack_pity_caption",rows)
			check(rows.size()==E.pack_catalog().size(),"every crate has an actual guarantee caption")
			for label in rows:
				check(label_fits(label) and label.get_line_count()==1,"crate guarantee stays on one readable line")
		"wardrobe":
			meta_nodes(ui.center,"wardrobe_title",rows)
			var neutral_count:int=0
			for label in rows:
				if not str(label.get_meta("wardrobe_title","")).ends_with("_none"):continue
				neutral_count+=1
				var tint:Color=label.get_theme_color("font_color")
				check(tint.a>=.5 and tint.get_luminance()>=.16,"neutral wardrobe title has visible contrast")
			check(neutral_count>0,"mounted neutral wardrobe caption")

func create_fixture()->bool:
	var created:Dictionary=game.create_character("QA Многогранный герой",0,"warrior","QA Frontier","sandbox",62051)
	if not check(created.get("ok",false) and game.npcs.size()==1000,"actual one synthetic 1000-NPC world"):return false
	game.set_speed(0)
	var rng=RandomNumberGenerator.new()
	rng.seed=481701
	var p:Dictionary=game.player
	for n in range(31):
		var rarity:int=n%6
		var weights=[0.0,0.0,0.0,0.0,0.0,0.0];weights[rarity]=100.0
		var slot:String=E.SLOTS[n%E.SLOTS.size()]
		# Explicit class affinity makes the generated weapon valid for this
		# fixture if the level requirement is satisfied.
		var it:Dictionary=E.generate_item(1+n%2,weights,rng,"Синтетический UI QA",slot,"warrior")
		E._assign_owned_id(p,it)
		p["inventory"].append(it)
	return true

func inventory_checks()->void:
	var cells:Array=[]
	meta_nodes(ui.center,"inventory_item_id",cells)
	if not check(cells.size()==ui.INVENTORY_PAGE_SIZE,"first page shows actual 24 item controls"):return
	var selected_id:String=str(ui.selected_item)
	var first:Control=first_meta(ui.center,"inventory_selected")
	check(first!=null and first.get_meta("inventory_item_id","")==selected_id,"first page inspector id belongs to visible selected card")
	if not await click(exact_button(ui.center,"Далее ›"),"next item page"):return
	var inspector:Control=first_meta(ui.center,"inventory_inspector")
	var page_cell:Control=first_meta(ui.center,"inventory_selected")
	if not check(inspector!=null and page_cell!=null and ui.inventory_page==1,"second page selects a mounted item"):return
	var page_id:String=str(page_cell.get_meta("inventory_item_id",""))
	check(page_id!=selected_id and page_id==str(inspector.get_meta("inventory_selected_id","")),"inspector cannot target previous-page item")
	var actions:Array=[]
	meta_nodes(ui.center,"inspector_action_item",actions)
	check(actions.size()==2 and actions.all(func(action):return str(action.get_meta("inspector_action_item",""))==page_id),"actual equip/sell controls target the same visible item")
	if not await click(exact_button(ui.center,"‹ Назад"),"previous item page"):return
	inspector=first_meta(ui.center,"inventory_inspector")
	check(inspector!=null and ui.inventory_page==0 and str(inspector.get_meta("inventory_selected_id",""))==str(ui.selected_item),"return page selects actual current item")

func ranking_checks()->void:
	var rows:Array=[]
	meta_nodes(ui.center,"rank_actor_id",rows)
	check(rows.size()==ui.RANK_PAGE_SIZE,"rank first page retains all sixteen actual actors")
	var own_place:Control=first_meta(ui.center,"ranking_own_place")
	var own_metric:Control=first_meta(ui.center,"ranking_own_metric")
	var board:Array=game.leaderboard(ui.ranking_by,game.npcs.size()+1)
	var expected:int=0
	for i in range(board.size()):
		if str(board[i].get("id",""))==str(game.player.get("id","")):expected=i+1;break
	check(own_place!=null and int(own_place.get_meta("ranking_own_place",0))==expected,"pinned rank is actual canonical leaderboard index")
	check(own_metric!=null and own_metric.get_meta("ranking_own_metric","")==ui.ranking_by,"rank metric label follows selected standings")
	if not await click(exact_button(ui.center,"Моё место"),"jump to own rank"):return
	var found=false
	rows.clear()
	meta_nodes(ui.center,"rank_actor_id",rows)
	for row in rows:
		if row.get_meta("rank_actor_id","")==game.player.get("id",""):found=true
	check(found,"actual player row exists on own-rank destination")

func _run()->void:
	Engine.max_fps=60
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):output_path=arg.trim_prefix("--out=")
		if arg.begins_with("--source-sha="):source_sha=arg.trim_prefix("--source-sha=")
		if arg=="--baseline":baseline=true
		if arg=="--focus-layout":focus_layout=true
	var xdg:String=OS.get_environment("XDG_DATA_HOME").simplify_path()
	var expected:String=OS.get_environment("RUBEZH_UI_QA_XDG").simplify_path()
	var user_root:String=ProjectSettings.globalize_path("user://").simplify_path()
	if not check(expected.is_absolute_path() and expected==xdg and user_root.begins_with(expected.trim_suffix("/")+"/") and output_path.is_absolute_path(),"explicit fresh isolated XDG and absolute output path"):finish();return
	if not check(DisplayServer.get_name()!="headless","native graphical renderer required"):finish();return
	if not check(DirAccess.make_dir_recursive_absolute(output_path)==OK,"native artifact directory"):finish();return
	game=root.get_node("Game")
	if not check(game.player.is_empty() and not FileAccess.file_exists(game.save_path) and root.get_node_or_null("CoopSession")==null,"fresh standalone save namespace"):finish();return
	game.save_enabled=false
	game.activity_worker_count=1
	root.borderless=true
	root.size=Vector2i(1920,1080)
	root.position=Vector2i.ZERO
	if not check(change_scene_to_file("res://scenes/main.tscn")==OK,"real Main scene"):finish();return
	await frames(5)
	ui=current_scene
	if not check(is_instance_valid(ui),"mounted UI"):finish();return
	if not create_fixture():finish();return
	await frames(6)
	for size in [Vector2i(1920,1080),Vector2i(1600,900)]:
		root.size=size
		await frames(5)
		for tab in (["inventory","dungeon","packs","wardrobe"] if focus_layout else TAB_LIST):
			if tab=="inventory":
				ui.inventory_page=0;ui.inventory_query="";ui.inventory_filter=-1;ui.selected_item=""
			if tab=="ranking":
				ui.ranking_page=0;ui.ranking_query="";ui.ranking_by="rating";ui.ranking_portraits=false
			var button:Button=ui.nav_buttons.get(tab)
			if button!=null:
				if not await click(button,"actual "+tab+" navigation"):continue
			else:
				# Secondary pages are reachable via existing native controls;
				# the shared route is used when they have no permanent nav icon.
				ui._go(tab)
				await frames(3)
			check(ui.current_tab==tab and ui.center.get_child_count()>0,tab+" actual mounted destination")
			fits(tab)
			if not baseline and tab in ["inventory","dungeon","packs","wardrobe"]:layout_visual_checks(tab)
			if tab in ["city","hero","inventory","dungeon","tower","arena","boss","packs","shop","vip","ranking","collection","wardrobe"]:
				await capture("%d_%s" % [size.x,tab],size)
			if not baseline and tab=="inventory":await inventory_checks()
			if not baseline and tab=="ranking":await ranking_checks()
	check(not FileAccess.file_exists(game.save_path),"synthetic fixture never touched a save")
	finish()
