extends SceneTree

# Regression: real rewarded dungeon combat, no world ticking or saves.
# Optional native-game PNGs are captured only after frame_post_draw.
var ui:Control
var game:Node
var failures:int=0
var checks:int=0
var actual_clicks:int=0
var frame_count:int=0
var capture_dir:String=""
var resolution_label:String=""
var requested:Vector2i

func _initialize()->void:
	call_deferred("run")

func check(ok:bool,label:String,detail:Variant="")->bool:
	checks+=1
	if not ok:failures+=1
	print("CHECK ","PASS" if ok else "FAIL"," ",resolution_label," ",label," | ",detail)
	return ok

func frames(count:int=3)->void:
	for i in count:await process_frame

func descendants(n:Node)->Array:
	var out:Array=[]
	for c in n.get_children():
		out.append(c)
		out.append_array(descendants(c))
	return out

func find_button(n:Node,title:String,prefix:bool=false)->Button:
	for c in descendants(n):
		if c is Button and c.is_visible_in_tree() and (c.text.begins_with(title) if prefix else c.text==title):
			return c
	return null

func press(b:Button,label:String)->bool:
	if not check(is_instance_valid(b) and b.is_visible_in_tree() and not b.disabled,"actionable "+label):return false
	if is_instance_valid(ui.center_scroll) and ui.center.is_ancestor_of(b):
		ui.center_scroll.ensure_control_visible(b)
		await frames(2)
	if not is_instance_valid(b):return check(false,"stale button "+label)
	var receipt=[0]
	b.pressed.connect(func():receipt[0]+=1,CONNECT_ONE_SHOT)
	var pos:Vector2=b.get_global_rect().get_center()
	var movement=InputEventMouseMotion.new()
	movement.position=pos;movement.global_position=pos
	root.push_input(movement,true)
	await frames(1)
	for down in [true,false]:
		var ev=InputEventMouseButton.new()
		ev.button_index=MOUSE_BUTTON_LEFT;ev.pressed=down;ev.position=pos;ev.global_position=pos
		root.push_input(ev,true)
		await frames(1)
	await frames()
	if receipt[0]==1:actual_clicks+=1
	return check(receipt[0]==1,"one actual GUI click "+label,receipt[0])

func geometry(res:Vector2i)->void:
	requested=res
	resolution_label="%dx%d"%[res.x,res.y]
	if DisplayServer.get_name()!="headless":
		if res==Vector2i(1920,1080):
			root.mode=Window.MODE_FULLSCREEN
		else:
			root.mode=Window.MODE_WINDOWED
			await frames()
			root.borderless=true
			root.position=Vector2i.ZERO
			root.size=res
	else:root.size=res
	await frames(5)
	print("GEOMETRY requested=",res," window=",root.size," logical=",ui.size," display=",DisplayServer.get_name()," screen=",DisplayServer.screen_get_size() if DisplayServer.get_name()!="headless" else Vector2i.ZERO)
	check(root.size.x>0 and root.size.y>0,"actual viewport nonempty",root.size)

func capture(name:String)->void:
	if capture_dir.is_empty():return
	if not check(DisplayServer.get_name()!="headless","native renderer required"):return
	await RenderingServer.frame_post_draw
	var im:Image=root.get_texture().get_image()
	if not check(im!=null and not im.is_empty(),"actual game frame"):return
	var target=capture_dir.path_join(resolution_label+"_"+name+".png")
	check(im.get_size()==requested,"actual PNG dimensions",im.get_size())
	var result=im.save_png(target)
	check(result==OK,"raw PNG written",target)
	if result==OK:frame_count+=1

func item_label(item_name:String)->Label:
	var panel=ui.center.get_node_or_null("ResultPanel")
	if panel==null:return null
	for c in descendants(panel):
		if c is Label and c.text==item_name:return c
	return null

func inspect_reward(reward:Dictionary,report_name:String)->void:
	await frames()
	var panel=ui.center.get_node_or_null("ResultPanel")
	if not check(panel!=null,"real reward panel exists"):return
	for it in reward.get("items",[]):
		var name:String=str(it.get("name","Предмет"))
		var l=item_label(name)
		if not check(l!=null,"loot text exactly retained",name):continue
		var row:HBoxContainer=l.get_parent()
		var font:Font=l.get_theme_font("font")
		var font_size:int=l.get_theme_font_size("font_size")
		var full_width:float=font.get_string_size(name,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size).x
		var available:float=row.size.x-31.0-6.0
		var line_count:int=l.get_line_count()
		var visible_lines:int=l.get_visible_line_count()
		var text_rect:Rect2=l.get_global_rect()
		var row_rect:Rect2=row.get_global_rect()
		print("LOOT_LAYOUT ",resolution_label," item=",name," full_width=",full_width," actual_label=",l.size," parent_row=",row.size," available=",available," lines=",line_count," visible_lines=",visible_lines," flags=",l.size_flags_horizontal," min_size=",l.get_combined_minimum_size())
		check(l.size.x>=minf(full_width,available)-2.0,"loot receives available horizontal space",[l.size.x,full_width,available])
		if full_width<=available-2.0:
			check(line_count==1 and visible_lines==1,"normal name fits one readable line",[line_count,visible_lines])
			check(row.size.y<=maxf(60.0,l.get_theme_font("font").get_height(font_size)+20.0),"compact loot row",row.size.y)
		else:
			check(line_count<=ceili(full_width/maxf(available,1.0))+2 and visible_lines==line_count,"long name wraps by words within width",[line_count,visible_lines,full_width,available])
		check(text_rect.position.x>=row_rect.position.x and text_rect.end.x<=row_rect.end.x+2.0,"loot label fits row horizontally",[text_rect,row_rect])
		check(not l.tooltip_text.is_empty(),"item details tooltip preserved")
	await capture(report_name)

func snapshot()->Dictionary:
	return {"gold":int(game.player.gold),"xp":int(game.player.get("xp",0)),"crystals":int(game.player.crystals),"energy":float(game.energy_of()),"inventory":game.player.get("inventory",[]).duplicate(true),"history":game.player.get("history",[]).duplicate(true),"rng_state":game.rng.state}

func run()->void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):capture_dir=arg.trim_prefix("--capture-dir=").replace("\\","/")
	if not capture_dir.is_empty():
		var expected=OS.get_environment("APPDATA").replace("\\","/").to_lower()
		var observed=OS.get_user_data_dir().replace("\\","/").to_lower()
		if not check(not expected.is_empty() and observed.begins_with(expected+"/"),"isolated Windows runtime user path",observed):quit(9);return
		if DirAccess.make_dir_recursive_absolute(capture_dir)!=OK:quit(8);return
	game=root.get_node("Game")
	game.save_enabled=false
	game.save_path="user://slot04_loot_layout_never_written.save"
	game.set_speed(0)
	if not check(game.player.is_empty(),"no prior save in isolated fixture"):quit(7);return
	ui=load("res://scenes/main.tscn").instantiate()
	root.add_child(ui)
	await geometry(Vector2i(1920,1080))
	game.create_character("Рубеж QA GUI",2,"warrior","Рубеж — графический QA","f2p",5193781)
	game.set_speed(0)
	await frames()
	if not check(game.npcs.size()==1000,"actual world fixture",game.npcs.size()):quit(6);return
	var before:Dictionary=snapshot()
	await press(ui.nav_buttons.get("dungeon"),"dungeon tab")
	var manual:CheckButton=null
	for c in descendants(ui.shell_top):
		if c is CheckButton and c.text=="Ручной":manual=c;break
	if manual!=null and not manual.button_pressed:await press(manual,"manual combat option")
	var fight:Button=null
	for c in descendants(ui.center):
		if c is Button and c.text.begins_with("В бой") and not c.disabled:fight=c;break
	await press(fight,"real first dungeon fight")
	if not check(ui.current_tab=="manual" and not game.manual_pending.is_empty(),"real pending combat"):quit(5);return
	await press(find_button(ui.center,"Завершить автобоем"),"finalize actual combat")
	if not check(ui.current_tab=="battle" and game.manual_pending.is_empty(),"real finalized result",ui.current_tab):quit(4);return
	var skip_button=find_button(ui.center,"Пропустить")
	if skip_button!=null and not skip_button.disabled:await press(skip_button,"skip battle replay")
	await frames()
	var result:Dictionary=ui.battle_result
	var reward:Dictionary=result.get("reward",{})
	var after:Dictionary=snapshot()
	var items:Array=reward.get("items",[])
	print("REAL_REWARD ",JSON.stringify(reward))
	print("REWARD_TX gold=",before.gold,"->",after.gold," xp=",before.xp,"->",after.xp," crystals=",before.crystals,"->",after.crystals," energy=",before.energy,"->",after.energy," history=",before.history.size(),"->",after.history.size()," inventory=",before.inventory.size(),"->",after.inventory.size()," rng=",after.rng_state)
	if not check(int(result.get("winner",1))==0 and not items.is_empty(),"deterministic real win with loot",items.size()):quit(3);return
	check(after.gold-before.gold==int(reward.get("gold",0)) and after.crystals-before.crystals==int(reward.get("crystals",0)),"actual currency delta matches reward")
	check(after.history.size()==before.history.size()+1,"one actual combat history entry")
	for item in items:
		check(after.inventory.any(func(v):return v.get("id","")==item.get("id","")),"real awarded item in inventory",item.get("id",""))
	for res in [Vector2i(1920,1080),Vector2i(2560,1440)]:
		if res!=requested:await geometry(res)
		await inspect_reward(reward,"loot_result")
		await press(find_button(ui.center,"ИТОГОВАЯ ТАБЛИЦА",true),"actual scoreboard CTA")
		check(ui.current_tab=="scoreboard","scoreboard opens from result")
		await press(find_button(ui.center,"‹ К результату"),"scoreboard returns")
		check(ui.current_tab=="battle","scoreboard returns to result")
		check(snapshot()==after,"no gameplay or RNG change on rerender/return")
	# Explicit UI-only fixture: test long string wrapping using a copy of the
	# real reward. It is never applied to Game, inventory, ledger or a save.
	var rendering_original:Dictionary=ui.battle_result
	var view_only:Dictionary=rendering_original.duplicate(true)
	var view_reward:Dictionary=view_only["reward"]
	var first_item:Dictionary=view_reward["items"][0]
	first_item["name"]="Испытание длинного названия · "+"длинная характеристика предмета ".repeat(20)
	ui.battle_result=view_only
	ui._render_center()
	for res in [Vector2i(1920,1080),Vector2i(2560,1440)]:
		if res!=requested:await geometry(res)
		await inspect_reward(view_reward,"long_name_fixture")
	ui.battle_result=rendering_original
	ui._render_center()
	await frames()
	check(snapshot()==after,"view-only fixture did not mutate rewards, actor or RNG")
	check(game.time_min==0 and game.time_scale==0,"world remained paused",[game.time_min,game.time_scale])
	check(not FileAccess.file_exists(game.save_path),"no save created")
	print("BATTLE_REWARD_LAYOUT ","PASS" if failures==0 else "FAIL"," checks=",checks," failures=",failures," actual_gui_clicks=",actual_clicks," signal_fallback=0 captures=",frame_count," world_minutes=",game.time_min," save_exists=",FileAccess.file_exists(game.save_path))
	quit(0 if failures==0 else 1)