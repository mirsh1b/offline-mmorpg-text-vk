extends RefCounted
## Combat-only native material vocabulary. No gameplay or asset changes;
## shared dark-fantasy palette matches the rest of the redesigned interface.
const INK=Color("0c1118")
const SLATE=Color("151f29")
const LIFT=Color("1a2832")
const PARCHMENT=Color("eee7d8")
const GOLD=Color("ddb77c")
const CYAN=Color("77c9cd")
const MUTED=Color("a8b5bc")
const STEEL=Color("3a4549")
const RED=Color("d77772")
const GREEN=Color("9cd09b")
const HEADING=preload("res://assets/fonts/NotoSerif-Bold.ttf")
const BOLD=preload("res://assets/fonts/NotoSans-Bold.ttf")
const REGULAR=preload("res://assets/fonts/NotoSans-Regular.ttf")
static var _boxes:Dictionary={}
static var _materials:Dictionary={}

# A restrained inset steel/bronze rail. This is native UI geometry, not
# generated artwork: a cached nine-slice with two pixel bevels, clipped
# corners, a quiet brushed interior and an intentional state inlay.
static func _surface(bg:Color,accent:Color,kind:String)->ImageTexture:
	var key:String="%s:%s:%s"%[bg.to_html(),accent.to_html(),kind]
	if _materials.has(key):return _materials[key]
	const N:int=48
	var im:Image=Image.create(N,N,false,Image.FORMAT_RGBA8)
	var active:bool=kind in ["selected","recommended","active","focus"]
	var major:bool=kind in ["header","dock","meter","arena"]
	var trim:Color=accent.darkened(.28) if active else STEEL.lerp(accent,.24 if major else .08)
	for y in N:
		for x in N:
			var rx:int=N-1-x;var ry:int=N-1-y
			var d:int=mini(mini(x,rx),mini(y,ry))
			if mini(x,rx)+mini(y,ry)<2:
				im.set_pixel(x,y,Color.TRANSPARENT);continue
			# Narrow directional sheen and subtle fixed steel grain. No
			# bright/busy ornament behind native text or meter values.
			var gleam:float=.026*(1.0-float(y)/float(N-1))
			var grain:float=float((x*13+y*7+(x*y)%5)%7-3)*.0009
			var c:Color=bg.lightened(gleam+grain if gleam+grain>0.0 else 0.0)
			if d==0:c=trim.darkened(.28)
			elif y==1:c=trim.lightened(.14 if major or active else .04)
			elif x==1:c=trim.lightened(.05) if major or active else trim
			elif ry==1:c=INK.darkened(.38)
			elif rx==1:c=INK.darkened(.18)
			elif d==2:c=bg.darkened(.16)
			if active and x in [2,3] and y>3 and ry>3:c=accent.darkened(.05)
			if active and ry==2 and x>3 and rx>3:c=accent.darkened(.25)
			if major and y==2 and x>3 and rx>3:c=trim.lightened(.09)
			if major and (x==4 or rx==4) and y in [4,5]:c=trim.lightened(.24)
			im.set_pixel(x,y,c)
	var tex:ImageTexture=ImageTexture.create_from_image(im)
	_materials[key]=tex
	return tex

static func plate(bg:Color,accent:Color,pad_x:float=6,pad_y:float=4,kind:String="panel")->StyleBoxTexture:
	var key:String="%s:%s:%s:%s:%s"%[bg.to_html(),accent.to_html(),pad_x,pad_y,kind]
	if _boxes.has(key):return _boxes[key]
	var st:=StyleBoxTexture.new()
	st.texture=_surface(bg,accent,kind)
	for side in [SIDE_LEFT,SIDE_RIGHT,SIDE_TOP,SIDE_BOTTOM]:
		st.set_texture_margin(side,6.0)
		st.set_content_margin(side,pad_x if side in [SIDE_LEFT,SIDE_RIGHT] else pad_y)
	_boxes[key]=st
	return st

static func material(control:PanelContainer,bg:Color,accent:Color,pad_x:float,pad_y:float,kind:String="panel")->void:
	control.add_theme_stylebox_override("panel",plate(bg,accent,pad_x,pad_y,kind))
	control.set_meta("manual_hud_material",kind)

static func _flat(bg:Color,edge:Color=Color.TRANSPARENT,pad:int=4)->StyleBoxFlat:
	var st:=StyleBoxFlat.new();st.bg_color=bg;st.border_color=edge
	st.set_border_width_all(0 if edge.a<.01 else 1);st.set_corner_radius_all(2)
	st.content_margin_left=pad;st.content_margin_right=pad;st.content_margin_top=2;st.content_margin_bottom=2
	return st

static func button(b:Button,accent:Color=CYAN,mode:String="control",px:int=14)->void:
	var fill:Color=LIFT if mode=="primary" else SLATE
	var muted:Color=MUTED.lerp(INK,.24)
	if mode=="danger":fill=Color("2a2028")
	b.add_theme_font_override("font",BOLD)
	b.add_theme_font_size_override("font_size",px)
	b.add_theme_color_override("font_color",PARCHMENT if mode in ["primary","skill"] else accent.lerp(PARCHMENT,.25))
	b.add_theme_color_override("font_disabled_color",muted)
	b.add_theme_color_override("font_hover_color",PARCHMENT)
	b.add_theme_color_override("font_pressed_color",GOLD)
	b.add_theme_color_override("font_hover_pressed_color",GOLD)
	b.add_theme_color_override("icon_disabled_color",Color(.66,.72,.74,.72))
	b.add_theme_stylebox_override("focus",_flat(Color.TRANSPARENT,GOLD,4))
	if mode=="skill":
		b.add_theme_stylebox_override("normal",_flat(Color.TRANSPARENT,Color.TRANSPARENT,5))
		b.add_theme_stylebox_override("hover",_flat(Color("23333d"),CYAN.darkened(.48),5))
		b.add_theme_stylebox_override("pressed",_flat(Color("1c2933"),GOLD.darkened(.30),5))
		b.add_theme_stylebox_override("hover_pressed",b.get_theme_stylebox("pressed"))
		b.add_theme_stylebox_override("disabled",_flat(Color.TRANSPARENT,Color.TRANSPARENT,5))
	else:
		b.add_theme_stylebox_override("normal",plate(fill,accent,7,3,"control"))
		b.add_theme_stylebox_override("hover",plate(fill.lightened(.07),accent,7,3,"active"))
		b.add_theme_stylebox_override("pressed",plate(fill.darkened(.09),GOLD,7,3,"selected"))
		b.add_theme_stylebox_override("hover_pressed",plate(fill,accent,7,3,"selected"))
		b.add_theme_stylebox_override("disabled",plate(INK.lightened(.025),STEEL,7,3,"disabled"))
	b.set_meta("manual_hud_button",mode)

static func label(l:Label,px:int,color:Color=PARCHMENT,weight:String="regular")->void:
	l.add_theme_font_override("font",HEADING if weight=="title" else (BOLD if weight=="bold" else REGULAR))
	l.add_theme_font_size_override("font_size",px);l.add_theme_color_override("font_color",color)

static func meter(bar:ProgressBar,accent:Color=CYAN)->void:
	var bed:=_flat(INK,STEEL.darkened(.32),0);var fill:=_flat(accent.darkened(.14),accent.lightened(.14),0)
	bed.content_margin_top=0;bed.content_margin_bottom=0;fill.content_margin_top=0;fill.content_margin_bottom=0
	bar.add_theme_stylebox_override("background",bed);bar.add_theme_stylebox_override("fill",fill)
