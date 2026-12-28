extends RefCounted
## Source-pixel material patches. Atlases contain the original alpha at each
## painted pixel; masked native blits do not grow the silhouette or blend into
## the face, blade, wings, ground pivot, or other physical equipment slots.
const Proof=preload("res://scripts/worn_slot_appearance.gd")
const Panels=preload("res://scripts/worn_slot_panels.gd")
const DIR:String="res://assets/art/worn_slot/"
const ATLAS_CACHE_LIMIT:int=8 # independent of actor identity/signature
static var _decoded:Dictionary={}
static var _order:Array[String]=[]

static func _atlas(name:String,expected:Vector2i)->Image:
	if _decoded.has(name):return _decoded[name]
	var path:String=DIR+name+".webp"
	if not ResourceLoader.exists(path):return null
	var tex:Texture2D=load(path)
	if tex==null or Vector2i(tex.get_size())!=expected:return null
	var bitmap:Image=tex.get_image()
	if bitmap==null or bitmap.is_empty() or bitmap.get_size()!=expected:return null
	if bitmap.is_compressed():
		if bitmap.decompress()!=OK:return null
	bitmap.convert(Image.FORMAT_RGBA8)
	_decoded[name]=bitmap
	_order.append(name)
	while _order.size()>ATLAS_CACHE_LIMIT:
		_decoded.erase(_order.pop_front())
	return bitmap

static func apply(image:Image,source_name:String,packed:int)->bool:
	if image==null or image.is_empty() or packed==0 or not Proof.valid(packed):return false
	var data:Variant=Panels.DATA.get(source_name)
	if not data is Array or data.size()!=3:return false
	var actual:Vector2i=image.get_size()
	if actual!=Vector2i(data[0][0],data[0][1]):return false
	var expected:=Vector2i(data[1][0],data[1][1])
	var atlas:Image=_atlas(source_name,expected)
	if atlas==null:return false
	# Validate every source/atlas rect before mutating a single pixel. Missing
	# or wrong pose/mismatch stays original, never a generic band or other art.
	for p in data[2]:
		if not p is Array or p.size()!=6:return false
		var slot:int=p[0]
		var box:=Rect2i(p[1],p[2],p[3],p[4])
		var strip:=Rect2i(0,p[5],p[3]*6,p[4])
		if slot<0 or slot>=Proof.SLOTS.size() or not box.has_area() or not Rect2i(Vector2i.ZERO,actual).encloses(box) or not Rect2i(Vector2i.ZERO,expected).encloses(strip):return false
	var applied:bool=false
	for p in data[2]:
		var digit:int=Proof.digit(packed,p[0])
		if digit==0:continue
		var rect:=Rect2i((digit-1)*int(p[3]),p[5],p[3],p[4])
		# The atlas is its own alpha mask: transparent pixels are never copied;
		# nontransparent pixels carry the corresponding source's exact alpha.
		image.blit_rect_mask(atlas,atlas,rect,Vector2i(p[1],p[2]))
		applied=true
	return applied
