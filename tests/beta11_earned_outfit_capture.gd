extends RefCounted
## Extension of the single existing graphical 30x30/PvE journey. QA-only
## actual equipment/reward APIs, actual persistent actors from its isolated
## world, never a production save or natural progression claim.
const Economy=preload("res://scripts/economy.gd")
const Art=preload("res://scripts/art.gd")
const Outfit=preload("res://scripts/earned_outfit_art.gd")
const Enchant=preload("res://scripts/weapon_upgrade_visual.gd")
const Glow=preload("res://scripts/weapon_glow.gd")
const Grounded=preload("res://scripts/grounded_actor_visual.gd")
const Authority=preload("res://tests/beta6_weapon_visual_authority.gd")
const WornSlotProof=preload("res://scripts/worn_slot_appearance.gd")
const WardrobeWing=preload("res://scripts/wardrobe_wing_layout.gd")

static func _upgrade_to(a:Dictionary,id:String,rank:int,rng:RandomNumberGenerator,check_crimson:bool=false)->bool:
	for k in range(500):
		var current:Dictionary=Economy.find_item(a,id)
		if current.is_empty():return false
		if int(current.get("upgrade",0))>=rank:return int(current.get("upgrade",0))==rank
		if check_crimson and int(current.get("upgrade",0)) in [8,9]:
			var name:String=Art.hero_asset_key(a,4)
			var actual_rank:int=int(current.get("upgrade",0))
			var expected:String="b7_berserker_wing_steel" if actual_rank==8 else "b7_berserker_wing_crimson"
			if Enchant.level(a)!=actual_rank or Art._gear_wing_variant(a,name)!=expected:return false
		if not Economy.upgrade(a,id,rng).get("ok",false):return false
	return false

static func _equip_fixture(a:Dictionary,rng:RandomNumberGenerator,tier:int,rank:int)->bool:
	a["level"]=90 if tier==5 else 75
	a["gold"]=1000000000
	for slot in ["wing","aura","weapon_skin","frame"]:
		if not Economy.equip_cosmetic(a,slot,slot+"_none").get("ok",false):return false
	if tier>=4:a["tower"]=100 if tier==5 else 60
	if tier==5:
		for i in range(5):
			a["progress"][str(i)]=4
			a["progress"]["elite_%d"%i]=4
		a["progress"]["heroic_0"]=4
	var level:int=40 if tier==3 else (65 if tier==4 else 80)
	var weights:Array=[0,0,0,100,0,0] if tier==3 else [0,0,0,0,100,0]
	var slots:Array=Economy.VISIBLE_GEAR_SLOTS if tier<5 else Economy.SLOTS.slice(0,6)
	for slot in slots:
		var item:=Economy.generate_item(level,weights,rng,"Фикстура силуэта QA",slot,str(a.class_id))
		var receipt:="qa:beta6-mantle:%s:%d:%s"%[a.id,tier,slot]
		if not Economy.assign_reward_item(a,item,receipt).get("ok",false):return false
		if not Economy.equip(a,str(item.id)).get("ok",false):return false
		if tier==5 and not _upgrade_to(a,str(item.id),5,rng):return false
	var id:String=str(a.equipment.weapon.id)
	if not _upgrade_to(a,id,rank,rng,rank==10 and tier==4 and str(a.class_id)=="berserker"):return false
	return Economy.gear_visual_tier(a)==tier and Enchant.level(a)==rank and str(a.equipment.weapon.id)==id

static func _candidate(game:Node,cls:String,used:Dictionary)->Dictionary:
	for candidate in game.npcs:
		if candidate.get("class_id")!=cls or used.has(candidate.id):continue
		if Economy.gear_visual_tier(candidate)>1:continue
		used[candidate.id]=true
		return candidate
	return {}

static func _extra_pixels(above:Image,base:Image)->int:
	if above==null or base==null or above.get_size()!=base.get_size():return 0
	if above.is_compressed():above.decompress()
	if base.is_compressed():base.decompress()
	var extra:int=0
	for y in range(above.get_height()):
		for x in range(above.get_width()):
			if above.get_pixel(x,y).a>=.45 and base.get_pixel(x,y).a<.10:extra+=1
	return extra

static func _pose(a:Dictionary,tier:int,pose:String)->bool:
	var skin:int=int(a.avatar)
	var name:String=Art.hero_asset_key(a,tier)+("_attack" if pose=="attack" else "")
	var key:String=Outfit.asset_key(name)
	var source:Texture2D=Art._asset(name)
	if key.is_empty() or Art._asset(key)==null or source==null:return false
	var layout:Dictionary=Art.hero_render_layout(a,144,skin,pose)
	var fitted:Texture2D=Art.sprite_pose(a,pose,144,skin)
	var mask:Texture2D=Art.weapon_mask(a,144,skin,pose)
	if layout.is_empty() or layout.clips or fitted==null or mask==null or fitted.get_size()!=mask.get_size():return false
	# Real source body vs real composited body: no placeholder garment.
	var original:Image=source.get_image()
	if original.is_compressed():original.decompress()
	original=original.get_region(layout.crop);original.resize(layout.wh.x,layout.wh.y,Image.INTERPOLATE_LANCZOS)
	var only_body:=Image.create_empty(int(layout.canvas_size.x),int(layout.canvas_size.y),false,Image.FORMAT_RGBA8)
	only_body.blend_rect(original,Rect2i(Vector2i.ZERO,original.get_size()),Vector2i(layout.position))
	var merged:Image=fitted.get_image()
	if _extra_pixels(merged,only_body)<8:return false
	if tier==4:
		var wing:String=Art._gear_wing_variant(a,name)
		if wing.is_empty() or wing!=Outfit.wing_key(name,Enchant.level(a)) or Art._asset(wing)==null:return false
		# Compare against the same authored source and garment but without
		# the earned wing. Its own new visible footprint is separately real.
		var no_wing:Image=Art._fit_generated(source,144,skin,name,"").get_image()
		if _extra_pixels(merged,no_wing)<8:return false
		if Art.cosmetic_layers(a,144).has("wing"):return false
	else:
		if not Art._gear_wing_variant(a,name).is_empty():return false
	var sprite:=Sprite2D.new();sprite.texture=fitted
	Grounded.plant(sprite,a,144,pose,Vector2(70.0,126.0))
	var exact:bool=Grounded.planted_error(sprite)<=.05 and float(sprite.get_meta("foot_alpha",0.0))>=.42
	sprite.free()
	return exact

# The new original wardrobe layer intentionally needs extra transparent
# canvas padding. The historical equal-texture-size condition is replaced by
# a stronger body / blade scale, pixel, shoulder and planted-foot proof.
static func _mask_footprint(tex:Texture2D)->Dictionary:
	if tex==null:return {}
	var image:Image=tex.get_image()
	if image==null or image.is_empty():return {}
	if image.is_compressed():image.decompress()
	image.convert(Image.FORMAT_RGBA8)
	var bounds:Rect2i=image.get_used_rect()
	if not bounds.has_area():return {}
	return {"size":bounds.size,"pixels":image.get_region(bounds).get_data()}

static func _opaque_bounds(image:Image)->Rect2i:
	var low:Vector2i=image.get_size();var high:=Vector2i(-1,-1)
	for y in image.get_height():
		for x in image.get_width():
			if image.get_pixel(x,y).a>=8.0/255.0:
				var p:=Vector2i(x,y);low=low.min(p);high=high.max(p)
	return Rect2i(low,high-low+Vector2i.ONE) if high.x>=0 else Rect2i()

static func _wardrobe_geometry(before:Dictionary,a:Dictionary)->bool:
	var skin:int=int(a.avatar)
	var poses:Array=["idle","attack"] if Art.has_pose(a,"attack",skin) else ["idle"]
	for pose in poses:
		var name:String=Art.hero_asset_key(a,4)+("_attack" if pose=="attack" else "")
		var src:Texture2D=Art._asset(name)
		var prior:Dictionary=Art.hero_render_layout(before,144,skin,pose)
		var layout:Dictionary=Art.hero_render_layout(a,144,skin,pose)
		if src==null or prior.is_empty() or layout.is_empty() or prior.clips or layout.clips:return false
		for k in ["crop","wh","scale","body_h","visible_body_h","reference_height","nominal_baseline"]:
			if prior[k]!=layout[k]:return false
		var old_base:Texture2D=Art.sprite_pose(before,pose,144,skin)
		var current:Texture2D=Art.sprite_pose(a,pose,144,skin)
		var expected:Texture2D=Art._fit_generated(src,144,skin,name,"",WornSlotProof.proof(a),true)
		if old_base==null or current==null or expected==null or old_base.get_size()!=Vector2(prior.canvas_size) or current.get_size()!=Vector2(layout.canvas_size):return false
		# Explicitly render the same source / actual worn armour with no earned
		# wings, so the active base cannot secretly retain a second gear pair.
		if current.get_image().get_data()!=expected.get_image().get_data():return false
		var old_mask:Texture2D=Art.weapon_mask(before,144,skin,pose)
		var new_mask:Texture2D=Art.weapon_mask(a,144,skin,pose)
		if old_mask==null or new_mask==null or old_mask.get_size()!=old_base.get_size() or new_mask.get_size()!=current.get_size():return false
		var blade:Dictionary=_mask_footprint(new_mask)
		if blade.is_empty() or blade!=_mask_footprint(old_mask):return false
		var frame:Dictionary=Art.wardrobe_wing_frame(a,144,skin,pose)
		if frame.is_empty() or frame.style!=str(Economy.cosmetic_visuals(a).wing.style) or frame.source!=name or frame.canvas_size!=layout.canvas_size or not WardrobeWing.SOURCE_POINTS.has(name):return false
		var source_point:Vector2=WardrobeWing.SOURCE_POINTS[name]*src.get_size()
		var expected_anchor:Vector2=Vector2(layout.position)+(source_point-Vector2(layout.crop.position))*float(layout.scale)
		if expected_anchor.distance_to(Vector2(frame.root_canvas))>.001:return false
		var tex:Texture2D=frame.texture;var rect:Rect2i=_opaque_bounds(tex.get_image())
		var start:Vector2=expected_anchor-tex.get_size()*.5+Vector2(rect.position)
		if not rect.has_area() or start.x<-.51 or start.y<-.51 or start.x+rect.size.x>layout.canvas_size.x+.51 or start.y+rect.size.y>layout.canvas_size.y+.51:return false
		for pair in [[before,old_base],[a,current]]:
			var sprite:=Sprite2D.new();sprite.texture=pair[1];Grounded.plant(sprite,pair[0],144,pose,Vector2(70,126))
			var planted:bool=Grounded.planted_error(sprite)<=.05 and float(sprite.get_meta("foot_alpha",0.0))>=.42;sprite.free()
			if not planted:return false
		print("B11_OUTFIT_PRECEDENCE_GEOMETRY pose=",pose," original_body_pixels=true exact_blade_footprint=true unchanged_body_scale=true measured_wardrobe_anchor=true planted=true earned_canvas=",old_base.get_size()," wardrobe_canvas=",current.get_size())
	# Actual composed character must visibly gain precisely its selected
	# wardrobe layer, not just carry an unused cosmetic ID.
	var base:Texture2D=Art.base_sprite(a,144,skin);var rendered:Texture2D=Art.normalized_hero(a,144,skin)
	return base!=null and rendered!=null and _extra_pixels(rendered.get_image(),base.get_image())>8

static func _precedence(a:Dictionary,game:Node,used:Dictionary,evidence:Dictionary={})->bool:
	# Actual saved selection proof is not replaced by a compact cache. QA
	# tower milestone is explicit; the real equipment/wardrobe APIs decide.
	var before:Dictionary=a.duplicate(true)
	var source_name:String=Art.hero_asset_key(a,4)
	var earned:Texture2D=Art.base_sprite(a,144,int(a.avatar))
	var rank:int=Enchant.level(a)
	var earned_key:String=Art._gear_wing_variant(a,source_name)
	if earned_key.is_empty():return false
	a["tower"]=100
	if not Economy.equip_cosmetic(a,"wing","wing_tower").get("ok",false) or not Economy.equip_cosmetic(a,"weapon_skin","weapon_tower").get("ok",false):return false
	var override_data:Dictionary=Economy.cosmetic_visuals(a)
	var no_earned:Texture2D=Art.base_sprite(a,144,int(a.avatar))
	var single:Dictionary=Art.cosmetic_layers(a,144)
	if not Art._gear_wing_variant(a,source_name).is_empty() or no_earned==earned or not single.has("wing") or single.has("weapon_skin"):return false
	if not _wardrobe_geometry(before,a):return false
	if Art.wing_caption(a)!=str(override_data["wing"]["name"]) or Art.weapon_skin_caption(a).is_empty() or Enchant.level(a)!=rank:return false
	# Restore actual default selection, then show that a stale cached
	# selected wing and weapon are not accepted as live authority.
	if not Economy.equip_cosmetic(a,"wing","wing_none").get("ok",false) or not Economy.equip_cosmetic(a,"weapon_skin","weapon_skin_none").get("ok",false):return false
	a["tower"]=before.get("tower",0)
	var stale:Dictionary=a.duplicate(true);stale["cosmetic_visuals"]=override_data
	if Art._gear_wing_variant(stale,source_name)!=earned_key or Art.cosmetic_layers(stale,144).has("wing") or not Art.weapon_skin_caption(stale).is_empty():return false
	# An actual late earned outfit and earned wardrobe wings coexist as
	# data, but the approved immutable gear wings are the sole painted pair.
	var baked:Dictionary=_candidate(game,"warrior",used)
	if baked.is_empty() or not _equip_fixture(baked,game.rng,5,5):return false
	if not Economy.equip_cosmetic(baked,"wing","wing_tower").get("ok",false) or not Economy.equip_cosmetic(baked,"weapon_skin","weapon_tower").get("ok",false):return false
	var visible:Dictionary=Art.cosmetic_layers(baked,144)
	if visible.has("wing") or visible.has("weapon_skin") or Art._cosmetic_visuals(baked).get("wing",{}).get("id")!="wing_tower" or Art._cosmetic_visuals(baked).get("weapon_skin",{}).get("id")!="weapon_tower":return false
	if Art.wing_caption(baked).is_empty() or not Art.wing_caption(baked).contains("Встроенные") or Art.weapon_skin_caption(baked).is_empty():return false
	if Art.normalized_hero(baked,144,int(baked.avatar))!=Art.base_sprite(baked,144,int(baked.avatar)):return false
	var frozen:Dictionary={"class_id":"warrior","gear_visual_tier":5,"weapon_upgrade":5,"cosmetic_visuals":Economy.cosmetic_visuals(baked)}
	if Art.cosmetic_layers(frozen,144).has("wing") or Art.cosmetic_layers(frozen,144).has("weapon_skin"):return false
	evidence["baked_id"]=str(baked.id)
	print("BETA6_OUTFIT_PRECEDENCE true tier4_override=actual tier5_baked_one_pair=actual generic_weapon_extra=false live_cache_override=false")
	return true

static func _capture(tree:SceneTree,ui:Control,actor:Dictionary,folder:String,tier:int,rank:int)->bool:
	ui.call("_profile",str(actor.id))
	await tree.process_frame
	await tree.process_frame
	var preview:TextureRect
	for n in ui.find_children("*","TextureRect",true,false):
		var rect:=n as TextureRect
		if rect!=null and rect.has_meta("hero_preview_nominal") and rect.is_visible_in_tree() and rect.texture==Glow.hero(actor,520,int(actor.avatar)):preview=rect;break
	if not is_instance_valid(preview) or str(ui.get("selected_profile"))!=str(actor.id):return false
	await RenderingServer.frame_post_draw
	var frame:Image=tree.root.get_texture().get_image()
	var path:=folder.path_join("beta6-%s-tier%d-plus%d.png"%[str(actor.class_id),tier,rank])
	if frame==null or frame.get_size()!=Vector2i(1920,1080) or frame.save_png(path)!=OK:return false
	print("BETA6_OUTFIT_NATIVE_FRAME path=",path," class=",actor.class_id," tier=",tier," +",rank)
	return true

static func run(tree:SceneTree,ui:Control,game:Node,folder:String)->bool:
	if game.save_enabled or game.npcs.size()!=1000 or DisplayServer.get_name()=="headless":return false
	var view:Variant=ui.get("active_battle")
	if is_instance_valid(view):view.skip()
	game.set_speed(0)
	ui.call("_go","city")
	await tree.process_frame
	var used:Dictionary={}
	for cls in Art.HERO_CLASSES:
		for tier in [3,4]:
			var a:Dictionary=_candidate(game,cls,used)
			if a.is_empty():return false
			var rank:int=(10 if cls=="berserker" else (7 if cls=="archer" else 0)) if tier==4 else 0
			if not _equip_fixture(a,game.rng,tier,rank) or not Authority.verify(a):
				printerr("BETA6_OUTFIT_FAIL actual fixture/authority ",cls," tier ",tier);return false
			var poses:Array=["idle","attack"] if Art.has_pose(a,"attack",int(a.avatar)) else ["idle"]
			for pose in poses:
				if not _pose(a,tier,pose):
					printerr("BETA6_OUTFIT_FAIL pose ",cls," tier ",tier," ",pose);return false
			print("BETA6_OUTFIT_FIXTURE actor=",a.id," class=",cls," tier=",tier," weapon_id=",a.equipment.weapon.id," +",rank," name=",Art.outfit_caption(a)," wing=",Art.wing_caption(a)," poses=",poses)
			if tier==4:
				if not await _capture(tree,ui,a,folder,tier,rank):return false
				if cls=="archer" and not _precedence(a,game,used):
					printerr("BETA6_OUTFIT_FAIL wardrobe/gear precedence");return false
	return not game.save_enabled
