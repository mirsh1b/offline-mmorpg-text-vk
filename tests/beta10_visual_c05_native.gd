extends "res://tests/post_beta_provenance_pointer_qa.gd"
## Real Main, both actual canvas/window sizes, each primary tab through a
## viewport mouse click. Original PNG captures require a live Godot renderer.
var capture_dir:=""
var resolution:=Vector2i.ZERO
var image_count:=0
const PremiumSkin=preload("res://scripts/ui_premium_skin.gd")

func metanodes(node:Node,key:String)->Array:
	var out:Array=[]
	if node.has_meta(key):out.append(node)
	for child in node.get_children():out.append_array(metanodes(child,key))
	return out

func exact_label(node:Node,value:String)->Label:
	if node is Label and node.text==value and node.is_visible_in_tree():return node
	for child in node.get_children():
		var found=exact_label(child,value)
		if found!=null:return found
	return null

func check_original_art()->void:
	var sigil=PremiumSkin.sigil()
	check(sigil!=null and sigil.get_size()==Vector2(112,112),"actual imported original frontier sigil")
	var original:Texture2D=load(PremiumSkin.CRYSTAL_PATH)
	var source:Image=original.get_image() if original!=null else null
	if not check(source!=null and source.get_size()==Vector2i(1254,1254),"exact imported original crystal dimensions"):return
	if source.is_compressed():source.decompress()
	for tier in 4:
		var whole:Rect2i=PremiumSkin.crystal_region(tier)
		var crop:Rect2i=PremiumSkin.crystal_content_region(tier)
		var cell:Image=source.get_region(whole)
		var minp=cell.get_size()
		var maxp=Vector2i(-1,-1)
		var outside:=0
		for y in range(cell.get_height()):
			for x in range(cell.get_width()):
				if cell.get_pixel(x,y).a<1.5/255.0:continue
				var pos=Vector2i(x,y);minp=minp.min(pos);maxp=maxp.max(pos)
				if not crop.has_point(pos):outside+=1
		var actual=Rect2i(minp,maxp-minp+Vector2i.ONE)
		var expected:Array=[Rect2i(142,134,375,379),Rect2i(91,97,390,450),Rect2i(41,82,561,466),Rect2i(19,35,558,544)]
		check(actual==expected[tier] and outside==0,"actual alpha>=2 crop completeness tier "+str(tier)+" "+str(actual)+" "+str(crop))
		print("CRYSTAL_ORIGINAL_ALPHA tier=",tier," visible=",actual," crop=",crop," outside=",outside)
	var icons=metanodes(ui, "premium_frontier_sigil")
	check(icons.size()==1 and icons[0] is TextureRect and icons[0].texture==sigil and icons[0].mouse_filter==Control.MOUSE_FILTER_IGNORE,"actual decorative sigil in native shell, not hit target")

func check_donation()->void:
	var cards=metanodes(ui.center,"premium_crystal_offer")
	var offers:Array=ui.Economy.crystal_offers()
	check(cards.size()==offers.size() and cards.size()==8,"actual canonical eight offer cards")
	var tier_sha:Dictionary={}
	for offer in offers:
		var rows=cards.filter(func(c):return c.get_meta("premium_crystal_offer")==str(offer.get("id","")))
		if not check(rows.size()==1,"unique concrete offer "+str(offer.get("id",""))):continue
		var card=rows[0]
		var quantity=int(offer.get("crystals",0));var price=int(offer.get("price",0))
		var bits=metanodes(card,"premium_crystal_tier")
		if not check(bits.size()==1 and bits[0] is TextureRect and bits[0].texture!=null,"real image for offer "+str(quantity)):continue
		var icon:TextureRect=bits[0]
		var tier:int=0 if quantity<=110 else (1 if quantity<=570 else (2 if quantity<=2360 else 3))
		check(int(icon.get_meta("premium_crystal_tier"))==tier and icon.texture==PremiumSkin.crystal_bundle(quantity),"quantity selects correct original bundle")
		var img:Image=icon.texture.get_image()
		check(img!=null and img.get_size()==Vector2i(144,144),"actual cropped native render texture")
		if img!=null:
			var fingerprint=hash(img.get_data())
			if tier_sha.has(tier):check(tier_sha[tier]==fingerprint,"same tier reuse exact cached original crop")
			else:tier_sha[tier]=fingerprint
			var edge_visible:=false
			for i in img.get_width():
				if img.get_pixel(i,0).a>.01 or img.get_pixel(i,img.get_height()-1).a>.01 or img.get_pixel(0,i).a>.01 or img.get_pixel(img.get_width()-1,i).a>.01:edge_visible=true
			check(not edge_visible,"actual alpha padding avoids cut edge")
		check(exact_label(card,"%s кристаллов"%ui._fmt(quantity))!=null,"exact canonical offer quantity native label")
		var one=find_button(card,"%s ₽"%ui._fmt(price))
		var ten=find_button(card,"×10 · %s ₽"%ui._fmt(price*10))
		check(one!=null and ten!=null and one.disabled and ten.disabled and one.get_meta("timed_action")=="buy_crystals" and ten.get_meta("timed_action")=="buy_crystals","exact price and real F2P-disabled purchase controls")
	check(tier_sha.size()==4 and Array(tier_sha.values()).size()==4 and tier_sha.values().all(func(h):return tier_sha.values().count(h)==1),"four visually distinct actual native image rasters")

func check_pack()->void:
	var cards=metanodes(ui.center,"premium_pack_id")
	var catalog:Array=ui.Economy.pack_catalog()
	check(cards.size()==catalog.size(),"actual pack count unchanged")
	for pack in catalog:
		var id=str(pack.get("id",""));var rows=cards.filter(func(c):return c.get_meta("premium_pack_id")==id)
		if not check(rows.size()==1,"actual pack "+id):continue
		var weights=ui.Economy.effective_pack_weights(game.player,id)
		for index in weights.size():
			if float(weights[index])<=0:continue
			check(exact_label(rows[0],ui._rarity_name(index))!=null and exact_label(rows[0],"%s%%"%str(snappedf(float(weights[index]),.001)))!=null,"actual unchanged effective odds "+id+" "+str(index))
		var open=find_button(rows[0],"×1")
		var available=int(ui.Economy.available_pack_count(game.player,id,ui._calendar()))
		check(open!=null and open.disabled==(available<1) and open.get_meta("timed_action")=="open_pack","actual open action availability "+id)
		if id!="free":
			var price=int(pack.get("price",0));var unit="зол." if str(pack.get("currency",""))=="gold" else "кр."
			var buy=find_button(rows[0],"Ключ · %s %s"%[ui._fmt(price),unit])
			check(buy!=null and buy.get_meta("timed_action")=="buy_pack","actual preserved key purchase control "+id)
		else:
			if open!=null and not open.disabled:
				ui.center_scroll.ensure_control_visible(open);await frames(3)
				var pos=open.get_global_rect().get_center()
				var motion=InputEventMouseMotion.new();motion.position=pos;motion.global_position=pos;root.push_input(motion,true);await frames(2)
				check(root.gui_get_hovered_control()==open,"actual pointer reaches free pack opening control")

func check_guild_catalog()->void:
	var empty=metanodes(ui.center,"guild_invites_empty")
	if check(empty.size()==1 and empty[0] is Label,"actual no-invitation label"):
		var invitation:Label=empty[0]
		check(invitation.text=="Приглашений нет" and invitation.get_line_count()==1 and invitation.size.y<=34,"horizontal no-invitation caption, no vertical glyphs")
	var clip:Rect2=ui.center_scroll.get_global_rect()
	var rows=metanodes(ui.center,"guild_directory_row")
	var shown=0
	for row in rows:
		var r:Rect2=row.get_global_rect()
		if r.position.y>=clip.position.y and r.end.y<=clip.end.y:shown+=1
	print("GUILD_DIRECTORY_VISIBLE ",label," ",shown,"/",rows.size())
	check(shown>=mini(7,rows.size()),"actual compact roster visibility regained")

func check_guild_public(guild:Dictionary)->void:
	var labels=metanodes(ui.center,"guild_public_leader_summary")
	var leader:Dictionary=game.get_actor(str(guild.get("leader_id","")))
	if not check(labels.size()==1 and labels[0] is Label and not leader.is_empty(),"actual public leader summary exists"):return
	var summary:Label=labels[0]
	var expected="· ур. %d · ГС %s"%[leader.get("level",1),ui._fmt(ui._gear_score(leader))]
	check(summary.text==expected and summary.get_line_count()==1 and summary.size.y<=34,"horizontal exact actual leader GS and level")
	var rows=metanodes(ui.center,"guild_public_member_row")
	check(rows.size()>0 and rows.all(func(r):return game.get_actor(str(r.get_meta("guild_public_member_row"))).get("guild_id","")==guild.get("id","")),"actual roster identities preserved")


func snapshot(name:String)->void:
	await frames(4)
	if not check(ui.center.get_child_count()>0,"nonempty actual "+name):return
	var content:Vector2=ui.center.get_combined_minimum_size()
	var available:Vector2=ui.center_scroll.size
	check(content.x<=available.x+4,"actual horizontal overflow "+name+" "+str(content)+" / "+str(available))
	for surface in [ui.shell_top,ui.shell_nav,ui.shell_chat]:
		if surface.visible:
			var r:Rect2=surface.get_global_rect()
			check(r.position.x>=-1 and r.end.x<=ui.size.x+1 and r.end.y<=ui.size.y+1,"shell overflows "+name+" "+str(r))
	print("VISUAL_LAYOUT ",label," ",name," content=",content," scroll=",available," logical=",ui.size)
	if capture_dir.is_empty():return
	await RenderingServer.frame_post_draw
	var img:Image=root.get_texture().get_image()
	if not check(img!=null and not img.is_empty() and img.get_size()==resolution,"real native viewport PNG "+name+" "+str(root.size)):return
	var path:=capture_dir.path_join(label+"_"+name.validate_filename()+".png")
	if check(img.save_png(path)==OK,"save original PNG "+name):
		image_count+=1
		print("VISUAL_RAW ",path," size=",img.get_size())

func subpage(tab:String,page_name:String,caption:String)->void:
	var b:Button=find_button(ui,caption)
	if not await press(b,"open "+page_name):return
	check(ui.current_tab==tab,"subpage parent "+page_name)
	await snapshot(page_name)

func _run()->void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):capture_dir=arg.trim_prefix("--capture-dir=")
	if not capture_dir.is_empty():
		if not check(DisplayServer.get_name()!="headless","native renderer required"):quit(1);return
		DirAccess.make_dir_recursive_absolute(capture_dir)
	game=root.get_node("Game");game.set_process(false);game.activity_worker_count=1;game.save_enabled=false
	game.save_path="user://beta10_visual_c05_%d.save"%OS.get_process_id()
	root.size=Vector2i(1920,1080)
	ui=load("res://scenes/main.tscn").instantiate();root.add_child(ui);await frames(6)
	if not capture_dir.is_empty():
		await RenderingServer.frame_post_draw
		var creation:Image=root.get_texture().get_image()
		if check(creation!=null and not creation.is_empty() and creation.get_size()==Vector2i(1920,1080),"real creation image"):check(creation.save_png(capture_dir.path_join("1920x1080_creation.png"))==OK,"save creation")
	if not check(game.player.is_empty() and game.create_character("Демон_Длинный_Никнейм",2,"warrior","Рубеж — обзор интерфейса","f2p",928137).get("ok",false),"fresh actual world"):quit(1);return
	game.set_speed(0);await frames(6)
	check(game.npcs.size()==1000,"1000 actual NPCs")
	ui._close_modal()
	check_original_art()
	var tabs:Array=["city","hero","inventory","dungeon","tower","arena","boss","packs","shop","donation","vip","ranking","guilds","auction","seasons","party","chat"]
	for res in [Vector2i(1920,1080),Vector2i(1600,900)]:
		resolution=res;root.size=res;label="%dx%d"%[res.x,res.y];await frames(6)
		check(root.size==res,"actual size "+label)
		for tab in tabs:
			if not await press(ui.nav_buttons.get(tab),"nav "+tab):continue
			check(ui.current_tab==tab and ui.nav_buttons[tab].button_pressed,"actual selected "+tab)
			await snapshot(tab)
			match tab:
				"shop":check(metanodes(ui.center,"premium_crystal_offer").is_empty(),"gold shop excludes donor packs")
				"donation":check_donation()
				"packs":await check_pack()
				"guilds":check_guild_catalog()
		if await press(ui.nav_buttons.get("donation"),"donation actual linked VIP"):
			check(await press(find_button(ui.center,"Зал VIP"),"donation actual VIP button") and ui.current_tab=="vip","actual donation VIP navigation")
			check(await press(find_button(ui.center,"Косметические награды"),"VIP actual wardrobe button") and ui.current_tab=="wardrobe","actual VIP wardrobe navigation")
		if await press(ui.nav_buttons.get("city"),"city secondary"):
			await subpage("calendar","calendar","Календарь")
			await press(ui.nav_buttons.get("city"),"city again")
			await subpage("chronicle","chronicle","Все записи")
		if await press(ui.nav_buttons.get("hero"),"hero secondary"):
			await subpage("collection","collection","Коллекции")
			await press(ui.nav_buttons.get("hero"),"hero again")
			await subpage("wardrobe","wardrobe","Облик и ауры")
			await press(ui.nav_buttons.get("hero"),"hero modal")
			if await press(find_button(ui.center,"Рассмотреть облик"),"actual portrait inspector"):
				check(is_instance_valid(ui.modal) and ui.modal.has_meta("visual_inspector"),"actual visual inspector")
				await snapshot("visual_inspector")
				await press(find_button(ui.modal,"Закрыть"),"close real inspector")
		if await press(ui.header_labels.get("rest_button"),"actual rest menu"):
			check(is_instance_valid(ui.modal) and ui.modal.has_meta("activity_rest_menu"),"actual rest modal")
			await snapshot("rest")
			await press(find_button(ui.modal,"Закрыть"),"close rest")
		if await press(ui.nav_buttons.get("auction"),"auction subtabs"):
			for caption in ["Выставить предмет","Мои лоты и ставки","История сделок","Торговые лоты"]:
				await subpage("auction","auction_"+caption,caption)
		if await press(ui.nav_buttons.get("arena"),"arena modes"):
			for mode in [2,5]:
				ui.arena_ui.mode=mode;ui._render_center();await snapshot("arena_%d"%mode)
			ui.arena_ui.mode=1
		if await press(ui.nav_buttons.get("guilds"),"guild directory"):
			var rows=metanodes(ui.center,"guild_directory_row")
			if check(not rows.is_empty(),"actual guild directory row"):
				var first:Dictionary=game.guilds.filter(func(g):return str(g.get("id",""))==str(rows[0].get_meta("guild_directory_row"))).front()
				if await press(find_button(rows[0],"Открыть состав"),"actual guild roster pointer"):
					check(ui.guild_ui.public_guild_id==str(first.get("id","")),"actual selected guild preserved")
					await snapshot("guild_public")
					check_guild_public(first)
				ui.guild_ui.public_guild_id=""
		ui._profile(str(game.npcs[999].id))
		await snapshot("profile")
		for section in ["gear","career","identity","history"]:
			ui.profile_section=section;ui._render_center();await snapshot("profile_"+section)
		ui._show_actor_history("player");await snapshot("history")
		ui._show_actor_stats("player");await snapshot("stats")
		ui._open_battle_reports();await snapshot("battle_reports")
		ui.profile_section="overview"
	print("VISUAL_C05 ", "PASS" if failures==0 else "FAIL"," checks=",checks," clicks=",clicks," failures=",failures," originals=",image_count)
	quit(0 if failures==0 else 1)
