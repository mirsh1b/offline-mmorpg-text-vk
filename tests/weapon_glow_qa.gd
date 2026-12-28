extends SceneTree
## Actual Economy upgrade and real Game save, canonical Combat summaries and
## weapon-only texture; no power mutations from the effect itself.
const Art=preload("res://scripts/art.gd")
const Economy=preload("res://scripts/economy.gd")
const Combat=preload("res://scripts/combat.gd")
const Visual=preload("res://scripts/weapon_upgrade_visual.gd")
const Glow=preload("res://scripts/weapon_glow.gd")
const View=preload("res://scripts/battle_view.gd")
var checks:=0
var failures:=0
func _initialize()->void:_run.call_deferred()
func check(ok:bool,msg:String)->void:
	checks+=1
	if not ok:failures+=1;push_error("FAIL "+msg)
func _upgrade_to(a:Dictionary,n:int,rng:RandomNumberGenerator)->bool:
	var id:String=str(a["equipment"]["weapon"]["id"])
	for i in range(500):
		if Visual.level(a)==n:return true
		if Visual.level(a)>n or not Economy.upgrade(a,id,rng).get("ok",false):return false
	return false
func _run()->void:
	var game:Node=root.get_node("Game");game.set_process(false);game.save_enabled=false
	game.save_path="user://weapon_glow_qa_%d.save"%OS.get_process_id()
	check(game.create_character("QA",0,"warrior","QA заточка","f2p",82311).get("ok",false),"actual world")
	game.set_speed(0)
	var p:Dictionary=game.player
	p["gold"]=1000000000 # bounded explicit QA fixture resources, not gameplay claim
	var snapshots:Dictionary={};var images:Array[Image]=[];var small_images:Array[Image]=[];var tiny_images:Array[Image]=[]
	var checkpoints:Array[int]=[0,3,4,5,6,7,8,9,10]
	for n in range(11):
		check(_upgrade_to(p,n,game.rng),"actual upgrade +%d"%n)
		check(Visual.level(p)==n,"authoritative level +%d"%n)
		p["weapon_upgrade"]=10-n
		check(Visual.level(p)==n,"live item wins over supplied snapshot +%d"%n)
		p.erase("weapon_upgrade")
		var st:=Combat.stats(p);var gs:=Economy.gear_score(p);var pw:=Combat.power(p);var exact:=p.duplicate(true)
		var original:Texture2D=Art.normalized_hero(p,144,0);var mask:Texture2D=Art.weapon_mask(p,144,0)
		var t:Texture2D=Glow.hero(p,144,0)
		check(mask!=null and t!=null,"exact test hero has weapon mask +%d"%n)
		check(Glow.hero(p,144,0)==t,"deterministic cache +%d"%n)
		check(Combat.stats(p)==st and Economy.gear_score(p)==gs and Combat.power(p)==pw and p==exact,"visual has no stat or item mutation +%d"%n)
		check((t==original)==(n<4),"no glow below +4; exact glow afterward +%d"%n)
		if n>=4 and mask!=null:
			var canonical:=mask.get_image().get_used_rect().grow(ceilf(float(Visual.style(n).radius))*2+2)
			var a:=original.get_image();var b:=t.get_image();var changed:=0;var outside:=0
			if a.is_compressed():a.decompress()
			if b.is_compressed():b.decompress()
			a.convert(Image.FORMAT_RGBA8);b.convert(Image.FORMAT_RGBA8)
			for y in 144:
				for x in 144:
					if a.get_pixel(x,y)!=b.get_pixel(x,y):
						changed+=1
						if not canonical.has_point(Vector2i(x,y)):outside+=1
			print("PIXELS +",n," local=",changed," outside=",outside)
			check(changed>0 and outside==0,"emission confined to exact local weapon halo +%d"%n)
		if n in checkpoints:
			images.append(Glow.hero(p,420,0).get_image());small_images.append(Glow.hero(p,144,0).get_image());tiny_images.append(Glow.hero(p,96,0).get_image());snapshots[n]=p["equipment"]["weapon"].duplicate(true)
			check(Glow.hero(p,96,0).get_size()==Vector2(96,96),"true mass-resolution glow +%d"%n)
			print("GLOW +",n," GS=",gs," power=",pw," tier=",Economy.gear_visual_tier(p)," color=",Visual.style(n).color," strength=",Visual.style(n).intensity)
	var bag:=p.duplicate(true);bag["inventory"].append(bag["equipment"]["weapon"]);bag["equipment"].erase("weapon")
	check(Visual.level(bag)==0 and Glow.hero(bag,144,0)==Art.normalized_hero(bag,144,0),"upgraded weapon in bag does not emit")
	check(Visual.level({"class_id":"warrior"})==0,"old combat snapshot +0")
	check(float(Visual.style(3).intensity)==0 and float(Visual.style(4).intensity)<float(Visual.style(8).intensity) and Visual.style(8).color.b>Visual.style(8).color.r and Visual.style(10).color.r>Visual.style(10).color.b,"palette thresholds silver-blue-deep-blue-top red")
	# Actual persistent NPC with a different equipped rank; same save identity.
	var npc:Dictionary=game.npcs[0];npc["gold"]=1000000000
	check(_upgrade_to(npc,7,game.rng),"NPC actual upgrade +7")
	var npc_id:=str(npc["id"]);var before_player:Dictionary=p["equipment"]["weapon"].duplicate(true);var before_npc:Dictionary=npc["equipment"]["weapon"].duplicate(true)
	game.save_enabled=true;check(game.save_game(),"actual save")
	check(game.load_game(false),"actual reload")
	p=game.player;npc=game.get_actor(npc_id)
	check(p["equipment"]["weapon"]==before_player and npc["equipment"]["weapon"]==before_npc and Visual.level(p)==10 and Visual.level(npc)==7,"exact saved item identities and rank restored")
	var rng:=RandomNumberGenerator.new();rng.seed=57103
	var duel:=Combat.fight(p,npc,rng,true)
	check(int(duel["a"].get("weapon_upgrade",0))==10 and int(duel["b"].get("weapon_upgrade",0))==7,"real frozen duel includes equipped ranks")
	var view:=View.new();root.add_child(view);await process_frame;view.play(duel)
	var sprite:Sprite2D=view.team_view.bodies[0].get_node("BaseSprite");var overlay:=sprite.get_node_or_null("RealWeaponGlow") as Sprite2D
	check(overlay!=null and overlay.visible and overlay.get_meta("weapon_upgrade")==10,"actual duel weapon-only shader attached")
	view.skip();overlay=sprite.get_node_or_null("RealWeaponGlow") as Sprite2D;check(overlay!=null and overlay.visible,"idle restored after skip")
	var left:Array=[];var right:Array=[]
	for i in 30:
		left.append(game.npcs[i+10]);right.append(game.npcs[i+40])
	left[0]=p;right[0]=npc
	var mass:=Combat.team_fight(left,right,rng,true)
	check(mass.get("mass_mode",false) and mass["initial_units"].size()==60,"real 30x30 snapshot")
	var exact_ranks:=0
	for row in mass["initial_units"]:
		if row["id"]==p["id"]:check(int(row.get("weapon_upgrade",0))==10,"mass real player +10");exact_ranks+=1
		elif row["id"]==npc_id:check(int(row.get("weapon_upgrade",0))==7,"mass real NPC +7");exact_ranks+=1
	check(exact_ranks==2,"both actual upgraded mass actors present")
	var started:=Time.get_ticks_msec();view.play(mass);view.skip();print("MASS VISUAL 60 actors build/skip ms=",Time.get_ticks_msec()-started)
	var glowing:=0
	for id in view.team_view.bodies:
		var sp:Sprite2D=view.team_view.bodies[id].get_node("BaseSprite")
		var layer:Sprite2D=sp.get_node_or_null("RealWeaponGlow")
		if layer!=null and layer.visible:
			glowing+=1;check(not layer.material.get_shader_parameter("pulse_enabled"),"mass disables pulse")
	check(glowing>=1 and glowing<=2,"only real upgraded characters with exact existing mask emit in mass")
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--atlas="):
			var atlas:=Image.create(420*images.size(),420+144+96+30,false,Image.FORMAT_RGBA8);atlas.fill(Color("#171e2e"))
			for i in images.size():
				atlas.blend_rect(images[i],Rect2i(Vector2i.ZERO,images[i].get_size()),Vector2i(i*420,0))
				atlas.blend_rect(small_images[i],Rect2i(Vector2i.ZERO,small_images[i].get_size()),Vector2i(i*420+138,435))
				atlas.blend_rect(tiny_images[i],Rect2i(Vector2i.ZERO,tiny_images[i].get_size()),Vector2i(i*420+162,589))
			check(atlas.save_png(arg.trim_prefix("--atlas="))==OK,"actual Godot hero texture comparison atlas")
	view.queue_free();game.save_enabled=false
	print("WEAPON GLOW QA checks=",checks," failures=",failures)
	quit(0 if failures==0 else 1)
