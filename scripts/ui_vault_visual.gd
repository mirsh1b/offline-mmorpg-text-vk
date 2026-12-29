extends RefCounted
## Bespoke native ornament and vault artwork. The room/coffer are existing
## original game art; their presence never represents an earned item or a
## balance. All economy information is provided separately by the caller.
const Group=preload("res://scripts/ui_group_visual.gd")
const OATH:Texture2D=preload("res://assets/art/generated/b11_oath_hall.png")
const COFFER:Texture2D=preload("res://assets/art/generated/chest_painted.png")
const FORGED="res://assets/art/generated/b12_ui_forged_frame.png"
const DEDICATED_VAULT="res://assets/art/generated/b12_guild_treasury_scene.webp"
const GOLD=Color("ddb77c")
const LIGHT_GOLD=Color("f0cf92")
const INK=Color("0c1118")
const WARM=Color("241d1c")
const NAVY=Color("141c29")
const IVORY=Color("eee7d8")
const TEAL=Color("77c9cd")
const MUTED=Color("a8b5bc")
const EDGE=Color("594b3d")
static var _closed:AtlasTexture
static var _hall:AtlasTexture
static var _fade:Shader
static var _shadow:Shader

class Filigree extends Control:
	var tint:Color=Color("b89b6a")
	var narrow:bool=false
	func _ready()->void:
		mouse_filter=Control.MOUSE_FILTER_IGNORE;resized.connect(queue_redraw);queue_redraw()
	func _draw()->void:
		var low:Color=tint.darkened(.44);var high:Color=tint.lightened(.13)
		var d:float=11.0 if narrow else 25.0
		for corner in [Vector2(1,1),Vector2(-1,1),Vector2(1,-1),Vector2(-1,-1)]:
			var start=Vector2(5 if corner.x>0 else size.x-5,5 if corner.y>0 else size.y-5)
			draw_polyline(PackedVector2Array([start+Vector2(0,d)*corner,start,start+Vector2(d,0)*corner]),low,2.0,true)
			var q:Vector2=start+Vector2(4,4)*corner
			draw_polyline(PackedVector2Array([q+Vector2(0,d*.66)*corner,q,q+Vector2(d*.66,0)*corner]),high,1.05,true)
			var jewel:Vector2=start+Vector2(d*.42,d*.42)*corner
			var r:float=2.6 if narrow else 4.0
			draw_colored_polygon(PackedVector2Array([jewel+Vector2(0,-r),jewel+Vector2(r,0),jewel+Vector2(0,r),jewel+Vector2(-r,0)]),tint)
			if not narrow:
				draw_line(q+Vector2(0,d*.78)*corner,q+Vector2(d*.28,d*.48)*corner,low,1.2,true)
				draw_line(q+Vector2(d*.78,0)*corner,q+Vector2(d*.48,d*.28)*corner,low,1.2,true)

class BannerCloth extends Control:
	var accent:Color=Color("ddb77c")
	func _ready()->void:
		mouse_filter=Control.MOUSE_FILTER_IGNORE;resized.connect(queue_redraw);queue_redraw()
	func _draw()->void:
		var w:float=size.x;var h:float=size.y;var gold:Color=accent.darkened(.12)
		var cloth=PackedVector2Array([Vector2(10,6),Vector2(w-10,6),Vector2(w-10,h-20),Vector2(w*.5,h-3),Vector2(10,h-20)])
		draw_colored_polygon(cloth,Color("3a2630"));var border=cloth.duplicate();border.append(cloth[0]);draw_polyline(border,gold,2.0,true)
		var inner=PackedVector2Array([Vector2(15,10),Vector2(w-15,10),Vector2(w-15,h-23),Vector2(w*.5,h-10),Vector2(15,h-23),Vector2(15,10)])
		draw_polyline(inner,gold.darkened(.30),1.0,true)
		draw_line(Vector2(5,5),Vector2(w-5,5),gold,3.0,true)
		draw_circle(Vector2(4,5),3,gold);draw_circle(Vector2(w-4,5),3,gold)
		draw_line(Vector2(w*.5,h-12),Vector2(w*.5,h-6),gold,1.2,true)

static func ornament(canvas:Control,tint:Color=GOLD,narrow:bool=false,forged:bool=false)->void:
	# The coordinated optional original forged 9-slice is loaded only when
	# available in the integrated tree; standalone remains fully designed.
	if forged and ResourceLoader.exists(FORGED):
		var frame:=NinePatchRect.new();frame.texture=load(FORGED);frame.mouse_filter=Control.MOUSE_FILTER_IGNORE;frame.draw_center=false
		frame.patch_margin_left=24;frame.patch_margin_top=24;frame.patch_margin_right=24;frame.patch_margin_bottom=24
		canvas.add_child(frame);frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	else:
		var rail:=Filigree.new();rail.tint=tint;rail.narrow=narrow;canvas.add_child(rail);rail.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

static func banner(parent:Control,crest:Texture2D)->Control:
	var cloth:=BannerCloth.new();cloth.custom_minimum_size=Vector2(105,112);cloth.size_flags_vertical=Control.SIZE_SHRINK_CENTER;parent.add_child(cloth)
	var art:=TextureRect.new();art.texture=crest;art.expand_mode=TextureRect.EXPAND_IGNORE_SIZE;art.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	art.mouse_filter=Control.MOUSE_FILTER_IGNORE;cloth.add_child(art)
	art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);art.offset_left=19;art.offset_right=-19;art.offset_top=17;art.offset_bottom=-27
	return cloth

static func portrait(ui,parent:Control,actor:Dictionary,tint:Color,size:int=64)->Control:
	var frame:=Control.new();frame.custom_minimum_size=Vector2(size+10,size+10);parent.add_child(frame)
	var art:TextureRect=ui._portrait(frame,actor,size)
	art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);art.offset_left=5;art.offset_top=5;art.offset_right=-5;art.offset_bottom=-5
	ornament(frame,tint,true,false);return frame

static func _tex(parent:Control,texture:Texture2D,stretch:int,l:float,t:float,r:float,b:float)->TextureRect:
	var rect:=TextureRect.new();rect.texture=texture;rect.expand_mode=TextureRect.EXPAND_IGNORE_SIZE;rect.stretch_mode=stretch
	rect.mouse_filter=Control.MOUSE_FILTER_IGNORE;parent.add_child(rect)
	rect.anchor_left=l;rect.anchor_top=t;rect.anchor_right=r;rect.anchor_bottom=b
	return rect

static func vault(ui,parent:Control,guild:Dictionary,actor:Dictionary,audit:Dictionary)->Control:
	var frame=Group.panel(parent,GOLD,0,INK);frame.size_flags_horizontal=Control.SIZE_EXPAND_FILL;frame.size_flags_stretch_ratio=1.23
	var canvas:=Control.new();canvas.custom_minimum_size=Vector2(580,232);canvas.clip_contents=true;frame.add_child(canvas);canvas.set_meta("guild_vault_focal",true)
	# q01 owns the optional dedicated original-art composition. Never add
	# a duplicate second coffer on top of it. Standalone has its own accurate
	# decorative composition from the already-present original room/coffer.
	var dedicated:Texture2D=load(DEDICATED_VAULT) if ResourceLoader.exists(DEDICATED_VAULT) else null
	canvas.set_meta("guild_vault_art","dedicated" if dedicated!=null else "original_room_and_coffer")
	if dedicated!=null:
		_tex(canvas,dedicated,TextureRect.STRETCH_KEEP_ASPECT_COVERED,0,0,1,1)
	else:
		if _hall==null:
			_hall=AtlasTexture.new();_hall.atlas=OATH;_hall.region=Rect2(0,610,OATH.get_width(),OATH.get_height()-610);_hall.filter_clip=true
		if _closed==null:
			_closed=AtlasTexture.new();_closed.atlas=COFFER;_closed.region=Rect2(87,317,711,487);_closed.filter_clip=true
		_tex(canvas,_hall,TextureRect.STRETCH_KEEP_ASPECT_COVERED,.43,0,1,1)
	var glaze:=ColorRect.new();glaze.mouse_filter=Control.MOUSE_FILTER_IGNORE;canvas.add_child(glaze);glaze.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if _fade==null:
		_fade=Shader.new();_fade.code="""shader_type canvas_item;
render_mode unshaded;
void fragment(){
 float fade=1.0-smoothstep(.35,.68,UV.x);
 float edge=smoothstep(.88,1.0,UV.x);
 COLOR=vec4(.047,.048,.066,clamp(.06+fade*.94+edge*.20,0.,1.));
}"""
	var fm:=ShaderMaterial.new();fm.shader=_fade;glaze.material=fm
	if dedicated==null:
		var shadow:=ColorRect.new();shadow.mouse_filter=Control.MOUSE_FILTER_IGNORE;canvas.add_child(shadow);shadow.anchor_left=.56;shadow.anchor_top=.82;shadow.anchor_right=.98;shadow.anchor_bottom=.98
		if _shadow==null:
			_shadow=Shader.new();_shadow.code="""shader_type canvas_item;
render_mode unshaded;
void fragment(){ vec2 p=(UV-vec2(.5))*2.; COLOR=vec4(0.,0.,0.,(1.-smoothstep(.1,1.,length(p)))*.68); }"""
		var sm:=ShaderMaterial.new();sm.shader=_shadow;shadow.material=sm
		_tex(canvas,_closed,TextureRect.STRETCH_KEEP_ASPECT_CENTERED,.56,.14,.97,.94)
	var margin:=MarginContainer.new();margin.mouse_filter=Control.MOUSE_FILTER_IGNORE;canvas.add_child(margin)
	margin.anchor_right=.60;margin.anchor_bottom=1.0;margin.offset_left=16;margin.offset_top=12;margin.offset_right=-9;margin.offset_bottom=-11
	var col:VBoxContainer=ui._v(margin,3);col.alignment=BoxContainer.ALIGNMENT_CENTER
	ui._text(col,"СОКРОВИЩНИЦА  ·  ОБЩИЙ ФОНД",13,GOLD)
	var balance:int=int(guild.get("treasury",0))
	var amount:Label=Group.title(ui,col,ui._fmt(balance)+" зол.",42);amount.set_meta("guild_vault_balance",balance);amount.add_theme_color_override("font_color",LIGHT_GOLD)
	ui._text(col,"Подтверждённый баланс гильдии",15,IVORY)
	if audit.has("reserve_target"):
		var reserve:int=int(audit.reserve_target)
		var cap=ui._text(col,"Целевой резерв: "+ui._fmt(reserve)+" зол. · "+("достигнут" if balance>=reserve else "не хватает "+ui._fmt(reserve-balance)),14,GOLD)
		cap.set_meta("guild_vault_reserve",reserve);cap.tooltip_text=str(audit.get("reserve_rule",""))
		Group.meter(col,balance,reserve,GOLD,6)
	var facts=ui._h(col,14)
	for pair in [["ЛИЧНЫЕ СРЕДСТВА",ui._fmt(actor.get("gold",0))+" зол."],["ВАШ ВЗНОС",ui._fmt(actor.get("guild_contrib",0))+" зол."]]:
		var f=ui._v(facts,0);f.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		ui._text(f,pair[0],13,MUTED);ui._text(f,pair[1],20,IVORY)
	ornament(canvas,GOLD,false,true)
	return frame

static func operation_panel(ui,parent:Control)->VBoxContainer:
	var p=Group.panel(parent,EDGE,10,NAVY);p.size_flags_horizontal=Control.SIZE_EXPAND_FILL;p.size_flags_stretch_ratio=1.0
	var body=ui._v(p,7);body.set_meta("guild_vault_operations",true)
	Group.title(ui,body,"Распоряжения казной",25)
	return body

static func trophy_card(ui,parent:Control,accent:Color)->VBoxContainer:
	var p=Group.panel(parent,accent,7,NAVY);p.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var body=ui._v(p,5);return body

static func ledger_row(ui,parent:Control,index:int,header:bool=false,tint:Color=GOLD)->HBoxContainer:
	var p:=PanelContainer.new();p.custom_minimum_size.y=34 if header else 35
	var st=Group.box(WARM if header else (NAVY if index%2!=0 else Color("1b242e")),EDGE.darkened(.3),8,3,2).duplicate(true)
	st.set_border_width_all(0);st.border_width_bottom=2 if header else 1;st.border_width_left=3;st.border_color=tint.darkened(.38)
	p.add_theme_stylebox_override("panel",st);parent.add_child(p)
	return ui._h(p,8)
