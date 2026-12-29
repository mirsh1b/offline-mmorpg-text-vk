extends RefCounted
## Local group/guild composition kit. Shared palette follows the premium
## shell; all labels and controls remain native and all images are existing
## original game art, never a flattened mockup.
const INK=Color("0c1118")
const ELEVATED=Color("151f29")
const HIGH=Color("1a2832")
const IVORY=Color("eee7d8")
const GOLD=Color("ddb77c")
const TEAL=Color("77c9cd")
const MUTED=Color("a8b5bc")
const EDGE=Color("3a4549")
const RED=Color("d99583")
const GREEN=Color("a4cc9d")
const SERIF:Font=preload("res://assets/fonts/NotoSerif-Bold.ttf")
const HALL:Texture2D=preload("res://assets/art/generated/b11_social_guildhall.png")
static var _boxes:Dictionary={}
static var _shade:Shader

static func box(bg:Color,edge:Color,pad_x:int=9,pad_y:int=6,radius:int=5,bottom:int=1)->StyleBoxFlat:
	var key:Array=[bg,edge,pad_x,pad_y,radius,bottom]
	if _boxes.has(key):return _boxes[key]
	var st:=StyleBoxFlat.new();st.bg_color=bg;st.border_color=edge
	st.set_border_width_all(1);st.border_width_bottom=bottom;st.set_corner_radius_all(radius)
	st.content_margin_left=pad_x;st.content_margin_right=pad_x;st.content_margin_top=pad_y;st.content_margin_bottom=pad_y
	_boxes[key]=st;return st

static func panel(parent:Control,accent:Color=EDGE,pad:int=8,bg:Color=ELEVATED)->PanelContainer:
	var p:=PanelContainer.new();p.add_theme_stylebox_override("panel",box(bg,accent.darkened(.32),pad,pad))
	parent.add_child(p);return p

static func title(ui,parent:Control,value:String,size:int=28)->Label:
	var t:Label=ui._text(parent,value,size,GOLD);t.add_theme_font_override("font",SERIF)
	t.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS;t.tooltip_text=value;return t

static func button(b:Button,accent:Color=TEAL,tab:bool=false)->Button:
	b.flat=false;b.add_theme_stylebox_override("normal",box(INK.lerp(HIGH,.55),EDGE,10,5,4))
	b.add_theme_stylebox_override("hover",box(HIGH,accent.darkened(.12),10,5,4))
	b.add_theme_stylebox_override("pressed",box(ELEVATED.lerp(accent,.14),accent,10,5,4,3))
	b.add_theme_stylebox_override("hover_pressed",box(HIGH.lerp(accent,.13),accent,10,5,4,3))
	b.add_theme_stylebox_override("disabled",box(INK.lerp(ELEVATED,.65),EDGE.darkened(.28),10,5,4))
	b.add_theme_stylebox_override("focus",box(Color(0,0,0,0),accent,0,0,4))
	b.add_theme_color_override("font_color",IVORY if tab else accent);b.add_theme_color_override("font_hover_color",accent)
	b.add_theme_color_override("font_pressed_color",accent);b.add_theme_color_override("font_hover_pressed_color",accent)
	b.add_theme_color_override("font_disabled_color",MUTED.darkened(.26));b.tooltip_text=b.tooltip_text if not b.tooltip_text.is_empty() else b.text
	return b

static func choice(b:CheckButton,accent:Color=TEAL)->void:
	# Quiet field rows rather than a wall of heavy box outlines.
	b.add_theme_stylebox_override("normal",box(ELEVATED,Color("26343d"),7,3,3))
	b.add_theme_stylebox_override("hover",box(HIGH,accent.darkened(.4),7,3,3))
	b.add_theme_stylebox_override("pressed",box(ELEVATED.lerp(GOLD,.13),GOLD.darkened(.3),7,3,3,2))
	b.add_theme_stylebox_override("hover_pressed",box(ELEVATED.lerp(GOLD,.18),GOLD,7,3,3,2))
	b.add_theme_stylebox_override("disabled",box(INK,EDGE.darkened(.4),7,3,3))
	b.add_theme_color_override("font_color",IVORY);b.add_theme_color_override("font_pressed_color",GOLD)
	b.add_theme_color_override("font_disabled_color",MUTED.darkened(.24))

static func hero(ui,parent:Control,guild:bool,height:int=114)->HBoxContainer:
	var frame=panel(parent,GOLD if guild else TEAL,0,INK);frame.set_meta("group_visual_art", "hall" if guild else "dungeon")
	var canvas:=Control.new();canvas.custom_minimum_size.y=height;canvas.clip_contents=true;frame.add_child(canvas)
	if guild:
		var art:=TextureRect.new();art.texture=HALL;art.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
		art.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_COVERED;art.mouse_filter=Control.MOUSE_FILTER_IGNORE
		canvas.add_child(art);art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);art.anchor_left=.20
	else:ui._background(canvas,"dungeon")
	var shade:=ColorRect.new();shade.mouse_filter=Control.MOUSE_FILTER_IGNORE;canvas.add_child(shade);shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if _shade==null:
		_shade=Shader.new();_shade.code="""shader_type canvas_item;
render_mode unshaded;
void fragment(){
 float left=1.0-smoothstep(.22,.62,UV.x);
 float edge=smoothstep(.72,1.0,UV.x);
 float vertical=smoothstep(.70,1.0,UV.y)*.12;
 COLOR=vec4(.036,.054,.078,clamp(.17+left*.70+edge*.43+vertical,0.,.94));
}"""
	var material:=ShaderMaterial.new();material.shader=_shade;shade.material=material
	var inset:=MarginContainer.new();inset.mouse_filter=Control.MOUSE_FILTER_IGNORE;canvas.add_child(inset);inset.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left","right"]:inset.add_theme_constant_override("margin_"+side,14)
	for side in ["top","bottom"]:inset.add_theme_constant_override("margin_"+side,8)
	var row:HBoxContainer=ui._h(inset,11);row.size_flags_vertical=Control.SIZE_EXPAND_FILL;row.mouse_filter=Control.MOUSE_FILTER_IGNORE
	return row

static func metric(ui,parent:Control,caption:String,value:String,hint:String,accent:Color=GOLD,min_width:int=100)->VBoxContainer:
	var p=panel(parent,EDGE,6,HIGH);p.size_flags_horizontal=Control.SIZE_EXPAND_FILL;p.custom_minimum_size.x=min_width
	p.set_meta("group_visual_metric",caption);p.tooltip_text=value+" · "+hint
	var row:HBoxContainer=ui._h(p,8)
	var rail:=ColorRect.new();rail.custom_minimum_size.x=3;rail.color=accent;rail.mouse_filter=Control.MOUSE_FILTER_IGNORE;row.add_child(rail)
	var col:VBoxContainer=ui._v(row,1);col.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	ui._text(col,caption,13,MUTED)
	var amount:Label=ui._text(col,value,21,accent);amount.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS;amount.tooltip_text=value
	if not hint.is_empty():
		var note:Label=ui._text(col,hint,13,MUTED);note.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS;note.tooltip_text=hint
	return col

static func group_tabs(ui,parent:Control,caption:String,accent:Color=GOLD)->HBoxContainer:
	var p=panel(parent,EDGE,5,ELEVATED);p.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var col:VBoxContainer=ui._v(p,3);ui._text(col,caption,13,accent)
	var row:HBoxContainer=ui._h(col,4);return row

static func badge(ui,parent:Control,value:String,accent:Color,sz:int=14)->Label:
	var p=panel(parent,accent,3,ELEVATED.lerp(accent,.08));p.size_flags_horizontal=Control.SIZE_SHRINK_BEGIN
	# A badge is shrink-wrapped around its actual native text. Ellipsis on
	# a shrink-begin Label collapses the minimum width and hid every role.
	var label:Label=ui._text(p,value,sz,accent);label.tooltip_text=value
	return label

static func table_line(ui,parent:Control,index:int)->HBoxContainer:
	var p=PanelContainer.new();p.custom_minimum_size.y=26
	var st:StyleBoxFlat=box(ELEVATED if index%2==0 else HIGH,EDGE.darkened(.48),5,1,0).duplicate(true)
	st.set_border_width_all(0);st.border_width_bottom=1
	p.add_theme_stylebox_override("panel",st);parent.add_child(p)
	return ui._h(p,5)

static func meter(parent:Control,value:float,maximum:float,accent:Color=TEAL,height:int=5)->ProgressBar:
	var bar:=ProgressBar.new();bar.max_value=maxf(1.0,maximum);bar.value=value;bar.show_percentage=false;bar.custom_minimum_size.y=height
	bar.size_flags_horizontal=Control.SIZE_EXPAND_FILL;bar.mouse_filter=Control.MOUSE_FILTER_IGNORE
	bar.add_theme_stylebox_override("background",box(INK,EDGE.darkened(.38),0,0,2))
	bar.add_theme_stylebox_override("fill",box(accent,accent.darkened(.1),0,0,2))
	parent.add_child(bar);return bar

static func popup(ui,dialog:Window)->void:
	# Prefer coordinated shared embedded chrome when present. The isolated
	# social branch gets the identical material fallback, without mutating
	# the Main theme or a different window.
	var shared:Theme=ui.theme
	if shared==null:shared=Theme.new()
	if shared.has_stylebox("embedded_border","Window"):
		dialog.theme=shared;return
	var t:Theme=shared.duplicate(true)
	var defaults:Theme=ThemeDB.get_default_theme()
	for key in ["embedded_border","embedded_unfocused_border"]:
		var st:StyleBox=defaults.get_stylebox(key,"Window").duplicate(true)
		if st is StyleBoxFlat:
			st.bg_color=Color("24333d") if key=="embedded_border" else Color("202b34")
			st.border_color=Color("bda06b") if key=="embedded_border" else Color("69747a")
			st.set_border_width_all(2);st.set_corner_radius_all(5);st.shadow_size=10;st.shadow_color=Color(0,0,0,.62);st.shadow_offset=Vector2(0,3)
		t.set_stylebox(key,"Window",st)
	t.set_font("title_font","Window",SERIF);t.set_font_size("title_font_size","Window",20);t.set_color("title_color","Window",GOLD)
	var interior=box(Color("18252e"),Color("56656d"),14,11,5)
	t.set_stylebox("panel","AcceptDialog",interior);t.set_constant("buttons_separation","AcceptDialog",12);dialog.theme=t
