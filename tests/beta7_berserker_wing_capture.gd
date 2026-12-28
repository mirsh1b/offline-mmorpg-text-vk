extends RefCounted
## This is an actual native capture of the one corrected class, mounted
## through the existing earned outfit API on a real QA resident. No full
## mass/gear suite or composited screenshot; no production save.
const Previous=preload("res://tests/beta6_earned_outfit_capture.gd")
const Economy=preload("res://scripts/economy.gd")
const Art=preload("res://scripts/art.gd")
const Enchant=preload("res://scripts/weapon_upgrade_visual.gd")
const Glow=preload("res://scripts/weapon_glow.gd")
const Authority=preload("res://tests/beta6_weapon_visual_authority.gd")

static func _variant(a:Dictionary,expected:String)->bool:
	var name:String=Art.hero_asset_key(a,4)
	return name=="hero_berserker_prestige_2" and Art._gear_wing_variant(a,name)==expected and Art._gear_wing_variant(a,name+"_attack")==expected and Art._asset(expected)!=null and not Art.cosmetic_layers(a,144).has("wing") and not Art.cosmetic_layers(a,144).has("weapon_skin")

static func verify(tree:SceneTree,ui:Control,game:Node,folder:String)->bool:
	if game.save_enabled or game.npcs.size()!=1000 or DisplayServer.get_name()=="headless" or tree.root.size!=Vector2i(1920,1080):return false
	game.set_speed(0)
	var a:Dictionary=Previous._candidate(game,"berserker",{})
	if a.is_empty():return false
	var rng:=RandomNumberGenerator.new();rng.seed=57385042
	if not Previous._equip_fixture(a,rng,4,8) or not Authority.verify(a) or Enchant.level(a)!=8 or not _variant(a,"b7_berserker_wing_steel"):return false
	if not Previous._pose(a,4,"idle") or not Previous._pose(a,4,"attack"):return false
	var blade:String=str(a.equipment.weapon.id)
	if not Previous._upgrade_to(a,blade,9,rng,true) or Enchant.level(a)!=9 or not _variant(a,"b7_berserker_wing_crimson"):return false
	if not Previous._upgrade_to(a,blade,10,rng,true) or Enchant.level(a)!=10 or not _variant(a,"b7_berserker_wing_crimson") or not Authority.verify(a):return false
	if not Previous._pose(a,4,"idle") or not Previous._pose(a,4,"attack"):return false
	# Actual earned wardrobe still overrides the gear pair at tier4;
	# generic weapon skin never adds a second physical blade.
	var name:String=Art.hero_asset_key(a,4);var prior_tower:int=int(a.get("tower",0))
	a["tower"]=100
	if not Economy.equip_cosmetic(a,"wing","wing_tower").get("ok",false) or not Economy.equip_cosmetic(a,"weapon_skin","weapon_tower").get("ok",false):return false
	var layers:Dictionary=Art.cosmetic_layers(a,144)
	if not layers.has("wing") or layers.has("weapon_skin") or not Art._gear_wing_variant(a,name).is_empty() or Enchant.level(a)!=10:return false
	if not Economy.equip_cosmetic(a,"wing","wing_none").get("ok",false) or not Economy.equip_cosmetic(a,"weapon_skin","weapon_skin_none").get("ok",false):return false
	a["tower"]=prior_tower
	if Economy.gear_visual_tier(a)!=4 or not _variant(a,"b7_berserker_wing_crimson"):return false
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
	var path:String=folder.path_join("beta7-berserker-tier4-plus10.png")
	if frame==null or frame.get_size()!=Vector2i(1920,1080) or frame.save_png(path)!=OK:return false
	print("BETA7_BERSERKER_WING passed=true actor=",a.id," actual_tier=",Economy.gear_visual_tier(a)," actual_weapon=",blade," rank=",Enchant.level(a)," steel8=true crimson9_10=true idle_attack_ground_mask=true one_pair=true real_wardrobe_precedence=true generic_weapon_extra=false native=",path)
	return true
