extends RefCounted
## Runs at the end of the existing live 30x30/PvE acceptance process only.
## Exercise four real original cohort members in its isolated disposable world;
## two public profile captures are raw viewport frames. Fixture resources and
## credentials of progression below are intentional and are NOT actual play.
const Economy=preload("res://scripts/economy.gd")
const Art=preload("res://scripts/art.gd")
const Outfit=preload("res://scripts/earned_outfit_art.gd")
const Enchant=preload("res://scripts/weapon_upgrade_visual.gd")
const Glow=preload("res://scripts/weapon_glow.gd")

static func _equip_fixture(a:Dictionary,rng:RandomNumberGenerator,tier:int,rank:int)->bool:
	a["level"]=75
	a["gold"]=1000000000
	if tier==4: a["tower"]=60 # explicit fixture prerequisite, not a league/GS shortcut
	var level:int=40 if tier==3 else 65
	var weights:Array=[0,0,0,100,0,0] if tier==3 else [0,0,0,0,100,0]
	for slot in Economy.VISIBLE_GEAR_SLOTS:
		var item:=Economy.generate_item(level,weights,rng,"Фикстура силуэта QA",slot,str(a.class_id))
		var receipt:="qa:mantle:%s:%d:%s"%[a.id,tier,slot]
		if not Economy.assign_reward_item(a,item,receipt).get("ok",false):return false
		if not Economy.equip(a,str(item.id)).get("ok",false):return false
	var id:String=str(a.equipment.weapon.id)
	for k in range(500):
		if Enchant.level(a)>=rank:break
		if not Economy.upgrade(a,id,rng).get("ok",false):return false
	return Economy.gear_visual_tier(a)==tier and Enchant.level(a)==rank and str(a.equipment.weapon.id)==id

static func run(tree:SceneTree,ui:Control,game:Node,folder:String)->bool:
	if game.save_enabled or game.npcs.size()!=1000 or DisplayServer.get_name()=="headless":return false
	var view:Variant=ui.get("active_battle")
	if is_instance_valid(view):view.skip()
	game.set_speed(0)
	ui.call("_go","city")
	await tree.process_frame
	var used:Dictionary={}
	for cls in ["archer","berserker"]:
		for tier in [3,4]:
			var a:Dictionary={}
			for candidate in game.npcs:
				if candidate.get("class_id")!=cls or used.has(candidate.id):continue
				if Economy.gear_visual_tier(candidate)>1:continue
				a=candidate;break
			if a.is_empty():return false
			used[a.id]=true
			var rank:int=10 if tier==4 else 0
			if not _equip_fixture(a,game.rng,tier,rank):return false
			for pose in ["idle","attack"]:
				var name:String=Art.hero_asset_key(a,tier)+("_attack" if pose=="attack" else "")
				var key:String=Outfit.asset_key(name)
				if key.is_empty() or Art._asset(key)==null:return false
				var layout:Dictionary=Art.hero_render_layout(a,144,int(a.avatar),pose)
				var fitted:Texture2D=Art.sprite_pose(a,pose,144,int(a.avatar))
				var mask:Texture2D=Art.weapon_mask(a,144,int(a.avatar),pose)
				if layout.is_empty() or layout.clips or fitted==null or mask==null or fitted.get_size()!=mask.get_size():return false
				# Check actual visible cloth outside the original hero's source
				# rectangle when applicable (not merely the presence of a resource).
				var merged:Image=fitted.get_image()
				var original:Image=Art._asset(name).get_image()
				if merged.is_compressed():merged.decompress()
				if original.is_compressed():original.decompress()
				original=original.get_region(layout.crop);original.resize(layout.wh.x,layout.wh.y,Image.INTERPOLATE_LANCZOS)
				var extra:int=0
				for y in range(merged.get_height()):
					for x in range(merged.get_width()):
						if merged.get_pixel(x,y).a<.45:continue
						var q:=Vector2i(x,y)-Vector2i(layout.position)
						if q.x<0 or q.y<0 or q.x>=original.get_width() or q.y>=original.get_height() or original.get_pixelv(q).a<.10:extra+=1
				if extra<8:return false
			print("BETA5_OUTFIT_FIXTURE actor=",a.id," class=",cls," tier=",tier," weapon_id=",a.equipment.weapon.id," +",rank," name=",Art.outfit_caption(a))
			if not ((cls=="archer" and tier==3) or (cls=="berserker" and tier==4)):continue
			ui.call("_profile",str(a.id))
			await tree.process_frame
			await tree.process_frame
			var preview:TextureRect
			for n in ui.find_children("*","TextureRect",true,false):
				var rect:=n as TextureRect
				if rect!=null and rect.has_meta("hero_preview_nominal") and rect.is_visible_in_tree() and rect.texture==Glow.hero(a,520,int(a.avatar)):preview=rect;break
			if not is_instance_valid(preview) or str(ui.get("selected_profile"))!=str(a.id):return false
			await RenderingServer.frame_post_draw
			var frame:Image=tree.root.get_texture().get_image()
			var path:=folder.path_join("beta5-%s-tier%d-plus%d.png"%[cls,tier,rank])
			if frame==null or frame.get_size()!=Vector2i(1920,1080) or frame.save_png(path)!=OK:return false
			print("BETA5_OUTFIT_NATIVE_FRAME path=",path," class=",cls," tier=",tier," +",rank)
	return not game.save_enabled
