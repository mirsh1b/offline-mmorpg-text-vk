extends RefCounted
## One cached, restrained native material skin. The generated originals are
## decorative only: the actual UI still owns every label, price and action.
const SIGIL_PATH="res://assets/art/generated/b10_ui_frontier_sigil.png"
const CRYSTAL_PATH="res://assets/art/generated/b10_ui_crystal_bundles.png"
static var _plates:Dictionary={}
static var _sigil:Texture2D
static var _bundles:Dictionary={}
static var _crystals:Image

static func plate(bg:Color,edge:Color,pad_x:int,pad_y:int,kind:String="action")->StyleBox:
	var key="%s:%s:%d:%d:%s"%[bg.to_html(),edge.to_html(),pad_x,pad_y,kind]
	if _plates.has(key):return _plates[key]
	var panel=kind=="panel"
	var dark=kind=="disabled"
	var selected=kind=="selected"
	var upper=bg.lightened(.025 if panel else (.025 if dark else .105))
	var lower=bg.darkened(.13 if panel else (.08 if dark else .25))
	var glint=edge.lightened(.12 if panel else (.05 if dark else .24))
	var bottom=edge.lightened(.22) if selected else edge.darkened(.22)
	var lip_opacity=.20 if panel or dark else .52
	var svg='<svg xmlns="http://www.w3.org/2000/svg" width="64" height="48" viewBox="0 0 64 48"><defs><linearGradient id="face" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#%s"/><stop offset=".48" stop-color="#%s"/><stop offset="1" stop-color="#%s"/></linearGradient></defs><path d="M4 1H60L63 4V44L60 47H4L1 44V4Z" fill="url(#face)" stroke="#%s" stroke-width="1"/><path d="M6 2.5H58 M2.5 6V41 M61.5 6V41" fill="none" stroke="#%s" stroke-width="1" opacity="%s"/><path d="M5 45.5H59" stroke="#%s" stroke-width="%d" stroke-linecap="round"/></svg>'%[upper.to_html(false),bg.to_html(false),lower.to_html(false),edge.to_html(false),glint.to_html(false),str(lip_opacity),bottom.to_html(false),2 if selected else 1]
	var img=Image.new()
	var box:StyleBox
	if img.load_svg_from_string(svg)==OK:
		var textured=StyleBoxTexture.new()
		textured.texture=ImageTexture.create_from_image(img)
		for side in [SIDE_LEFT,SIDE_RIGHT,SIDE_TOP,SIDE_BOTTOM]:textured.set_texture_margin(side,6.0)
		box=textured
	else:
		var flat=StyleBoxFlat.new();flat.bg_color=bg;flat.border_color=edge
		flat.set_border_width_all(1);flat.set_corner_radius_all(3);box=flat
	for side in [SIDE_LEFT,SIDE_RIGHT,SIDE_TOP,SIDE_BOTTOM]:box.set_content_margin(side,pad_x if side in [SIDE_LEFT,SIDE_RIGHT] else pad_y)
	_plates[key]=box
	return box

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
