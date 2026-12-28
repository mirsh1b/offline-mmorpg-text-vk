extends RefCounted
## Original ImageGen menu-only weapon plates. This replaces only the menu
## thumbnail for a named, explicitly class-affined Legendary or Mythic item.
## Legacy/unknown weapon affinities, empty slots, non-weapons, and all other
## rarities deliberately retain the prior artwork. No gameplay or body art.
const SOURCE="res://assets/art/generated/b11_commerce_legendary_mythic_weapons.png"
const AFFINITIES=["warrior","berserker","archer","mage","assassin"]
const X=[0,396,793,1189,1586,1983]
const Y=[0,385,793]
static var _sheet:Image
static var _icons:Dictionary={}

static func cell_index(item:Dictionary)->int:
	if str(item.get("slot",""))!="weapon" or str(item.get("name","")).is_empty():return -1
	var rarity=int(item.get("rarity",-1))
	if rarity!=4 and rarity!=5:return -1
	var affinity=str(item.get("affinity",""))
	var column=AFFINITIES.find(affinity)
	if column<0:return -1
	var kind=str(item.get("weapon_type",""))
	if kind=="bow" and affinity!="archer":return -1
	if kind=="two_handed_sword" and affinity!="berserker":return -1
	if affinity=="archer" and not kind.is_empty() and kind!="bow":return -1
	if affinity=="berserker" and not kind.is_empty() and kind!="two_handed_sword":return -1
	return (rarity-4)*5+column

static func weapon_region(index:int)->Rect2i:
	if index<0 or index>=10:return Rect2i()
	var col=index%5;var row=index/5
	return Rect2i(X[col],Y[row],X[col+1]-X[col],Y[row+1]-Y[row])

static func weapon_icon(item:Dictionary)->Texture2D:
	var index=cell_index(item)
	if index<0:return null
	if _icons.has(index):return _icons[index]
	if _sheet==null:
		if not ResourceLoader.exists(SOURCE):return null
		var art:Texture2D=load(SOURCE)
		if art==null:return null
		_sheet=art.get_image()
		if _sheet==null or _sheet.is_empty():return null
		if _sheet.is_compressed():_sheet.decompress()
		_sheet.convert(Image.FORMAT_RGBA8)
	if _sheet.get_size()!=Vector2i(1983,793):return null
	# Solid midnight slate tiles, intentionally opaque. Original pixel ranges
	# were measured: a clean y=385 gutter and five safe x bounds.
	var frame=Image.create(192,192,false,Image.FORMAT_RGBA8)
	frame.fill(Color("10151d"))
	var crop=_sheet.get_region(weapon_region(index))
	var scale=182.0/float(maxi(crop.get_width(),crop.get_height()))
	var size=Vector2i(roundi(crop.get_width()*scale),roundi(crop.get_height()*scale))
	crop.resize(size.x,size.y,Image.INTERPOLATE_LANCZOS)
	frame.blit_rect(crop,Rect2i(Vector2i.ZERO,size),(Vector2i(192,192)-size)/2)
	var accent=Color("c4a15f") if index<5 else Color("b55057")
	frame.fill_rect(Rect2i(1,1,190,2),accent)
	frame.fill_rect(Rect2i(1,189,190,2),accent)
	frame.fill_rect(Rect2i(1,3,2,186),accent)
	frame.fill_rect(Rect2i(189,3,2,186),accent)
	var tex=ImageTexture.create_from_image(frame)
	_icons[index]=tex
	return tex
