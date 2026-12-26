extends RefCounted

const BACK=Color("#101820")
const CARD=Color("#141f28")
const PANEL=Color("#101921")
const LINE=Color("#384653")
const GOLD=Color("#ddb77d")
const GOLD_LIGHT=Color("#ffe6b4")
const WHITE=Color("#eaf0f3")
const MUTED=Color("#96a4ad")
const TEAL=Color("#85d9cb")
const RED=Color("#efa090")
const GREEN=Color("#a8d7a5")

const BODY_FONT=preload("res://assets/fonts/NotoSans-Regular.ttf")
const BOLD_FONT=preload("res://assets/fonts/NotoSans-Bold.ttf")
const TITLE_FONT=preload("res://assets/fonts/NotoSerif-Bold.ttf")

static func box(fill:Color,edge:Color,radius:int=5,padding:int=13,border:int=1)->StyleBoxFlat:
	var s:=StyleBoxFlat.new()
	s.bg_color=fill
	s.border_color=edge
	s.set_border_width_all(border)
	s.set_corner_radius_all(radius)
	s.set_content_margin_all(float(padding))
	s.corner_detail=5
	s.anti_aliasing=true
	return s

static func make_theme()->Theme:
	var result:=Theme.new()
	result.default_font=BODY_FONT
	result.default_font_size=17
	result.set_stylebox("panel","PanelContainer",box(CARD,LINE,6,16))
	result.set_stylebox("scroll","VScrollBar",box(Color("#0c131a"),Color("#0c131a"),3,0,0))
	result.set_stylebox("grabber","VScrollBar",box(Color("#44515c"),Color("#6b604f"),4,0,1))
	result.set_stylebox("grabber_highlight","VScrollBar",box(Color("#677582"),GOLD,4,0,1))
	result.set_stylebox("grabber_pressed","VScrollBar",box(Color("#77818a"),GOLD,4,0,1))
	return result

static func set_button(b:Button,variant:String="secondary")->void:
	var bright=variant=="primary"
	var quiet=variant=="muted"
	var fill=Color("#cba466") if bright else Color("#1c2933") if not quiet else Color("#14212a")
	var edge=Color("#f4d398") if bright else Color("#8b7557") if not quiet else Color("#465867")
	var normal=box(fill,edge,5,12,1)
	var hovered=box(fill.lightened(.13),GOLD_LIGHT if bright or not quiet else TEAL,5,12,2)
	var down=box(fill.darkened(.16),edge,5,12,1)
	var disabled=box(Color("#151d26"),Color("#34414a"),5,12,1)
	var focus=box(Color(0,0,0,0),GOLD_LIGHT,5,12,2)
	focus.draw_center=false
	b.add_theme_stylebox_override("normal",normal)
	b.add_theme_stylebox_override("hover",hovered)
	b.add_theme_stylebox_override("pressed",down)
	b.add_theme_stylebox_override("disabled",disabled)
	b.add_theme_stylebox_override("focus",focus)
	b.add_theme_color_override("font_color",Color("#161511") if bright else WHITE)
	b.add_theme_color_override("font_hover_color",Color("#161511") if bright else GOLD_LIGHT)
	b.add_theme_color_override("font_pressed_color",Color("#161511") if bright else WHITE)
	b.add_theme_color_override("font_disabled_color",Color("#75818a"))
	b.add_theme_font_override("font",BOLD_FONT)
	b.add_theme_font_size_override("font_size",24 if bright else 17)
	b.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND

static func style_progress(p:ProgressBar)->void:
	var base=box(Color("#0b121a"),Color("#42515c"),5,0,1)
	var fill=box(Color("#b99358"),Color("#e8cb86"),4,0,1)
	p.add_theme_stylebox_override("background",base)
	p.add_theme_stylebox_override("fill",fill)
	p.custom_minimum_size.y=12
	p.show_percentage=false
