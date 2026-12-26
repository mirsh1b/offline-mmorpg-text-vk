class_name TeamBattleView
extends Control
## Real synchronized team replay. Unit indices are stable and each health bar is driven by the event snapshot.
signal finished
signal target_selected(index:int)
signal visible_events_changed(count:int,terminal:bool)
signal camera_changed(camera:Dictionary)
const Art=preload("res://scripts/art.gd")
const CosmeticRigScript=preload("res://scripts/cosmetic_rig.gd")
const WeaponGlow=preload("res://scripts/weapon_glow.gd")
const BowVFX=preload("res://scripts/bow_projectile_fx.gd")
const HUD=preload("res://scripts/battle_hud_skin.gd")
const AbilityPresentation=preload("res://scripts/ability_event_presentation.gd")
const AbilityFX=preload("res://scripts/ability_fx.gd")
const Grounded=preload("res://scripts/grounded_actor_visual.gd")
var _ability_layer:Node2D
var _standalone_manual_cursor=AbilityPresentation.new()
const W:float=960.0
const H:float=476.0
# Mass fights own a much larger tactical floor, not a squeezed 60-unit
# version of the 960×476 duel/team scene. Small fights keep their old canvas.
const MASS_W:float=1920.0
const MASS_H:float=1080.0
const MASS_ZOOM_MAX:float=2.6
const MASS_PLATE_SIZE:=Vector2(134,61)
const ALLY=Color("#78d8cd")
const FOE=Color("#e79b91")
const GOLD=Color("#e5c783")
const TEXT=Color("#eaf3f1")
var speed_multiplier:float=1.0
var result:Dictionary={}
var events:Array=[]
var rows:Dictionary={}
var positions:Dictionary={}
var bodies:Dictionary={}
var sizes:Dictionary={}
var shown_hp:Dictionary={}
var active_index:int=-1
var target_index:int=-1
var round_n:int=0
var total_rounds:int=0
var event_ndx:int=0
var running:bool=false
var complete:bool=false
var title:String=""
var narration:String=""
var stage:Field
var _mass_hud:Field
var _backfill:TextureRect
var _t:Tween
var _generation:int=0
var _effects:Array[Node]=[]
var _tweens:Array[Tween]=[]
var _readable_label_tweens:Array[Tween]=[]
var _valid_targets:Array[int]=[]
var _manual:bool=false
var mass_mode:bool=false
var zoom_level:float=1.0
var zoom_focus:Vector2=Vector2(W*.5,H*.5)
var hover_index:int=-1
var _camera_dragging:bool=false

class Field extends Node2D:
	var host:TeamBattleView
	var background:Texture2D
	var font:Font
	var elapsed:float=0.0
	var summary_only:bool=false
	var summary_height:float=H
	func _process(delta:float)->void:
		if summary_only:
			if is_instance_valid(host) and host.mass_mode:queue_redraw()
			return
		elapsed+=delta
		if host==null:return
		for id in host.rows:
			var row:Dictionary=host.rows[id]
			var hp:float=float(row.get("hp",0))
			host.shown_hp[id]=lerpf(float(host.shown_hp.get(id,hp)),hp,minf(delta*8.0*host.speed_multiplier,1.0))
			if host.bodies.has(id) and is_instance_valid(host.bodies[id]):host._sync_ground_shadow(int(id))
		queue_redraw()
	func _txt(s:String,x:float,y:float,px:int,c:Color,width:float=-1, align:HorizontalAlignment=HORIZONTAL_ALIGNMENT_LEFT)->void:
		draw_string_outline(font,Vector2(x,y),s,align,width,px,2,Color("#101820"))
		draw_string(font,Vector2(x,y),s,align,width,px,c)
	func _center(s:String,x:float,y:float,w:float,px:int,c:Color)->void:
		_txt(s,x-w*.5,y,px,c,w,HORIZONTAL_ALIGNMENT_CENTER)
	func _short(s:String,max_n:int)->String:
		return s if s.length()<=max_n else s.substr(0,max_n-1)+"…"
	func _draw_summary()->void:
		var total:Array[int]=[0,0]
		var alive:Array[int]=[0,0]
		var hps:Array[int]=[0,0]
		var maxs:Array[int]=[0,0]
		for id in host.rows:
			var row:Dictionary=host.rows[id]
			var side:int=int(row.get("side",0))
			total[side]+=1
			hps[side]+=int(row.get("hp",0))
			maxs[side]+=int(row.get("max_hp",1))
			if int(row.get("hp",0))>0:alive[side]+=1
		for side in [0,1]:
			var x:float=18.0 if side==0 else 658.0
			var c:Color=ALLY if side==0 else FOE
			var label:String="ВАШ ОТРЯД" if side==0 else "ПРОТИВНИКИ"
			HUD.plate(self,Rect2(x,10,284,38),HUD.INK,c.darkened(.20),true)
			_txt(label,x+8,24,12,c)
			_txt("%d/%d"%[alive[side],total[side]],x+223,24,12,TEXT,50,HORIZONTAL_ALIGNMENT_RIGHT)
			var bar:=Rect2(x+8,29,268,13)
			HUD.health(self,bar,clampf(float(hps[side])/maxf(1,maxs[side]),0,1),c)
			_center("%d / %d HP"%[hps[side],maxs[side]],x+142,39,268,10,TEXT)
		HUD.plate(self,Rect2(389,10,182,38),HUD.INK,GOLD.darkened(.18),true)
		_center("ХОД  %02d / %02d"%[host.round_n,host.total_rounds],480,25,176,13,GOLD)
		_center("МАССОВАЯ · %d%%"%roundi(host.zoom_level*100) if host.mass_mode else "КОМАНДНЫЙ БОЙ",480,40,176,10,TEXT)
		var footer:float=summary_height-51.0 if host.mass_mode else 425.0
		var r:=Rect2(18,footer,924,47 if host.mass_mode else 36)
		HUD.plate(self,r,Color(.045,.065,.083,.94),GOLD.darkened(.25),true)
		_center(_short(host.title,95),480,footer+14.0,906,14,GOLD)
		_center(_short(host.narration,120),480,footer+30.0,906,11,TEXT)
		if host.mass_mode:_center("Колесо: зум   •   СКМ: панорама   •   ПКМ: вся арена",480,footer+44.0,906,10,TEXT)

	func _draw()->void:
		if host==null:return
		if summary_only:
			if host.mass_mode:_draw_summary()
			return
		var extent:Vector2=host.arena_dimensions()
		if background!=null:draw_texture_rect(background,Rect2(Vector2.ZERO,extent),false)
		else:draw_rect(Rect2(Vector2.ZERO,extent),Color("#142b39"))
		draw_rect(Rect2(Vector2.ZERO,extent),Color(.02,.035,.055,.18))
		draw_rect(Rect2(Vector2.ONE,extent-Vector2(2,2)),Color(.4,.49,.48,.78),false,1.0)
		# Soft atmospheric motes across the actual full tactical background.
		var scale_factor:float=extent.x/W
		for i in range(24):
			var x:float=fmod(float(i)*69.872+elapsed*(2.5+float(i%4)),950)+5
			var y:float=96+fmod(float(i)*41.31+sin(elapsed*.8+i)*8,280)
			var col:Color=Color(.68,.91,.85,.13+.14*maxf(0.0,sin(elapsed*2+i)))
			draw_circle(Vector2(x,y)*scale_factor,1.3+float(i%3)*.4,col)
		if host.mass_mode:
			# A subtle field center line gives scale and separation without
			# assigning invented collision zones or abilities to the battle.
			var cx:float=extent.x*.5
			draw_line(Vector2(cx,218),Vector2(cx,978),Color(GOLD,.12),2.0,true)
			for i in range(6):
				var y:float=222+float(i)*145.0
				draw_line(Vector2(cx-14,y),Vector2(cx+14,y),Color(GOLD,.22),1.6,true)
		if not host.mass_mode:_draw_summary()
		# Each actor now owns its actual sole-bound contact shadow. Field
		# draws only background/summary; interactive actor overlay remains.

class Overlay extends Node2D:
	var host:TeamBattleView
	var font:Font
	func _process(_delta:float)->void:queue_redraw()
	func _clip(s:String,max_n:int)->String:
		return s if s.length()<=max_n else s.substr(0,max_n-1)+"…"
	func _fit_px(value:String,width:float,ideal:int,minimum:int)->int:
		var px:int=ideal
		while px>minimum and font.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x>width:px-=1
		return px
	func _mass_text(value:String,p:Vector2,px:int,width:float,col:Color)->void:
		draw_string_outline(font,p,value,HORIZONTAL_ALIGNMENT_CENTER,width,px,2,Color("#081117"))
		draw_string(font,p,value,HORIZONTAL_ALIGNMENT_CENTER,width,px,col)
	func _draw()->void:
		if host==null:return
		for id in host.rows:
			if not host.positions.has(id):continue
			var r:Dictionary=host.rows[id]
			var pos:Vector2=host.positions[id]
			var s:float=float(host.sizes[id])
			var side:int=int(r.get("side",0))
			var hp:int=int(r.get("hp",0))
			var col:Color=ALLY if side==0 else FOE
			if host.mass_mode:
				# One real plate above every combatant, not only hovered rows.
				var box:Rect2=host.mass_nameplate_rect(id)
				var values:Dictionary=host.mass_nameplate_fields(id)
				var ratio:float=clampf(float(host.shown_hp.get(id,hp))/maxf(1,int(r.get("max_hp",1))),0,1)
				var active:bool=id in [host.active_index,host.target_index,host.hover_index]
				var cosmetic_frame:Dictionary=r.get("cosmetic_visuals",{}).get("frame",{})
				var edge:Color=GOLD if active else Color.html(str(cosmetic_frame.get("color","d4b68f"))) if str(cosmetic_frame.get("style","none"))!="none" else col.darkened(.12)
				if hp<=0 and not active:edge=col.darkened(.56)
				HUD.plate(self,box,Color(.025,.04,.06,.96),edge,active)
				# Text remains in logical scene units and grows with the camera.
				# Long names are shortened visually only; the tooltip keeps the exact nickname.
				var w:float=box.size.x-12.0
				var nick:String=str(values["nick"])
				var name_px:int=_fit_px(nick,w,19,14)
				while font.get_string_size(nick,HORIZONTAL_ALIGNMENT_LEFT,-1,name_px).x>w and nick.length()>1:
					nick=nick.trim_suffix("…").substr(0,nick.trim_suffix("…").length()-1)+"…"
				_mass_text(nick,box.position+Vector2(6,19),name_px,w,TEXT if hp>0 else Color("#abb8c0"))
				var detail:String=str(values["detail"])
				_mass_text(detail,box.position+Vector2(6,35),_fit_px(detail,w,16,12),w,Color("#b9d1da"))
				var exact_hp:String=str(values["hp"])
				_mass_text(exact_hp,box.position+Vector2(6,51),_fit_px(exact_hp,w,17,12),w,TEXT)
				var bar:=Rect2(box.position+Vector2(6,54),Vector2(w,5))
				HUD.health(self,bar,ratio,col,clampf(float(r.get("shield",0))/maxf(1,int(r.get("max_hp",1))),0,1))
				var wing:Dictionary=r.get("cosmetic_visuals",{}).get("wing",{})
				if str(wing.get("style","none"))!="none":
					draw_circle(box.position+Vector2(box.size.x-8,8),3.0,Color.html(str(wing.get("color","a9f4f4"))))
				continue
			var w:float=clampf(s*.72,70.0,128.0)
			var y:float=pos.y-s-9.0
			var active:bool=id in [host.active_index,host.target_index,host.hover_index]
			var edge:Color=GOLD if active else col.darkened(.24)
			var visuals:Dictionary=r.get("cosmetic_visuals",{})
			var frame:Dictionary=visuals.get("frame",{})
			if str(frame.get("style","none"))!="none" and not active:edge=Color.html(str(frame.get("color","d4b68f")))
			var name_text:String=_clip(str(r.get("nick","Боец")),maxi(10,int(w/6)))
			var name_pos:=Vector2(pos.x-w*.5,y-5)
			draw_string_outline(font,name_pos,name_text,HORIZONTAL_ALIGNMENT_CENTER,w,12,2,Color("#081117"))
			draw_string(font,name_pos,name_text,HORIZONTAL_ALIGNMENT_CENTER,w,12,Color("#f4fcff"))
			var bar:=Rect2(pos.x-w*.5,y,w,7)
			draw_rect(bar.grow(1.3),Color(.012,.025,.037,.97))
			draw_rect(bar,Color("#26303b"))
			var ratio:float=clampf(float(host.shown_hp.get(id,hp))/maxf(1,int(r.get("max_hp",1))),0,1)
			draw_rect(Rect2(bar.position,Vector2(w*ratio,bar.size.y)),col.darkened(.12))
			draw_rect(bar.grow(1.0),edge,false,1)
			if int(r.get("shield",0))>0:draw_rect(Rect2(bar.position+Vector2(0,7),Vector2(w*clampf(float(r.get("shield",0))/maxf(1,int(r.get("max_hp",1))),0,1),2)),Color("#96eaff"))
			if active:
				var hp_label:String="%d/%d"%[hp,r.get("max_hp",1)]
				var num_pos:=Vector2(pos.x-w*.5,y+18)
				draw_string_outline(font,num_pos,hp_label,HORIZONTAL_ALIGNMENT_CENTER,w,11,2,Color("#081117"))
				draw_string(font,num_pos,hp_label,HORIZONTAL_ALIGNMENT_CENTER,w,11,Color("#ffffff"))
			var wing:Dictionary=visuals.get("wing",{})
			if str(wing.get("style","none"))!="none":
				var wc:Color=Color.html(str(wing.get("color","99dddf")))
				draw_circle(bar.end+Vector2(0,-7),2.8,wc)
			var ef:Array=r.get("effects",[])
			if active:
				for j in mini(4,ef.size()):
					var rr:=Rect2(bar.position.x+j*13,y+20,12,12)
					draw_texture_rect(Art.status_icon(str(ef[j]),24),rr,false)
			if int(r.get("group_size",1))>1 and active:
				draw_string_outline(font,Vector2(bar.position.x,y+46),"%d/%d отряд"%[r.get("alive_count",1),r.get("group_size",1)],HORIZONTAL_ALIGNMENT_CENTER,w,10,2,Color("#081117"))
				draw_string(font,Vector2(bar.position.x,y+46),"%d/%d отряд"%[r.get("alive_count",1),r.get("group_size",1)],HORIZONTAL_ALIGNMENT_CENTER,w,10,col)

func _ready()->void:
	clip_contents=true
	mouse_filter=Control.MOUSE_FILTER_STOP
	custom_minimum_size.y=maxf(custom_minimum_size.y,365)
	texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR
	_ensure()
	resized.connect(_fit)
	_fit()

func _ensure()->void:
	if is_instance_valid(stage):return
	# Cover wide/asymmetric parent panels with a softly dimmed continuation of the scene
	# instead of empty bars. The battle geometry stays aspect-correct.
	_backfill=TextureRect.new()
	_backfill.mouse_filter=Control.MOUSE_FILTER_IGNORE
	_backfill.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_backfill.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	_backfill.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_backfill.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR
	_backfill.modulate=Color(.44,.55,.64,.65)
	add_child(_backfill)
	stage=Field.new()
	stage.host=self
	stage.font=Art.battle_font()
	stage.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR
	add_child(stage)
	_mass_hud=Field.new()
	_mass_hud.host=self
	_mass_hud.font=stage.font
	_mass_hud.summary_only=true
	_mass_hud.z_index=100
	_mass_hud.hide()
	add_child(_mass_hud)
	_fit()

func arena_dimensions()->Vector2:
	return Vector2(MASS_W,MASS_H) if mass_mode else Vector2(W,H)

func mass_nameplate_rect(index:int)->Rect2:
	if not mass_mode or not positions.has(index):return Rect2()
	var at:Vector2=positions[index]
	return Rect2(at-Vector2(MASS_PLATE_SIZE.x*.5,float(sizes[index])+MASS_PLATE_SIZE.y+3.0),MASS_PLATE_SIZE)

func mass_nameplate_fields(index:int)->Dictionary:
	if not rows.has(index):return {}
	var r:Dictionary=rows[index]
	return {"nick":str(r.get("nick","—")),
		"detail":"ур. %s · ГС %s"%[str(r.get("level","—")),str(r.get("gear_score","—"))],
		"hp":"%s/%s HP"%[str(r.get("hp","—")),str(r.get("max_hp","—"))]}

func _fit()->void:
	if not is_instance_valid(stage):return
	var extent:Vector2=arena_dimensions()
	var f:float=maxf(.001,minf(size.x/extent.x,size.y/extent.y))
	var scaled:float=f*zoom_level
	stage.scale=Vector2(scaled,scaled)
	var visible_half:Vector2=extent/(2.0*zoom_level)
	zoom_focus=zoom_focus.clamp(visible_half,extent-visible_half)
	var base:Vector2=(size-extent*f)*.5
	stage.position=base+extent*f*.5-zoom_focus*scaled
	if is_instance_valid(_mass_hud):
		# Summaries stay fixed and readable while the field and the actor
		# nameplates zoom/pan together. No overlay can change game state.
		var hud_fit:float=maxf(.001,minf(size.x/W,size.y/H))
		_mass_hud.visible=mass_mode
		_mass_hud.scale=Vector2.ONE*hud_fit
		# Anchor summary to actual viewport edges, not the letterboxed
		# 960×476 legacy center; first/last rows stay clear at 16:9 too.
		_mass_hud.position=Vector2((size.x-W*hud_fit)*.5,0.0)
		_mass_hud.summary_height=size.y/hud_fit
		_mass_hud.queue_redraw()

func set_zoom(mult:float,focus:Vector2=Vector2(-1,-1))->void:
	var extent:Vector2=arena_dimensions()
	zoom_level=clampf(mult,1.0,MASS_ZOOM_MAX) if mass_mode else 1.0
	zoom_focus=extent*.5 if zoom_level<=1.0 or focus.x<0.0 or focus.y<0.0 else focus
	_fit()
	if mass_mode:camera_changed.emit(camera_state())

func zoom_at(mult:float,screen_point:Vector2)->void:
	if not mass_mode or not is_instance_valid(stage):return
	var before:Vector2=(screen_point-stage.position)/stage.scale
	var extent:Vector2=arena_dimensions()
	var f:float=maxf(.001,minf(size.x/extent.x,size.y/extent.y))
	zoom_level=clampf(mult,1.0,MASS_ZOOM_MAX)
	# Pointer anchors the same world location until an arena edge is reached.
	zoom_focus=before+(size*.5-screen_point)/(f*zoom_level)
	_fit()
	camera_changed.emit(camera_state())

func pan_camera(screen_delta:Vector2)->void:
	if not mass_mode or not is_instance_valid(stage):return
	zoom_focus-=screen_delta/stage.scale
	_fit()
	camera_changed.emit(camera_state())

func camera_state()->Dictionary:
	return {"zoom":zoom_level,"focus":zoom_focus}

func _clear()->void:
	_generation+=1
	if is_instance_valid(_ability_layer):_ability_layer.clear()
	_ability_layer=null
	if is_instance_valid(_t) and _t.is_valid():_t.kill()
	for t in _tweens:
		if is_instance_valid(t) and t.is_valid():t.kill()
	_tweens.clear();_readable_label_tweens.clear()
	for node in stage.get_children():
		stage.remove_child(node)
		node.queue_free()
	if is_instance_valid(_mass_hud):
		for node in _mass_hud.get_children():
			_mass_hud.remove_child(node);node.queue_free()
	rows.clear()
	bodies.clear()
	positions.clear()
	sizes.clear()
	shown_hp.clear()
	_effects.clear()
	mass_mode=false
	zoom_level=1.0
	zoom_focus=Vector2(W*.5,H*.5)
	hover_index=-1
	_camera_dragging=false
	tooltip_text=""

func _background(initial:Array)->String:
	for r in initial:
		if int(r.get("side",0))!=1:continue
		var art:String=str(r.get("art_variant",""))
		if art.contains("goblin"):return "forest"
		if art.contains("mine") or art in ["miner","golem"]:return "mine"
		if art in ["skeleton","ghoul","necromancer","lich"]:return "crypt"
		if art.contains("fire") or art=="sentinel":return "volcano"
		if art.contains("dragon") or art in ["drake","world_boss"]:return "boss"
		if art=="tower_guard":return "tower"
	return "arena"

func _layout(initial:Array)->void:
	var counts:Array[int]=[0,0]
	var seen:Array[int]=[0,0]
	var rank_counts:Dictionary={}
	for row in initial:
		var side:int=int(row.get("side",0))
		counts[side]+=1
		var k:Vector2i=Vector2i(side,int(row.get("formation_row",0)))
		rank_counts[k]=int(rank_counts.get(k,0))+1
	mass_mode=maxi(counts[0],counts[1])>10
	for row in initial:
		var id:int=int(row.get("index",rows.size()))
		var side:int=int(row.get("side",0))
		var ord:int=seen[side]
		var count:int=counts[side]
		seen[side]+=1
		# Formation depth mirrors an actual arena's front/back rows. Characters occupy at most
		# a quarter of the scene height except bosses; the environment remains the main composition.
		var x:float=325.0 if side==0 else 635.0
		var y:float=365.0
		var sp_size:float=188.0 if bool(row.get("boss",false)) else 132.0
		var mirror:float=1.0 if side==0 else -1.0
		if mass_mode:
			# Actual rank 0 faces the opponent. 3 ranks × 2 staggered files ×
			# 5 depth lanes leave room for every sprite AND its own nameplate.
			# Full world is ~2× each dimension; artwork itself is larger than before.
			var depth:int=clampi(int(row.get("formation_row",ord/10)),0,2)
			var column:int=clampi(int(row.get("formation_col",ord%10)),0,9)
			var lane:int=column/2
			var file:int=column%2
			var rank_x:float=[760.0,485.0,210.0][depth]
			var diagonal:float=(float(lane)-2.0)*5.0+(float(file)-.5)*137.0
			x=rank_x+diagonal if side==0 else MASS_W-rank_x-diagonal
			y=264.0+float(lane)*164.0+float(file)*29.0+float(depth%2)*7.0
			sp_size=clampf(88.0+(y-264.0)*.014,88.0,98.0)
		elif count>=2:
			var depth:int=clampi(int(row.get("formation_row",0)),0,2)
			var col:int=int(row.get("formation_col",0))
			var row_count:int=maxi(1,int(rank_counts.get(Vector2i(side,depth),1)))
			var rank_x:float=[388.0,282.0,177.0][depth]
			y=[375.0,305.0,242.0][depth] if row_count==1 else 274.0+float(col)*103.0/maxf(1.0,row_count-1)
			var offset:float=(y-308.0)*.16+float(depth%2)*9.0
			x=rank_x+offset if side==0 else W-rank_x-offset
			sp_size=clampf(100.0+(y-240.0)*.26,100.0,137.0)

		positions[id]=Vector2(x,y)
		sizes[id]=sp_size
		rows[id]=row.duplicate(true)
		shown_hp[id]=float(row.get("hp",0))
		var body:=Node2D.new()
		body.position=positions[id]
		body.z_index=int(y/60)+1
		Grounded.attach_shadow(body,sp_size*.67,ALLY if side==0 else FOE,mass_mode)
		var sprite:=Sprite2D.new()
		sprite.name="BaseSprite"
		sprite.texture=Art.base_sprite(row,roundi(sp_size*2),int(row.get("avatar",0)))
		sprite.scale=Vector2(.5,.5)
		sprite.flip_h=side==1
		Grounded.plant(sprite,row,roundi(sp_size*2),"idle",Vector2.ZERO)
		sprite.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR
		body.add_child(sprite)
		WeaponGlow.attach(sprite,row,roundi(sp_size*2),int(row.get("avatar",0)),"idle",not mass_mode)
		var rig=CosmeticRigScript.new()
		rig.name="EquippedCosmetics"
		body.add_child(rig)
		rig.configure(row,roundi(sp_size*2),side==1)
		rig.scale=Vector2(.5,.5)
		rig.set_speed(speed_multiplier)
		stage.add_child(body)
		bodies[id]=body
		if int(row.get("hp",0))<=0:
			body.modulate=Color(.42,.42,.49,.35)
		_sync_ground_shadow(id)
	var overlay:=Overlay.new()
	overlay.host=self
	overlay.font=stage.font
	overlay.z_index=20
	stage.add_child(overlay)

func play(battle_result:Dictionary)->void:
	_standalone_manual_cursor.reset()
	_ensure()
	_clear()
	result=battle_result
	var initial:Array=result.get("initial_units",result.get("units",[]))
	if initial.is_empty():return
	_layout(initial)
	stage.background=Art.background(_background(initial))
	_backfill.texture=stage.background
	events=result.get("events",[])
	event_ndx=0
	round_n=0
	total_rounds=int(result.get("rounds",0))
	title="Отряды вступают в бой"
	narration="Результат рассчитан единым боевым движком"
	running=true
	complete=false
	_manual=false
	_valid_targets.clear()
	active_index=-1
	target_index=-1
	_fit()
	visible_events_changed.emit(0,false)
	var g:int=_generation
	_t=create_tween().set_speed_scale(speed_multiplier)
	_t.tween_interval(.30)
	_t.tween_callback(func():
		if _generation==g and running:_step()
	)

func show_snapshot(snapshot:Dictionary,presentation_start:int=-1)->void:
	_ensure()
	_clear()
	var units:Array=snapshot.get("units",[])
	if units.is_empty():return
	_layout(units)
	stage.background=Art.background(_background(units))
	_backfill.texture=stage.background
	round_n=int(snapshot.get("rounds",0))
	total_rounds=round_n
	active_index=int(snapshot.get("choice",{}).get("actor_index",-1))
	target_index=int(snapshot.get("choice",{}).get("recommended_target",-1))
	title="Выберите цель и способность" if bool(snapshot.get("waiting",false)) else "Следующий ход"
	var es:Array=snapshot.get("events",[])
	narration=str(es.back().get("text","")) if not es.is_empty() else "Отряды готовы"
	running=false
	complete=false
	_manual=true
	_valid_targets.clear()
	for target in snapshot.get("choice",{}).get("targets",[]):
		_valid_targets.append(int(target.get("index",-1)))
	_fit()
	# New actual suffix only, never repeat a redraw. Standalone views may
	# display their newest genuine round once without a persisted session.
	var start:int=presentation_start
	if start<0:start=_standalone_manual_cursor.advance(snapshot,"team-view:%d"%get_instance_id(),true)
	start=clampi(maxi(start,es.size()-6),0,es.size())
	var recent:Array=AbilityPresentation.prefix_cues(snapshot,start)
	var moved:Dictionary={};var highlighted:int=0
	for i in range(recent.size()-1,-1,-1):
		var item:Dictionary=recent[i];var ev:Dictionary=item.event;var cue:Dictionary=item.cue
		var actor:int=int(ev.get("actor",-1))
		if not moved.has(actor) and moved.size()<3 and str(ev.get("kind","")) in ["attack","miss"]:
			moved[actor]=true;var flew:bool=_mass_actor_motion(ev,cue)
			if not cue.is_empty():cue["external_arrow"]=flew
		if highlighted<3:
			_mass_effect(ev,cue);highlighted+=1
		elif moved.has(actor):_ability_emit(cue,"windup")

func set_target(index:int)->void:
	if index in _valid_targets:
		target_index=index

func _unit_at(local:Vector2,legal_only:bool=false)->int:
	var best:int=-1
	var distance:float=10000.0
	var candidates:Array=Array(_valid_targets) if legal_only else rows.keys()
	if mass_mode:
		for id in candidates:
			if mass_nameplate_rect(int(id)).has_point(local):return int(id)
	for id in candidates:
		if not positions.has(id):continue
		var p:Vector2=positions[id]-Vector2(0,float(sizes[id])*.42)
		var d:float=p.distance_to(local)
		if d<distance and d<float(sizes[id])*.68:
			best=id
			distance=d
	return best

func _gui_input(event:InputEvent)->void:
	if not is_instance_valid(stage):return
	if event is InputEventMouseMotion:
		if mass_mode and _camera_dragging:
			pan_camera(event.relative)
			hover_index=-1;tooltip_text=""
			accept_event();return
		var local:Vector2=(event.position-stage.position)/stage.scale
		hover_index=_unit_at(local)
		if hover_index>=0:
			var row:Dictionary=rows[hover_index]
			tooltip_text="%s · ур. %s\nHP %d/%d"%[row.get("nick","Боец"),row.get("level","—"),row.get("hp",0),row.get("max_hp",1)]
			if row.has("gear_score"):tooltip_text+="\nГС: %s"%row.gear_score
			if row.has("power"):tooltip_text+=" · Сила: %s"%row.power
		else:tooltip_text="Колесо: зум · СКМ: панорама · ПКМ: вся арена" if mass_mode else ""
		return
	if event is InputEventMouseButton:
		if mass_mode and event.button_index==MOUSE_BUTTON_MIDDLE:
			_camera_dragging=event.pressed
			accept_event();return
		if not event.pressed:return
		if mass_mode and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			zoom_at(zoom_level*(1.18 if event.button_index==MOUSE_BUTTON_WHEEL_UP else 1.0/1.18),event.position)
			accept_event();return
		if mass_mode and event.button_index==MOUSE_BUTTON_RIGHT:
			set_zoom(1.0)
			accept_event();return
		var local:Vector2=(event.position-stage.position)/stage.scale
		if not _manual or _valid_targets.is_empty() or event.button_index!=MOUSE_BUTTON_LEFT:return
		var best:int=_unit_at(local,true)
		if best>=0:
			target_index=best
			target_selected.emit(best)
			accept_event()

func set_speed(mult:float)->void:
	speed_multiplier=clampf(mult,.25,16.0)
	if is_instance_valid(_ability_layer):_ability_layer.set_speed(speed_multiplier)
	for id in bodies:
		var rig=bodies[id].get_node_or_null("EquippedCosmetics")
		if is_instance_valid(rig):rig.set_speed(speed_multiplier)
	if is_instance_valid(_t) and _t.is_valid():_t.set_speed_scale(speed_multiplier)
	for t in _tweens:
		if is_instance_valid(t) and t.is_valid():t.set_speed_scale(minf(speed_multiplier,4.0) if t in _readable_label_tweens else speed_multiplier)

func skip()->void:
	if not running or complete:return
	if is_instance_valid(_t) and _t.is_valid():_t.kill()
	for t in _tweens:
		if is_instance_valid(t) and t.is_valid():t.kill()
	for node in _effects:
		if is_instance_valid(node):node.queue_free()
	_finish()

func _track(t:Tween)->Tween:
	_tweens=_tweens.filter(func(x):return is_instance_valid(x) and x.is_valid())
	_tweens.append(t)
	return t

func _sync_ground_shadow(id:int)->void:
	if not rows.has(id) or not bodies.has(id) or not is_instance_valid(bodies[id]):return
	var body:Node2D=bodies[id]
	var sprite:Sprite2D=body.get_node_or_null("BaseSprite")
	if not is_instance_valid(sprite):return
	Grounded.sync_shadow(body,[sprite],int(rows[id].get("shield",0))>0,id==active_index or id==target_index or id==hover_index,int(rows[id].get("hp",0))>0)

func _lean_actor(id:int,angle:float)->void:
	if not bodies.has(id) or not is_instance_valid(bodies[id]):return
	var body:Node2D=bodies[id]
	var sprite:Sprite2D=body.get_node_or_null("BaseSprite")
	if is_instance_valid(sprite):Grounded.set_lean(sprite,angle)
	var rig:Node2D=body.get_node_or_null("EquippedCosmetics")
	if is_instance_valid(rig):rig.rotation=angle
	_sync_ground_shadow(id)

func _berserker_pose(id:int,pose:String)->bool:
	if not rows.has(id) or not bodies.has(id) or not str(rows[id].get("class_id","")) in ["berserker","archer"]:return false
	var sprite:Sprite2D=bodies[id].get_node_or_null("BaseSprite")
	if not is_instance_valid(sprite):return false
	var row:Dictionary=rows[id]
	var skin:int=int(row.get("avatar",0))
	if pose!="idle" and not Art.has_pose(row,pose,skin):return false
	var size:int=roundi(float(sizes[id])*2)
	sprite.texture=Art.base_sprite(row,size,skin) if pose=="idle" else Art.sprite_pose(row,pose,size,skin)
	Grounded.replant(sprite,row,size,pose)
	WeaponGlow.attach(sprite,row,size,skin,pose,not mass_mode)
	_sync_ground_shadow(id)
	var rig:Node=bodies[id].get_node_or_null("EquippedCosmetics")
	if is_instance_valid(rig):
		var weapon:Variant=rig.get("weapon")
		if is_instance_valid(weapon):weapon.visible=false
	return true

func _ability_cue(ev:Dictionary)->Dictionary:
	var actor:int=int(ev.get("actor",-1));var target:int=int(ev.get("target",-1))
	if not rows.has(actor) or not rows.has(target):return {}
	return AbilityPresentation.describe(ev,rows[actor],rows[target])

func _ability_emit(cue:Dictionary,phase:String)->void:
	if cue.is_empty() or not positions.has(cue.actor) or not positions.has(cue.target):return
	if not is_instance_valid(_ability_layer):
		_ability_layer=AbilityFX.new();stage.add_child(_ability_layer)
	_ability_layer.mass=mass_mode;_ability_layer.set_speed(speed_multiplier)
	var a:Vector2=positions[cue.actor]-Vector2(0,float(sizes[cue.actor])*.50)
	var b:Vector2=positions[cue.target]-Vector2(0,float(sizes[cue.target])*.48)
	_ability_layer.add_cue(cue,a,b,phase,.60 if mass_mode else 1.0)

func _step()->void:
	if mass_mode:
		_mass_step()
		return
	if event_ndx>=events.size():
		_finish()
		return
	var ev:Dictionary=events[event_ndx]
	event_ndx+=1
	active_index=int(ev.get("actor",-1))
	target_index=int(ev.get("target",-1))
	if not rows.has(active_index) or not rows.has(target_index):
		_step()
		return
	round_n=int(ev.get("round",round_n))
	title="%s · %s"%[rows[active_index].get("nick","Боец"),ev.get("skill","Удар")]
	var actor:Node2D=bodies[active_index]
	var sprite:Sprite2D=actor.get_node_or_null("BaseSprite")
	var start:Vector2=positions[active_index]
	var target_pos:Vector2=positions[target_index]
	var move:Vector2=(target_pos-start).normalized()
	var kind:String=str(ev.get("kind","attack"))
	var caster:bool=str(rows[active_index].get("class_id","warrior"))=="mage"
	var archer:bool=str(rows[active_index].get("class_id",""))=="archer"
	var ranged:bool=caster or archer
	var g:int=_generation
	_t=create_tween().set_speed_scale(speed_multiplier)
	var pose:String="cast" if caster else "attack"
	var cue:Dictionary=_ability_cue(ev)
	if not cue.is_empty():cue["external_arrow"]=archer
	_ability_emit(cue,"windup")
	var exact_pose:bool=str(rows[active_index].get("class_id","")) in ["berserker","archer"]
	if kind in ["attack","miss"] and is_instance_valid(sprite):
		if exact_pose:_berserker_pose(active_index,"attack")
		elif Art.has_pose(rows[active_index],pose,int(rows[active_index].get("avatar",0))):
			sprite.texture=Art.sprite_pose(rows[active_index],pose,roundi(float(sizes[active_index])*2),int(rows[active_index].get("avatar",0)))
			Grounded.replant(sprite,rows[active_index],roundi(float(sizes[active_index])*2),pose)
			WeaponGlow.attach(sprite,rows[active_index],roundi(float(sizes[active_index])*2),int(rows[active_index].get("avatar",0)),pose,true)
	if kind in ["attack","miss"] and active_index!=target_index and not ranged:
		var direction:float=signf(move.x)
		var moving_id:int=active_index
		_t.tween_property(actor,"position",start-move*9.0,.07)
		if not exact_pose:_t.parallel().tween_method(func(v:float):_lean_actor(moving_id,v),0.0,-direction*.065,.07)
		_t.tween_property(actor,"position",start+move*62.0*float(cue.get("motion",1.0)),.105).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
		if not exact_pose:_t.parallel().tween_method(func(v:float):_lean_actor(moving_id,v),-direction*.065,direction*.10,.105)
		_t.tween_callback(func():
			if g==_generation and running:_impact(ev)
		)
		_t.tween_property(actor,"position",start,.15).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		if not exact_pose:_t.parallel().tween_method(func(v:float):_lean_actor(moving_id,v),direction*.10,0.0,.15)
	elif kind in ["attack","miss"] and active_index!=target_index:
		if archer:_bow_projectile(active_index,target_index,bool(ev.get("crit",false)))
		elif str(cue.get("style","hit"))=="hit":_projectile(start-Vector2(0,sizes[active_index]*.52),target_pos-Vector2(0,sizes[target_index]*.51),false)
		_t.tween_interval(.18)
		_t.tween_callback(func():
			if g==_generation and running:_impact(ev)
		)
		_t.tween_interval(.08)
	else:
		_t.tween_callback(func():
			if g==_generation and running:_impact(ev)
		)
		_t.tween_interval(.17)
	_t.tween_interval(.08)
	_t.tween_callback(func():
		if g!=_generation or not running:return
		if is_instance_valid(sprite) and rows.has(active_index):
			if exact_pose:_berserker_pose(active_index,"idle")
			else:
				sprite.texture=Art.base_sprite(rows[active_index],roundi(float(sizes[active_index])*2),int(rows[active_index].get("avatar",0)))
				Grounded.replant(sprite,rows[active_index],roundi(float(sizes[active_index])*2),"idle")
				WeaponGlow.attach(sprite,rows[active_index],roundi(float(sizes[active_index])*2),int(rows[active_index].get("avatar",0)),"idle",true)
			_lean_actor(active_index,0.0)
		_step()
	)

func _mass_step()->void:
	if event_ndx>=events.size():
		_finish()
		return
	# The log remains exact: consume every event and merge every compact snapshot.
	# Only the number of simultaneous transient effects is capped to keep 60 actors readable.
	var batch_round:int=int(events[event_ndx].get("round",round_n))
	var batch:Array[Dictionary]=[]
	while event_ndx<events.size() and batch.size()<6:
		var ev:Dictionary=events[event_ndx]
		if int(ev.get("round",batch_round))!=batch_round:break
		batch.append(ev)
		event_ndx+=1
	var cues:Array[Dictionary]=[]
	for ev in batch:
		cues.append(_ability_cue(ev))
		_update_rows(ev.get("units",[]))
		active_index=int(ev.get("actor",-1))
		target_index=int(ev.get("target",-1))
		round_n=int(ev.get("round",round_n))
		narration=str(ev.get("text",""))
	visible_events_changed.emit(event_ndx,false)
	if rows.has(active_index):
		title="%s · %s · %d/%d"%[rows[active_index].get("nick","Боец"),batch.back().get("skill","Удар"),event_ndx,events.size()]
	var effects:Array[int]=[]
	for i in batch.size():
		if bool(batch[i].get("crit",false)) and effects.size()<2:effects.append(i)
	if not (batch.size()-1 in effects):effects.append(batch.size()-1)
	if effects.size()<2 and batch.size()>1 and not 0 in effects:effects.append(0)
	var moved:Dictionary={}
	for i in batch.size():
		var ev:Dictionary=batch[i];var cue:Dictionary=cues[i]
		var actor:int=int(ev.get("actor",-1))
		if not moved.has(actor) and str(ev.get("kind","")) in ["attack","miss"]:
			moved[actor]=true
			var flew:bool=_mass_actor_motion(ev,cue)
			if not cue.is_empty():cue["external_arrow"]=flew
		if not i in effects:_ability_emit(cue,"windup")
	for i in effects:_mass_effect(batch[i],cues[i])
	var g:int=_generation
	_t=create_tween().set_speed_scale(speed_multiplier)
	_t.tween_interval(.28)
	_t.tween_callback(func():
		if g==_generation and running:_mass_step()
	)

func _mass_effect(ev:Dictionary,confirmed:Variant=null)->void:
	var cue:Dictionary=_ability_cue(ev) if confirmed==null else confirmed
	if cue.is_empty():return
	var at:Vector2=positions[cue.target]-Vector2(0,float(sizes[cue.target])*.47)
	_ability_emit(cue,"full")
	if not str(cue.label).is_empty():_damage(cue.label,at,cue.label_color,cue.crit)

func _mass_actor_motion(ev:Dictionary,cue:Dictionary={})->bool:
	if cue.is_empty():cue=_ability_cue(ev)
	var actor:int=int(ev.get("actor",-1))
	var target:int=int(ev.get("target",-1))
	if actor==target or not positions.has(actor) or not positions.has(target) or int(rows[actor].get("hp",0))<=0:return false
	var body:Node2D=bodies[actor]
	var start:Vector2=positions[actor]
	var dest:Vector2=positions[target]
	if str(rows[actor].get("class_id",""))=="archer":
		var posed:bool=_berserker_pose(actor,"attack")
		_bow_projectile(actor,target,bool(ev.get("crit",false)))
		if posed:
			var g:int=_generation
			var t:Tween=_track(create_tween().set_speed_scale(speed_multiplier))
			t.tween_interval(.21)
			t.tween_callback(func():
				if g==_generation and is_instance_valid(body):_berserker_pose(actor,"idle")
			)
		return true
	elif str(rows[actor].get("class_id",""))=="mage":
		if str(cue.get("style","hit"))=="hit":_projectile(start-Vector2(0,float(sizes[actor])*.52),dest-Vector2(0,float(sizes[target])*.47),false)
		var face:float=signf(dest.x-start.x)
		var cast_t:Tween=_track(create_tween().set_speed_scale(speed_multiplier))
		cast_t.tween_method(func(v:float):_lean_actor(actor,v),0.0,-face*.045,.07)
		cast_t.tween_method(func(v:float):_lean_actor(actor,v),-face*.045,face*.05,.09)
		cast_t.tween_method(func(v:float):_lean_actor(actor,v),face*.05,0.0,.11)
	else:
		var posed:bool=_berserker_pose(actor,"attack")
		var move:Vector2=(dest-start).normalized()
		var travel:float=(17.0 if mass_mode else 45.0)*float(cue.get("motion",1.0))
		var g:int=_generation
		var t:Tween=_track(create_tween().set_speed_scale(speed_multiplier))
		t.tween_property(body,"position",start+move*travel,.09)
		if not posed:t.parallel().tween_method(func(v:float):_lean_actor(actor,v),0.0,signf(move.x)*.065,.09)
		t.tween_property(body,"position",start,.12).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		if not posed:t.parallel().tween_method(func(v:float):_lean_actor(actor,v),signf(move.x)*.065,0.0,.12)
		t.tween_callback(func():
			if g==_generation and is_instance_valid(body):
				if posed:_berserker_pose(actor,"idle")
				_lean_actor(actor,0.0)
		)

	return false

func _update_rows(snap:Array,instant:bool=false)->void:
	for row in snap:
		var id:int=int(row.get("index",-1))
		if not rows.has(id):continue
		var prior:int=int(rows[id].get("hp",0))
		rows[id].merge(row.duplicate(true),true)
		var hp:int=int(rows[id].get("hp",0))
		if instant:shown_hp[id]=float(hp)
		if hp<=0 and (prior>0 or instant):
			var b:Node2D=bodies[id]
			if instant:
				b.modulate=Color(.48,.48,.56,.27)
				b.rotation=-.25 if int(rows[id].get("side",0))==0 else .25
			else:
				var fall:Tween=_track(create_tween().set_speed_scale(speed_multiplier))
				fall.tween_property(b,"modulate",Color(.42,.42,.49,.29),.25)
				fall.parallel().tween_property(b,"rotation",-.25 if int(rows[id].get("side",0))==0 else .25,.23)
		elif hp>0:
			bodies[id].modulate=Color.WHITE
			bodies[id].rotation=0.0

func _color(kind:String,crit:bool)->Color:
	if crit:return Color("#ffdc7f")
	match kind:
		"heal":return Color("#8ee9a5")
		"shield":return Color("#92e1ff")
		"miss":return Color("#d0dbe8")
		"stun","status":return Color("#d6b1f1")
		"dot":return Color("#f27f79")
	return Color("#ffb18b")

func _impact(ev:Dictionary)->void:
	var cue:Dictionary=_ability_cue(ev)
	var target:int=int(ev.get("target",-1))
	narration=str(ev.get("text",""))
	_update_rows(ev.get("units",[]))
	visible_events_changed.emit(event_ndx,false)
	if cue.is_empty():return
	var at:Vector2=positions[target]-Vector2(0,float(sizes[target])*.48)
	_ability_emit(cue,"impact")
	if not str(cue.label).is_empty():_damage(cue.label,at,cue.label_color,cue.crit)
	if int(cue.damage)>0 and int(rows[target].get("hp",0))>0:
		var target_body:Node2D=bodies[target]
		var start:Vector2=positions[target]
		var t:Tween=_track(create_tween().set_speed_scale(speed_multiplier))
		t.tween_property(target_body,"position",start+Vector2(-7 if int(rows[target].get("side",0))==0 else 7,0),.055)
		t.parallel().tween_property(target_body,"modulate",Color(1.0,.65,.6),.055)
		t.tween_property(target_body,"position",start,.09)
		t.parallel().tween_property(target_body,"modulate",Color.WHITE,.10)

func _damage(value:String,at:Vector2,col:Color,critical:bool)->void:
	_effects=_effects.filter(func(n):return is_instance_valid(n) and not n.is_queued_for_deletion())
	var live:Array=_effects.filter(func(n):return n is Label and n.has_meta("combat_cue_label"))
	if live.size()>=(12 if mass_mode else 8):
		var oldest:Label=live.front();oldest.hide();oldest.queue_free()
	var l:=Label.new();l.set_meta("combat_cue_label",true)
	l.text=value
	l.add_theme_font_override("font",stage.font)
	l.add_theme_font_size_override("font_size",(15 if critical else 12) if mass_mode else (27 if critical else 21))
	l.add_theme_color_override("font_color",col)
	l.add_theme_color_override("font_outline_color",Color("#12212b"))
	l.add_theme_constant_override("outline_size",3 if mass_mode else 5)
	l.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	l.position=at-(Vector2(45,28) if mass_mode else Vector2(95,85))
	l.size=Vector2(90,22) if mass_mode else Vector2(190,32)
	l.z_index=25
	l.mouse_filter=Control.MOUSE_FILTER_IGNORE
	stage.add_child(l)
	_effects.append(l)
	var t:Tween=_track(create_tween().set_speed_scale(minf(speed_multiplier,4.0)))
	_readable_label_tweens=_readable_label_tweens.filter(func(x):return is_instance_valid(x) and x.is_valid());_readable_label_tweens.append(t)
	t.tween_property(l,"position:y",l.position.y-(18 if mass_mode else 35),.5).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(l,"modulate:a",0.0,.32).set_delay(.18)
	t.tween_callback(l.queue_free)

func _burst(at:Vector2,c:Color,count:int)->void:
	var p:=GPUParticles2D.new()
	p.position=at
	p.amount=count
	p.lifetime=.45
	p.one_shot=true
	p.explosiveness=1.0
	p.emitting=false
	p.z_index=22
	var mat:=ParticleProcessMaterial.new()
	mat.direction=Vector3(0,-1,0)
	mat.spread=180
	mat.initial_velocity_min=40
	mat.initial_velocity_max=110
	mat.gravity=Vector3(0,120,0)
	mat.scale_min=.11
	mat.scale_max=.30
	mat.color=c
	p.process_material=mat
	p.texture=Art.spark_texture()
	p.material=Art.additive_material()
	p.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR
	stage.add_child(p)
	p.speed_scale=speed_multiplier
	p.emitting=true
	_effects.append(p)
	var t:=_track(create_tween().set_speed_scale(speed_multiplier))
	t.tween_interval(.65)
	t.tween_callback(p.queue_free)

func _ring(at:Vector2,col:Color)->void:
	var line:=Line2D.new()
	var pts:=PackedVector2Array()
	for n in range(33):
		var rad=TAU*float(n)/32.0
		pts.append(Vector2(cos(rad)*36,sin(rad)*12))
	line.points=pts
	line.width=3
	line.antialiased=true
	line.default_color=col
	line.position=at
	if mass_mode:line.scale=Vector2(.6,.6)
	line.z_index=22
	stage.add_child(line)
	_effects.append(line)
	var t:=_track(create_tween().set_speed_scale(speed_multiplier))
	t.tween_property(line,"scale",Vector2(1.0,1.0) if mass_mode else Vector2(1.7,1.7),.32)
	t.parallel().tween_property(line,"modulate:a",0.0,.32)
	t.tween_callback(line.queue_free)

func _slash(at:Vector2,col:Color)->void:
	var line:=Line2D.new()
	var arc:=PackedVector2Array()
	for j in 17:
		var u:float=float(j)/16.0
		arc.append(Vector2(lerpf(-34,34,u),lerpf(-26,22,u)-sin(u*PI)*13.0))
	line.points=arc
	line.width=6
	line.width_curve=Art.slash_curve()
	line.antialiased=true
	line.default_color=col
	line.position=at
	line.z_index=22
	stage.add_child(line)
	_effects.append(line)
	var t:=_track(create_tween().set_speed_scale(speed_multiplier))
	t.tween_property(line,"modulate:a",0.0,.24)
	t.parallel().tween_property(line,"scale",Vector2(1.4,1.4),.24)
	t.tween_callback(line.queue_free)

func _bow_projectile(actor:int,target:int,crit:bool)->void:
	if not bodies.has(actor) or not positions.has(target):return
	var sprite:Sprite2D=bodies[actor].get_node_or_null("BaseSprite")
	var size:int=roundi(float(sizes[actor])*2)
	var from:=BowVFX.origin(stage,sprite,rows[actor],size,positions[actor]-Vector2(0,float(sizes[actor])*.52))
	var to:Vector2=positions[target]-Vector2(0,float(sizes[target])*.51)
	var arrow:=BowVFX.make(from,to,crit,mass_mode)
	stage.add_child(arrow);_effects.append(arrow)
	var t:=_track(create_tween().set_speed_scale(speed_multiplier))
	t.tween_property(arrow,"position",to,.18);t.tween_callback(arrow.queue_free)

func _projectile(from:Vector2,to:Vector2,fire:bool)->void:
	var poly:=Sprite2D.new()
	poly.texture=Art.spark_texture()
	poly.material=Art.additive_material()
	poly.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR
	poly.modulate=Color("#ffb270") if fire else Color("#a0fffa")
	poly.scale=Vector2(.65,.65) if mass_mode else Vector2(1.15,1.15)
	poly.position=from
	poly.z_index=22
	stage.add_child(poly)
	_effects.append(poly)
	var t:=_track(create_tween().set_speed_scale(speed_multiplier))
	t.tween_property(poly,"position",to,.18)
	t.tween_callback(poly.queue_free)

func _finish()->void:
	if complete:return
	if is_instance_valid(_ability_layer):_ability_layer.clear()
	running=false
	complete=true
	_update_rows(result.get("units",[]),true)
	for id in bodies:
		_berserker_pose(int(id),"idle")
		bodies[id].position=positions[id]
		bodies[id].scale=Vector2.ONE
		_lean_actor(int(id),0.0)
	active_index=-1
	target_index=-1
	round_n=int(result.get("rounds",round_n))
	var won:bool=int(result.get("winner",0))==0
	title="ПОБЕДА ОТРЯДА" if won else "ОТРЯД ПОТЕРПЕЛ ПОРАЖЕНИЕ"
	narration="Ходов: %d · нанесено %d · выживших: %d"%[round_n,int(result.get("a_damage",0)),int(result.get("left_remaining",0))]
	var card:=PanelContainer.new()
	card.position=Vector2(300,170)
	card.size=Vector2(360,120)
	card.add_theme_stylebox_override("panel",HUD.result_style(GOLD if won else FOE,10))
	card.z_index=30
	card.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var v:=VBoxContainer.new()
	card.add_child(v)
	var heading:=Label.new()
	heading.text=title
	heading.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	heading.add_theme_font_size_override("font_size",24)
	heading.add_theme_color_override("font_color",GOLD if won else FOE)
	v.add_child(heading)
	var sub:=Label.new()
	sub.text=narration
	sub.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size",13)
	sub.add_theme_color_override("font_color",TEXT)
	v.add_child(sub)
	if mass_mode:
		# Outcome is the unchanged real engine result; its card is screen-fixed
		# so a previously panned camera cannot hide it.
		card.position.y=(_mass_hud.summary_height-120.0)*.5
		_mass_hud.add_child(card)
	else:stage.add_child(card)
	if won:_burst(arena_dimensions()*Vector2(.5,180.0/H),GOLD,35)
	visible_events_changed.emit(events.size(),true)
	finished.emit()

func _sigil(at:Vector2,c:Color)->void:
	var ring:=Node2D.new()
	ring.position=at
	ring.z_index=22
	for j in 2:
		var line:=Line2D.new()
		var pts:=PackedVector2Array()
		for n in range(33):
			var a:float=TAU*float(n)/32.0
			pts.append(Vector2(cos(a)*(26+j*10),sin(a)*(26+j*10)*.65))
		line.points=pts
		line.default_color=c.lightened(.10*float(j))
		line.width=2.0
		line.antialiased=true
		ring.add_child(line)
	var diamond:=Line2D.new()
	diamond.points=PackedVector2Array([Vector2(0,-28),Vector2(22,0),Vector2(0,28),Vector2(-22,0),Vector2(0,-28)])
	diamond.default_color=c
	diamond.width=2.0
	diamond.antialiased=true
	ring.add_child(diamond)
	stage.add_child(ring)
	_effects.append(ring)
	var t:=_track(create_tween().set_speed_scale(speed_multiplier))
	t.tween_property(ring,"scale",Vector2(1.5,1.5),.30)
	t.parallel().tween_property(ring,"rotation",.38,.30)
	t.parallel().tween_property(ring,"modulate:a",0.0,.30)
	t.tween_callback(ring.queue_free)
