extends RefCounted

# Small vector heraldry, intentionally independent from game RNG and saved
# stats. Each persistent guild/team identity maps to a stable coat of arms.
static var _cache:Dictionary={}
const FIELDS=[
	["#244f62","#102b3c","#e4c28a"],["#6d3548","#361e35","#f1ceb1"],["#3f5d46","#172f2a","#d9c68a"],["#464468","#24203d","#d5c6e7"],
	["#80603d","#3d2c20","#e9d39f"],["#315461","#17363d","#b6dadd"],["#603d3e","#2e222d","#dcb78b"],["#465369","#242d44","#d6dbe2"],
	["#735e35","#2f3b2b","#d8d8a8"],["#4a365c","#28263b","#edc987"]
]
const SIGILS=[
	'<path d="M48 22 L57 43 L80 47 L62 61 L66 83 L48 71 L30 83 L34 61 L16 47 L39 43 Z"/>',
	'<path d="M48 20 L55 40 L61 33 L56 60 L67 69 L48 85 L29 69 L40 60 L35 33 L41 40 Z M48 41 L44 58 L52 58 Z" fill-rule="evenodd"/>',
	'<path d="M24 28 L29 25 L48 49 L67 25 L72 28 L54 56 L72 75 L65 82 L48 63 L31 82 L24 75 L42 56 Z M22 48 L39 34 L43 39 L26 53 Z M74 48 L57 34 L53 39 L70 53 Z"/>',
	'<path d="M48 24 L80 49 L48 82 L16 49 Z M48 35 L27 50 L48 71 L69 50 Z" fill-rule="evenodd"/><circle cx="48" cy="50" r="7"/>',
	'<path d="M67 28 C43 18 24 35 25 54 C26 76 48 84 68 70 C47 73 39 61 39 48 C39 35 50 28 67 28 Z"/><path d="M66 39 L70 47 L79 48 L72 54 L74 63 L66 58 L58 63 L60 54 L53 48 L62 47 Z"/>',
	'<path d="M48 28 L60 46 L79 36 L72 68 L24 68 L17 36 L36 46 Z M28 74 H68 V80 H28 Z"/><circle cx="48" cy="23" r="4"/>',
	'<path d="M47 22 L64 35 L58 48 L77 59 L58 59 L48 81 L37 59 L19 59 L38 48 L32 35 Z M48 36 L43 44 L53 44 Z" fill-rule="evenodd"/>',
	'<path d="M47 23 L77 50 L63 50 L74 63 L57 63 L57 78 L39 78 L39 63 L22 63 L33 50 L19 50 Z"/>',
	'<path d="M48 23 L55 39 L72 35 L70 52 L80 64 L62 66 L48 82 L34 66 L16 64 L26 52 L24 35 L41 39 Z M48 40 L37 53 L48 67 L59 53 Z" fill-rule="evenodd"/>',
	'<path d="M48 24 C63 38 69 44 69 58 C69 71 59 81 48 81 C37 81 27 71 27 58 C27 45 39 37 48 24 Z M48 47 C41 58 38 63 48 72 C58 63 55 58 48 47 Z" fill-rule="evenodd"/>',
	'<path d="M48 23 L61 42 L73 28 L78 32 L66 58 L72 74 L64 79 L48 66 L32 79 L24 74 L30 58 L18 32 L23 28 L35 42 Z M48 45 L40 56 L48 64 L56 56 Z" fill-rule="evenodd"/>',
	'<path d="M20 38 L48 23 L76 38 L65 73 L48 84 L31 73 Z M48 34 L34 43 L40 65 L48 72 L56 65 L62 43 Z" fill-rule="evenodd"/><path d="M45 42 H51 V62 H45 Z"/>'
]
const SHAPES=[
	"M11 11 Q48 4 85 11 L81 57 Q75 82 48 93 Q21 82 15 57 Z",
	"M13 8 H83 V49 Q83 73 48 93 Q13 73 13 49 Z",
	"M13 10 Q48 20 83 10 L80 62 L48 93 L16 62 Z",
	"M10 13 L23 8 H73 L86 13 L81 61 Q75 80 48 93 Q21 80 15 61 Z"
]

static func _texture(svg:String,key:String)->Texture2D:
	if _cache.has(key):return _cache[key]
	var img=Image.new()
	if img.load_svg_from_string(svg)!=OK:return null
	var tx=ImageTexture.create_from_image(img);_cache[key]=tx
	return tx

static func crest(id:String)->Texture2D:
	var key="crest:"+id
	if _cache.has(key):return _cache[key]
	var h=abs(id.hash());var field=FIELDS[posmod(h,FIELDS.size())]
	var shape=SHAPES[posmod(h/17,SHAPES.size())]
	var sigil=SIGILS[posmod(h/13,SIGILS.size())]
	var pattern=""
	match posmod(h/37,4):
		0:pattern='<path d="M5 10 L95 75 L95 95 L5 30 Z" fill="%s" opacity=".22"/><path d="M5 22 L95 87" stroke="%s" stroke-width="2" opacity=".3"/>'%[field[2],field[2]]
		1:pattern='<path d="M0 56 H96 V96 H0 Z" fill="#060d17" opacity=".45"/><path d="M0 53 H96" stroke="%s" stroke-width="2" opacity=".3"/>'%field[2]
		2:pattern='<path d="M43 0 H53 V96 H43 Z" fill="%s" opacity=".28"/><path d="M14 0 L82 96 M82 0 L14 96" stroke="%s" opacity=".16" stroke-width="2"/>'%[field[2],field[2]]
		_:pattern='<path d="M0 30 L48 63 L96 30 V49 L48 82 L0 49 Z" fill="%s" opacity=".22"/>'%field[2]
	var svg='<svg xmlns="http://www.w3.org/2000/svg" width="96" height="96" viewBox="0 0 96 96"><defs><linearGradient id="f" x1="0" x2="0.5" y1="0" y2="1"><stop offset="0" stop-color="%s"/><stop offset="1" stop-color="%s"/></linearGradient><clipPath id="s"><path d="%s"/></clipPath></defs><path d="%s" transform="translate(0 1)" fill="#090d13" stroke="#11161a" stroke-width="4"/><path d="%s" fill="url(#f)" stroke="%s" stroke-width="3"/><g clip-path="url(#s)">%s<path d="M13 18 Q48 11 83 18" fill="none" stroke="#fff4d5" opacity=".32" stroke-width="1"/></g><g transform="translate(5 4) scale(.9)" fill="#090f17" opacity=".5">%s</g><g transform="translate(5 2) scale(.9)" fill="%s" stroke="%s" stroke-width=".5">%s</g><path d="M48 85 L50 88 L48 91 L46 88 Z" fill="%s"/></svg>'%[field[0],field[1],shape,shape,shape,field[2],pattern,sigil,field[2],field[2],sigil,field[2]]
	return _texture(svg,key)

static func symbol(key:String)->Texture2D:
	var shapes={
		"vip":'<path d="M8 16 L20 24 L32 8 L44 24 L56 16 L50 49 H14 Z M15 55 H49" fill="none" stroke-width="4" stroke-linejoin="round"/><circle cx="32" cy="8" r="3"/>',
		"power":'<path d="M12 8 L20 10 L48 43 L56 45 L52 52 L45 50 L42 56 L36 50 L39 44 Z M52 8 L44 10 L16 43 L8 45 L12 52 L19 50 L22 56 L28 50 L25 44 Z" stroke-width="2"/>',
		"energy":'<path d="M36 5 L12 35 H29 L24 60 L53 27 H36 Z" stroke-width="2" stroke-linejoin="round"/>',
		"online":'<circle cx="22" cy="21" r="9" fill="none" stroke-width="4"/><circle cx="45" cy="26" r="7" fill="none" stroke-width="4"/><path d="M6 54 V48 Q6 37 22 37 Q38 37 38 48 V54 Z M40 40 Q57 38 58 50 V54 H43" fill="none" stroke-width="4"/>',
		"clock":'<circle cx="32" cy="32" r="25" fill="none" stroke-width="4"/><path d="M32 13 V32 L45 41" fill="none" stroke-width="4" stroke-linecap="round"/><circle cx="32" cy="32" r="3"/>'
	}
	var colors={"vip":"#d6b87d","power":"#c3d6e5","energy":"#8ec99b","online":"#80c1c6","clock":"#c9b18b"}
	var color=str(colors.get(key,"#d6b87d"))
	return _texture('<svg xmlns="http://www.w3.org/2000/svg" width="64" height="64" viewBox="0 0 64 64"><path d="M32 2 L61 18 V46 L32 62 L3 46 V18 Z" fill="#14212a" stroke="%s" stroke-width="1.5"/><g transform="translate(8 8) scale(.75)" fill="%s" stroke="%s">%s</g></svg>'%[color,color,color,shapes.get(key,"")],"symbol:"+key)
