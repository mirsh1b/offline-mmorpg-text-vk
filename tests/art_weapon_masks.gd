extends SceneTree
# Original visual-only masks: validate exact source dimensions, no visible
# alpha outside the real source, same-fit sprite placement, missing pose fallback.
const Art=preload("res://scripts/art.gd")
func _initialize()->void:
	var tested:int=0
	var missing:int=0
	for cls in Art.HERO_CLASSES:
		for tier in Art.HERO_TIER_SUFFIXES.size():
			var actor:Dictionary={"class_id":cls,"gear_visual_tier":tier}
			var key:String=Art.hero_asset_key(actor,tier)
			var body:Texture2D=Art._asset(key)
			var mask:Texture2D=Art._asset(key+"_weapon_mask")
			if body==null:
				assert(mask==null)
				assert(Art.weapon_mask_source(actor)==null)
				assert(Art.weapon_mask(actor,144,0)==null)
				missing+=1
				continue
			assert(mask!=null,key+" missing weapon mask")
			assert(Art.weapon_mask_source(actor)==mask,key+" raw source mask mismatch")
			assert(mask.get_size()==body.get_size(),key+" source dimension mismatch")
			var mi:Image=mask.get_image()
			var bi:Image=body.get_image()
			if mi.is_compressed():mi.decompress()
			if bi.is_compressed():bi.decompress()
			assert(mi.get_used_rect().has_area())
			for y in range(0,mi.get_height(),5):
				for x in range(0,mi.get_width(),5):
					assert(mi.get_pixel(x,y).a<=bi.get_pixel(x,y).a+.02,key+" source mask alpha outside base")
			var fitted:Texture2D=Art.weapon_mask(actor,144,0)
			var layout:Dictionary=Art.hero_render_layout(actor,144,0)
			assert(fitted!=null and fitted.get_size()==Vector2(layout.canvas_size))
			assert(Art.weapon_mask(actor,144,0)==fitted)
			var f:Image=fitted.get_image()
			var b:Image=Art.base_sprite(actor,144,0).get_image()
			var visible:int=0
			var body_pixels:int=0
			assert(b.get_size()==f.get_size())
			for y in f.get_height():
				for x in f.get_width():
					if b.get_pixel(x,y).a>.2:body_pixels+=1
					if f.get_pixel(x,y).a>.25:
						visible+=1
						assert(b.get_pixel(x,y).a>.12,key+" fitted mask alpha outside base")
			assert(visible>0 and visible<body_pixels*.40,key+" mask is empty or consumes body")
			if not Art.has_pose(actor,"attack"):
				assert(Art.weapon_mask(actor,144,0,"attack")==fitted,key+" missing attack did not fall back to idle mask")
			tested+=1
	print("ART WEAPON MASK PASS: ",tested," existing exact-source masks, ",missing," absent hero slots honestly reported")
	quit(0)
