extends "res://tests/beta6_premium_ui_c04_qa.gd"
# One bounded current native journey. Base harness supplies pointer and geometry
# utilities only; its broad legacy suite is not run. The world is fresh and no
# save is written. Synthetic fixture states use real production actors/items.
const Guild=preload("res://scripts/guilds.gd")
const Arena=preload("res://scripts/team_arena.gd")
const Relations=preload("res://scripts/world_relations.gd")
const Auction=preload("res://scripts/auction.gd")
const Scheduler=preload("res://scripts/activity_scheduler.gd")
var wing_out:String=""

func check(ok:bool,message:String)->bool:
	checks+=1
	if not ok:failures+=1;push_error("BETA7_UI_FAIL "+message)
	return ok

func finish()->void:
	print("BETA7_UI checks=",checks," failures=",failures," pointer_clicks=",pointer_clicks," native_pngs=",png_count," source=",source_sha)
	quit(failures)

func capture(name:String,expected:Vector2i)->void:
	await frames(2);await RenderingServer.frame_post_draw
	var image:Image=root.get_texture().get_image()
	if not check(image!=null and not image.is_empty() and image.get_size()==expected,"current actual native frame "+name):return
	if check(image.save_png(output_path.path_join(name+".png"))==OK,"original image saved "+name):
		png_count+=1;print("BETA7_UI_FRAME ",name," native=",image.get_size())

func labels(node:Node)->String:
	var result:String=str(node.get("text"))+"\n" if node is Label or node is Button else ""
	for child in node.get_children():result+=labels(child)
	return result

func actual_fixture()->bool:
	var made:Dictionary=game.create_character("QA Многогранный герой",0,"warrior","QA Frontier","sandbox",62051)
	if not check(made.get("ok",false) and game.npcs.size()==1000,"one actual 1000 NPC world"):return false
	game.set_speed(0)
	var rng=RandomNumberGenerator.new();rng.seed=481701
	# Four actual clothing categories at each rarity; same slots across all
	# six tiers appear together at ordinary scale, not a bespoke test gallery.
	for r in range(6):
		var weights:Array=[0.0,0.0,0.0,0.0,0.0,0.0];weights[r]=100.0
		for slot in ["helmet","chest","gloves","boots"]:
			var item:Dictionary=E.generate_item(1,weights,rng,"Синтетический UI QA",slot,"warrior")
			if not check(int(item.get("rarity",-1))==r and str(item.get("slot",""))==slot,"fixture exact rarity and slot"):return false
			E._assign_owned_id(game.player,item);game.player["inventory"].append(item)
	return true

func all_art_variants()->void:
	var rng=RandomNumberGenerator.new();rng.seed=991772
	var families:Array=[]
	for cls in ["warrior","berserker","archer","mage","assassin"]:families.append(["weapon",cls])
	for slot in ["helmet","chest","gloves","boots","ring","amulet"]:families.append([slot,"warrior"])
	for family in families:
		var pictures:Dictionary={}
		for r in range(6):
			var weights:Array=[0.0,0.0,0.0,0.0,0.0,0.0];weights[r]=100.0
			var item:Dictionary=E.generate_item(1,weights,rng,"QA actual illustration",family[0],family[1])
			var tex:Texture2D=Artwork.equipment_icon(item,r)
			if not check(int(item.get("rarity",-1))==r and tex!=null and tex.get_size()==Vector2(192,192),"actual illustrated %s tier %d"%[str(family),r]):continue
			# Exclude the whole surrounding rim: compare only painted interior.
			var interior:Image=tex.get_image().get_region(Rect2i(16,16,160,160))
			pictures[interior.get_data().hex_encode().sha256_text()]=true
		check(pictures.size()==6,"six distinct art interiors for "+str(family))
	print("BETA7_RARITY_INTERIORS families=",families.size()," tiers=6")

func inventory_journey(size:Vector2i)->void:
	root.size=size;await frames(5)
	ui.inventory_page=0;ui.inventory_query="";ui.inventory_filter=-1;ui.selected_item=""
	if not await click(ui.nav_buttons.get("inventory"),"actual inventory navigation "+str(size.x)):return
	check(ui.current_tab=="inventory","actual inventory mounted")
	fits("inventory");layout_visual_checks("inventory")
	var cards:Array=[];meta_nodes(ui.center,"inventory_item_id",cards)
	var surfaces:Array=[];meta_nodes(ui.center,"inventory_surface",surfaces)
	check(cards.size()==24 and surfaces.size()==24,"all real item cards and new static inlays mounted")
	var rarities:Dictionary={}
	for card in cards:
		var item:Dictionary=E.find_item(game.player,str(card.get_meta("inventory_item_id")))
		if not check(not item.is_empty(),"card physical item exists"):continue
		rarities[int(item["rarity"])]=true
		var icons:Array=[];meta_nodes(card,"equipment_art_cell",icons)
		check(icons.size()==1 and icons[0].texture!=null and icons[0].get_meta("equipment_illustrated",false),"card shows actual illustrated equipment")
	check(rarities.size()==6,"all six actual rarity labels in first viewport")
	await capture("%d_inventory"%size.x,size)
	if cards.size()>1 and await click(cards[1],"native click second card with inset"):
		var selected:Control=first_meta(ui.center,"inventory_selected")
		var inspector:Control=first_meta(ui.center,"inventory_inspector")
		check(selected!=null and inspector!=null and str(selected.get_meta("inventory_item_id"))==str(inspector.get_meta("inventory_selected_id")),"premium inlay does not intercept native pointer or alter physical item selection")

func ready(actor:Dictionary)->void:
	actor["online"]=true;actor["energy"]=100.0;actor["energy_time"]=game.time_min;actor["break_until"]=0.0;actor["session_end"]=game.time_min+600.0
	Scheduler.transition_presence(game,str(actor["id"]),true)

func settle(result:Dictionary)->bool:
	if not check(bool(result.get("ok",false)),"actual QA action accepted "+str(result.get("error",""))):return false
	var id:String=str(result.get("job_id",""))
	if id.is_empty():return true
	var job:Dictionary=Scheduler.job(game,id)
	if not check(not job.is_empty() and job.has("end_ms"),"actual timed QA action"):return false
	var done:Dictionary=game.activity_process_due_until(int(job["end_ms"]))
	return check(bool(done.get("ok",false)),"actual action boundary "+str(done.get("error","")))

func social_calendar_market_boss()->void:
	# Canonical mature-guild test fixture, no real save or invented success.
	var mature:Dictionary={}
	for g in game.guilds:
		if str(g.get("leader_id",""))=="player":continue
		g["level"]=12;g["strategy"]="elite";g["min_level"]=1;g["open"]=true;g["recruit_target"]=Guild.capacity(g)
		var admission:Dictionary=Guild.admission_status(game,game.player,g)
		if admission.get("requires_career",false) and not admission.get("eligible",false):mature=g;break
	if check(not mature.is_empty(),"actual mature guild rejects unqualified fixture"):
		ui._go("guilds");ui.guild_ui._open_public(str(mature["id"]));await frames(3)
		var gate:Dictionary=Guild.admission_status(game,game.player,mature)
		check(labels(ui.center).contains(str(gate["reason"])),"public guild shows exact canonical gate reason")
		var peer:Dictionary=game.get_actor(str(mature["leader_id"]))
		if check(not peer.is_empty(),"actual inspected actor"):
			# Deliberate directional QA fixture; receipt history itself is tested
			# by the domain gate. Here the real profile must render only this pair.
			var incoming:Dictionary=Relations._link(peer,game.player,game.time_min)
			var outgoing:Dictionary=Relations._link(game.player,peer,game.time_min)
			incoming["trust"]=0.72;outgoing["trust"]=0.63
			incoming["interaction_days"]=[0,1];outgoing["interaction_days"]=[0,1]
			incoming["loot_grievance"]=0.31;incoming["loot_unfair_count"]=3
			outgoing["treasury_grievance"]=0.19;outgoing["treasury_unfair_count"]=2
			ui._profile(str(peer["id"]));ui.profile_section="identity";ui._render_center();await frames(3)
			var text:String=labels(ui.center)
			check(text.contains("Взаимная связь") and text.contains("Трофеи: 31%") and text.contains("Казна: 19%") and text.contains("доверие 72%") and text.contains("доверие 63%"),"directed real-read model, two distinct grievances and reciprocal trust")
	# Actual permanent team entity, seeded schedule for this presentation gate.
	ready(game.player)
	if awaitable_team():
		ui._go("arena");ui.arena_ui.mode=2;ui.arena_ui.sections[2]="calendar";ui._render_center();await frames(3)
		check(labels(ui.center).contains("Действительные общие отрезки") and (labels(ui.center).contains("Записаны") or labels(ui.center).contains("записаны")),"real slots and RSVP caption on arena")
		ui._go("calendar");await frames(3)
		check(labels(ui.center).contains("Записаны"),"unified calendar shows actual RSVP count rather than future ready count")
	# Use a real actor's lawful item and actual auction actions; the user
	# quote is interpreted with already locked credit, not a made-up price.
	ready(game.player)
	var seller:Dictionary=game.npcs[10];ready(seller);seller["gold"]=10000
	var rng=RandomNumberGenerator.new();rng.seed=15173
	var item:Dictionary=E.generate_item(1,[0.0,0.0,100.0,0.0,0.0,0.0],rng,"QA actual market","weapon","archer")
	E._assign_owned_id(seller,item);seller["inventory"].append(item)
	game.player["gold"]=4000
	if settle(game.activity_start_economy(seller,"auction_list",{"item_id":item["id"],"start_price":1000,"buy_now":5000,"duration":180})):
		var lot_id:String=""
		for row in Auction.catalog(game):
			if row.get("item",{}).get("id")==item["id"]:lot_id=str(row["id"]);break
		if check(not lot_id.is_empty(),"actual item in escrow") and settle(game.auction_bid(lot_id,1000)):
			var terms:Dictionary=Auction.lot_terms(game,game.player,lot_id)
			check(terms.get("bid_credit",0)==1000 and terms.get("can_bid",false) and not terms.get("can_buy",true),"actual affordability with escrow credit")
			ui._go("auction");ui.auction_ui.section="buy";ui.auction_ui.query=str(seller["nick"]);ui.auction_ui.affordability_filter=2;ui.auction_ui.sort_mode=5;ui._render_center();await frames(3)
			check(labels(ui.center).contains("Минимум к списанию сейчас: "+ui._fmt(int(terms["bid_min"])-int(terms["bid_credit"]))) and (labels(ui.center).contains("Доплат") or labels(ui.center).contains("доплата")),"native market quote labels reflect actual net debit")
			var facts=ui.auction_ui._observations_text(str(item["id"]))
			var obs:Dictionary=game.market_observation(str(item["id"]))
			check(obs.get("ok",false) and str(obs.get("comparison_kind",""))=="weapon_archer" and facts.contains(str(obs.get("comparison_label",""))),"historical comparison exposes canonical weapon specialization")
	ui._go("boss");await frames(3)
	var boss:Dictionary=game.boss_status();var key:String="min_level" if boss.get("active",false) else "next_min_level"
	check(int(boss.get(key,0))>0 and labels(ui.center).contains("Герой ур. %d+"%int(boss[key])),"world boss actual current/next entry gate")

# Returns genuine state prepared by actual TeamArena creation and its own
# canonical slot preview; isolated membership/approval fixture, not a fake
# played match and not saved. Domain tests independently check RSVP settlement.
func awaitable_team()->bool:
	if not settle(game.team_arena_create(2,"QA постоянная пара")):return false
	var member:Dictionary=game.npcs[20];ready(member)
	member["schedule"]={"windows":[{"start":1080.0,"duration":180.0}],"week_mask":127}
	member["time_profile"]={"version":1,"free_time":0.6,"flexibility":0.4,"work_kind":"evening","work_start_min":1080,"work_duration_min":60,"work_week_mask":127,"sleep_minutes":420}
	var data:Dictionary=Arena.ensure_data(game)
	var team:Dictionary=Arena._team_of(data,2,"player")
	if not check(not team.is_empty() and Arena._team_of(data,2,str(member["id"])).is_empty(),"actual permanent team and free member"):return false
	Arena._add(game,data,team,member)
	var preview:Dictionary=Arena.schedule_preview(game,game.player,2,18,21)
	if not check(bool(preview.get("ok",false)),"canonical work-subtracted window"):return false
	var proposal:Dictionary=preview["proposal"].duplicate(true)
	for slot in proposal.get("slots",[]):check(posmod(int(slot),48)>=38,"actual slots omit work 18:00–19:00")
	proposal["approved_by"]=team["members"].duplicate();proposal["approved"]=true;team["schedule"]=proposal
	return check(not game.team_arena_state(2).get("attendance_windows",[]).is_empty(),"genuine attendance window exists")

func _run()->void:
	Engine.max_fps=60
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):output_path=arg.trim_prefix("--out=")
		if arg.begins_with("--source-sha="):source_sha=arg.trim_prefix("--source-sha=")
		if arg.begins_with("--wing-out="):wing_out=arg.trim_prefix("--wing-out=")
	var xdg:String=OS.get_environment("XDG_DATA_HOME").simplify_path()
	var expected:String=OS.get_environment("RUBEZH_UI_QA_XDG").simplify_path()
	var user_root:String=ProjectSettings.globalize_path("user://").simplify_path()
	if not check(expected.is_absolute_path() and expected==xdg and user_root.begins_with(expected.trim_suffix("/")+"/") and output_path.is_absolute_path(),"explicit isolated XDG and absolute output path"):finish();return
	if not check(DisplayServer.get_name()!="headless" and DirAccess.make_dir_recursive_absolute(output_path)==OK,"actual native renderer and output directory"):finish();return
	game=root.get_node("Game")
	if not check(game.player.is_empty() and not FileAccess.file_exists(game.save_path) and root.get_node_or_null("CoopSession")==null,"fresh standalone QA save namespace"):finish();return
	game.save_enabled=false;game.activity_worker_count=1;game.set_process(false)
	root.borderless=true;root.size=Vector2i(1920,1080);root.position=Vector2i.ZERO
	if not check(change_scene_to_file("res://scenes/main.tscn")==OK,"actual Main scene"):finish();return
	await frames(5);ui=current_scene
	if not check(is_instance_valid(ui),"actual native UI mounted") or not actual_fixture():finish();return
	await frames(5)
	all_art_variants()
	for size in [Vector2i(1920,1080),Vector2i(1600,900)]:await inventory_journey(size)
	root.size=Vector2i(1920,1080);await frames(5)
	await social_calendar_market_boss()
	if not wing_out.is_empty():
		if check(wing_out.is_absolute_path() and DirAccess.make_dir_recursive_absolute(wing_out)==OK and ResourceLoader.exists("res://tests/beta7_berserker_wing_capture.gd"),"optional shared native wing helper"):
			var Wing=load("res://tests/beta7_berserker_wing_capture.gd")
			root.size=Vector2i(1920,1080);await frames(5)
			check(await Wing.verify(self,ui,game,wing_out),"actual shared wing native proof")
	check(png_count==2 and not FileAccess.file_exists(game.save_path),"both current inventory frames, no fixture save written")
	finish()
