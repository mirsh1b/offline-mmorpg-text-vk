extends RefCounted
## Independent visual QA, read-only. Samples the actual live sprite texture and
## transform, not its nominal square nor an asserted production hitbox. The
## field must already exist in Main after an actual Game manual reservation.
## At native frame_post_draw, require_drawn verifies the rendered plate owner
## and transform metadata where available. Always retain all failures.
const GROUND = preload("res://scripts/grounded_actor_visual.gd")
const ALPHA := 0.50
const OVERLAP_AREA := 3.0
const EDGE_EPS := 0.5

static func _box(xf:Transform2D,r:Rect2)->Rect2:
	var p:Vector2=xf*r.position
	var out:=Rect2(p,Vector2.ZERO)
	for corner in [Vector2(r.end.x,r.position.y),r.end,Vector2(r.position.x,r.end.y)]:
		out=out.expand(xf*corner)
	return out

static func _inside(outer:Rect2,inner:Rect2)->bool:
	return outer.grow(EDGE_EPS).encloses(inner)

static func _close(a:Rect2,b:Rect2)->bool:
	return a.position.distance_to(b.position)<=EDGE_EPS and a.size.distance_to(b.size)<=EDGE_EPS

static func _gap(a:Rect2,b:Rect2)->float:
	return Vector2(maxf(0,maxf(a.position.x-b.end.x,b.position.x-a.end.x)),maxf(0,maxf(a.position.y-b.end.y,b.position.y-a.end.y))).length()

static func _opaque(sprite:Sprite2D,stage:Node2D,cache:Dictionary)->Dictionary:
	if not is_instance_valid(sprite) or not sprite.is_visible_in_tree() or sprite.texture==null:return {}
	var body:Node2D=sprite.get_parent()
	if sprite.modulate.a*body.modulate.a<ALPHA:return {}
	# BaseSprite/PackMember are unframed, centered, uncropped live rasters.
	# Refuse to silently test an incorrect mapping if that changes.
	if sprite.region_enabled or sprite.hframes!=1 or sprite.vframes!=1:return {}
	var tid:int=sprite.texture.get_instance_id()
	var im:Image=cache.get(tid) as Image
	if im==null:
		im=sprite.texture.get_image()
		if im==null or im.is_empty():return {}
		if im.is_compressed() and im.decompress()!=OK:return {}
		cache[tid]=im
	var used:Rect2=im.get_used_rect()
	if not used.has_area():return {}
	var rect:Rect2=sprite.get_rect()
	var pixels:Vector2=Vector2(im.get_size())
	var px_to_local:=Transform2D(Vector2(rect.size.x/pixels.x,0),Vector2(0,rect.size.y/pixels.y),rect.position)
	if sprite.flip_h:
		px_to_local.x=-px_to_local.x
		px_to_local.origin.x=rect.end.x
	if sprite.flip_v:
		px_to_local.y=-px_to_local.y
		px_to_local.origin.y=rect.end.y
	var xf:Transform2D=stage.get_global_transform().affine_inverse()*sprite.get_global_transform()*px_to_local
	return {"image":im,"bounds":_box(xf,used),"to_pixel":xf.affine_inverse(),"sprite":sprite}

static func _intersect_opaque(plate:Rect2,record:Dictionary)->Vector2i:
	var intersect:Rect2=plate.intersection(record.bounds)
	if not intersect.has_area():return Vector2i.ZERO
	var im:Image=record.image
	var inverse:Transform2D=record.to_pixel
	var n:int=0
	var upper:int=0
	var upper_edge:float=record.bounds.position.y+record.bounds.size.y*.25
	# One sample / stage square-unit (roughly ≥1 screen pixel for 2–10
	# units; mass is checked in its own world coordinates). Tiny antialias
	# contact is tolerated, not intentional opaque coverage.
	for y in range(floori(intersect.position.y),ceili(intersect.end.y)):
		for x in range(floori(intersect.position.x),ceili(intersect.end.x)):
			var at:=Vector2(x+.5,y+.5)
			if not intersect.has_point(at):continue
			var p:=Vector2i((inverse*at).floor())
			if p.x<0 or p.y<0 or p.x>=im.get_width() or p.y>=im.get_height():continue
			if im.get_pixelv(p).a>=ALPHA:
				n+=1
				if at.y<upper_edge:upper+=1
	return Vector2i(n,upper)

static func _small_rect(field:TeamBattleView,id:int)->Rect2:
	if field.has_method("small_nameplate_rect"):return field.call("small_nameplate_rect",id)
	var w:float=field.small_plate_width(id)
	return Rect2(field.small_nameplate_anchor(id)-Vector2(w*.5,38),Vector2(w,44))

static func _mass_rect(field:TeamBattleView,id:int)->Rect2:
	# B12 mass overlay has a width-174 allotted box, but draws a shorter
	# pill based on actual clipped nickname/metadata/numeric text. Reconstruct
	# that actual envelope from font metrics, including its bottom HP bar,
	# rather than treating transparent allocation space as occupied.
	var box:Rect2=field.mass_nameplate_rect(id)
	var values:Dictionary=field.mass_nameplate_fields(id)
	var m:Dictionary=field.mass_text_metrics()
	var stats:Dictionary=field.mass_stats_layout(id)
	var meta:Dictionary=field.actor_presentation(id)
	var font:Font=field.stage.font
	var name_px:int=int(m.nick_px)
	var icon_size:float=minf(16.0,float(name_px)-2.0)
	var left:float=icon_size+3.0 if meta.get("guild_crest")!=null or meta.has("league_index") else 0.0
	var vip_number:String=str(meta.vip) if meta.get("vip_icon")!=null and meta.has("vip") else ""
	var vip_px:int=maxi(12,name_px-3)
	var vip_w:float=ceilf(font.get_string_size(vip_number,HORIZONTAL_ALIGNMENT_LEFT,-1,vip_px).x)+2.0 if not vip_number.is_empty() else 0.0
	var right:float=icon_size+vip_w+5.0 if meta.get("vip_icon")!=null else 0.0
	var nw:float=box.size.x-left-right-8.0
	var nick:String=str(values.nick)
	while font.get_string_size(nick,HORIZONTAL_ALIGNMENT_LEFT,-1,name_px).x>nw and nick.length()>1:
		nick=nick.trim_suffix("…").substr(0,nick.trim_suffix("…").length()-1)+"…"
	var group_w:float=minf(nw,ceilf(font.get_string_size(nick,HORIZONTAL_ALIGNMENT_LEFT,-1,name_px).x)+2.0)+left+right
	var combined_w:float=minf(box.size.x,maxf(group_w,float(stats.render_width))+8.0)
	if field.mass_nameplates_detailed:combined_w=box.size.x
	return Rect2(box.get_center().x-combined_w*.5,box.position.y,combined_w,box.size.y)

static func _mass_fixed_hud(field:TeamBattleView)->Array[Rect2]:
	var out:Array[Rect2]=[]
	if not field.mass_mode or not is_instance_valid(field._mass_hud) or not field._mass_hud.is_visible_in_tree():return out
	# These actual draw_summary boxes are in the fixed HUD's own 960-unit
	# frame, NOT the mass world's 1920-unit frame. Convert through the live
	# relative transforms; at whole-field fit their scale is quite different.
	var hud:Node2D=field._mass_hud
	var relative:Transform2D=field.stage.get_global_transform().affine_inverse()*hud.get_global_transform()
	var local:Array[Rect2]=[]
	# Revised production summary can record the exact boxes actually sent
	# to the draw call. Do not retain obsolete dimensions after a genuine
	# layout change, and do not assume a proposed rectangle was drawn.
	if hud.has_meta("rendered_fixed_hud_rects"):
		var drawn:Variant=hud.get_meta("rendered_fixed_hud_rects")
		if not drawn is Array or drawn.size()<4:return out
		for box in drawn:
			if not box is Rect2 or not box.has_area():return []
			local.append(box)
	else:
		# Released Beta12 baseline has no draw metadata and its exact old
		# draw_summary constants are independently known from the source.
		local=[Rect2(18,9,284,50),Rect2(658,9,284,50),Rect2(389,10,182,38),Rect2(18,hud.summary_height-51.0,924,47)]
		if field.zoom_level>1.001 and field.rows.has(field.hover_index):local.append(Rect2(305,53,350,34))
	for box in local:out.append(_box(relative,box))
	return out

static func inspect(field:TeamBattleView,label:String,_strict:bool=true,require_drawn:bool=false)->Dictionary:
	var errors:Array[String]=[]
	var contacts:Array[Dictionary]=[]
	var hud_contacts:Array[Dictionary]=[]
	var plate_boxes:Dictionary={}
	var actual_bodies:Dictionary={}
	var cache:Dictionary={}
	if not is_instance_valid(field) or not is_instance_valid(field.stage) or field.rows.size()<2:
		return {"ok":false,"errors":["Missing actual live battle field"],"label":label}
	var arena:=Rect2(Vector2.ZERO,field.arena_dimensions())
	var view:Rect2=field.get_global_rect()
	var viewport:Rect2=field.get_viewport().get_visible_rect()
	var xf:Transform2D=field.stage.get_global_transform()
	var physical_scale:float=absf(xf.get_scale().x*field.get_viewport().get_stretch_transform().get_scale().x)
	var min_height:float=INF
	var body_heights:Dictionary={}
	var window_ratio:float=maxf(.1,float(field.get_window().size.y)/1080.0)
	var max_area:int=0
	var rendered:int=0
	var expected_live:int=0
	var visible_live:int=0
	var is_whole:bool=not field.mass_mode or field.zoom_level<=1.001
	if absf(xf.get_scale().x-xf.get_scale().y)>.001:errors.append("Arena aspect distorted")
	if is_whole and not _inside(view.intersection(viewport),_box(xf,arena)):errors.append("Whole-field canvas cropped")
	for raw in field.rows:
		var id:int=int(raw)
		var row:Dictionary=field.rows[id]
		var mass:bool=field.mass_mode
		var facts:Dictionary=field.mass_nameplate_fields(id) if mass else field.small_nameplate_fields(id)
		if facts.get("nick")!=str(row.get("nick","—")) or not str(facts.get("hp","")).begins_with("%s/%s"%[row.hp,row.max_hp]) or not str(row.get("gear_score","—")) in str(facts.get("detail","")) or not str(row.get("level","—")) in str(facts.get("detail","")):
			errors.append("Incorrect name/HP/GS for actor %d"%id)
		var box:Rect2=_mass_rect(field,id) if mass else _small_rect(field,id)
		if mass and not field.mass_label_visible(field.mass_nameplate_rect(id)):continue
		if not mass:
			var node:Node2D=field._small_plates.get(id) as Node2D
			if not is_instance_valid(node) or not node.is_visible_in_tree() or node.actor_index!=id:
				errors.append("Missing actual independent nameplate owner %d"%id)
			else:
				var rendered_local:Rect2
				if node.has_meta("rendered_local_rect"):
					rendered_local=node.get_meta("rendered_local_rect")
				elif node.has_meta("rendered_local_anchor"):
					var anchor:Vector2=node.get_meta("rendered_local_anchor")
					rendered_local=Rect2(anchor-Vector2(box.size.x*.5,38),Vector2(box.size.x,44))
				else:rendered_local=Rect2()
				if rendered_local.has_area():
					rendered+=1
					var real:Rect2=_box(xf.affine_inverse()*node.get_global_transform(),rendered_local)
					if not _close(box,real):errors.append("Draw/API plate mismatch actor %d expected=%s drawn=%s"%[id,box,real])
					box=real
				elif require_drawn:errors.append("Missing native rendered plate metadata actor %d"%id)
		if not box.has_area():
			errors.append("Missing plate box actor %d"%id);continue
		if is_whole and (not _inside(arena,box) or not _inside(view.intersection(viewport),_box(xf,box))):
			errors.append("Clipped plate actor %d %s"%[id,box])
		plate_boxes[id]=box
		if not mass and (box.size.x*physical_scale<105.0*window_ratio or box.size.y*physical_scale<45.0*window_ratio):
			errors.append("Undersized physical 3-line information plate actor %d"%id)
		var body:Node2D=field.bodies.get(id) as Node2D
		if int(row.hp)<=0:continue
		expected_live+=1
		if not is_instance_valid(body):
			errors.append("Missing living body %d"%id);continue
		var base:Sprite2D=body.get_node_or_null("BaseSprite") as Sprite2D
		var records:Array[Dictionary]=[]
		for sprite in body.get_children():
			if not sprite is Sprite2D or (sprite!=base and not sprite.has_meta("pack_member")):continue
			if sprite!=base and sprite.modulate.a<ALPHA:continue
			var record:Dictionary=_opaque(sprite,field.stage,cache)
			if record.is_empty():
				errors.append("Missing inspectable opaque sprite %d %s"%[id,sprite.name]);continue
			records.append(record)
			var bounds:Rect2=record.bounds
			if is_whole and not _inside(view.intersection(viewport),_box(xf,bounds)):
				errors.append("Clipped living sprite %d %s"%[id,sprite.name])
			if GROUND.planted_error(sprite)>.07 or float(sprite.get_meta("foot_alpha",0.0))<.42:
				errors.append("Unplanted/unverified sole %d %s"%[id,sprite.name])
			# Physical raster/body heights: deliberately distinguish enlarged
			# solo (player at least 180 px at 900p), small teams and masses.
			if sprite==base:
				var px:float=bounds.size.y*physical_scale
				min_height=minf(min_height,px)
				var minimum:float=(27.0 if mass else (105.0 if field.rows.size()>2 else (165.0 if int(row.get("group_size",1))>1 else (185.0 if bool(row.get("is_enemy",false)) else 215.0))))*window_ratio
				body_heights[id]=px
				if px<minimum:errors.append("Undersized physical body %d %.1f px < %.1f"%[id,px,minimum])
				# A plate can be above/below but must remain tied locally to
				# its own real actor rather than migrate across the field.
				if not mass and _gap(box,bounds)>86.0:errors.append("Detached own plate actor %d gap=%.1f"%[id,_gap(box,bounds)])
		if records.is_empty():errors.append("No opaque living raster actor %d"%id)
		else:visible_live+=1;actual_bodies[id]=records
	var ids:Array=plate_boxes.keys()
	# Original native 30x30 showed upper names hidden behind the fixed
	# larger-scale HP strips despite no sprite/plate rectangle contacts.
	# Prove header/footer exclusion independently, not only arena clip.
	if field.mass_mode and is_whole:
		var hud_boxes:Array[Rect2]=_mass_fixed_hud(field)
		if hud_boxes.size()<4:errors.append("Mass fixed HUD missing from actual rendered field")
		for hud_index in hud_boxes.size():
			var hud_box:Rect2=hud_boxes[hud_index]
			for actor in plate_boxes:
				var intersect:Rect2=hud_box.intersection(plate_boxes[actor])
				if intersect.get_area()>OVERLAP_AREA:
					hud_contacts.append({"hud":hud_index,"plate":actor,"area":intersect.get_area(),"hud_rect":str(hud_box),"plate_rect":str(plate_boxes[actor])})
					errors.append("Fixed mass HUD %d obscures nameplate %d area=%.1f"%[hud_index,actor,intersect.get_area()])
			for actor in actual_bodies:
				for record in actual_bodies[actor]:
					var sample:Vector2i=_intersect_opaque(hud_box,record)
					if sample.x>OVERLAP_AREA:
						hud_contacts.append({"hud":hud_index,"body":actor,"opaque_samples":sample.x})
						errors.append("Fixed mass HUD %d obscures opaque body %d (%d stage px²)"%[hud_index,actor,sample.x])
	for a in range(ids.size()):
		var ai:int=ids[a]
		var pa:Rect2=plate_boxes[ai]
		for b in range(a+1,ids.size()):
			var bi:int=ids[b]
			var intersect:Rect2=pa.intersection(plate_boxes[bi])
			if intersect.get_area()>OVERLAP_AREA:
				errors.append("Plate %d intersects plate %d area=%.1f"%( [ai,bi,intersect.get_area()]))
		for id in actual_bodies:
			for record in actual_bodies[id]:
				var sample:Vector2i=_intersect_opaque(pa,record)
				var area:int=sample.x
				max_area=maxi(max_area,area)
				if area>OVERLAP_AREA:
					var contact:Dictionary={"plate":ai,"covered_actor":id,"sprite":str(record.sprite.name),"opaque_samples":area,"upper_quarter_samples":sample.y,"plate_rect":str(pa),"body_bounds":str(record.bounds)}
					contacts.append(contact)
					errors.append("Plate %d covers opaque %s body %d (%d stage px²)"%[ai,"own" if ai==id else "OTHER",id,area])
	if is_whole and (plate_boxes.size()!=field.rows.size() or visible_live!=expected_live):
		errors.append("Incomplete whole-field plate/living body enumeration")
	var out:Dictionary={"label":label,"ok":errors.is_empty(),"errors":errors,"opaque_contacts":contacts,"mass_fixed_hud_contacts":hud_contacts,"max_overlap_area":max_area,"plate_count":plate_boxes.size(),"actual_living":visible_live,"expected_living":expected_live,"native_rendered_small_plates":rendered,"min_physical_body_height":min_height,"physical_body_heights":body_heights,"physical_scale":physical_scale}
	print("Q03_VISUAL_OVERLAP ",JSON.stringify(out))
	return out
