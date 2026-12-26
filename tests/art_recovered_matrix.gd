extends SceneTree
## Runtime, not source mock-up: 35 idle figures and all 14 exact new-class
## attacks, same actual body/weapon-mask geometry at mass and gallery sizes.
## Optional --out=<absolute_dir> exports each real engine sprite for review.
const Art=preload("res://scripts/art.gd")
const Glow=preload("res://scripts/weapon_glow.gd")
var checks:int=0
var failures:PackedStringArray=[]
func check(ok:bool,msg:String)->void:
	checks+=1
	if not ok:failures.append(msg);push_error(msg)
func _initialize()->void:
	var out:String=""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):out=arg.trim_prefix("--out=")
	if not out.is_empty():check(DirAccess.make_dir_recursive_absolute(out)==OK,"review folder")
	var raw_hashes:Dictionary={}
	var idle_count:int=0
	var attack_count:int=0
	for cls in Art.HERO_CLASSES:
		for tier in 7:
			var actor:Dictionary={"class_id":cls,"gear_visual_tier":tier}
			var k:String=Art.hero_asset_key(actor,tier)
			var poses:PackedStringArray=["idle"]
			if cls in ["berserker","archer"]:poses.append("attack")
			for pose in poses:
				var name:String=k+("_attack" if pose=="attack" else "")
				var source:Texture2D=Art._asset(name)
				var raw_mask:Texture2D=Art._asset(name+"_weapon_mask")
				check(source!=null and raw_mask!=null,name+" exact source and mask")
				if source==null or raw_mask==null:continue
				var src:Image=source.get_image()
				var h:=HashingContext.new();h.start(HashingContext.HASH_SHA256);h.update(src.get_data());var digest:String=h.finish().hex_encode()
				check(not raw_hashes.has(digest),name+" unique raw hash");raw_hashes[digest]=name
				check(Art.weapon_mask_source(actor,0,pose)==raw_mask,name+" exact weapon mask selection")
				if pose=="attack":check(Art.has_pose(actor,"attack"),name+" authentic pose");attack_count+=1
				else:idle_count+=1
				for size in [30,144,420,520]:
					var layout:Dictionary=Art.hero_render_layout(actor,size,0,pose)
					check(not layout.is_empty() and not layout.get("clips",true),name+" fully visible at size "+str(size))
					if layout.is_empty():continue
					var actual:Texture2D=Art.sprite_pose(actor,pose,size,0) if pose=="attack" else Art.base_sprite(actor,size,0)
					var mask:Texture2D=Art.weapon_mask(actor,size,0,pose)
					var shape:Vector2i=layout.canvas_size
					check(actual.get_size()==Vector2(shape) and mask!=null and mask.get_size()==actual.get_size(),name+" same actual body/mask canvas")
					check(shape==Vector2i(size,size)+layout.canvas_padding*2 and absf(float(layout.feet_y)-float(shape.y)*.5-(float(layout.nominal_baseline)-float(size)*.5))<=.55,name+" symmetric world baseline")
					check(absf(float(layout.reference_height)*float(layout.scale)-float(size)*Art.HERO_BODY_HEIGHT_RATIO)<=.1,name+" physical anatomy scale")
					if pose=="attack" or cls in ["archer","berserker"]:check(absf(float(layout.body_x_canvas)-float(shape.x)*.5)<=.55,name+" centered real body")
					if mask!=null:check(mask.get_image().get_used_rect().has_area(),name+" nonempty fitted weapon mask")
					if not out.is_empty() and size in [30,144,420]:check(actual.get_image().save_png(out.path_join("%s_%d.png"%[name,size]))==OK,name+" actual engine export")
			if cls in ["berserker","archer"] and tier>=5:
				var decor:Dictionary=actor.duplicate(true);decor["cosmetic_visuals"]={"wing":{"style":"astral","id":"qa_snapshot"}};decor["weapon_upgrade"]=8
				var merged:Texture2D=Art.sprite(decor,144,0);var base:Texture2D=Art.base_sprite(actor,144,0)
				check(merged.get_size()==base.get_size(),k+" cosmetic does not shrink or clip wide body")
				check(Glow.hero(decor,144,0).get_size()==base.get_size(),k+" weapon glow stays aligned on wide composite")
	check(idle_count==35 and attack_count==14 and raw_hashes.size()==49,"all 35 idle and 14 attack slots, no duplicate raw art")
	print("RECOVERED ART MATRIX: idle=",idle_count," attack=",attack_count," unique=",raw_hashes.size()," checks=",checks," failures=",failures.size())
	quit(0 if failures.is_empty() else 1)
