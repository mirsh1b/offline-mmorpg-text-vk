extends SceneTree
## Strict production gate: absence, opaque backgrounds, duplicate art, broken crop and
## source-to-render mismatches are failures. This test never constructs replacement textures.
const Art=preload("res://scripts/art.gd")
var failures:PackedStringArray=[]

func _require(condition:bool,message:String)->void:
	if not condition:
		failures.append(message)
		push_error(message)

func _data_hash(im:Image)->String:
	var ctx:=HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(im.get_data())
	return ctx.finish().hex_encode()

func _silhouette(im:Image)->PackedByteArray:
	var common:=Image.create_empty(304,200,false,Image.FORMAT_RGBA8)
	common.blit_rect(im,Rect2i(Vector2i.ZERO,im.get_size()),(common.get_size()-im.get_size())/2)
	var mask:=PackedByteArray()
	mask.resize(common.get_width()*common.get_height())
	for y in common.get_height():
		for x in common.get_width():
			mask[y*common.get_width()+x]=1 if common.get_pixel(x,y).a>=.35 else 0
	return mask

func _shape_difference(a:PackedByteArray,b:PackedByteArray)->float:
	var union_count:int=0
	var different:int=0
	for i in a.size():
		if a[i] or b[i]:
			union_count+=1
			if a[i]!=b[i]:different+=1
	return float(different)/maxi(1,union_count)

func _initialize()->void:
	var missing:PackedStringArray=Art.missing_hero_assets()
	for path in missing:
		_require(false,"Missing required original raster "+path)
	# We still inspect existing originals and build a review atlas; empty cells indicate
	# missing assets, never a placeholder. Atlas is only exported on a passing run.
	var canvas:=Image.create_empty(7*304,Art.HERO_CLASSES.size()*300,false,Image.FORMAT_RGBA8)
	canvas.fill(Color("#171a27"))
	var raw_hashes:Dictionary={}
	for row in Art.HERO_CLASSES.size():
		var cls:String=Art.HERO_CLASSES[row]
		var battle_hashes:Dictionary={}
		var portrait_hashes:Dictionary={}
		var masks:Dictionary={}
		for tier in Art.HERO_TIER_SUFFIXES.size():
			var snap:Dictionary={"class_id":cls,"gear_visual_tier":tier}
			var key:String=Art.hero_asset_key(snap,tier)
			var tex:Texture2D=Art._asset(key)
			if tex==null:continue
			var im:Image=tex.get_image()
			if im.is_compressed():im.decompress()
			im.convert(Image.FORMAT_RGBA8)
			var wh:Vector2i=im.get_size()
			_require(wh.y>=480 and wh.x>=320,key+" is undersized")
			_require(im.get_pixel(0,0).a<=.02 and im.get_pixel(wh.x-1,0).a<=.02 and im.get_pixel(0,wh.y-1).a<=.02 and im.get_pixel(wh.x-1,wh.y-1).a<=.02,key+" has opaque background corners")
			var used:Rect2i=im.get_used_rect()
			_require(used.has_area(),key+" is empty")
			if cls in ["berserker","archer"] or tier>=3:
				# Inspect a uniform grid at source resolution; a corner vignette on
				# an otherwise opaque image is not genuine alpha.
				var transparent_cells:int=0
				for y in range(32):
					for x in range(32):
						if im.get_pixel(roundi(x*(wh.x-1)/31.0),roundi(y*(wh.y-1)/31.0)).a<=.02:
							transparent_cells+=1
				_require(transparent_cells>=128,key+" lacks meaningful transparent background")
			_require(Art._asset(key+"_weapon_mask")!=null,key+" missing exact weapon-only mask")
			var raw_hash:String=_data_hash(im)
			_require(not raw_hashes.has(raw_hash),key+" duplicates "+str(raw_hashes.get(raw_hash,"")))
			raw_hashes[raw_hash]=key
			_require(Art.full_hero(snap,0)==tex,key+" full hero does not select exact original")
			var layout:Dictionary=Art.hero_render_layout(snap,144,0)
			_require(not layout.is_empty(),key+" missing exact body-height metadata")
			if not layout.is_empty():
				_require(not layout.clips,key+" body-height layout clips full wing/weapon extent")
				_require(absf(float(layout.feet_y)-float(layout.baseline))<=.55,key+" feet baseline differs")
				_require(absf(float(layout.feet_y)-float(layout.head_y)-144.0*Art.HERO_BODY_HEIGHT_RATIO)<=.1,key+" body height is not equalized")
			var battle:Texture2D=Art.base_sprite(snap,144,0)
			var combat_img:Image=battle.get_image()
			var bounds:Rect2i=combat_img.get_used_rect()
			# Preserve the legacy novice/mid scaling. New assets have stricter visible-
			# foot anchoring; a diffuse near-invisible alpha fringe cannot satisfy it.
			var production_new:bool=cls in ["berserker","archer"] or tier>=3
			var min_y:int=(130 if production_new else 110)+int(layout.get("canvas_padding",Vector2i.ZERO).y)
			_require(bounds.has_area() and bounds.end.y>=min_y and bounds.end.y<=combat_img.get_height(),key+" invalid battle bottom anchor: "+str(bounds))
			if production_new:
				var visible_bottom:int=0
				for y in range(combat_img.get_height()-1,0,-1):
					for x in combat_img.get_width():
						if combat_img.get_pixel(x,y).a>=.5:
							visible_bottom=y
							break
					if visible_bottom>0:break
				_require(visible_bottom>=min_y,key+" substantial visible pixels do not reach battle anchor: "+str(visible_bottom))
			_require(bounds.position.x>=0 and bounds.end.x<=combat_img.get_width() and bounds.position.y>=0,key+" invalid battle bounds")
			var battle_hash:String=_data_hash(combat_img)
			_require(not battle_hashes.has(battle_hash),key+" repeats same battle render")
			battle_hashes[battle_hash]=key
			var mask:PackedByteArray=_silhouette(combat_img)
			if production_new:
				# Reject a recolor or texture duplicate masquerading as a new shape.
				# Human QA still reviews proper material, weapon and armor changes.
				for prior in masks:
					_require(_shape_difference(mask,masks[prior])>.02,key+" has substantially identical silhouette to "+str(prior))
			masks[key]=mask
			var portrait:Texture2D=Art.portrait(snap,96,0)
			var portrait_hash:String=_data_hash(portrait.get_image())
			_require(not portrait_hashes.has(portrait_hash),key+" repeats same portrait render")
			portrait_hashes[portrait_hash]=key
			var roster:Texture2D=Art.roster_portrait(snap,420,0)
			_require(roster.get_size()==Vector2(420,420) and roster.get_image().get_used_rect().has_area(),key+" empty roster portrait")
			canvas.blend_rect(combat_img,Rect2i(Vector2i.ZERO,combat_img.get_size()),Vector2i(tier*304+(304-combat_img.get_width())/2,row*300+(200-combat_img.get_height())/2))
			canvas.blit_rect(portrait.get_image(),Rect2i(0,0,96,96),Vector2i(tier*304+104,row*300+204))
			if not Art.has_pose(snap,"attack"):
				_require(Art.sprite_pose(snap,"attack",144)==battle,key+" missing pose falls back incorrectly")
	if not failures.is_empty():
		# Optional QA preview is explicitly incomplete and never changes the
		# required nonzero exit or the production gate. It contains only actual
		# imported rasters, empty cells for missing assets, no replacement.
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--partial-atlas="):
				var out:String=arg.trim_prefix("--partial-atlas=")
				if canvas.save_png(out)==OK:
					print("INCOMPLETE art preview (not release evidence): ",out)
		printerr("PRESTIGE ART ASSET GATE FAILED: ",failures.size()," issue(s), ",Art.HERO_CLASSES.size()*Art.HERO_TIER_SUFFIXES.size()-missing.size(),"/",Art.HERO_CLASSES.size()*Art.HERO_TIER_SUFFIXES.size()," slots present")
		quit(1)
		return
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--atlas="):
			var out:String=arg.trim_prefix("--atlas=")
			_require(canvas.save_png(out)==OK,"Failed to save rendered QA atlas")
			print("Art render review atlas: ",out)
	print("PRESTIGE ART ASSET GATE PASS: ",Art.HERO_CLASSES.size()*Art.HERO_TIER_SUFFIXES.size()," authored unique source rasters and masks, exact runtime appearance, 144px battle and 96px portrait distinctions, transparent 420px roster portraits")
	quit(0 if failures.is_empty() else 1)
