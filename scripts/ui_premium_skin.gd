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
	var box=StyleBoxFlat.new()
	box.bg_color=bg
	box.border_color=edge
	box.set_border_width_all(1)
	box.set_corner_radius_all(2)
	if kind=="selected":box.border_width_bottom=3
	if kind=="disabled":box.border_color=edge.darkened(.17)
	for side in [SIDE_LEFT,SIDE_RIGHT,SIDE_TOP,SIDE_BOTTOM]:
		box.set_content_margin(side,pad_x if side in [SIDE_LEFT,SIDE_RIGHT] else pad_y)
	_plates[key]=box
	return box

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
