extends RefCounted

# Original static art for native menus only. The actual slot/weapon affinity/
# rarity selects a representative item silhouette; these are not gameplay stats.
const ATLAS_PATH = "res://assets/art/generated/b7_ui_equipment_rarity_atlas.webp"
const ATLAS_CELL_SIZE = 192
const ATLAS_COLUMNS = 16
const ATLAS_RARITIES = 6
const ACCENTS = ["9e9a92","6ebd67","62addc","be79df","f7c75d","f56667"]
static var _atlas: Image
static var _icons: Dictionary = {}
static var _seals: Dictionary = {}
static var _materials: Dictionary = {}

static func equipment_cell(item: Dictionary, rarity: int) -> int:
	var slot = str(item.get("slot", ""))
	var name = str(item.get("name", "")).to_lower()
	var fine = rarity >= 2
	match slot:
		"weapon":
			match str(item.get("affinity", "")):
				"berserker": return 1
				"archer": return 2
				"mage": return 3
				"assassin": return 4
				"warrior": return 0
			if str(item.get("weapon_type", "")) == "bow" or name.contains("лук"): return 2
			if name.contains("двуруч") or name.contains("клеймор"): return 1
			if name.contains("посох") or name.contains("жезл"): return 3
			if name.contains("кинжал") or name.contains("нож"): return 4
			return 0
		"helmet": return 6 if name.contains("корон") or name.contains("венец") else 5
		"chest": return 8 if fine else 7
		"gloves": return 10 if fine else 9
		"boots": return 12 if fine else 11
		"ring": return 14 if fine else 13
		"amulet": return 15
	return -1

static func _svg(svg: String) -> Image:
	var img = Image.new()
	if img.load_svg_from_string(svg) != OK: return null
	return img

static func equipment_icon(item: Dictionary, rarity: int) -> Texture2D:
	var empty:bool=str(item.get("name","" )).is_empty()
	# Gameplay rarity wins over a display hint whenever the item knows it.
	# The placeholder stays neutral and the weapon affinity/cell is unchanged.
	var rid:int=clampi(int(item.get("rarity",rarity)) if not empty else 0,0,ATLAS_RARITIES-1)
	var cell:int=equipment_cell(item,rid)
	if cell < 0: return null
	if _atlas == null or _atlas.is_empty():
		if not ResourceLoader.exists(ATLAS_PATH): return null
		var loaded:Texture2D = load(ATLAS_PATH)
		if loaded==null:return null
		_atlas=loaded.get_image()
		if _atlas==null or _atlas.is_empty():return null
		if _atlas.is_compressed():_atlas.decompress()
		_atlas.convert(Image.FORMAT_RGBA8)
	if _atlas.get_size()!=Vector2i(ATLAS_CELL_SIZE*ATLAS_COLUMNS,ATLAS_CELL_SIZE*ATLAS_RARITIES):return null
	var key = "%d:%d:%s" % [cell,rid,empty]
	if _icons.has(key): return _icons[key]
	# Exact rarity row and canonical item cell. Every illustration is painted
	# differently, including its material, plate/guard/setting and silhouette.
	var pos=Vector2i(cell*ATLAS_CELL_SIZE,rid*ATLAS_CELL_SIZE)
	var art=_atlas.get_region(Rect2i(pos,Vector2i(ATLAS_CELL_SIZE,ATLAS_CELL_SIZE)))
	art.resize(182,182,Image.INTERPOLATE_LANCZOS)
	var img = Image.create(192,192,false,Image.FORMAT_RGBA8)
	img.fill(Color("10212b"))
	img.blit_rect(art,Rect2i(Vector2i.ZERO,art.get_size()),Vector2i(5,5))
	var accent = Color(ACCENTS[rid]) if not empty else Color("5d6b73")
	if empty:
		for y in range(192):
			for x in range(192):
				var lum = img.get_pixel(x,y).get_luminance() * .52
				img.set_pixel(x,y,Color(lum*.85,lum*.95,lum,1.0))
	# The quiet rim reinforces the *already different* interiors; native labels
	# still identify actual rarity, class compatibility and real item name.
	var frame = _svg('<svg xmlns="http://www.w3.org/2000/svg" width="192" height="192" viewBox="0 0 192 192"><rect x="1" y="1" width="190" height="190" rx="8" fill="none" stroke="#0a121b" stroke-width="5"/><rect x="5" y="5" width="182" height="182" rx="7" fill="none" stroke="#%s" stroke-width="2" opacity=".8"/><path d="M4 35V9L9 4H35 M157 4H183L188 9V35 M4 157V183L9 188H35 M157 188H183L188 183V157" fill="none" stroke="#%s" stroke-width="4" stroke-linecap="square"/><path d="M77 187H115" stroke="#%s" stroke-width="5"/></svg>' % [accent.darkened(.22).to_html(false),accent.lightened(.20).to_html(false),accent.to_html(false)])
	if frame != null: img.blend_rect(frame,Rect2i(Vector2i.ZERO,frame.get_size()),Vector2i.ZERO)
	var tex = ImageTexture.create_from_image(img)
	_icons[key] = tex
	return tex

# Decorative class insignia, not a fictional guild/VIP/achievement badge.
static func class_seal(class_id: String, accent: Color) -> Texture2D:
	if _seals.has(class_id): return _seals[class_id]
	var mark = str({
		"warrior":'<path d="M24 17L42 11L60 17V38Q58 54 42 65Q26 54 24 38Z M42 21V53 M33 29H51" fill="none" stroke-width="3.4"/>',
		"berserker":'<path d="M23 60L57 23L61 13L51 17L17 54 M61 60L27 23L23 13L33 17L67 54 M18 48L30 60 M54 60L66 48" fill="none" stroke-width="3.6"/>',
		"archer":'<path d="M23 13Q75 40 23 67L41 40Z M14 41H66L54 30M66 41L54 52" fill="none" stroke-width="3.5"/>',
		"mage":'<path d="M42 12L55 33L42 52L29 33Z M42 52V67 M17 33H26 M58 33H67 M25 17L31 23 M59 17L53 23" fill="none" stroke-width="3.5"/>',
		"assassin":'<path d="M15 18Q38 18 42 39L32 35L16 18Z M69 18Q46 18 42 39L52 35L68 18Z M28 39L39 49L30 60 M56 39L45 49L54 60 M25 56L33 64 M51 64L59 56" fill="none" stroke-width="3.6"/>'
	}.get(class_id,'<path d="M42 16L64 42L42 68L20 42Z" fill="none" stroke-width="3.5"/>'))
	var col = accent.to_html(false)
	var img = _svg('<svg xmlns="http://www.w3.org/2000/svg" width="84" height="84" viewBox="0 0 84 84"><path d="M42 2L76 20V64L42 82L8 64V20Z" fill="#101b25" stroke="#%s" stroke-width="1.7"/><path d="M42 7L71 23V61L42 77L13 61V23Z" fill="none" stroke="#%s" stroke-width="1" opacity=".55"/><g stroke="#%s" stroke-linejoin="round" stroke-linecap="round">%s</g></svg>'%[col,col,col,mark])
	if img == null: return null
	var texture = ImageTexture.create_from_image(img)
	_seals[class_id] = texture
	return texture

# Scalable dark-metal engraved panels. 9-slicing preserves the ornamental
# corner geometry; all text remains a native control. Dense rows stay flat.
static func material_panel(bg:Color,edge:Color,pad_x:int,pad_y:int)->StyleBox:
	var key = "%s:%s:%d:%d"%[bg.to_html(),edge.to_html(),pad_x,pad_y]
	if _materials.has(key): return _materials[key]
	var hi = bg.lightened(.035).to_html(false)
	var lo = bg.darkened(.26).to_html(false)
	var line = edge.darkened(.16).to_html(false)
	var gleam = edge.lightened(.22).to_html(false)
	var svg='<svg xmlns="http://www.w3.org/2000/svg" width="64" height="64" viewBox="0 0 64 64"><defs><linearGradient id="slate" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#%s"/><stop offset=".40" stop-color="#%s"/><stop offset="1" stop-color="#%s"/></linearGradient></defs><path d="M7 1H57L63 7V57L57 63H7L1 57V7Z" fill="url(#slate)" stroke="#%s" stroke-width="1"/><path d="M10 3H54 M3 10V54 M61 10V54 M10 61H54" stroke="#%s" opacity=".38" stroke-width="1"/><g fill="none" stroke="#%s" stroke-width="1" opacity=".75"><path d="M3 16V9L9 3H16 M48 3H55L61 9V16 M3 48V55L9 61H16 M48 61H55L61 55V48"/><path d="M6 17V12L12 6H17 M47 6H52L58 12V17 M6 47V52L12 58H17 M47 58H52L58 52V47" opacity=".36"/></g></svg>'%[hi,bg.to_html(false),lo,line,gleam,gleam]
	var img = _svg(svg)
	if img == null:
		var fallback = StyleBoxFlat.new()
		fallback.bg_color=bg;fallback.border_color=edge;fallback.set_border_width_all(1)
		for side in [SIDE_LEFT,SIDE_RIGHT,SIDE_TOP,SIDE_BOTTOM]:fallback.set_content_margin(side,pad_x if side in [SIDE_LEFT,SIDE_RIGHT] else pad_y)
		return fallback
	var box = StyleBoxTexture.new()
	box.texture = ImageTexture.create_from_image(img)
	for side in [SIDE_LEFT,SIDE_RIGHT,SIDE_TOP,SIDE_BOTTOM]:
		box.set_texture_margin(side,18.0)
		box.set_content_margin(side,pad_x if side in [SIDE_LEFT,SIDE_RIGHT] else pad_y)
	_materials[key] = box
	return box
