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
const TeamArcher=preload("res://scripts/team_archer_release.gd")
const TeamVisual=preload("res://scripts/team_ability_visual.gd")
const PreviewMeter=preload("res://scripts/team_prefix_meter.gd")
const SummaryStats=preload("res://scripts/battle_stats_presenter.gd")
const SummaryScheduler=preload("res://scripts/activity_scheduler.gd")
var _preview_meter=PreviewMeter.new()
var _manual_team_summary:Array[Dictionary]=[]
const HUD=preload("res://scripts/battle_hud_skin.gd")
const MassPresentation=preload("res://scripts/mass_actor_presentation.gd")
const ArenaFloor=preload("res://scripts/arena_floor_projection.gd")
const AbilityPresentation=preload("res://scripts/ability_event_presentation.gd")
const ChoicePresentation=preload("res://scripts/manual_choice_presentation.gd")
const AbilityFX=preload("res://scripts/ability_fx.gd")
const Grounded=preload("res://scripts/grounded_actor_visual.gd")
const PlateLayout=preload("res://scripts/team_plate_layout.gd")
const DuelLayout=preload("res://scripts/duel_battle_layout.gd")
const MassTargetFooter=preload("res://scripts/mass_target_footer.gd")
const SmallTargetCue=preload("res://scripts/small_target_cue.gd")
var _plate_geometry=PlateLayout.new()
var _plate_rects:Dictionary={}
var _visible_body_rects:Dictionary={}
var _plate_frame:int=-1
var _plate_draw_phase:bool=false
const Footwork=preload("res://scripts/battle_footwork.gd")
const FloatingCue=preload("res://scripts/battle_floating_cue.gd")
var _footwork_layer:Node2D
var _ability_layer:Node2D
var _team_visual_layer:Node2D
var _named_motion_actors:Dictionary={}
# One current real named Archer event per actor, presentation-only; never saved.
var _archer_shots:Dictionary={}
var _standalone_manual_cursor=AbilityPresentation.new()
const W:float=960.0
const H:float=476.0
# Mass fights own a much larger tactical floor, not a squeezed 60-unit
# version of the 960×476 duel/team scene. Small fights keep their old canvas.
const MASS_W:float=1920.0
const MASS_H:float=1080.0
const MASS_ZOOM_MAX:float=2.6
const MASS_PLATE_WIDTH:float=174.0
const MASS_HUD_TOP:float=46.0
const MASS_HUD_FOOTER:float=51.0
const ALLY=Color("#69bfc4")
const FOE=Color("#d77772")
const GOLD=Color("#d8ac69")
const TEXT=Color("#e6e0d0")
var speed_multiplier:float=1.0
var result:Dictionary={}
var events:Array=[]
var rows:Dictionary={}
var positions:Dictionary={}
var bodies:Dictionary={}
var _small_plates:Dictionary={}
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
var mass_nameplates_detailed:bool=false
# Read-only annotations indexed by canonical actor ID, never merged into rows.
var _actor_presentation:Dictionary={}
var _mass_stats_narrow:FontVariation
var _mass_stats_tight:FontVariation
var _mass_stats_tighter:FontVariation
var _ground_scene:String="arena"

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
		if host._is_duel():DuelLayout.draw_summary(self,host);return
		var hud_rects:Array[Rect2]=[]
		var drawn_summaries:Array[Dictionary]=[]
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
			var label:String=("ГЕРОЙ" if side==0 else "ПРОТИВНИК") if host._is_duel() else ("ВАШ ОТРЯД" if side==0 else "ПРОТИВНИКИ")
			var summary:Dictionary=host._team_summary_for_display(side)
			var summary_text:String="Урон: %s · DPS %s"%[summary.damage_text,summary.dps_text]
			if host._manual:
				summary["text"]=summary_text
				drawn_summaries.append(summary)
			if host.mass_mode:
				# A quiet transparent strip, not a second black banner.
				# Same exact three readable lines, compact fixed header:
				# cap ends at y=46 (including health rail), not over names.
				var side_strip:=Rect2(x,9,284,MASS_HUD_TOP-9.0)
				HUD.plate(self,side_strip,Color(.06,.08,.11,.90),c,true)
				hud_rects.append(side_strip)
				_txt(label,x+8,20,11,c)
				_txt("%d/%d"%[alive[side],total[side]],x+223,20,12,TEXT,50,HORIZONTAL_ALIGNMENT_RIGHT)
				_center("%d / %d HP"%[hps[side],maxs[side]],x+142,31,268,10,TEXT)
				var bar:=Rect2(x+8,44,268,2.0)
				_center(summary_text,x+142,42,268,11,TEXT)
				HUD.health(self,bar,clampf(float(hps[side])/maxf(1,maxs[side]),0,1),c)
			else:
				HUD.plate(self,Rect2(x,10,284,52),HUD.INK,c.darkened(.20),true)
				_txt(label,x+8,24,12,c)
				_txt("%d/%d"%[alive[side],total[side]],x+223,24,12,TEXT,50,HORIZONTAL_ALIGNMENT_RIGHT)
				var bar:=Rect2(x+8,29,268,13)
				HUD.health(self,bar,clampf(float(hps[side])/maxf(1,maxs[side]),0,1),c)
				_center("%d / %d HP"%[hps[side],maxs[side]],x+142,39,268,10,TEXT)
				_center(summary_text,x+142,55,268,11,TEXT)
		# Actual text consumed by the draw calls above, for native QA.
		if host._manual:set_meta("rendered_team_summary",drawn_summaries)
		elif has_meta("rendered_team_summary"):remove_meta("rendered_team_summary")
		var round_rect:=Rect2(389,9,182,36) if host.mass_mode else Rect2(389,10,182,38)
		HUD.plate(self,round_rect,HUD.INK,GOLD.darkened(.18),true)
		if host.mass_mode:hud_rects.append(round_rect)
		_center("ХОД  %02d / %02d"%[host.round_n,host.total_rounds],480,23 if host.mass_mode else 25,176,13,GOLD)
		_center("МАССОВАЯ · %d%%"%roundi(host.zoom_level*100) if host.mass_mode else (("ПОДЗЕМЕЛЬЕ" if host._is_pve() else "ДУЭЛЬ") if host._is_duel() else "КОМАНДНЫЙ БОЙ"),480,37 if host.mass_mode else 40,176,10,TEXT)
		var footer:float=summary_height-51.0 if host.mass_mode else 425.0
		var r:=Rect2(18,footer,924,47 if host.mass_mode else 36)
		HUD.plate(self,r,Color(.045,.065,.083,.94),GOLD.darkened(.25),true)
		# Keep selection and inspection inside the existing footer. The old
		# zoom-hover box covered the field, and all three marks were gold.
		var selected:Dictionary={}
		if host.mass_mode and host._manual and host.target_index in host._valid_targets and host.rows.has(host.target_index):
			selected=MassTargetFooter.line(host.rows[host.target_index],host.actor_presentation(host.target_index),"ЦЕЛЬ: ",font,906,14)
			selected["index"]=host.target_index
		elif not host.mass_mode and host._manual and host.target_index in host._valid_targets and host.rows.has(host.target_index) and host.rows.has(host.active_index):
			selected=SmallTargetCue.summary(host.rows[host.target_index],host.rows[host.active_index],host.rows,Array(host._valid_targets),font,906)
			selected["index"]=host.target_index
		if not host.mass_mode:set_meta("rendered_small_target_summary",selected)
		_center(str(selected.get("text",_short(host.title,95))),480,footer+14.0,906,14,MassTargetFooter.TARGET if not selected.is_empty() else GOLD)
		_center(_short(host.narration,120),480,footer+30.0,906,11,TEXT)
		if host.mass_mode:
			var inspected:Dictionary={}
			if host.rows.has(host.hover_index) and host.hover_index!=host.target_index:
				var row:Dictionary=host.rows[host.hover_index]
				var protected:bool=host._manual and host.rows.has(host.active_index) and int(row.get("side",0))!=int(host.rows[host.active_index].get("side",0)) and int(row.get("hp",0))>0 and host.hover_index not in host._valid_targets
				inspected=MassTargetFooter.line(row,host.actor_presentation(host.hover_index),"Осмотр: ",font,906,10,protected)
				inspected["index"]=host.hover_index
			_center(str(inspected.get("text","Колесо: зум   •   СКМ: панорама   •   ПКМ: вся арена")),480,footer+44.0,906,10,TEXT)
			set_meta("rendered_mass_target",selected)
			set_meta("rendered_mass_inspection",inspected)
			hud_rects.append(r)
			# Audit the actual draw commands, not a separately guessed
			# screen geometry; independent native QA projects these.
			set_meta("rendered_fixed_hud_rects",hud_rects)

	func _draw()->void:
		if host==null:return
		if summary_only:
			if host.mass_mode:_draw_summary()
			return
		var extent:Vector2=host.arena_dimensions()
		if background!=null:draw_texture_rect(background,Rect2(Vector2.ZERO,extent),false)
		else:draw_rect(Rect2(Vector2.ZERO,extent),Color("#142b39"))
		draw_rect(Rect2(Vector2.ZERO,extent),Color(.02,.035,.055,.07 if host.mass_mode else .10))
		draw_rect(Rect2(Vector2.ONE,extent-Vector2(2,2)),Color("#766044"),false,1.0)
		# Soft atmospheric motes across the actual full tactical background.
		var scale_factor:float=extent.x/W
		# A few subtle sky motes disappear from tactical mass floor.
		for i in range(0 if host.mass_mode else 12):
			var x:float=fmod(float(i)*69.872+elapsed*(2.5+float(i%4)),950)+5
			var y:float=96+fmod(float(i)*41.31+sin(elapsed*.8+i)*8,280)
			var col:Color=Color(.68,.91,.85,.13+.14*maxf(0.0,sin(elapsed*2+i)))
			draw_circle(Vector2(x,y)*scale_factor,1.3+float(i%3)*.4,col)
		# The original painted medallion supplies the field center line.
		if not host.mass_mode:_draw_summary()
		# Each actor now owns its actual sole-bound contact shadow. Field
		# draws only background/summary; interactive actor overlay remains.

class Overlay extends Node2D:
	var host:TeamBattleView
	var actor_index:int=-1 # -1 is the unchanged fixed mass overlay.
	var font:Font
	var _name_scrim:StyleBoxFlat
	var _target_scrim:StyleBoxFlat
	var _actor_scrim:StyleBoxFlat
	func _ready()->void:
		# Just two tightly grouped lines. The scrim is intentionally small,
		# translucent, rounded and borderless, not a black nameplate frame.
		_name_scrim=StyleBoxFlat.new();_name_scrim.bg_color=Color(.063,.082,.114,.87)
		_name_scrim.set_corner_radius_all(3)
		_name_scrim.shadow_size=2;_name_scrim.shadow_color=Color(.015,.025,.04,.42)
		_target_scrim=_name_scrim.duplicate();_target_scrim.bg_color=Color(.21,.14,.065,.96)
		_actor_scrim=_name_scrim.duplicate();_actor_scrim.bg_color=Color(.055,.165,.19,.96)
	func _process(_delta:float)->void:queue_redraw()
	func _clip(s:String,max_n:int)->String:
		return s if s.length()<=max_n else s.substr(0,max_n-1)+"…"
	func _fit_px(value:String,width:float,ideal:int,minimum:int)->int:
		var px:int=ideal
		while px>minimum and font.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x>width:px-=1
		return px
	func _mass_text(value:String,p:Vector2,px:int,width:float,col:Color,outline_px:int=2,face:Font=null)->void:
		var f:Font=face if face!=null else font
		draw_string_outline(f,p,value,HORIZONTAL_ALIGNMENT_CENTER,width,px,outline_px,Color(.025,.035,.055,.99))
		draw_string(f,p,value,HORIZONTAL_ALIGNMENT_CENTER,width,px,col)
	func _draw()->void:
		if host==null:return
		host._refresh_plate_layout(true)
		# Fixed mass plates keep their proven no-overlap layout. A moving
		# fighter gets an unobtrusive leader line under all the text.
		if host.mass_mode:
			for id in host.rows:
				var tether:Dictionary=host.mass_nameplate_tether(int(id))
				if tether.is_empty():continue
				var end:Vector2=tether.to
				var start:Vector2=tether.from
				var side:Color=ALLY if int(host.rows[id].get("side",0))==0 else FOE
				draw_line(start,end,Color(side,.46),1.25,true)
				draw_circle(end,2.1,Color(side,.78))
		var draw_ids:Array=[actor_index] if actor_index>=0 else host.rows.keys()
		var rendered_marks:Dictionary={}
		for id in draw_ids:
			if not host.positions.has(id):continue
			var r:Dictionary=host.rows[id]
			# Small plates are transform-linked stage children. Draw their
			# coordinates in the actual body-local frame, not last frame's
			# travelling world offset. Mass still draws home boxes.
			var pos:Vector2=Vector2.ZERO if actor_index>=0 else host.actor_render_position(int(id))
			var s:float=float(host.sizes[id])
			var side:int=int(r.get("side",0))
			var hp:int=int(r.get("hp",0))
			var col:Color=ALLY if side==0 else FOE
			if host.mass_mode:
				# Actual screen-physical font minimum at whole-field fit. Long
				# NICKNAMES alone are elided instead of shrinking the font.
				var box:Rect2=host.mass_nameplate_rect(id)
				if not box.has_area() or not host.mass_label_visible(box):continue
				var values:Dictionary=host.mass_nameplate_fields(id)
				var m:Dictionary=host.mass_text_metrics()
				var stats:Dictionary=host.mass_stats_layout(id)
				var ratio:float=clampf(float(host.shown_hp.get(id,hp))/maxf(1,int(r.get("max_hp",1))),0,1)
				var active:bool=id in [host.active_index,host.target_index,host.hover_index]
				var meta:Dictionary=host.actor_presentation(id)
				var name_color:Color=TEXT if hp>0 else Color("#bac6cb")
				if meta.has("vip_color") and hp>0:name_color=Color(meta["vip_color"]).lerp(Color("#f4eedc"),.30)
				var name_px:int=m["nick_px"];var stat_px:int=m["stats_px"];var outline:int=m["outline_px"]
				var crest:Texture2D=meta.get("guild_crest");var vip_icon:Texture2D=meta.get("vip_icon")
				var icon_size:float=minf(16.0,float(name_px)-2.0)
				var left:float=icon_size+3.0 if crest!=null or meta.has("league_index") else 0.0
				var vip_number:String=str(meta["vip"]) if vip_icon!=null and meta.has("vip") else ""
				var vip_px:int=maxi(12,name_px-3)
				var vip_w:float=ceilf(font.get_string_size(vip_number,HORIZONTAL_ALIGNMENT_LEFT,-1,vip_px).x)+2.0 if not vip_number.is_empty() else 0.0
				var right:float=icon_size+vip_w+5.0 if vip_icon!=null else 0.0
				var nw:float=box.size.x-left-right-8.0
				var nick:String=str(values["nick"])
				while font.get_string_size(nick,HORIZONTAL_ALIGNMENT_LEFT,-1,name_px).x>nw and nick.length()>1:
					nick=nick.trim_suffix("…").substr(0,nick.trim_suffix("…").length()-1)+"…"
				var name_w:float=minf(nw,ceilf(font.get_string_size(nick,HORIZONTAL_ALIGNMENT_LEFT,-1,name_px).x)+2.0)
				var group_w:float=name_w+left+right
				var group_x:float=box.get_center().x-group_w*.5
				var combined_w:float=minf(box.size.x,maxf(group_w,float(stats["render_width"]))+8.0)
				var y:float=box.position.y
				var pill:=Rect2(box.get_center().x-combined_w*.5,y,combined_w,box.size.y-4.5)
				var mark:Dictionary=MassTargetFooter.marker(int(id),host.active_index,host.target_index if host.target_index in host._valid_targets else -1,host.hover_index) if host._manual else {}
				var mark_role:String=str(mark.get("role",""))
				var mark_color:Color=mark.get("color",GOLD)
				draw_style_box(_target_scrim if mark_role=="target" else (_actor_scrim if mark_role=="actor" else _name_scrim),pill)
				if mark_role in ["target","actor"]:
					# Stay inside the existing plate envelope: no bigger badge,
					# no covering adjacent characters with a targeting decal.
					draw_rect(pill.grow(-1),mark_color,false,2.0 if mark_role=="target" else 1.5)
				elif active:
					draw_line(pill.position+Vector2(3,1),pill.position+Vector2(pill.size.x-3,1),mark_color,1.2,true)
				if not mark.is_empty():rendered_marks[int(id)]={"role":mark_role,"color":mark_color}
				if crest!=null:
					var icon_rect:=Rect2(group_x,y+2,icon_size,icon_size)
					draw_texture_rect(crest,icon_rect,false,Color(1,1,1,.97 if hp>0 else .52))
					if meta.get("guild_rank_id","") in ["leader","deputy","officer","veteran"]:
						var rank_color:Color=Color(meta.get("guild_rank_color",TEXT))
						draw_rect(icon_rect.grow(.5),rank_color,false,1.3)
						# One small rank underline, actual rank metadata only.
						draw_line(icon_rect.position+Vector2(1,icon_size+1),icon_rect.position+Vector2(icon_size-1,icon_size+1),rank_color,1.4,true)
					if meta.has("league_index"):
						# A compact league diamond at the crest corner retains
						# the actual PvP rank even when a guild crest is shown.
						var badge:=icon_rect.end-Vector2(1.0,1.0)
						var rank_c:Color=Color(meta.get("league_color",TEXT))
						var rr:float=3.0
						draw_colored_polygon(PackedVector2Array([badge+Vector2(0,-rr),badge+Vector2(rr,0),badge+Vector2(0,rr),badge+Vector2(-rr,0)]),rank_c)
				elif meta.has("league_index"):
					var badge:=Vector2(group_x+icon_size*.5,y+2+icon_size*.5);var rank_c:Color=meta.get("league_color",TEXT)
					var r0:float=icon_size*.40
					draw_colored_polygon(PackedVector2Array([badge+Vector2(0,-r0),badge+Vector2(r0,0),badge+Vector2(0,r0),badge+Vector2(-r0,0)]),Color(rank_c,.95))
				if vip_icon!=null:
					var icon_x:float=group_x+left+name_w+2
					draw_texture_rect(vip_icon,Rect2(icon_x,y+2,icon_size,icon_size),false,Color(1,1,1,.94 if hp>0 else .5))
					if not vip_number.is_empty():
						var vip_col:Color=Color(meta.get("vip_color",GOLD)).lerp(Color("#fff0cf"),.36) if hp>0 else Color("#aab8bf")
						_mass_text(vip_number,Vector2(icon_x+icon_size+1,y+float(name_px)-1),vip_px,vip_w,vip_col,outline)
				_mass_text(nick,Vector2(group_x+left,y+float(name_px)),name_px,name_w,name_color,outline)
				# The exact level/GS/current/max HP remains on ONE readable row.
				# Tighten only glyph spacing if necessary; never shrink stat size.
				var stat_w:float=float(stats["width"]);var sx:float=float(stats["x_scale"])
				# Extreme numeric widths condense horizontally only, preserving
				# actual font height and every digit, with full uncondensed hover.
				draw_set_transform(Vector2(box.get_center().x,y+float(name_px+stat_px+2)),0,Vector2(sx,1.0))
				_mass_text(str(stats["text"]),Vector2(-stat_w*.5,0),stat_px,stat_w,Color("#ecf2f2") if hp>0 else Color("#b9c9cc"),outline,stats["face"])
				draw_set_transform(Vector2.ZERO)
				if host.mass_nameplates_detailed and int(m["tag_px"])>=9:
					var tags:PackedStringArray=[]
					if meta.has("vip"):tags.append("VIP %d"%meta["vip"])
					if meta.has("guild_rank"):tags.append(str(meta["guild_rank"]))
					if meta.has("league"):tags.append(str(meta["league"]))
					if not tags.is_empty():
						var tag:String=" · ".join(tags);var tag_px:int=m["tag_px"];var tw:float=box.size.x-8.0
						while font.get_string_size(tag,HORIZONTAL_ALIGNMENT_LEFT,-1,tag_px).x>tw and tag.length()>1:tag=tag.trim_suffix("…").substr(0,tag.trim_suffix("…").length()-1)+"…"
						_mass_text(tag,Vector2(box.position.x+4,y+float(name_px+stat_px+tag_px+3)),tag_px,tw,Color("#e8d6a5"),outline)
				var bar_w:float=minf(108.0,combined_w-8.0)
				var bar:=Rect2(box.get_center().x-bar_w*.5,box.end.y-3.6,bar_w,3.3)
				draw_rect(bar.grow(.65),Color(.02,.035,.05,.97));draw_rect(bar,Color(.055,.085,.10,.9))
				draw_rect(Rect2(bar.position,Vector2(bar.size.x*ratio,bar.size.y)),Color(col,.97 if hp>0 else .40))
				if int(r.get("shield",0))>0:draw_rect(Rect2(bar.position-Vector2(0,1.3),Vector2(bar.size.x*clampf(float(r["shield"])/maxf(1,int(r.get("max_hp",1))),0,1),1.2)),Color("#b5e7ff"))
				if active:
					for k in [-1,1]:
						var bx:float=bar.get_center().x+float(k)*(bar_w*.5+3)
						draw_line(Vector2(bx,bar.position.y-2),Vector2(bx,bar.end.y+2),mark_color,1.5,true)
				continue
			var w:float=host.small_plate_width(int(id))
			var plate_rect:Rect2=host.small_nameplate_rect(int(id))
			if not plate_rect.has_area():
				set_meta("rendered_local_rect",Rect2());continue
			var anchor:Vector2=host.small_nameplate_anchor(int(id))
			if actor_index>=0:
				pos=anchor-position
				set_meta("rendered_local_anchor",pos)
				set_meta("rendered_local_rect",Rect2(plate_rect.position-position,plate_rect.size))
			else:pos=anchor
			var y:float=pos.y
			if not host.mass_mode:
				var link:Dictionary=host.team_nameplate_tether(int(id),plate_rect)
				if not link.is_empty():
					draw_line(Vector2(link.from)-position,Vector2(link.to)-position,Color(col,.66),1.0,true)
					draw_circle(Vector2(link.to)-position,1.7,Color(col,.84))
			var active:bool=id in [host.active_index,host.target_index,host.hover_index]
			var edge:Color=GOLD if active else col.darkened(.24)
			if host._manual and id==host.active_index and id!=host.target_index:edge=ALLY
			var visuals:Dictionary=r.get("cosmetic_visuals",{})
			var frame:Dictionary=visuals.get("frame",{})
			if str(frame.get("style","none"))!="none" and not active:edge=Color.html(str(frame.get("color","d4b68f")))
			var fields:Dictionary=host.small_nameplate_fields(int(id))
			var name_text:String=fields.nick
			var name_px:int=16 if host._is_duel() else 13
			var meta:Dictionary=host.actor_presentation(int(id)) if not host._is_duel() else {}
			var crest:Texture2D=meta.get("guild_crest")
			var vip_icon:Texture2D=meta.get("vip_icon")
			var vip_number:String=str(meta.get("vip","")) if vip_icon!=null else ""
			var vip_w:float=ceilf(font.get_string_size(vip_number,HORIZONTAL_ALIGNMENT_LEFT,-1,9).x)+2.0 if not vip_number.is_empty() else 0.0
			var left_w:float=13.0 if crest!=null or meta.has("league_index") else 0.0
			var right_w:float=12.0+vip_w if vip_icon!=null else 0.0
			var name_w:float=w-8-left_w-right_w
			while font.get_string_size(name_text,HORIZONTAL_ALIGNMENT_LEFT,-1,name_px).x>name_w and name_text.length()>1:
				name_text=name_text.trim_suffix("…").substr(0,name_text.trim_suffix("…").length()-1)+"…"
			var bar:=Rect2(pos.x-w*.5+7,y+3,w-14,2.7)
			var badge:=Rect2(pos.x-w*.5,y-38,w,44)
			var mark:Dictionary=SmallTargetCue.role(int(id),r,host.active_index,host.rows.get(host.active_index,{}),host.target_index,host.hover_index,Array(host._valid_targets),host._manual)
			var marked:bool=mark.get("role","") in ["target","actor"]
			# Retain the prior automatic-replay/cosmetic frame behavior. In a
			# pending manual choice, only the true target and actor get frames.
			HUD.nameplate(self,badge,mark.get("color",edge) if marked else edge,marked if host._manual and not host._valid_targets.is_empty() else active)
			SmallTargetCue.draw(self,badge,mark)
			if not mark.is_empty():mark["rect"]=badge
			set_meta("rendered_small_target_cue",mark)
			var name_pos:=Vector2(pos.x-w*.5+4+left_w,y-24)
			var name_color:Color=TEXT if hp>0 else Color("#9baab5")
			if hp>0 and meta.has("vip_color"):name_color=Color(meta.vip_color).lerp(Color("#fff0cf"),.34)
			if crest!=null:
				var icon_rect:=Rect2(badge.position+Vector2(4,4),Vector2(11,11))
				draw_texture_rect(crest,icon_rect,false,Color(1,1,1,.95 if hp>0 else .5))
				if meta.has("guild_rank_color"):draw_rect(icon_rect,Color(meta.guild_rank_color),false,.8)
			if meta.has("league_index"):
				var rank_at:=badge.position+(Vector2(14,14) if crest!=null else Vector2(9,9))
				var rank_col:Color=Color(meta.get("league_color",TEXT))
				draw_colored_polygon(PackedVector2Array([rank_at+Vector2(0,-2.5),rank_at+Vector2(2.5,0),rank_at+Vector2(0,2.5),rank_at+Vector2(-2.5,0)]),rank_col)
			if vip_icon!=null:
				var icon_pos:=Vector2(badge.end.x-4-right_w,y-34)
				draw_texture_rect(vip_icon,Rect2(icon_pos,Vector2(10,10)),false)
				HUD.text(self,font,icon_pos+Vector2(10,9),vip_number,HORIZONTAL_ALIGNMENT_CENTER,vip_w,9,name_color)
			HUD.text(self,font,name_pos,name_text,HORIZONTAL_ALIGNMENT_CENTER,name_w,name_px,name_color)
			# Numeric fields retain every digit at minimum readable height;
			# very large actual values are narrowed horizontally only.
			var detail:String=fields.detail
			if not host._is_duel() and int(r.get("group_size",1))>1:detail+=" · %d/%d"%[r.get("alive_count",1),r.get("group_size",1)]
			var stat_px:int=13 if host._is_duel() else 10
			var text_w:float=maxf(w-8,ceilf(font.get_string_size(detail,HORIZONTAL_ALIGNMENT_LEFT,-1,stat_px).x)+2)
			draw_set_transform(Vector2(pos.x,y-12),0,Vector2((w-8)/text_w,1))
			HUD.text(self,font,Vector2(-text_w*.5,0),detail,HORIZONTAL_ALIGNMENT_CENTER,text_w,stat_px,Color("#daccb5"))
			draw_set_transform(Vector2.ZERO)
			var ratio:float=clampf(float(host.shown_hp.get(id,hp))/maxf(1,int(r.get("max_hp",1))),0,1)
			HUD.health(self,bar,ratio,col,clampf(float(r.get("shield",0))/maxf(1,int(r.get("max_hp",1))),0,1))
			var hp_label:String=fields.hp
			var hp_px:int=13 if host._is_duel() else 10
			var hp_w:float=maxf(bar.size.x,ceilf(font.get_string_size(hp_label,HORIZONTAL_ALIGNMENT_LEFT,-1,hp_px).x)+2)
			draw_set_transform(Vector2(pos.x,y-1),0,Vector2(bar.size.x/hp_w,1))
			HUD.text(self,font,Vector2(-hp_w*.5,0),hp_label,HORIZONTAL_ALIGNMENT_CENTER,hp_w,hp_px,Color("#f2f4ef"))
			draw_set_transform(Vector2.ZERO)
			var wing:Dictionary=visuals.get("wing",{})
			if str(wing.get("style","none"))!="none":
				var wc:Color=Color.html(str(wing.get("color","99dddf")))
				draw_circle(badge.end-Vector2(5,20),2.3,wc)
			var ef:Array=r.get("effects",[])
			if active and host._is_duel():
				for j in mini(4,ef.size()):
					var rr:=Rect2(bar.position.x+j*13,y+8,12,12)
					draw_texture_rect(Art.status_icon(str(ef[j]),24),rr,false)
			if host._is_duel() and int(r.get("group_size",1))>1:
				draw_string_outline(font,Vector2(bar.position.x,y+32),"%d/%d отряд"%[r.get("alive_count",1),r.get("group_size",1)],HORIZONTAL_ALIGNMENT_CENTER,w,10,2,Color("#081117"))
				draw_string(font,Vector2(bar.position.x,y+32),"%d/%d отряд"%[r.get("alive_count",1),r.get("group_size",1)],HORIZONTAL_ALIGNMENT_CENTER,w,10,col)

		if host.mass_mode:set_meta("rendered_manual_mass_marks",rendered_marks)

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

func mass_text_metrics()->Dictionary:
	var window_h:float=float(get_window().size.y)
	var wanted_nick:float=maxf(12.0,15.0*window_h/1080.0)
	var wanted_stats:float=maxf(9.0,12.0*window_h/1080.0)
	# Native 1080/1440 capture demonstrates CanvasItem screen transform is
	# pre-stretch in canvas_items mode. Multiply the separate real viewport
	# stretch once to obtain measured physical pixels, not logical size.
	var pre_stretch:float=absf(stage.get_screen_transform().get_scale().x) if is_instance_valid(stage) else 1.0
	var viewport_stretch:float=absf(get_viewport().get_stretch_transform().get_scale().x)
	var physical_scale:float=pre_stretch*maxf(.01,viewport_stretch)
	var fit_scale:float=maxf(.01,physical_scale/maxf(1.0,zoom_level))
	var nick_px:int=clampi(ceili(wanted_nick/fit_scale),17,24)
	var stats_px:int=clampi(ceili(wanted_stats/fit_scale),13,18)
	var compact_h:float=float(nick_px+stats_px+8)
	var detailed_h:float=minf(56.0,compact_h+12.0)
	var tag_px:int=clampi(int(detailed_h)-nick_px-stats_px-9,0,11)
	return {"nick_px":nick_px,"stats_px":stats_px,"outline_px":clampi(roundi(1.5/maxf(.1,fit_scale)),1,3),"height":detailed_h if mass_nameplates_detailed else compact_h,"tag_px":tag_px,"physical_scale":physical_scale,"fit_scale":fit_scale,"actual_nick_px":nick_px*physical_scale,"actual_stats_px":stats_px*physical_scale,"wanted_nick_px":wanted_nick,"wanted_stats_px":wanted_stats}

# In small fights the plate and hit-test follow the body actually on
# screen, not its formation home. All 60 mass plate boxes remain fixed.
func actor_render_position(index:int)->Vector2:
	if bodies.has(index) and is_instance_valid(bodies[index]):return bodies[index].position
	return positions.get(index,Vector2.ZERO)

func small_plate_width(index:int)->float:
	if not sizes.has(index):return 108.0
	if _is_duel():return DuelLayout.plate_width(rows.get(index,{}))
	return 132.0 if rows.size()<=4 else 112.0

func small_nameplate_fields(index:int)->Dictionary:
	if not rows.has(index):return {}
	var r:Dictionary=rows[index]
	return {"nick":str(r.get("nick","—")),"detail":"ур.%s · ГС %s"%[str(r.get("level","—")),str(r.get("gear_score","—"))],"hp":"%s/%s"%[str(r.get("hp","—")),str(r.get("max_hp","—"))]}

func small_plate_lift(index:int,width:float)->float:
	if mass_mode or index!=active_index or not positions.has(index):return 0.0
	var p:Vector2=actor_render_position(index)
	if p.distance_to(positions[index])<6.0:return 0.0
	var y:float=p.y-float(sizes[index])-9.0
	for other in rows:
		if other==index or int(rows[other].get("hp",0))<=0:continue
		var b:Vector2=actor_render_position(int(other))
		var ow:float=small_plate_width(int(other))
		var by:float=b.y-float(sizes[other])-9.0
		if absf(p.x-b.x)<(width+ow)*.5+3.0 and absf(y-by)<44.0:return 46.0
	return 0.0

func small_nameplate_anchor(index:int)->Vector2:
	if not sizes.has(index):return Vector2.ZERO
	var box:Rect2=small_nameplate_rect(index)
	return Vector2(box.get_center().x,box.position.y+38.0) if box.has_area() else Vector2.ZERO

func small_nameplate_rect(index:int)->Rect2:
	if not sizes.has(index):return Rect2()
	# Do not re-solve against a later tween position between frames. Input,
	# draw and post-draw checks all use the exact last rendered world boxes.
	if not _plate_rects.has(index):_refresh_plate_layout()
	return _plate_rects.get(index,Rect2())

# Real opaque raster envelope at the actual current transform; include
# visible pack sprites and attached wings, but not translucent aura/FX.
func actor_visible_bounds(index:int)->Rect2:
	var out:Rect2=Rect2()
	if not bodies.has(index) or not is_instance_valid(bodies[index]):return out
	var sprites:Array[Sprite2D]=_pack_sprites(index)
	var rig:Node2D=bodies[index].get_node_or_null("EquippedCosmetics")
	if is_instance_valid(rig):
		var wing:Sprite2D=rig.get_node_or_null("Wing")
		if not is_instance_valid(wing):wing=rig.get("wing")
		if is_instance_valid(wing) and wing.visible:sprites.append(wing)
	for sp in sprites:
		if not is_instance_valid(sp) or sp.modulate.a<=.15:continue
		var used:Rect2=_plate_geometry.visible_sprite_bounds(sp,stage)
		if used.has_area():out=out.merge(used) if out.has_area() else used
	return out

func _refresh_plate_layout(drawing:bool=false)->void:
	if rows.is_empty():return
	var frame:int=Engine.get_process_frames()
	if _plate_frame==frame and (_plate_draw_phase or not drawing):return
	_plate_frame=frame;_plate_draw_phase=drawing
	_visible_body_rects.clear()
	var preferred:Dictionary={}
	var mass_plate_height:float=float(mass_text_metrics()["height"]) if mass_mode else 0.0
	for id in rows:
		var body:Rect2=actor_visible_bounds(int(id))
		if not body.has_area():
			var p:Vector2=actor_render_position(int(id));var s:float=float(sizes[id])
			body=Rect2(p-Vector2(s*.34,s),Vector2(s*.68,s))
		_visible_body_rects[id]=body
		if mass_mode:
			var at:Vector2=positions[id];var ps:=Vector2(MASS_PLATE_WIDTH,mass_plate_height)
			preferred[id]=Rect2(at-Vector2(ps.x*.5,float(sizes[id])+ps.y+3.0),ps)
		else:
			var w:float=small_plate_width(int(id))
			var x:float=actor_render_position(int(id)).x-w*.5
			# Manual human duel attacks can crouch and then stand in one frame.
			# Reserve a genuine lower floor band across those pose transitions;
			# the planted sole is stable, while the actual opaque envelope still
			# guards against lower-reaching weapons. The same collision solver and
			# exact actor tether keep each plate distinct. Automatic replay retains
			# its original upper preferences and bottom recap, and PvE/team/mass
			# layouts remain byte-for-byte unchanged.
			var duel_floor:bool=_manual and _is_duel() and not _is_pve()
			var below:bool=not _is_duel() and Vector2(positions[id]).y>340.0 and body.end.y+7.0+44.0<=422.0
			var py:float=body.end.y+7.0 if below else body.position.y-51.0
			if duel_floor:py=maxf(body.end.y+7.0,maxf(Vector2(positions[id]).y,actor_render_position(int(id)).y)+35.0)
			preferred[id]=Rect2(x,py,w,44.0)
	var safe:=Rect2(5,44,950,379) if _is_duel() else Rect2(5,64,950,359)
	# Only the manual human duel has no internal recap after y425. The
	# footer-free space to y468 prevents a low weapon from forcing a plate
	# to the actor's flank, where the next upright pose could cover it.
	if _manual and _is_duel() and not _is_pve():safe=Rect2(5,44,950,424)
	if mass_mode:safe=_mass_hud_safe_world()
	_plate_rects=PlateLayout.place(preferred,_visible_body_rects,safe,[active_index,target_index,hover_index],.25 if mass_mode else 3.0)

# Fixed summary bars use a different camera/scale than the tactical floor.
# Measure the real view-local strips, then convert to the whole-field
# logical world. Zoom/pan must not reassign the home label arrangement.
func _mass_hud_safe_world()->Rect2:
	var extent:=Vector2(MASS_W,MASS_H)
	var f:float=maxf(.001,minf(size.x/MASS_W,size.y/MASS_H))
	var base:Vector2=(size-extent*f)*.5
	var top:float=MASS_HUD_TOP*_mass_hud.scale.y+_mass_hud.position.y
	var bottom:float=(_mass_hud.summary_height-MASS_HUD_FOOTER)*_mass_hud.scale.y+_mass_hud.position.y
	var y0:float=clampf((top-base.y)/f+4.0,7.0,MASS_H-72.0)
	var y1:float=clampf((bottom-base.y)/f-4.0,y0+56.0,MASS_H-7.0)
	return Rect2(7.0,y0,MASS_W-14.0,y1-y0)

func team_nameplate_tether(index:int,box:Rect2)->Dictionary:
	if not box.has_area():return {}
	var body:Rect2=_visible_body_rects.get(index,Rect2())
	if not body.has_area():return {}
	var at:Vector2=actor_render_position(index)
	var from:Vector2=box.get_center()
	var dest:Vector2=Vector2(at.x,body.get_center().y).clamp(body.position,body.end)
	if from.y<body.position.y:
		from.y=box.end.y;dest.y=body.position.y
	elif from.y>body.end.y:
		from.y=box.position.y;dest.y=body.end.y
	elif from.x<body.position.x:
		from.x=box.end.x;dest.x=body.position.x
	else:
		from.x=box.position.x;dest.x=body.end.x
	from.x=clampf(dest.x,box.position.x+3,box.end.x-3) if dest.y!=body.get_center().y else from.x
	if from.distance_to(dest)<12.0 and absf(box.get_center().x-at.x)<4.0:return {}
	return {"from":from,"to":dest}

## Actual drawn small-name layer transform, not just expected arithmetic.
## A raw native acceptance samples this AFTER frame_post_draw while moving.
func small_plate_render_error(index:int)->float:
	var plate:Node2D=_small_plates.get(index) as Node2D
	var body:Node2D=bodies.get(index) as Node2D
	if not is_instance_valid(plate) or not is_instance_valid(body) or not plate.has_meta("rendered_local_anchor"):return INF
	var anchor:Vector2=plate.get_meta("rendered_local_anchor")
	var rendered:Vector2=stage.to_local(plate.to_global(anchor))
	return rendered.distance_to(small_nameplate_anchor(index))

func mass_nameplate_tether(index:int)->Dictionary:
	if not mass_mode or not positions.has(index):return {}
	var box:Rect2=mass_nameplate_rect(index)
	if not mass_label_visible(box):return {}
	var live:Vector2=actor_render_position(index)
	# Default mass placements and modest in-place leans read naturally;
	# tethers are reserved for genuine movement or lateral badge relocation.
	if absf(box.get_center().x-live.x)<8.0 and Vector2(positions[index]).distance_to(live)<10.0:return {}
	return team_nameplate_tether(index,box)

func mass_nameplate_rect(index:int)->Rect2:
	if not mass_mode or not positions.has(index):return Rect2()
	if not _plate_rects.has(index):_refresh_plate_layout()
	return _plate_rects.get(index,Rect2())

# At whole-field fit preserve the verified sixty-plate layout exactly.
# During pan/zoom hide partially occluded plates behind fixed HUD strips
# instead of offering broken text, with full actual hover readout below.
func mass_label_visible(box:Rect2)->bool:
	if not box.has_area():return false
	if not mass_mode or zoom_level<=1.001 or not is_instance_valid(stage) or not is_instance_valid(_mass_hud):return true
	var local:=Rect2(stage.position+box.position*stage.scale,box.size*stage.scale)
	var top:float=MASS_HUD_TOP*_mass_hud.scale.y
	var bottom:float=size.y-55.0*_mass_hud.scale.y
	var safe:=Rect2(3.0,top,maxf(0.0,size.x-6.0),maxf(0.0,bottom-top))
	return safe.encloses(local)

func mass_stats_layout(index:int)->Dictionary:
	if not rows.has(index):return {}
	var r:Dictionary=rows[index];var m:Dictionary=mass_text_metrics();var px:int=m["stats_px"]
	var row:Array=[str(r.get("level","—")),str(r.get("gear_score","—")),str(r.get("hp","—")),str(r.get("max_hp","—"))]
	var text:String="ур.%s · ГС%s · %s/%s"%row
	var f:Font=stage.font;var limit:float=MASS_PLATE_WIDTH-8.0
	if f.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x>limit:text="ур.%s·ГС%s·%s/%s"%row
	if f.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x>limit:
		if _mass_stats_narrow==null:_mass_stats_narrow=FontVariation.new();_mass_stats_narrow.base_font=f;_mass_stats_narrow.spacing_glyph=-1
		f=_mass_stats_narrow
	if f.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x>limit:
		if _mass_stats_tight==null:_mass_stats_tight=FontVariation.new();_mass_stats_tight.base_font=stage.font;_mass_stats_tight.spacing_glyph=-2
		f=_mass_stats_tight
	if f.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x>limit:
		if _mass_stats_tighter==null:_mass_stats_tighter=FontVariation.new();_mass_stats_tighter.base_font=stage.font;_mass_stats_tighter.spacing_glyph=-3
		f=_mass_stats_tighter
	var width:float=ceilf(f.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x)+2.0
	var x_scale:float=minf(1.0,limit/maxf(1.0,width))
	# Any extremely long exact future values stay within this actor's
	# geometry without ellipsis or reducing the physical font height.
	return {"text":text,"face":f,"width":width,"render_width":width*x_scale,"x_scale":x_scale,"fits":x_scale>=.999}

func set_actor_presentation(metadata:Dictionary)->void:
	_actor_presentation=metadata.duplicate(true)

func actor_presentation(index:int)->Dictionary:
	if not rows.has(index):return {}
	return _actor_presentation.get(str(rows[index].get("id","")),{})

func set_mass_nameplates_detailed(enabled:bool)->void:
	mass_nameplates_detailed=enabled
	_plate_frame=-1

func mass_nameplate_fields(index:int)->Dictionary:
	if not rows.has(index):return {}
	var r:Dictionary=rows[index]
	return {"nick":str(r.get("nick","—")),
		"detail":"ур. %s · ГС %s"%[str(r.get("level","—")),str(r.get("gear_score","—"))],
		"hp":"%s/%s HP"%[str(r.get("hp","—")),str(r.get("max_hp","—"))]}

func _fit()->void:
	if not is_instance_valid(stage):return
	_plate_frame=-1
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
	_preview_meter.reset()
	_manual_team_summary.clear()
	_archer_shots.clear() # stage children and tweens are retired immediately below
	_named_motion_actors.clear()
	if is_instance_valid(_ability_layer):_ability_layer.clear()
	_ability_layer=null
	if is_instance_valid(_team_visual_layer):_team_visual_layer.clear()
	_team_visual_layer=null
	if is_instance_valid(_footwork_layer):_footwork_layer.clear()
	_footwork_layer=null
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
	_small_plates.clear()
	positions.clear()
	sizes.clear()
	shown_hp.clear()
	_plate_rects.clear();_visible_body_rects.clear();_plate_frame=-1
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

func _set_ground_backdrop(initial:Array)->void:
	_ground_scene=_background(initial)
	stage.background=ArenaFloor.reframe(Art.background(_ground_scene),_ground_scene,mass_mode)
	_backfill.texture=stage.background

func ground_contains(at:Vector2)->bool:
	return ArenaFloor.contains(at,arena_dimensions(),_ground_scene,mass_mode)

# Only established row-based results may use the unified replay. Do not
# reinterpret historical aggregate-only snapshots or invent unit indices.
static func has_canonical_rows(battle_result:Dictionary)->bool:
	var initial:Variant=battle_result.get("initial_units",[])
	if not initial is Array or initial.size()<2:return false
	var seen:Dictionary={}
	for row in initial:
		if not row is Dictionary or not row.get("index") is int or not row.get("side") in [0,1] or seen.has(row.index):return false
		seen[row.index]=true
	return true

func _is_duel()->bool:
	return rows.size()==2 and not mass_mode

func _is_pve()->bool:
	for row in rows.values():
		if bool(row.get("is_enemy",false)):return true
	return false

# A multi-creature combat row has one canonical HP/event cursor. Its extra
# figures depict only the recorded group count, never extra selectable units.
# The primary sprite stays at the front for exact projectile/contact geometry.
func _pack_sprites(id:int)->Array[Sprite2D]:
	var out:Array[Sprite2D]=[]
	if not bodies.has(id) or not is_instance_valid(bodies[id]):return out
	var sprite:Sprite2D=bodies[id].get_node_or_null("BaseSprite")
	if is_instance_valid(sprite):out.append(sprite)
	for child in bodies[id].get_children():
		if child is Sprite2D and child.has_meta("pack_member"):out.append(child)
	return out

func _sync_pack(id:int)->void:
	var alive:int=clampi(int(rows[id].get("alive_count",1)),0,int(rows[id].get("group_size",1)))
	var sprites:Array[Sprite2D]=_pack_sprites(id)
	for i in sprites.size():
		if i==0:continue
		sprites[i].modulate.a=1.0 if i<alive else .12
		var shadow:Node2D=sprites[i].get_meta("pack_shadow",null) as Node2D
		if is_instance_valid(shadow):shadow.modulate.a=1.0 if i<alive else .16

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
		var sp_size:float=188.0 if bool(row.get("boss",false)) else (145.0 if initial.size()==2 and int(row.get("group_size",1))==1 else 132.0)
		var pack_size:int=clampi(int(row.get("group_size",1)),1,5) if not mass_mode else 1
		if pack_size>1:sp_size=114.0
		var mirror:float=1.0 if side==0 else -1.0
		if mass_mode:
			# Actual rank 0 faces the opponent. 3 ranks × 2 staggered files ×
			# 5 depth lanes leave room for every sprite AND its own nameplate.
			# Full world is ~2× each dimension; artwork itself is larger than before.
			var depth:int=clampi(int(row.get("formation_row",ord/10)),0,2)
			var column:int=clampi(int(row.get("formation_col",ord%10)),0,9)
			var lane:int=column/2
			var file:int=column%2
			var rank_x:float=[780.0,490.0,200.0][depth]
			# Exact released c4e5 glyph-safe geometry, unchanged.
			var diagonal:float=(float(lane)-2.0)*3.0+(float(file)-.5)*150.0
			x=rank_x+diagonal if side==0 else MASS_W-rank_x-diagonal
			# Preserve the released five lane separations and all actual
			# body sizes. The compact screen-fixed summary now clears
			# their top labels without pushing actors into adjacent lanes.
			y=256.0+float(lane)*158.0+float(file)*64.0+float(depth%2)*4.0
			sp_size=clampf(88.0+(y-264.0)*.014,88.0,98.0)
		elif initial.size()==2:
			var duel_geometry:Vector3=DuelLayout.actor_geometry(row,side)
			x=duel_geometry.x;y=duel_geometry.y;sp_size=duel_geometry.z
		elif count>=2:
			var depth:int=clampi(int(row.get("formation_row",0)),0,2)
			var col:int=int(row.get("formation_col",0))
			var row_count:int=maxi(1,int(rank_counts.get(Vector2i(side,depth),1)))
			var geometry:Vector3=PlateLayout.geometry(side,depth,col,row_count,count)
			x=geometry.x;y=geometry.y;sp_size=geometry.z
			if pack_size>1:sp_size=minf(sp_size,114.0)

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
		# Back-file members share the exact same row, skin and current count;
		# distinct grounded formations remain legible on a duel canvas.
		for member in range(1,pack_size):
			var companion:=Sprite2D.new()
			companion.name="PackMember%d"%member
			companion.texture=sprite.texture
			companion.scale=Vector2(.44,.44)
			companion.flip_h=sprite.flip_h
			companion.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR
			companion.set_meta("pack_member",member)
			var floor:=Vector2(-mirror*(28.0+float(member-1)*31.0),-12.0+float(member%2)*18.0)
			if initial.size()==2:floor=DuelLayout.pack_floor(member,pack_size,side)
			Grounded.plant(companion,row,roundi(sp_size*2),"idle",floor)
			var shadow_pivot:=Node2D.new()
			shadow_pivot.position=floor
			body.add_child(shadow_pivot)
			Grounded.attach_shadow(shadow_pivot,sp_size*.52,ALLY if side==0 else FOE,false)
			companion.set_meta("pack_shadow",shadow_pivot)
			body.add_child(companion)
		body.add_child(sprite)
		WeaponGlow.attach(sprite,row,roundi(sp_size*2),int(row.get("avatar",0)),"idle",not mass_mode)
		var rig=CosmeticRigScript.new()
		rig.name="EquippedCosmetics"
		body.add_child(rig)
		# Beta11 appearance rig takes the exact live sprite transform. The
		# older optional signature remains usable on historic source-only builds.
		if rig.has_method("_sync_body"):rig.call("configure",row,roundi(sp_size*2),side==1,sprite)
		else:rig.configure(row,roundi(sp_size*2),side==1)
		rig.scale=Vector2(.5,.5)
		rig.set_speed(speed_multiplier)
		stage.add_child(body)
		bodies[id]=body
		_sync_pack(id)
		if int(row.get("hp",0))<=0:
			body.modulate=Color(.42,.42,.49,.35)
		_sync_ground_shadow(id)
	if mass_mode:
		var overlay:=Overlay.new()
		overlay.name="MassNameplateOverlay"
		overlay.host=self
		overlay.font=stage.font
		overlay.z_index=20
		stage.add_child(overlay)
	else:
		# Each plate has a stable actor index and an identity-transform
		# stage origin. Do not parent it to a moving actor or use a
		# RemoteTransform2D: transforms can change after _draw, displacing
		# a previously composed local rect relative to the hit-test box.
		for id in bodies:
			var plate:=Overlay.new()
			plate.actor_index=int(id);plate.host=self;plate.font=stage.font
			plate.name="SmallNameplate%d"%id;plate.z_index=20;plate.position=Vector2.ZERO
			stage.add_child(plate);_small_plates[id]=plate

func play(battle_result:Dictionary)->void:
	_standalone_manual_cursor.reset()
	_ensure()
	_clear()
	result=battle_result
	var initial:Array=result.get("initial_units",result.get("units",[]))
	if initial.is_empty():return
	_layout(initial)
	_set_ground_backdrop(initial)
	events=result.get("events",[])
	event_ndx=0
	round_n=0
	total_rounds=int(result.get("rounds",0))
	title="Бой начинается" if _is_duel() else "Отряды вступают в бой"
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

# Manual summaries come from the same authoritative committed reports and
# canonical duration as the separate live fighter meter. Replay retains its
# original prefix/event-time semantics; neither path mutates the snapshot.
func _project_manual_team_summary(snapshot:Dictionary)->void:
	_manual_team_summary.clear()
	if not snapshot.get("ok",false) or not snapshot.get("events") is Array or snapshot.events.size()!=event_ndx or not snapshot.get("units") is Array or snapshot.units.size()!=rows.size():return
	var logical:Variant=snapshot.get("canonical_duration")
	if not (logical is int or logical is float) or not is_finite(float(logical)) or float(logical)<0.0:return
	var elapsed:int=SummaryScheduler.duration_ms(snapshot)
	if elapsed<0:return
	if float(logical)==0.0 and not snapshot.has("winner"):elapsed=0
	var reports:Array=[]
	var seen:Dictionary={}
	for unit in snapshot.units:
		if not unit is Dictionary or not unit.get("index") is int or seen.has(unit.index) or not rows.has(unit.index) or not unit.get("side") in [0,1] or not unit.get("report") is Dictionary:return
		var report:Dictionary=unit.report
		if report.get("index")!=unit.index or report.get("id")!=unit.get("id") or report.get("side")!=unit.side or rows[unit.index].get("id")!=unit.get("id") or rows[unit.index].get("side")!=unit.side:return
		var damage:Variant=SummaryStats.counter(report,"damage")
		if damage==null:return
		seen[unit.index]=true
		reports.append({"side":unit.side,"metrics":report})
	for side in [0,1]:
		var damage:Variant=SummaryStats.side_total(reports,side,"damage")
		var dps:Variant=SummaryStats.metric({"damage":damage},"dps",elapsed)
		_manual_team_summary.append({"side":side,"damage":damage,"dps":dps,"damage_text":SummaryStats.formatted(damage,"damage"),"dps_text":SummaryStats.formatted(dps,"dps"),"canonical_elapsed_ms":elapsed,"visible_events":event_ndx,"authoritative":damage!=null})

func _team_summary_for_display(side:int)->Dictionary:
	if not _manual:return {"damage_text":str(_preview_meter.damage[side]),"dps_text":_preview_meter.dps(side)}
	if side<_manual_team_summary.size():return _manual_team_summary[side].duplicate()
	# Missing or invalid authoritative counters are not estimated from replay.
	return {"side":side,"damage":null,"dps":null,"damage_text":"—","dps_text":"—","canonical_elapsed_ms":-1,"visible_events":event_ndx,"authoritative":false}

func show_snapshot(snapshot:Dictionary,presentation_start:int=-1)->void:
	_ensure()
	_clear()
	var units:Array=snapshot.get("units",[])
	if units.is_empty():return
	_layout(units)
	_set_ground_backdrop(units)
	round_n=int(snapshot.get("rounds",0))
	total_rounds=round_n
	active_index=int(snapshot.get("choice",{}).get("actor_index",-1))
	target_index=int(snapshot.get("choice",{}).get("recommended_target",-1))
	title="Выберите цель и способность" if bool(snapshot.get("waiting",false)) else "Следующий ход"
	var es:Array=snapshot.get("events",[])
	# Only the already committed manual prefix; no next event or local clock.
	events=es;event_ndx=es.size()
	_preview_meter.advance(events,event_ndx)
	narration=str(es.back().get("text","")) if not es.is_empty() else "Отряды готовы"
	running=false
	complete=false
	_manual=true
	if not _is_duel():_project_manual_team_summary(snapshot)
	_valid_targets.clear()
	var choice:Dictionary=snapshot.get("choice",{})
	for id in ChoicePresentation.legal_by_target(choice):_valid_targets.append(int(id))
	target_index=ChoicePresentation.selected_target(choice,-1)
	_fit()
	# New actual suffix only, never repeat a redraw. Standalone views may
	# display their newest genuine round once without a persisted session.
	var start:int=presentation_start
	if start<0:start=_standalone_manual_cursor.advance(snapshot,"team-view:%d"%get_instance_id(),true)
	start=clampi(maxi(start,es.size()-6),0,es.size())
	var recent:Array=AbilityPresentation.prefix_cues(snapshot,start)
	# In a small manual duel, a later committed reply can invalidate
	# actual projectile/weapon contact. A heavy attack can also be dropped
	# behind later passive heal labels. Play the chosen entered attack
	# first, then that already-committed reply. This delays cosmetics only; the same
	# complete prefix, live meter and next canonical choice are present.
	if _is_duel() and not mass_mode:
		for i in recent.size():
			var item:Dictionary=recent[i];var cue:Dictionary=item.cue
			if i>=recent.size()-1 or not (cue.get("style") in ["arcane_orb","arrow"] or _solo_heavy(cue) or _solo_dagger(cue) or _solo_steel(cue)) or int(cue.get("actor",-1))!=active_index or not rows.has(active_index) or int(rows[active_index].get("side",1))!=0 or int(rows[active_index].get("hp",0))<=0:continue
			var rest:Array=recent.slice(i+1)
			if not rest.any(func(r):return r.event.get("actor")!=active_index and r.event.get("kind") in ["attack","miss"]):continue
			# Retain the same bounded three highlights. The earlier real
			# shot gets one; the latest two actual reply cues follow it.
			# The Warrior often has heal and reflect after the counter;
			# preserve its actual direct opponent reply as one of the two.
			if _solo_steel(cue) and rest.size()>2:
				var actual_reply:Dictionary={}
				for later in rest:
					if later.event.get("actor")!=active_index and later.event.get("kind") in ["attack","miss"]:actual_reply=later
				if not actual_reply.is_empty() and actual_reply!=rest.back():rest=[actual_reply,rest.back()]
			if cue.style=="arrow":cue["ordered_solo_reply"]=true
			_present_manual_suffix([item],1)
			var generation:int=_generation
			var delay:Tween=_track(create_tween().set_speed_scale(speed_multiplier))
			delay.tween_interval(BowVFX.MEASURED_DRAW+BowVFX.MEASURED_FLIGHT+BowVFX.MEASURED_REPLY_GAP if cue.style=="arrow" else (.72 if _solo_heavy(cue) else (.56 if _solo_dagger(cue) else (.63 if _solo_steel(cue) else .48))))
			delay.tween_callback(func():
				if generation==_generation and _manual and not complete:_present_manual_suffix(rest,2)
			)
			return
	_present_manual_suffix(recent,3)

func _present_manual_suffix(recent:Array,highlight_limit:int)->void:
	var moved:Dictionary={};var highlighted:int=0;var close_contact_used:bool=false
	for i in range(recent.size()-1,-1,-1):
		var item:Dictionary=recent[i];var ev:Dictionary=item.event;var cue:Dictionary=item.cue
		var actor:int=int(ev.get("actor",-1))
		if not moved.has(actor) and moved.size()<3 and str(ev.get("kind","")) in ["attack","miss"]:
			moved[actor]=true
			var near_melee:bool=highlighted<highlight_limit and _mass_front_contact(cue)
			var flew:bool=_mass_actor_motion(ev,cue,int(item.index),highlighted<highlight_limit and (not near_melee or not close_contact_used))
			if near_melee and bool(cue.get("team_direct_defer_label",false)):close_contact_used=true
			if not cue.is_empty():cue["external_arrow"]=flew
		if highlighted<highlight_limit:
			_mass_effect(ev,cue,int(item.index));highlighted+=1
		elif moved.has(actor) and not _named_direct(cue):_ability_emit(cue,"windup")

func set_target(index:int)->void:
	if index in _valid_targets:
		target_index=index

func _unit_at(local:Vector2,legal_only:bool=false)->int:
	var best:int=-1
	var distance:float=10000.0
	var candidates:Array=Array(_valid_targets) if legal_only else rows.keys()
	if mass_mode:
		if zoom_level>1.001:
			var screen:Vector2=stage.position+local*stage.scale
			var top:float=MASS_HUD_TOP*_mass_hud.scale.y
			var bottom:float=size.y-55.0*_mass_hud.scale.y
			if screen.y<top or screen.y>bottom:return -1
	for id in rows:
		var plate:Rect2=mass_nameplate_rect(int(id)) if mass_mode else small_nameplate_rect(int(id))
		if plate.has_area() and (not mass_mode or mass_label_visible(plate)) and plate.has_point(local):
			return int(id) if id in candidates else -1
	for id in candidates:
		if not positions.has(id):continue
		var p:Vector2=actor_render_position(int(id))-Vector2(0,float(sizes[id])*.42)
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
			if int(row.get("shield",0))>0:tooltip_text+="\nЩит: %d"%int(row["shield"])
			if _manual and active_index>=0 and int(row.get("side",0))!=int(rows.get(active_index,{}).get("side",0)) and int(row.get("hp",0))>0 and hover_index not in _valid_targets:tooltip_text+="\nЗащищён линией: нет доступной способности."
			var effects:Array=row.get("effects",[])
			if not effects.is_empty():tooltip_text+="\nЭффекты: "+", ".join(effects.map(func(e):return str(e)))
			for line in MassPresentation.tooltip_lines(actor_presentation(hover_index)):tooltip_text+="\n"+line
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
	if is_instance_valid(_team_visual_layer):_team_visual_layer.set_speed(speed_multiplier)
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

# Explicit post-pose sync only. Idle cosmetic processing owns its own
# regular frame sync; avoid doing two identical 60-actor passes per frame.
func _sync_cosmetic_pose(id:int)->void:
	if not bodies.has(id) or not is_instance_valid(bodies[id]):return
	var rig:Node2D=bodies[id].get_node_or_null("EquippedCosmetics")
	if is_instance_valid(rig) and rig.has_method("_sync_body"):rig.call("_sync_body")

func _lean_actor(id:int,angle:float)->void:
	if not bodies.has(id) or not is_instance_valid(bodies[id]):return
	var body:Node2D=bodies[id]
	var sprite:Sprite2D=body.get_node_or_null("BaseSprite")
	if is_instance_valid(sprite):Grounded.set_lean(sprite,angle)
	for companion in _pack_sprites(id):
		if companion!=sprite:Grounded.set_lean(companion,angle*.67)
	var rig:Node2D=body.get_node_or_null("EquippedCosmetics")
	# The anchored Beta11 rig mirrors the actual planted/leaning sprite;
	# never add angle a second time on the same transform.
	if is_instance_valid(rig) and not rig.has_method("_sync_body"):rig.rotation=angle
	_sync_cosmetic_pose(id)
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
	_sync_cosmetic_pose(id)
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

func _ability_emit(cue:Dictionary,phase:String,anchors:Dictionary={})->void:
	if cue.is_empty() or not positions.has(cue.actor) or not positions.has(cue.target):return
	if not anchors.is_empty() and not bool(anchors.get("verified",false)):return
	if not is_instance_valid(_ability_layer):
		_ability_layer=AbilityFX.new();stage.add_child(_ability_layer)
	_ability_layer.mass=mass_mode;_ability_layer.set_speed(speed_multiplier)
	var a:Vector2=positions[cue.actor]-Vector2(0,float(sizes[cue.actor])*.50)
	var b:Vector2=positions[cue.target]-Vector2(0,float(sizes[cue.target])*.48)
	var render_cue:Dictionary=cue
	if not anchors.is_empty():
		a=anchors.from;b=anchors.to
		render_cue=cue.duplicate(true);render_cue["visual_event_index"]=int(anchors.event)+1;render_cue["external_arrow"]=true
	_ability_layer.add_cue(render_cue,a,b,phase,.60 if mass_mode else 1.0)

# Exact named class/skill only. Legacy unnamed/generic routes are deliberately
# unchanged; no claim that an unverified generic arrow is a named release.
# New named routes are render-only and exact raw class/skill. Legacy/status
# routes still use their released generic layer. Never infer a named effect.
func _named_direct(cue:Dictionary)->bool:
	return not cue.is_empty() and rows.has(cue.get("actor")) and rows.has(cue.get("target")) and TeamVisual.named(cue,rows[cue.actor])

func _entered_direct(ev:Dictionary,cue:Dictionary,index:int)->bool:
	return _named_direct(cue) and TeamVisual.entered(events,event_ndx,index,ev,cue,rows[cue.actor],rows[cue.target])

func _team_visual()->Node2D:
	if not is_instance_valid(_team_visual_layer):
		_team_visual_layer=TeamVisual.new();_team_visual_layer.mass=mass_mode;stage.add_child(_team_visual_layer)
	_team_visual_layer.set_speed(speed_multiplier)
	return _team_visual_layer

# Tween motion runs after the ordinary overlay process; a same-frame
# changed raster/transform must request a fresh draw, not reuse geometry
# measured before the actual contact or recovery pose.
func _redraw_mass_motion_plates()->void:
	if not mass_mode or not is_instance_valid(stage):return
	var overlay:Node2D=stage.get_node_or_null("MassNameplateOverlay")
	if is_instance_valid(overlay):
		_plate_frame=-1
		overlay.queue_redraw()

func _mark_motion(actor:int,index:int,cue:Dictionary,phase:String,move:Vector2,u:float,paint:bool)->void:
	if not bodies.has(actor) or not is_instance_valid(bodies[actor]):return
	var body:Node2D=bodies[actor]
	body.set_meta("motion_event",index);body.set_meta("motion_phase",phase)
	_redraw_mass_motion_plates()
	if not paint:return
	if not is_instance_valid(_footwork_layer):
		_footwork_layer=Footwork.new();_footwork_layer.mass=mass_mode;stage.add_child(_footwork_layer)
	_footwork_layer.set_frame(actor,index,str(cue.style),phase,body.position,move,u,float(sizes[actor]))

func _retire_motion(actor:int,index:int)->void:
	if bodies.has(actor) and is_instance_valid(bodies[actor]) and bodies[actor].get_meta("motion_event",-1)==index:
		bodies[actor].remove_meta("motion_event");bodies[actor].remove_meta("motion_phase")
	if is_instance_valid(_footwork_layer):_footwork_layer.retire(actor,index)
	_redraw_mass_motion_plates()

func _safe_step(actor:int,start:Vector2,dest:Vector2)->Vector2:
	# Neither anticipation nor short defensive shifts pass through
	# neighbouring live feet. Only known floor strips are checked.
	var axis:Vector2=(dest-start).normalized()
	var travel:float=start.distance_to(dest)
	if travel<.01:return start
	for id in bodies:
		if id==actor or int(rows[id].get("hp",0))<=0:continue
		var other:Vector2=bodies[id].position-start
		var along:float=other.dot(axis)
		var radius:float=.20*(float(sizes[actor])+float(sizes[id]))
		if along>0.0 and absf(other.cross(axis))<radius:travel=minf(travel,maxf(0.0,along-radius))
	var p:Vector2=start+axis*travel
	if _ground_scene=="arena" and not ground_contains(p):return start
	if _ground_scene!="arena" and _is_duel() and not ArenaFloor.duel_corridor(p,arena_dimensions(),_ground_scene):return start
	return p

func _direct_scale(cue:Dictionary)->float:
	var p:Dictionary=TeamVisual.profile(str(cue.get("style","")))
	var relative:float=clampf(float(sizes.get(cue.get("actor"),132.0))/132.0,.62,1.0)
	return clampf(float(p.get("fx_scale",1.0))*relative*(.77 if mass_mode else 1.0),.40,.60 if mass_mode else 1.0)

func _direct_geometry(cue:Dictionary,index:int,margin:float=0.0)->Dictionary:
	if index<0 or index>=event_ndx or index>=events.size() or not _entered_direct(events[index],cue,index) or not bodies.has(cue.actor) or not bodies.has(cue.target):return {}
	var actor_sprite:Sprite2D=bodies[cue.actor].get_node_or_null("BaseSprite")
	var target_sprite:Sprite2D=bodies[cue.target].get_node_or_null("BaseSprite")
	var source_info:Dictionary=TeamVisual.source(stage,actor_sprite,rows[cue.actor],roundi(float(sizes[cue.actor])*2),str(cue.style))
	var anchors:Dictionary=TeamVisual.landing(stage,target_sprite,bodies[cue.target],float(sizes[cue.target]),source_info,cue,margin)
	if not anchors.is_empty():anchors.merge({"event":index,"actor":cue.actor,"target":cue.target,"kind":cue.kind,"skill":cue.skill},true)
	return anchors

func _direct_visual_impact(cue:Dictionary,index:int,anchors:Dictionary)->void:
	if is_instance_valid(_team_visual_layer):_team_visual_layer.retire(index)
	if not _named_direct(cue) or anchors.is_empty() or not bodies.has(cue.target):return
	var target_sprite:Sprite2D=bodies[cue.target].get_node_or_null("BaseSprite")
	_team_visual().impact(index,cue,anchors,_direct_scale(cue),target_sprite)

func _direct_pose(actor:int,pose:String)->bool:
	if not rows.has(actor) or not bodies.has(actor):return false
	if str(rows[actor].get("class_id","")) in ["berserker","archer"]:return _berserker_pose(actor,pose)
	var sprite:Sprite2D=bodies[actor].get_node_or_null("BaseSprite")
	if not is_instance_valid(sprite):return false
	var row:Dictionary=rows[actor];var skin:int=int(row.get("avatar",0));var size:int=roundi(float(sizes[actor])*2)
	if pose!="idle" and not Art.has_pose(row,pose,skin):return false
	sprite.texture=Art.base_sprite(row,size,skin) if pose=="idle" else Art.sprite_pose(row,pose,size,skin)
	Grounded.replant(sprite,row,size,pose);WeaponGlow.attach(sprite,row,size,skin,pose,not mass_mode);_sync_ground_shadow(actor);_sync_cosmetic_pose(actor)
	return true

# Only the selected player's actual, approved two-handed basic artwork in
# manual arena duels receives the uncompressed heavy choreography. Teams,
# autoplay, enemy moves, different abilities and missing art stay unchanged.
func _solo_heavy(cue:Dictionary)->bool:
	if not (_manual and _is_duel() and _ground_scene=="arena" and cue.get("style")=="great_swing" and cue.get("actor")==active_index and rows.has(active_index)):return false
	var row:Dictionary=rows[active_index]
	return int(row.get("side",1))==0 and str(row.get("class_id",""))=="berserker" and _named_direct(cue) and Art.has_pose(row,"attack",int(row.get("avatar",0)))

# The approved Assassin usually has only its original standing raster.
# Give the selected, genuinely entered basic dagger a swift grounded lunge
# rather than inventing a second attack frame or borrowing another outfit.
func _solo_dagger(cue:Dictionary)->bool:
	if not (_manual and _is_duel() and _ground_scene=="arena" and cue.get("style")=="quick_blade" and cue.get("actor")==active_index and rows.has(active_index)):return false
	var row:Dictionary=rows[active_index]
	return int(row.get("side",1))==0 and str(row.get("class_id",""))=="assassin" and _named_direct(cue) and Art.weapon_mask(row,roundi(float(sizes[active_index])*2),int(row.get("avatar",0)),"idle")!=null

# Warrior has the real sword mask, but ordinarily no alternate pose.
# Give the selected basic a shield-led advance, not a fictional swing
# raster. Keep the actual opaque blade as the source for every contact.
func _solo_steel(cue:Dictionary)->bool:
	if not (_manual and _is_duel() and _ground_scene=="arena" and cue.get("style")=="steel_slice" and cue.get("actor")==active_index and rows.has(active_index)):return false
	var row:Dictionary=rows[active_index]
	return int(row.get("side",1))==0 and str(row.get("class_id",""))=="warrior" and _named_direct(cue) and Art.weapon_mask(row,roundi(float(sizes[active_index])*2),int(row.get("avatar",0)),"idle")!=null

# Advance along the actual painted-ground formation segment, never vertically
# lift the cutout. If another actor blocks the path or true geometry does not
# permit contact, keep the short weight transfer and truthful label instead.
func _direct_advance(cue:Dictionary,anchors:Dictionary,move:Vector2,compact:bool)->Vector2:
	var actor:int=int(cue.actor);var target:int=int(cue.target)
	var start:Vector2=bodies[actor].position
	if anchors.is_empty() or move.is_zero_approx():return start
	var p:Dictionary=TeamVisual.profile(str(cue.style))
	var cap:float=75.0 if compact else (230.0 if rows.size()<=2 else 132.0)
	# In mass, only one selected front-to-front actual melee highlight may
	# approach the opponent along the checked floor. All other actors keep
	# their compact weight transfer and immutable formation slots.
	if compact and mass_mode:cap=210.0
	# The two genuine large duel sprites have more checked floor space.
	# The same target-foot separation and exact measured blade gap cap it.
	if compact and _solo_heavy(cue):cap=180.0
	# Short blades have to close to the actual edge. Permit no extra
	# lunge for unknown/missing masks; retain the bounded floor segment.
	var quick:bool=compact and _solo_dagger(cue) and anchors.get("source_kind")=="weapon_mask"
	if quick:cap=204.0
	# The real lowered sword lies nearer the warrior's own feet than a
	# dagger. The shield leads the close step; still bound foot separation.
	var steel:bool=compact and _solo_steel(cue) and anchors.get("source_kind")=="weapon_mask"
	if steel:cap=224.0
	if _ground_scene!="arena" and not _is_duel():cap=minf(cap,62.0) # preserve existing PvE team composition
	var gap:float=maxf(3.0,float(p.gap)*_direct_scale(cue))
	var travel:float=clampf((Vector2(anchors.to)-Vector2(anchors.from)).dot(move)-gap,0.0,cap)
	var target_foot:Vector2=bodies[target].position
	travel=minf(travel,maxf(0.0,(target_foot-start).dot(move)-(.18 if steel else (.22 if quick else .27))*(float(sizes[actor])+float(sizes[target]))))
	for id in bodies:
		if id==actor or id==target or int(rows[id].get("hp",0))<=0:continue
		var other:Vector2=bodies[id].position-start
		var along:float=other.dot(move)
		var radius:float=.32*(float(sizes[actor])+float(sizes[id]))
		if along>0.0 and absf(other.cross(move))<radius:travel=minf(travel,maxf(0.0,along-radius))
	var dest:Vector2=start+move*travel
	if _ground_scene=="arena" and not ground_contains(dest):return start
	if _ground_scene!="arena" and _is_duel() and not ArenaFloor.duel_corridor(dest,arena_dimensions(),_ground_scene):return start
	return dest

# A distinct anticipation/release/recovery for each named class ability;
# fixed artwork/foot pivots, bounded team movement and exact impact callback.
# Manual is only an already-committed suffix and stays on a short cosmetic
# timeline. No live choice, host deadline or canonical time is delayed.
func _schedule_direct(t:Tween,ev:Dictionary,cue:Dictionary,index:int,compact:bool,paint:bool,done:Callable)->bool:
	if not _entered_direct(ev,cue,index) or _named_archer(cue):return false
	var actor:int=int(cue.actor);var target:int=int(cue.target)
	var body:Node2D=bodies[actor];var sprite:Sprite2D=body.get_node_or_null("BaseSprite")
	var start:Vector2=positions[actor];var move:Vector2=(Vector2(positions[target])-start).normalized()
	var p:Dictionary=TeamVisual.profile(str(cue.style));var ranged:bool=str(rows[actor].get("class_id",""))=="mage"
	var exact_pose:bool=str(rows[actor].get("class_id",""))=="berserker" and Art.has_pose(rows[actor],"attack",int(rows[actor].get("avatar",0)))
	var quick:bool=_solo_dagger(cue)
	var steel:bool=_solo_steel(cue)
	if steel:
		# Deliberate shield-first weight transfer, distinct from the
		# dagger dash and the heavier full two-handed lunge.
		p.merge({"anticipation":.140,"strike":.160,"hold":.090,"recovery":.200,"back":11.0,"lean_back":.045,"lean_forward":.135},true)
	if quick:
		# Quicker than the heavy swing: a light preload, accelerating
		# blade lunge and short nimble return, still on the same foot pivots.
		p.merge({"anticipation":.132,"strike":.145,"hold":.070,"recovery":.190,"back":9.0,"lean_back":.065,"lean_forward":.170},true)
	var face:float=-1.0 if is_instance_valid(sprite) and sprite.flip_h else 1.0
	var lean_back:float=-face*float(p.lean_back)
	var lean_forward:float=face*float(p.lean_forward)
	# The compact non-mass Mage bolt needs enough real screen frames to
	# read preparation, single flight and contact separately. The bigger
	# allowance is only for the existing cosmetic Tween, never domain time.
	var heavy:bool=_solo_heavy(cue)
	var visual_budget:float=.70 if heavy else (.54 if quick else (.60 if steel else (.48 if not mass_mode and ranged and cue.style=="arcane_orb" else .26)))
	var factor:float=minf(1.0,visual_budget/(float(p.anticipation)+float(p.strike)+float(p.hold)+float(p.recovery))) if compact else 1.0
	var back:Vector2=_safe_step(actor,start,start-move*float(p.back)*(.64 if compact and not heavy else 1.0))
	var initial_z:int=body.z_index
	var key:Dictionary={"from":back,"to":start,"anchors":{},"began":false,"restored":false}
	_named_motion_actors[actor]=index
	var g:int=_generation
	var charge:bool=false
	if paint:
		var actor_row:Dictionary=rows[actor]
		var charge_source:Dictionary=TeamVisual.source(stage,sprite,actor_row,roundi(float(sizes[actor])*2),str(cue.style))
		charge=_team_visual().anticipate(index,cue,charge_source,sprite,_direct_scale(cue))
	t.tween_method(func(u:float):
		if g!=_generation or complete or not is_instance_valid(body):return
		var q:float=smoothstep(0.0,1.0,u)
		body.position=start.lerp(back,q)
		# Two-handed windup pivots the genuine sole and weapon together.
		_lean_actor(actor,lean_back*q)
		_mark_motion(actor,index,cue,"anticipation",move,u,paint)
		if charge and is_instance_valid(_team_visual_layer):_team_visual_layer.progress(index,u)
	,0.0,1.0,float(p.anticipation)*factor)
	t.tween_callback(func():
		if g!=_generation or complete or not (running or _manual):return
		if is_instance_valid(_team_visual_layer):_team_visual_layer.retire(index)
		if exact_pose:_direct_pose(actor,"attack")
		elif ranged:_direct_pose(actor,"cast")
		elif Art.has_pose(rows[actor],"attack",int(rows[actor].get("avatar",0))):_direct_pose(actor,"attack")
		if ranged:_lean_actor(actor,lean_forward*.42)
		var anchors:Dictionary=_direct_geometry(cue,index,65.0 if compact else 7.0)
		key.anchors=anchors;key.from=body.position
		var reach:Dictionary=anchors
		var depth:Vector2=Vector2.ZERO
		if (quick or steel) and anchors.get("source_kind")=="weapon_mask" and is_instance_valid(sprite):
			# Measure the real blade at the final planted lean, not the
			# recoiled position. Restore now; only the Tween draws motion.
			var pre_lean:float=sprite.rotation
			# The shield bearer steps into the adjacent near-floor lane on
			# contact. This keeps both bodies/feet distinct with the actual
			# low sword reaching the enemy's visible boot, not through a torso.
			var pre_position:Vector2=body.position
			if steel and cue.kind=="attack" and ground_contains(pre_position+Vector2(0,24)):body.position+=Vector2(0,24)
			_lean_actor(actor,lean_forward)
			var posed:Dictionary=_direct_geometry(cue,index,65.0)
			var advance_depth:Vector2=body.position-pre_position
			body.position=pre_position
			_lean_actor(actor,pre_lean)
			if posed.get("source_kind")=="weapon_mask":reach=posed;depth=advance_depth
		key.to=_safe_step(actor,body.position,start+move*(3.0 if compact else 6.0)) if ranged else _direct_advance(cue,reach,move,compact)+depth
		if _ground_scene=="arena" and not ground_contains(key.to):key.to=start
		if paint and not anchors.is_empty():
			var target_sprite:Sprite2D=bodies[target].get_node_or_null("BaseSprite")
			key.began=_team_visual().begin(index,cue,anchors,_direct_scale(cue),sprite,target_sprite)
	)
	t.tween_method(func(u:float):
		if g!=_generation or complete or not is_instance_valid(body):return
		var q:float=Footwork.strike(str(cue.style),u)
		body.position=Vector2(key.from).lerp(Vector2(key.to),q)
		# The real near-floor step draws in front, not with the distant
		# enemy's sword painted over the foreground warrior's face.
		if steel:body.z_index=maxi(initial_z,bodies[target].z_index+1) if body.position.y>start.y+2.0 else initial_z
		_lean_actor(actor,lerpf(lean_forward*.42 if ranged else lean_back,lean_forward,q))
		_mark_motion(actor,index,cue,"strike",move,u,paint)
		if bool(key.began) and is_instance_valid(_team_visual_layer):_team_visual_layer.progress(index,u)
	,0.0,1.0,float(p.strike)*factor)
	t.tween_callback(func():
		if g!=_generation or complete or not (running or _manual):return
		var impact_anchors:Dictionary={}
		if paint:
			if ranged:
				if bool(key.began) and is_instance_valid(_team_visual_layer) and _team_visual_layer.flight_valid(index):impact_anchors=key.anchors
			else:impact_anchors=_direct_geometry(cue,index)
		_mark_motion(actor,index,cue,"contact",move,1.0,paint)
		done.call(impact_anchors)
	)
	t.tween_interval(float(p.hold)*factor)
	t.tween_method(func(u:float):
		if g!=_generation or complete or not is_instance_valid(body):return
		body.position=Vector2(key.to).lerp(start,u)
		if steel:body.z_index=maxi(initial_z,bodies[target].z_index+1) if body.position.y>start.y+2.0 else initial_z
		# Recover stance before the final planted rest; attack art does not
		# slide through the entire return as a rigid duplicate silhouette.
		if u>=.46 and not bool(key.restored):
			key.restored=true;_direct_pose(actor,"idle")
		_lean_actor(actor,lerpf(lean_forward,0.0,u))
		_mark_motion(actor,index,cue,"recovery",move,u,paint)
	,0.0,1.0,float(p.recovery)*factor).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	t.tween_callback(func():
		if g!=_generation or complete or not is_instance_valid(body):return
		_direct_pose(actor,"idle");_lean_actor(actor,0.0)
		if steel:body.z_index=initial_z
		_retire_motion(actor,index)
		if _named_motion_actors.get(actor)==index:_named_motion_actors.erase(actor)
	)
	if not compact:t.tween_interval(float(p.rest))
	return true

func _named_archer(cue:Dictionary)->bool:
	return not cue.is_empty() and rows.has(cue.get("actor")) and rows.has(cue.get("target")) and TeamArcher.named(cue,rows[cue["actor"]])

func _retire_archer(actor:int,restore_idle:bool)->void:
	var old:Dictionary=_archer_shots.get(actor,{})
	if old.is_empty():return
	var arrow:Node2D=old.get("arrow") as Node2D
	if is_instance_valid(arrow):
		arrow.hide();_effects.erase(arrow)
		if not arrow.is_queued_for_deletion():arrow.queue_free()
	_archer_shots.erase(actor)
	if is_instance_valid(_team_visual_layer):_team_visual_layer.retire(int(old.event))
	_retire_motion(actor,int(old.event))
	if restore_idle and bodies.has(actor):_berserker_pose(actor,"idle");_lean_actor(actor,0.0)

func _shot_current(shot:Dictionary)->bool:
	if shot.is_empty() or int(shot.get("generation",-1))!=_generation or complete or not (running or _manual):return false
	var current:Dictionary=_archer_shots.get(int(shot.actor),{})
	return not current.is_empty() and current.event==shot.event and current.target==shot.target and current.generation==shot.generation

func _prepare_archer(ev:Dictionary,cue:Dictionary,event_index:int,paint:bool=true)->Dictionary:
	# Production paths pass the exact in-scope raw index. In manual/mass the
	# prefix is already committed; in sequential replay _step entered this
	# exact event and will publish it at its normal impact boundary.
	if not _named_archer(cue) or event_index<0 or event_index>=event_ndx or event_index>=events.size() or events[event_index]!=ev:return {}
	var actor:int=int(cue.actor);var target:int=int(cue.target)
	if ev.get("actor")!=actor or ev.get("target")!=target or ev.get("kind")!=cue.kind or ev.get("skill")!=cue.skill or not bodies.has(actor) or not bodies.has(target) or int(rows[actor].get("hp",0))<=0:return {}
	_retire_archer(actor,true)
	var shot:Dictionary={"actor":actor,"target":target,"event":event_index,"generation":_generation,"drawn":_berserker_pose(actor,"attack"),"miss":str(ev.kind)=="miss","arrow":null,"anchors":{},"flight_valid":false,"paint":paint,"cue":cue.duplicate(true)}
	_archer_shots[actor]=shot
	return shot

func _launch_archer(shot:Dictionary)->void:
	if not _shot_current(shot) or not bool(shot.drawn):return
	var actor:int=int(shot.actor);var target:int=int(shot.target)
	var sprite:Sprite2D=bodies[actor].get_node_or_null("BaseSprite")
	var target_sprite:Sprite2D=bodies[target].get_node_or_null("BaseSprite")
	var size:int=roundi(float(sizes[actor])*2)
	var origin:Dictionary=TeamArcher.draw_origin(stage,sprite,rows[actor],size)
	# Measure the real draw mask first. Both the exact approved idle texture
	# and its opaque sole are restored before the airborne shaft is visible.
	var released:bool=_berserker_pose(actor,"idle")
	_lean_actor(actor,0.0)
	# In a mass batch only its selected actual Archer gets one shaft. The
	# other committed shots keep their draw/release and canonical labels.
	if mass_mode and not bool(shot.paint):return
	if not released or not is_instance_valid(sprite) or sprite.texture!=Art.base_sprite(rows[actor],size,int(rows[actor].get("avatar",0))) or Grounded.planted_error(sprite)>.05 or origin.is_empty() or int(rows[actor].get("hp",0))<=0:return
	var a:Vector2=origin.point
	var desired:Vector2=bodies[target].position-Vector2(0,float(sizes[target])*.48)
	# Concurrent committed motion can approach the flight path. Leave room
	# for the current renderer's bounded depth motion; every whiff frame
	# also checks the actual current target bounds without changing HP.
	# The explicitly ordered manual solo reply cannot lunge into this
	# shaft until after the resolved visual. Retain the full 44-unit actual
	# raster clearance and live check, without the unnecessary extra 65px
	# movement allowance that used to make a miss fizzle at the bow.
	var ordered:bool=bool(shot.cue.get("ordered_solo_reply",false)) and _manual and _is_duel() and not mass_mode
	var margin:float=26.0 if mass_mode else (65.0 if _manual and not ordered else 10.0)
	var landing:Dictionary=TeamArcher.landing(stage,target_sprite,a,desired,bool(shot.miss),margin)
	if landing.is_empty():return
	var b:Vector2=landing.to
	var measured:bool=_manual and not mass_mode and _is_duel() and shot.cue.style=="arrow"
	var arrow:Node2D=BowVFX.make_measured(a,b) if measured else BowVFX.make(a,b,false,mass_mode) # no future crit before impact
	arrow.set_meta("team_archer_event",int(shot.event));arrow.set_meta("team_archer_actor",actor);arrow.set_meta("team_archer_target",target)
	arrow.set_meta("team_archer_from",a);arrow.set_meta("team_archer_to",b);arrow.set_meta("team_archer_origin_alpha",float(origin.alpha))
	arrow.set_meta("team_archer_target_alpha",float(landing.alpha));arrow.set_meta("team_archer_miss",bool(shot.miss));arrow.set_meta("team_archer_release_idle",true)
	_effects=_effects.filter(func(n):return is_instance_valid(n) and not n.is_queued_for_deletion())
	stage.add_child(arrow);_effects.append(arrow)
	landing["from"]=a;landing["event"]=int(shot.event);landing["source_alpha"]=origin.alpha
	landing.merge({"actor":actor,"target":target,"kind":shot.cue.kind,"skill":shot.cue.skill},true)
	shot.arrow=arrow;shot.anchors=landing;shot.flight_valid=true
	if bool(shot.paint):
		_team_visual().begin(int(shot.event),shot.cue,landing,_direct_scale(shot.cue),null,target_sprite,true)

func _move_archer(shot:Dictionary,u:float)->void:
	if not _shot_current(shot) or not bool(shot.flight_valid):return
	var arrow:Node2D=shot.get("arrow") as Node2D
	if not is_instance_valid(arrow) or arrow.is_queued_for_deletion():shot.flight_valid=false;return
	var anchors:Dictionary=shot.anchors
	var point:Vector2=Vector2(anchors.from).lerp(Vector2(anchors.to),clampf(u,0.0,1.0))
	if bool(shot.miss):
		var target_sprite:Sprite2D=bodies[int(shot.target)].get_node_or_null("BaseSprite")
		if not TeamArcher.flight_clear(stage,target_sprite,point,Vector2(anchors.direction)):
			arrow.hide();shot.flight_valid=false
			if is_instance_valid(_team_visual_layer):_team_visual_layer.retire(int(shot.event))
			return
	arrow.position=point
	var actor:int=int(shot.actor)
	var axis:Vector2=(Vector2(positions[shot.target])-Vector2(positions[actor])).normalized()
	if arrow.has_meta("measured_arrow_tip"):
		BowVFX.progress_measured(arrow,u)
		# Approved idle raster is already present; a tiny natural release
		# follow-through pivots the real planted sole, not a second bow pose.
		_lean_actor(actor,signf(axis.x)*.034*sin(PI*u))
	_mark_motion(actor,int(shot.event),shot.cue,"release",axis,u,bool(shot.paint))
	if is_instance_valid(_team_visual_layer):_team_visual_layer.progress(int(shot.event),u)

func _arrive_archer(shot:Dictionary)->Dictionary:
	if not _shot_current(shot):return {}
	var actor:int=int(shot.actor);var anchors:Dictionary=shot.anchors
	var arrow:Node2D=shot.get("arrow") as Node2D
	var verified:Dictionary={}
	if bool(shot.flight_valid) and is_instance_valid(arrow) and not arrow.is_queued_for_deletion():
		var target_sprite:Sprite2D=bodies[int(shot.target)].get_node_or_null("BaseSprite")
		if TeamArcher.impact_verified(stage,target_sprite,anchors):
			arrow.position=Vector2(anchors.to);verified=anchors.duplicate(true);verified["verified"]=true
	_retire_archer(actor,true)
	return verified

func _schedule_archer(t:Tween,shot:Dictionary)->void:
	# Same cosmetic Tween owns draw, launch and flight. No independent shaft
	# clock, no manual/scheduler wait, even when ×8/×16 compresses the frames.
	var p:Dictionary=TeamVisual.profile(str(shot.get("cue",{}).get("style","")))
	var draw:float=float(p.get("anticipation",TeamArcher.DRAW_SECONDS))
	var flight:float=float(p.get("strike",TeamArcher.FLIGHT_SECONDS))
	if _manual and not mass_mode and _is_duel() and str(shot.get("cue",{}).get("style",""))=="arrow":
		# This only changes the real manual solo display Tween. A longer
		# read of the owner's bow art leaves Game timing/skill untouched.
		draw=BowVFX.MEASURED_DRAW;flight=BowVFX.MEASURED_FLIGHT
	elif mass_mode or _manual:
		var compact:float=minf(1.0,.238/maxf(.001,draw+flight))
		draw*=compact;flight*=compact
	var charge:bool=false
	if _shot_current(shot) and bool(shot.drawn) and bool(shot.paint):
		var actor:int=int(shot.actor)
		var sprite:Sprite2D=bodies[actor].get_node_or_null("BaseSprite")
		var source_info:Dictionary=TeamArcher.draw_origin(stage,sprite,rows[actor],roundi(float(sizes[actor])*2))
		charge=_team_visual().anticipate(int(shot.event),shot.cue,source_info,sprite,_direct_scale(shot.cue))
	if not shot.is_empty():
		t.tween_method(func(u:float):
			if not _shot_current(shot):return
			var actor:int=int(shot.actor);var axis:Vector2=(Vector2(positions[shot.target])-Vector2(positions[actor])).normalized()
			var sprite:Sprite2D=bodies[actor].get_node_or_null("BaseSprite")
			var facing:float=-1.0 if sprite.flip_h else 1.0
			_lean_actor(actor,-facing*float(p.get("lean_back",.03))*smoothstep(0,1,u))
			_mark_motion(actor,int(shot.event),shot.cue,"draw",axis,u,bool(shot.paint))
			if charge and is_instance_valid(_team_visual_layer):_team_visual_layer.progress(int(shot.event),u)
		,0.0,1.0,draw)
	else:t.tween_interval(draw)
	t.tween_callback(func():
		if _shot_current(shot) and is_instance_valid(_team_visual_layer):_team_visual_layer.retire(int(shot.event))
		_launch_archer(shot)
	)
	t.tween_method(func(u:float):_move_archer(shot,u),0.0,1.0,flight)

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
	var named_archer:bool=_named_archer(cue)
	var named_direct:bool=_named_direct(cue)
	if not named_direct:_ability_emit(cue,"windup") # legacy/status route only
	var exact_pose:bool=str(rows[active_index].get("class_id","")) in ["berserker","archer"]
	if kind in ["attack","miss"] and is_instance_valid(sprite) and not named_direct:
		if exact_pose:_berserker_pose(active_index,"attack")
		elif Art.has_pose(rows[active_index],pose,int(rows[active_index].get("avatar",0))):
			sprite.texture=Art.sprite_pose(rows[active_index],pose,roundi(float(sizes[active_index])*2),int(rows[active_index].get("avatar",0)))
			Grounded.replant(sprite,rows[active_index],roundi(float(sizes[active_index])*2),pose)
			_sync_cosmetic_pose(active_index)
			WeaponGlow.attach(sprite,rows[active_index],roundi(float(sizes[active_index])*2),int(rows[active_index].get("avatar",0)),pose,true)
	if named_archer:
		var shot:Dictionary=_prepare_archer(ev,cue,event_ndx-1)
		_schedule_archer(_t,shot)
		_t.tween_callback(func():
			if g==_generation and running:
				var anchors:Dictionary=_arrive_archer(shot)
				_impact(ev,anchors)
		)
		_t.tween_interval(float(TeamVisual.profile(str(cue.style)).get("recovery",.12)))
	elif named_direct:
		var raw_index:int=event_ndx-1
		var scheduled:bool=_schedule_direct(_t,ev,cue,raw_index,false,true,func(anchors:Dictionary):
			if g==_generation and running:_impact(ev,{},anchors)
		)
		if not scheduled:_t.tween_callback(func():
			if g==_generation and running:_impact(ev)
		)
	elif kind in ["attack","miss"] and active_index!=target_index and not ranged:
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
	var batch:Array[Dictionary]=[];var batch_start:int=event_ndx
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
	_preview_meter.advance(events,event_ndx)
	visible_events_changed.emit(event_ndx,false)
	if rows.has(active_index):
		title="%s · %s · %d/%d"%[rows[active_index].get("nick","Боец"),batch.back().get("skill","Удар"),event_ndx,events.size()]
	# At most three real event highlights; preserve the last committed
	# action and prioritize first, renderable action per distinct actor.
	var effects:Array[int]=[batch.size()-1]
	var first_action:Dictionary={}
	for i in batch.size():
		var id:int=int(batch[i].get("actor",-1))
		if not first_action.has(id) and str(batch[i].kind) in ["attack","miss"] and rows.has(id) and int(rows[id].get("hp",0))>0:first_action[id]=i
	var end_cue:Dictionary=cues.back()
	for i in first_action.values():
		if effects.size()>=2 or _mass_front_contact(end_cue):break
		if i not in effects and _mass_front_contact(cues[i]):effects.append(i)
	for i in first_action.values():
		if effects.size()>=3 or _named_archer(end_cue):break
		if i not in effects and _named_archer(cues[i]):effects.append(i);break
	for i in first_action.values():
		if effects.size()>=3:break
		if i not in effects and _named_direct(cues[i]) and str(cues[i].style) in Footwork.CAST:effects.append(i);break
	for i in first_action.values():
		if effects.size()>=3:break
		if i not in effects and bool(batch[i].get("crit",false)):effects.append(i)
	if effects.size()<2 and batch.size()>1 and not 0 in effects:effects.append(0)
	var moved:Dictionary={};var close_contact_used:bool=false;var arrow_used:bool=false;var cast_used:bool=false
	for i in batch.size():
		var ev:Dictionary=batch[i];var cue:Dictionary=cues[i]
		var actor:int=int(ev.get("actor",-1))
		if not moved.has(actor) and str(ev.get("kind","")) in ["attack","miss"]:
			moved[actor]=true
			var show_contact:bool=i in effects
			var arrow:bool=_named_archer(cue)
			var cast:bool=_named_direct(cue) and str(cue.style) in Footwork.CAST
			var near_melee:bool=show_contact and _mass_front_contact(cue)
			var paint:bool=show_contact and (not near_melee or not close_contact_used) and (not arrow or not arrow_used) and (not cast or not cast_used)
			var flew:bool=_mass_actor_motion(ev,cue,batch_start+i,paint)
			if near_melee and bool(cue.get("team_direct_defer_label",false)):close_contact_used=true
			if arrow and bool(cue.get("team_archer_defer_label",false)):arrow_used=true
			if cast and bool(cue.get("team_direct_defer_label",false)):cast_used=true
			if not cue.is_empty():cue["external_arrow"]=flew
		if not i in effects and not _named_direct(cue):_ability_emit(cue,"windup")
	for i in effects:_mass_effect(batch[i],cues[i],batch_start+i)
	var g:int=_generation
	_t=create_tween().set_speed_scale(speed_multiplier)
	_t.tween_interval(.28)
	_t.tween_callback(func():
		if g==_generation and running:_mass_step()
	)

func _mass_effect(ev:Dictionary,confirmed:Variant=null,event_index:int=-1)->void:
	var cue:Dictionary=_ability_cue(ev) if confirmed==null else confirmed
	if cue.is_empty():return
	var at:Vector2=actor_render_position(int(cue.target))-Vector2(0,float(sizes[cue.target])*.47)
	# Named Archer has exactly one selected real flight. An unselected or
	# unverified named event still shows only its truthful committed label.
	if not _named_direct(cue):_ability_emit(cue,"full")
	elif mass_mode and not _named_archer(cue) and not bool(cue.get("team_direct_defer_label",false)) and _entered_direct(ev,cue,event_index):
		# Raw selected mass events only, already applied. Compact local
		# contact paint, no extra mass flight or phantom skill/proc.
		_direct_visual_impact(cue,event_index,_direct_geometry(cue,event_index,26.0))
	if not bool(cue.get("team_archer_defer_label",false)) and not bool(cue.get("team_direct_defer_label",false)) and not str(cue.label).is_empty():_damage(cue.label,at,cue.label_color,cue.crit,int(cue.target))

# Choreograph only one genuine nearby front-rank contact, never reorder
# canonical formation/depth or move a ranged/rear unit into a fictitious hit.
func _mass_front_contact(cue:Dictionary)->bool:
	if not mass_mode or not _named_direct(cue) or not positions.has(cue.actor) or not positions.has(cue.target):return false
	var a:Dictionary=rows[cue.actor];var b:Dictionary=rows[cue.target]
	return str(a.get("class_id","")) not in ["mage","archer"] and int(a.get("formation_row",-1))==0 and int(b.get("formation_row",-1))==0 and Vector2(positions[cue.actor]).distance_to(positions[cue.target])<=380.0

func _mass_actor_motion(ev:Dictionary,cue:Dictionary={},event_index:int=-1,show_impact:bool=false)->bool:
	if cue.is_empty():cue=_ability_cue(ev)
	var actor:int=int(ev.get("actor",-1))
	var target:int=int(ev.get("target",-1))
	if actor==target or not positions.has(actor) or not positions.has(target) or int(rows[actor].get("hp",0))<=0:return false
	var body:Node2D=bodies[actor]
	var start:Vector2=positions[actor]
	var dest:Vector2=positions[target]
	if _named_archer(cue):
		var shot:Dictionary=_prepare_archer(ev,cue,event_index,show_impact)
		if shot.is_empty():return false
		if show_impact:cue["team_archer_defer_label"]=true
		var flight_t:Tween=_track(create_tween().set_speed_scale(speed_multiplier))
		_schedule_archer(flight_t,shot)
		flight_t.tween_callback(func():
			if not _shot_current(shot):return
			var anchors:Dictionary=_arrive_archer(shot)
			if show_impact:
				var actual:Dictionary=shot.cue
				if not anchors.is_empty():_direct_visual_impact(actual,int(shot.event),anchors)
				if not str(actual.label).is_empty():_damage(actual.label,actor_render_position(target)-Vector2(0,float(sizes[target])*.47),actual.label_color,actual.crit,target)
		)
		return true
	var front_contact:bool=show_impact and _mass_front_contact(cue)
	var cast_highlight:bool=show_impact and str(cue.get("style","")) in Footwork.CAST
	if _named_direct(cue) and (not mass_mode or front_contact or cast_highlight) and _entered_direct(ev,cue,event_index):
		var motion_t:Tween=_track(create_tween().set_speed_scale(speed_multiplier))
		var actual_cue:Dictionary=cue.duplicate(true)
		var g:int=_generation
		var scheduled:bool=_schedule_direct(motion_t,ev,actual_cue,event_index,true,show_impact,func(anchors:Dictionary):
			if g!=_generation or complete:return
			if show_impact:
				_direct_visual_impact(actual_cue,event_index,anchors)
				if not str(actual_cue.label).is_empty():_damage(actual_cue.label,actor_render_position(target)-Vector2(0,float(sizes[target])*.47),actual_cue.label_color,actual_cue.crit,target)
		)
		if scheduled:
			if show_impact:cue["team_direct_defer_label"]=true
			return false
		motion_t.kill()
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
		if not _named_direct(cue) and str(cue.get("style","hit"))=="hit":_projectile(start-Vector2(0,float(sizes[actor])*.52),dest-Vector2(0,float(sizes[target])*.47),false)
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
		t.tween_property(body,"position",_safe_step(actor,start,start+move*travel),.09)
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
		# Frozen visual identity comes only from the detailed initial row.
		# Compact events/final updates must never replace it or add a new proof
		# to a historic no-proof battle. Do not recover from current live gear.
		var mutable:Dictionary=row.duplicate(true)
		mutable.erase("worn_slot_appearance")
		rows[id].merge(mutable,true)
		var hp:int=int(rows[id].get("hp",0))
		_sync_pack(id)
		if instant:shown_hp[id]=float(hp)
		if hp<=0 and (prior>0 or instant):
			var b:Node2D=bodies[id]
			if instant:
				b.modulate=Color(.48,.48,.56,.27)
				_lean_actor(id,-.25 if int(rows[id].get("side",0))==0 else .25)
			else:
				var fall:Tween=_track(create_tween().set_speed_scale(speed_multiplier))
				fall.tween_property(b,"modulate",Color(.42,.42,.49,.29),.25)
				var sprite:Sprite2D=b.get_node_or_null("BaseSprite")
				var initial_lean:float=sprite.rotation if is_instance_valid(sprite) else 0.0
				fall.parallel().tween_method(func(v:float):_lean_actor(id,v),initial_lean,-.25 if int(rows[id].get("side",0))==0 else .25,.23)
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

func _impact(ev:Dictionary,archer_visual:Dictionary={},direct_visual:Dictionary={})->void:
	var cue:Dictionary=_ability_cue(ev)
	var target:int=int(ev.get("target",-1))
	narration=str(ev.get("text",""))
	_update_rows(ev.get("units",[]))
	_preview_meter.advance(events,event_ndx)
	visible_events_changed.emit(event_ndx,false)
	if cue.is_empty():return
	var at:Vector2=actor_render_position(target)-Vector2(0,float(sizes[target])*.48)
	if _named_direct(cue):
		_direct_visual_impact(cue,event_ndx-1,archer_visual if _named_archer(cue) else direct_visual)
	else:_ability_emit(cue,"impact")
	if not str(cue.label).is_empty():_damage(cue.label,at,cue.label_color,cue.crit,int(cue.target))
	if int(cue.damage)>0 and int(rows[target].get("hp",0))>0:
		var target_body:Node2D=bodies[target]
		var start:Vector2=positions[target]
		var t:Tween=_track(create_tween().set_speed_scale(speed_multiplier))
		var weight:float=11.0 if str(cue.style) in ["shield_bash","great_swing","cleave","blood_rush"] else (5.0 if str(cue.style) in ["arrow","quick_blade","arcane_bolt"] else 7.0)
		var recoil:float=-weight if int(rows[target].get("side",0))==0 else weight
		var dest:Vector2=_safe_step(target,start,start+Vector2(recoil,0))
		var reaction:float=signf(recoil)*Footwork.recoil(str(cue.style))
		var raw_index:int=event_ndx-1
		target_body.set_meta("recoil_event",raw_index)
		t.tween_property(target_body,"position",dest,.045).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		t.parallel().tween_method(func(v:float):_lean_actor(target,v),0.0,reaction,.045)
		t.tween_property(target_body,"position",start,.12).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		t.parallel().tween_method(func(v:float):_lean_actor(target,v),reaction,0.0,.12)
		t.tween_callback(func():
			if is_instance_valid(target_body) and target_body.get_meta("recoil_event",-1)==raw_index:target_body.remove_meta("recoil_event")
		)

func _damage(value:String,at:Vector2,col:Color,critical:bool,target:int=-1)->void:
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
	var rise:float=18.0 if mass_mode else FloatingCue.RISE
	if mass_mode:
		# Keep released whole-field geometry and transient budget unchanged.
		l.position=at-Vector2(45,28);l.size=Vector2(90,22)
	else:
		var font_size:int=27 if critical else 21
		var text_width:float=ceilf(stage.font.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size).x)+12.0
		var extent:=Vector2(maxf(52.0,text_width),36.0 if critical else 30.0)
		var obstacles:Array[Rect2]=[]
		for id in rows:
			var box:Rect2=small_nameplate_rect(int(id))
			if box.has_area():obstacles.append(box.grow(5.0))
		for previous in live:
			if is_instance_valid(previous) and previous.visible:
				obstacles.append(Rect2(previous.position,previous.size).grow(3.0))
		var side:int=int(rows.get(target,{}).get("side",1));var facing:float=-1.0 if side==0 else 1.0
		var placement:Dictionary=FloatingCue.place(at,extent,facing,obstacles)
		l.position=placement.position;l.size=extent;rise=float(placement.rise)
		l.set_meta("combat_cue_target",target)
		l.set_meta("combat_cue_sweep",Rect2(l.position-Vector2(0,rise),extent+Vector2(0,rise)))
	l.z_index=25
	l.mouse_filter=Control.MOUSE_FILTER_IGNORE
	stage.add_child(l)
	_effects.append(l)
	var t:Tween=_track(create_tween().set_speed_scale(minf(speed_multiplier,4.0)))
	_readable_label_tweens=_readable_label_tweens.filter(func(x):return is_instance_valid(x) and x.is_valid());_readable_label_tweens.append(t)
	t.tween_property(l,"position:y",l.position.y-rise,.5).set_ease(Tween.EASE_OUT)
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
	for actor in _archer_shots.keys():_retire_archer(int(actor),true)
	for actor in _named_motion_actors.keys():_direct_pose(int(actor),"idle")
	_named_motion_actors.clear()
	if is_instance_valid(_footwork_layer):_footwork_layer.clear()
	for id in bodies:
		var body:Node2D=bodies[id]
		if body.has_meta("motion_event"):body.remove_meta("motion_event")
		if body.has_meta("motion_phase"):body.remove_meta("motion_phase")
		if body.has_meta("recoil_event"):body.remove_meta("recoil_event")
	if is_instance_valid(_ability_layer):_ability_layer.clear()
	if is_instance_valid(_team_visual_layer):_team_visual_layer.clear()
	running=false
	complete=true
	_preview_meter.advance(events,events.size())
	_preview_meter.terminal(result)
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
	title=("ПОБЕДА" if won else "ПОРАЖЕНИЕ") if _is_duel() else ("ПОБЕДА ОТРЯДА" if won else "ОТРЯД ПОТЕРПЕЛ ПОРАЖЕНИЕ")
	narration="Ходов: %d · нанесено %d · выживших: %d"%[round_n,int(result.get("a_damage",0)),int(result.get("left_remaining",0))]
	var card:=PanelContainer.new()
	card.name="ReplayOutcomeCard"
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
