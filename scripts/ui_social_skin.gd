extends RefCounted

## Native social display only. No game-state mutations, timers or action dispatch.
const INK=Color("0c1118")
const SURFACE=Color("151f29")
const ROW=Color("1a2832")
const DIVIDER=Color("3a4549")
const BRONZE=Color("766044")
const GOLD=Color("ddb77c")
const MUTED=Color("a8b5bc")
const IVORY=Color("eee7d8")
const TEAL=Color("77c9cd")

static func cols(node:Control,min_width:int,ratio:float=1.0)->void:
	node.custom_minimum_size.x=min_width
	node.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	node.size_flags_stretch_ratio=ratio

static func cell_label(label:Label,min_width:int,ratio:float=1.0)->Label:
	cols(label,min_width,ratio)
	label.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	label.tooltip_text=label.text
	label.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	return label

static func surface(ui,parent:Control,accent:Color=BRONZE,pad:int=7)->PanelContainer:
	var p=PanelContainer.new()
	var style:StyleBoxFlat=ui._flat_box(SURFACE.lerp(accent,.035),DIVIDER,pad,pad)
	style.border_width_left=2;style.border_color=accent.darkened(.55)
	style.set_corner_radius_all(4)
	p.add_theme_stylebox_override("panel",style)
	parent.add_child(p);p.set_meta("social_surface",true)
	return p

static func row(ui,parent:Control,index:int,header:bool=false,accent:Color=Color(0,0,0,0))->HBoxContainer:
	var p=PanelContainer.new()
	var tone:Color=Color("202c34") if header else (ROW if index%2==0 else SURFACE)
	var edge:Color=DIVIDER
	if accent.a>0.0:
		tone=tone.lerp(accent,.07);edge=accent.darkened(.42)
	var style:StyleBoxFlat=ui._flat_box(tone,edge,8,2,true)
	style.border_width_bottom=1;style.border_width_left=3 if accent.a>0.0 else 0
	style.set_corner_radius_all(0)
	if header:style.border_width_bottom=2;style.border_color=BRONZE.darkened(.4)
	p.add_theme_stylebox_override("panel",style)
	p.custom_minimum_size.y=30 if header else 35
	parent.add_child(p);p.set_meta("social_row",true)
	return ui._h(p,10)

static func metric(ui,parent:Control,caption:String,value:String,accent:Color=GOLD,hint:String="",width:int=92)->VBoxContainer:
	var box=PanelContainer.new()
	var style:StyleBoxFlat=ui._flat_box(SURFACE,DIVIDER,9,3,true)
	style.border_color=accent.darkened(.58);style.border_width_bottom=2
	style.set_corner_radius_all(0)
	box.add_theme_stylebox_override("panel",style)
	cols(box,width);parent.add_child(box);box.set_meta("social_metric",caption)
	var v=ui._v(box,0)
	var label:Label=ui._text(v,caption,13,MUTED)
	label.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS;label.tooltip_text=caption
	var amount:Label=ui._text(v,value,18,accent)
	amount.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	amount.tooltip_text=value+(" · "+hint if not hint.is_empty() else "")
	return v

static func marker(parent:Control,accent:Color,height:int=12,width:int=3)->ColorRect:
	var rect=ColorRect.new();rect.color=accent;rect.custom_minimum_size=Vector2(width,height)
	rect.mouse_filter=Control.MOUSE_FILTER_IGNORE;parent.add_child(rect)
	return rect

static func chapter(ui,parent:Control,title:String,detail:String="",accent:Color=GOLD)->HBoxContainer:
	var bar=ui._h(parent,9)
	marker(bar,accent,20,3)
	var label:Label=ui._text(bar,title,23,accent)
	if ui.title_font!=null:label.add_theme_font_override("font",ui.title_font)
	label.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	if not detail.is_empty():ui._text(bar,detail,14,MUTED)
	bar.set_meta("social_table_section",title)
	return bar

static func segment_slots(ui,parent:Control,used:int,total:int,accent:Color=TEAL)->void:
	var line=ui._h(parent,3)
	var n:int=mini(12,maxi(0,total))
	for i in n:
		var active:bool=i<used if total<=12 else float(i)/float(n)<float(used)/float(total)
		var bar=ColorRect.new()
		bar.custom_minimum_size=Vector2(7,5)
		bar.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		bar.color=accent if active else DIVIDER
		bar.mouse_filter=Control.MOUSE_FILTER_IGNORE;line.add_child(bar)

## The illustration is original art; text stays native and accessible.
static func hall_banner(ui,parent:Control,title:String,detail:String)->void:
	var frame=surface(ui,parent,BRONZE,0)
	var canvas=Control.new();canvas.custom_minimum_size.y=86;canvas.clip_contents=true
	canvas.size_flags_horizontal=Control.SIZE_EXPAND_FILL;frame.add_child(canvas)
	var art=TextureRect.new()
	art.texture=load("res://assets/art/generated/b11_social_guildhall.png")
	art.expand_mode=TextureRect.EXPAND_IGNORE_SIZE;art.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_COVERED
	art.mouse_filter=Control.MOUSE_FILTER_IGNORE;canvas.add_child(art)
	art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shade=ColorRect.new();shade.mouse_filter=Control.MOUSE_FILTER_IGNORE;canvas.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shader=Shader.new()
	shader.code="""shader_type canvas_item;
render_mode unshaded;
void fragment() {
 float left=1.0-smoothstep(.22,.74,UV.x);
 COLOR=vec4(.035,.05,.077,.14+left*.77);
}"""
	var material=ShaderMaterial.new();material.shader=shader;shade.material=material
	var margin=MarginContainer.new();canvas.add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left",15)
	margin.add_theme_constant_override("margin_right",16)
	var copy=ui._v(margin,0);copy.alignment=BoxContainer.ALIGNMENT_CENTER
	ui._text(copy,title,34,GOLD)
	ui._text(copy,detail,15,IVORY,true)
	frame.set_meta("social_original_hall",true)
