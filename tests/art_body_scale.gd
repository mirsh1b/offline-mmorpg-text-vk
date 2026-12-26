extends SceneTree
# Body height, not full wings/weapon extent, determines size. All available
# original/candidate classes use authored exact source anchors and a common
# foot baseline. No clipping and no shrinking winged outfits.
const Art=preload("res://scripts/art.gd")
func _initialize()->void:
	var tested:int=0
	var missing:int=0
	for cls in Art.HERO_CLASSES:
		for tier in 7:
			var actor:Dictionary={"class_id":cls,"gear_visual_tier":tier}
			var key:String=Art.hero_asset_key(actor,tier)
			var body:Texture2D=Art._asset(key)
			if body==null:
				assert(Art.hero_body_anchor(actor).is_empty())
				missing+=1
				continue
			var anchor:Dictionary=Art.hero_body_anchor(actor)
			assert(not anchor.is_empty(),key+" source anchor missing")
			assert(anchor.source_size==Vector2i(body.get_size()))
			assert(anchor.feet>anchor.head_top)
			for size in [30,64,96,144,420,520]:
				var layout:Dictionary=Art.hero_render_layout(actor,size,0)
				assert(not layout.is_empty() and not layout.clips,key+" clipped full source at "+str(size))
				assert(layout.position.x>=0 and layout.position.y>=0)
				var canvas:Vector2i=layout.canvas_size
				assert(layout.position.x+layout.wh.x<=canvas.x and layout.position.y+layout.wh.y<=canvas.y)
				assert(canvas==Vector2i(size,size)+layout.canvas_padding*2)
				assert(absf(float(layout.feet_y)-float(layout.canvas_padding.y)-float(layout.nominal_baseline))<=.55)
				if cls in ["berserker","archer"]:assert(absf(float(layout.body_x_canvas)-float(canvas.x)*.5)<=.55)
				assert(absf(float(layout.feet_y)-float(layout.baseline))<=.55)
				assert(absf(float(layout.feet_y)-float(layout.head_y)-float(size)*Art.HERO_BODY_HEIGHT_RATIO)<=.1)
				if size==144 or size==520:
					var f:Texture2D=Art.normalized_hero(actor,size,0)
					assert(f==Art.sprite(actor,size,0) and f.get_size()==Vector2(canvas))
					var bounds:Rect2i=f.get_image().get_used_rect()
					assert(bounds.has_area() and bounds.end.y>=size*.88+layout.canvas_padding.y and bounds.end.y<=canvas.y)
			tested+=1
	print("ART BODY SCALE PASS: ",tested," exact body/feet anchors at 30/64/96/144/420/520, ",missing," absent source slots (not placeholders)")
	quit(0)
