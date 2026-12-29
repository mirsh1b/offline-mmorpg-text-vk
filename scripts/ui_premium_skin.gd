extends RefCounted
## One cached, restrained native material skin. The generated originals are
## decorative only: the actual UI still owns every label, price and action.
const SIGIL_PATH="res://assets/art/generated/b10_ui_frontier_sigil.png"
const CRYSTAL_PATH="res://assets/art/generated/b10_ui_crystal_bundles.png"
static var _plates:Dictionary={}
static var _sigil:Texture2D
static var _bundles:Dictionary={}
static var _crystals:Image

# Native, cached 9-slice: subdued forged slate with a soft bevel. The
# illustration is decorative only; text/hit areas remain native controls.
static func plate(bg:Color,edge:Color,pad_x:int,pad_y:int,kind:String="action")->StyleBox:
	var key="%s:%s:%d:%d:%s"%[bg.to_html(),edge.to_html(),pad_x,pad_y,kind]
	if _plates.has(key):return _plates[key]
	var hi:Color=bg.lightened(.055 if kind=="panel" else .075)
	var lo:Color=bg.darkened(.16)
	var perimeter:Color=edge.lerp(bg,.38 if kind=="panel" else .30)
	var sheen:Color=edge.lerp(bg,.28).lightened(.085)
	var selected:String='<path d="M5 38H59" stroke="#%s" stroke-width="2"/>'%edge.to_html(false) if kind=="selected" else ""
	if kind=="disabled":perimeter=perimeter.darkened(.20);sheen=perimeter
	var svg:String='<svg xmlns="http://www.w3.org/2000/svg" width="64" height="40" viewBox="0 0 64 40"><defs><linearGradient id="g" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#%s"/><stop offset=".40" stop-color="#%s"/><stop offset="1" stop-color="#%s"/></linearGradient></defs><path d="M4 1H60L63 4V36L60 39H4L1 36V4Z" fill="url(#g)" stroke="#%s" stroke-width="1"/><path d="M5 2H59" stroke="#%s" stroke-opacity=".54" stroke-width="1"/><path d="M4 37H60" stroke="#000000" stroke-opacity=".36" stroke-width="1"/>%s</svg>'%[hi.to_html(false),bg.to_html(false),lo.to_html(false),perimeter.to_html(false),sheen.to_html(false),selected]
	var img=Image.new();var box:StyleBox
	if img.load_svg_from_string(svg)==OK:
		var slice=StyleBoxTexture.new();slice.texture=ImageTexture.create_from_image(img)
		for side in [SIDE_LEFT,SIDE_RIGHT,SIDE_TOP,SIDE_BOTTOM]:slice.set_texture_margin(side,6.0)
		box=slice
	else:
		var fallback=StyleBoxFlat.new();fallback.bg_color=bg;fallback.border_color=perimeter;fallback.set_border_width_all(1);fallback.set_corner_radius_all(3)
		if kind=="selected":fallback.border_width_bottom=3
		box=fallback
	for side in [SIDE_LEFT,SIDE_RIGHT,SIDE_TOP,SIDE_BOTTOM]:box.set_content_margin(side,pad_x if side in [SIDE_LEFT,SIDE_RIGHT] else pad_y)
	_plates[key]=box
	return box

const FORGED_FRAME="res://assets/art/generated/b12_ui_forged_frame.png"
const FORGED_STEEL="res://assets/art/generated/b12_ui_forged_steel_tile.png"
const FORGED_DIVIDER="res://assets/art/generated/b12_ui_forged_divider.png"
static var _decoration:Dictionary={}
static var _forged:StyleBoxTexture

static func decoration(path:String)->Texture2D:
	if _decoration.has(path):return _decoration[path]
	if not ResourceLoader.exists(path):return null
	var tx:Texture2D=load(path)
	if tx!=null:_decoration[path]=tx
	return tx

static func forged_frame()->StyleBoxTexture:
	if _forged!=null:return _forged
	var tx:Texture2D=decoration(FORGED_FRAME)
	if tx==null:return null
	_forged=StyleBoxTexture.new();_forged.texture=tx;_forged.draw_center=false
	for side in [SIDE_LEFT,SIDE_RIGHT,SIDE_TOP,SIDE_BOTTOM]:_forged.set_texture_margin(side,24.0);_forged.set_content_margin(side,0.0)
	return _forged

static func decorate_header(panel:Control)->void:
	var steel:Texture2D=decoration(FORGED_STEEL)
	var border:StyleBoxTexture=forged_frame()
	if steel==null and border==null:return
	panel.texture_repeat=CanvasItem.TEXTURE_REPEAT_ENABLED
	panel.draw.connect(func():
		var rect=Rect2(Vector2.ZERO,panel.size)
		if steel!=null:panel.draw_texture_rect(steel,rect,true,Color(1,1,1,.10))
		if border!=null:panel.draw_style_box(border,rect)
	)
	panel.set_meta("premium_forged_header",border!=null and steel!=null)
	panel.queue_redraw()

static func decorate_art(parent:Control)->void:
	var border:StyleBoxTexture=forged_frame()
	if border==null:return
	var overlay=Panel.new();overlay.mouse_filter=Control.MOUSE_FILTER_IGNORE
	overlay.add_theme_stylebox_override("panel",border);overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.set_meta("premium_forged_art",true);parent.add_child(overlay)

static func section_rule(parent:Control)->bool:
	var tx:Texture2D=decoration(FORGED_DIVIDER)
	if tx==null:return false
	var line=TextureRect.new();line.texture=tx;line.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	line.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED;line.custom_minimum_size=Vector2(256,9)
	line.size_flags_horizontal=Control.SIZE_SHRINK_CENTER;line.mouse_filter=Control.MOUSE_FILTER_IGNORE
	line.set_meta("premium_forged_divider",true);parent.add_child(line);return true

const ENVIRONMENTS={
	"city":"res://assets/art/generated/b11_frontier_capital.png",
	"oath_hall":"res://assets/art/generated/b11_oath_hall.png"
}
static var _environments:Dictionary={}

static func environment(scene:String)->Texture2D:
	if not ENVIRONMENTS.has(scene):return null
	if _environments.has(scene):return _environments[scene]
	var path:String=ENVIRONMENTS[scene]
	if not ResourceLoader.exists(path):return null
	var tx:Texture2D=load(path)
	if tx!=null:_environments[scene]=tx
	return tx

static func _original(path:String)->Image:
	if not ResourceLoader.exists(path):return null
	var tx:Texture2D=load(path)
	if tx==null:return null
	var img=tx.get_image()
	if img==null or img.is_empty():return null
	if img.is_compressed():img.decompress()
	img.convert(Image.FORMAT_RGBA8)
	return img

static func sigil()->Texture2D:
	if _sigil!=null:return _sigil
	var img=_original(SIGIL_PATH)
	if img==null:return null
	img.resize(112,112,Image.INTERPOLATE_LANCZOS)
	_sigil=ImageTexture.create_from_image(img)
	return _sigil

static func crystal_tier(quantity:int)->int:
	# The illustration suggests approximate volume only. Exact offer quantity,
	# name, price and bonus remain authoritative ordinary native text.
	if quantity<=110:return 0
	if quantity<=570:return 1
	if quantity<=2360:return 2
	return 3

static func crystal_region(tier:int)->Rect2i:
	# Original 1254px sheet: split through the transparent gutter at y=580,
	# not y=627 (the large chest starts a little above the half-height).
	var x=627*(tier%2)
	var y=0 if tier<2 else 580
	return Rect2i(x,y,627,580 if tier<2 else 674)

static func crystal_content_region(tier:int)->Rect2i:
	# Measured from the exact source's alpha>=2/255 bounds, with 10px
	# padding on each side. The original's alpha=1 isolated noise is
	# outside the visible silhouettes and need not enlarge the icon.
	return [Rect2i(132,124,395,399),Rect2i(81,87,410,470),Rect2i(31,72,581,486),Rect2i(9,25,578,564)][tier]

static func crystal_bundle(quantity:int)->Texture2D:
	var tier=crystal_tier(quantity)
	if _bundles.has(tier):return _bundles[tier]
	if _crystals==null:_crystals=_original(CRYSTAL_PATH)
	if _crystals==null or _crystals.get_size()!=Vector2i(1254,1254):return null
	var cell=_crystals.get_region(crystal_region(tier))
	var cut=cell.get_region(crystal_content_region(tier))
	var side=ceili(float(maxi(cut.get_width(),cut.get_height()))*1.12)
	var framed=Image.create(side,side,false,Image.FORMAT_RGBA8)
	framed.fill(Color(0,0,0,0))
	framed.blit_rect(cut,Rect2i(Vector2i.ZERO,cut.get_size()),Vector2i((side-cut.get_width())/2,(side-cut.get_height())/2))
	framed.resize(144,144,Image.INTERPOLATE_LANCZOS)
	var tx=ImageTexture.create_from_image(framed)
	_bundles[tier]=tx
	return tx
