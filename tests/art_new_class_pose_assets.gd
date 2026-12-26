extends SceneTree
# Actual authored new-class attack assets (12 owner poses, 2 manual beta drafts). Default strict release
# gate requires every exact same-tier attack and its exact visible weapon mask.
# --available-only tests existing originals at checkpoints; absence is reported.
const Art=preload("res://scripts/art.gd")
var failures:PackedStringArray=[]
func _require(ok:bool,message:String)->void:
	if not ok:
		failures.append(message)
		push_error(message)
func _initialize()->void:
	var strict:bool=not OS.get_cmdline_user_args().has("--available-only")
	var tested:int=0
	var absent:int=0
	var raws:Dictionary={}
	for cls in ["berserker","archer"]:
		for tier in 7:
			var a:Dictionary={"class_id":cls,"gear_visual_tier":tier}
			var key:String=Art.hero_asset_key(a,tier)
			var idle:Texture2D=Art._asset(key)
			var attack:Texture2D=Art._asset(key+"_attack")
			var mask:Texture2D=Art._asset(key+"_attack_weapon_mask")
			if attack==null or idle==null or mask==null:
				absent+=1
				if strict:_require(false,"Missing authentic exact-tier idle, attack or mask: "+key)
				continue
			_require(Art.has_pose(a,"attack"),key+" does not select exact attack")
			var ri:Image=attack.get_image()
			var ii:Image=idle.get_image()
			var mi:Image=mask.get_image()
			if ri.is_compressed():ri.decompress()
			if ii.is_compressed():ii.decompress()
			if mi.is_compressed():mi.decompress()
			_require(ri.get_size()==mi.get_size(),key+" attack mask source size mismatch")
			_require(ri.get_size()!=ii.get_size() or ri.get_data()!=ii.get_data(),key+" attack duplicates idle")
			var ctx:=HashingContext.new();ctx.start(HashingContext.HASH_SHA256);ctx.update(ri.get_data())
			var raw_hash:String=ctx.finish().hex_encode()
			_require(not raws.has(raw_hash),key+" duplicates another attack source");raws[raw_hash]=key
			_require(Art.weapon_mask_source(a,0,"attack")==mask,key+" exact attack mask not selected")
			for y in range(0,ri.get_height(),5):
				for x in range(0,ri.get_width(),5):
					_require(mi.get_pixel(x,y).a<=ri.get_pixel(x,y).a+.02,key+" mask outside actual source")
			for size in [30,64,96,144,420,520]:
				var layout:Dictionary=Art.hero_render_layout(a,size,0,"attack")
				_require(not layout.is_empty(),key+" attack anchor absent")
				if layout.is_empty():continue
				_require(not layout.clips,key+" attack clips at "+str(size))
				_require(absf(float(layout.feet_y)-float(layout.baseline))<=.55,key+" attack feet baseline mismatch")
				_require(absf(float(layout.scale)*float(layout.reference_height)-float(size)*Art.HERO_BODY_HEIGHT_RATIO)<=.1,key+" physical attack scale changed")
				var canvas:Vector2i=layout.canvas_size
				_require(canvas==Vector2i(size,size)+layout.canvas_padding*2 and canvas.x>=size and canvas.x<=size*2 and canvas.y>=size and canvas.y<=size*2,key+" attack canvas unbounded")
				_require(absf(float(layout.feet_y)-float(layout.canvas_padding.y)-float(layout.nominal_baseline))<=.55,key+" true world foot anchor drift")
				_require(absf(float(layout.body_x_canvas)-float(canvas.x)*.5)<=.55,key+" centered attack body_x drift")
				var sprite:Texture2D=Art.sprite_pose(a,"attack",size,0)
				var fitted:Texture2D=Art.weapon_mask(a,size,0,"attack")
				_require(sprite.get_size()==Vector2(canvas) and fitted!=null and fitted.get_size()==sprite.get_size(),key+" attack sprite and mask canvas mismatch")
				if fitted==null:continue
				var bi:Image=sprite.get_image();var fi:Image=fitted.get_image();var count:int=0
				for y in fi.get_height():
					for x in fi.get_width():
						if fi.get_pixel(x,y).a>.25:
							count+=1
							_require(bi.get_pixel(x,y).a>.12,key+" fitted attack glow outside visible source")
				_require(count>0,key+" fitted attack mask empty at "+str(size))
			tested+=1
	print("AUTHORED ATTACK ART QA: ",tested," exact attack sources, ",absent," absent idle/attack/mask slots; strict=",strict,"; failures=",failures.size())
	quit(0 if failures.is_empty() else 1)
