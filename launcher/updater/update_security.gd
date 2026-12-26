extends RefCounted
## The manifest can choose versions and hashes, never a path or a command.
const REPO_PATH: String="/mirsh1b/offline-mmorpg-text-vk/releases/"
const MANIFEST_URL: String="https://github.com"+REPO_PATH+"latest/download/update.json"
const BETA_MANIFEST_URL: String="https://raw.githubusercontent.com/mirsh1b/offline-mmorpg-text-vk/refs/heads/beta-channel/update.json"
const GAME_NAME: String="Rubezh.exe"
const LAUNCHER_NAME: String="RubezhLauncher.exe"
const HELPER_NAME: String="RubezhUpdaterHelper.exe"
const UPDATE_DIR: String=".rubezh-updater"
const MAX_MANIFEST: int=262144
const MAX_ASSET: int=1073741824 # 1 GiB per self-contained Windows executable.
const MAX_REDIRECTS: int=5
const ASSET_HOSTS: Array[String]=["release-assets.githubusercontent.com","objects.githubusercontent.com","github-releases.githubusercontent.com"]
const HEX: String="0123456789abcdef"
const TAG_CHARS: String="abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789._-"
const VERSION_CHARS: String="abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789.-+"

static func bad(message:String)->Dictionary:
	return {"ok":false,"error":message}

static func fixed_name(kind:String)->String:
	match kind:
		"game": return GAME_NAME
		"launcher": return LAUNCHER_NAME
		"manifest": return "update.json"
	return ""

static func valid_hex(value:Variant,length:int)->bool:
	if not value is String or value.length()!=length:return false
	for c in value:
		if not c in HEX:return false
	return true

static func _chars_only(value:String,allowed:String)->bool:
	if value.is_empty():return false
	for c in value:
		if not c in allowed:return false
	return true

static func _numeric(value:String)->bool:
	return _chars_only(value,"0123456789")

static func _version_parts(value:Variant)->Dictionary:
	if not value is String:return {}
	var input:String=value
	if input.length()>80 or not _chars_only(input,VERSION_CHARS):return {}
	var plus:PackedStringArray=input.split("+",true)
	if plus.size()>2:return {}
	if plus.size()==2:
		for id in plus[1].split(".",true):
			if not _chars_only(id,"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-"):return {}
	var main:String=plus[0]
	var dash:int=main.find("-")
	var core:String=main if dash<0 else main.substr(0,dash)
	var prerelease:PackedStringArray=PackedStringArray() if dash<0 else main.substr(dash+1).split(".",true)
	var numbers:PackedStringArray=core.split(".",true)
	if numbers.size()!=3:return {}
	var parsed:Array[int]=[]
	for n in numbers:
		if not _numeric(n) or n.length()>9 or (n.length()>1 and n.begins_with("0")):return {}
		parsed.append(n.to_int())
	for id in prerelease:
		if not _chars_only(id,"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-"):return {}
		if _numeric(id) and id.length()>1 and id.begins_with("0"):return {}
	return {"numbers":parsed,"pre":prerelease}

static func valid_version(value:Variant)->bool:
	return not _version_parts(value).is_empty()

static func compare_versions(a:String,b:String)->int:
	# SemVer 2 ordering; release build metadata does not change precedence.
	var av:Dictionary=_version_parts(a);var bv:Dictionary=_version_parts(b)
	if av.is_empty() or bv.is_empty():return 0
	for i in 3:
		if av["numbers"][i]!=bv["numbers"][i]:return -1 if av["numbers"][i]<bv["numbers"][i] else 1
	var ap:PackedStringArray=av["pre"];var bp:PackedStringArray=bv["pre"]
	if ap.is_empty()!=bp.is_empty():return 1 if ap.is_empty() else -1
	for i in mini(ap.size(),bp.size()):
		if ap[i]==bp[i]:continue
		var an:bool=_numeric(ap[i]);var bn:bool=_numeric(bp[i])
		if an and bn:
			if ap[i].length()!=bp[i].length():return -1 if ap[i].length()<bp[i].length() else 1
			return -1 if ap[i]<bp[i] else 1
		if an!=bn:return -1 if an else 1
		return -1 if ap[i]<bp[i] else 1
	return -1 if ap.size()<bp.size() else (1 if ap.size()>bp.size() else 0)

static func size_value(value:Variant)->int:
	# JSON decodes numbers as floats; reject lossy, negative and out-of-policy values.
	if not (value is int or value is float):return -1
	var number:float=float(value)
	if not is_finite(number) or number<128.0 or number>float(MAX_ASSET) or number!=floor(number):return -1
	return int(number)

static func _safe_url_text(url:String)->bool:
	if url.length()>8192 or not url.begins_with("https://"):return false
	for c in url:
		var code:int=c.unicode_at(0)
		if code<=32 or code>=127 or c=="\\" or c=="#":return false
	return true

static func split_https(url:String)->Dictionary:
	if not _safe_url_text(url):return {}
	var rest:String=url.substr(8)
	var slash:int=rest.find("/")
	if slash<1:return {}
	var host:String=rest.substr(0,slash)
	# Exact authorities only. No userinfo, aliases, alternate ports or IDN.
	if host!="github.com" and host!="raw.githubusercontent.com" and not host in ASSET_HOSTS:return {}
	var target:String=rest.substr(slash)
	var question:int=target.find("?")
	var path:String=target if question<0 else target.substr(0,question)
	var query:String="" if question<0 else target.substr(question+1)
	if path.contains("..") or path.contains("%") or path.contains("//"):return {}
	return {"host":host,"target":target,"path":path,"query":query,"url":url}

static func _valid_tag(tag:String)->bool:
	return tag.length()>0 and tag.length()<=80 and not tag.begins_with(".") and not tag.ends_with(".") and _chars_only(tag,TAG_CHARS) and not tag.contains("..")

static func _repo_url(parts:Dictionary,kind:String)->bool:
	if parts.is_empty() or parts["host"]!="github.com" or not str(parts["query"]).is_empty():return false
	var name:String=fixed_name(kind)
	if name.is_empty():return false
	var path:String=parts["path"]
	if path==REPO_PATH+"latest/download/"+name:return true
	if not path.begins_with(REPO_PATH+"download/"):return false
	var tail:PackedStringArray=path.substr((REPO_PATH+"download/").length()).split("/",true)
	return tail.size()==2 and _valid_tag(tail[0]) and tail[1]==name

static func initial_url_allowed(url:String,kind:String)->bool:
	if kind=="manifest":return url in [MANIFEST_URL,BETA_MANIFEST_URL]
	var parts:Dictionary=split_https(url)
	return _repo_url(parts,kind) and str(parts.get("path","")).begins_with(REPO_PATH+"download/")

static func _asset_redirect(parts:Dictionary)->bool:
	if parts.is_empty() or not str(parts["host"]) in ASSET_HOSTS:return false
	var path:String=parts["path"]
	var components:PackedStringArray=path.split("/",false)
	if components.size()!=3:return false
	if not components[0] in ["github-production-release-asset","github-production-release-asset-2e65be"]:return false
	# GitHub signed CDN URLs identify a repository and release asset. Query
	# signatures belong only to the transfer; never write them to disk or logs.
	return _numeric(components[1]) and components[1].length()<=20 and components[2].length()<=96 and _chars_only(components[2],"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-") and not str(parts["query"]).is_empty()

static func redirect_url(previous:String,location:String,kind:String)->String:
	if location.begins_with("/") and not location.begins_with("//"):
		var previous_parts:Dictionary=split_https(previous)
		if previous_parts.is_empty() or previous_parts["host"]!="github.com":return ""
		location="https://github.com"+location
	var start:Dictionary=split_https(previous)
	var end:Dictionary=split_https(location)
	if start.is_empty() or end.is_empty():return ""
	# Only the repository can introduce the CDN hop. No CDN-to-CDN hops or
	# arbitrary redirects are trusted, even if they happen to use HTTPS.
	if start["host"]!="github.com" or not _repo_url(start,kind):return ""
	if _repo_url(end,kind) or _asset_redirect(end):return location
	return ""

static func _keys_allowed(data:Dictionary,allowed:Array)->bool:
	for key in data:
		if not key in allowed:return false
	return true

static func local_spec(value:Variant)->Dictionary:
	if not value is Dictionary:return {}
	var data:Dictionary=value
	if not _keys_allowed(data,["version","sha256","size_bytes"]):return {}
	if not valid_version(data.get("version")):return {}
	var hash:Variant=data.get("sha256")
	if not hash is String:return {}
	var canonical:String=hash.to_lower()
	if not valid_hex(canonical,64):return {}
	var bytes:int=size_value(data.get("size_bytes"))
	if bytes<0:return {}
	return {"version":data["version"],"sha256":canonical,"size_bytes":bytes}

static func asset_spec(value:Variant,kind:String)->Dictionary:
	if not value is Dictionary:return {}
	var data:Dictionary=value
	if not _keys_allowed(data,["version","sha256","size_bytes","url","file","filename"]):return {}
	for key in ["file","filename"]:
		if data.has(key) and data[key]!=fixed_name(kind):return {}
	var spec:Dictionary=local_spec({"version":data.get("version"),"sha256":data.get("sha256"),"size_bytes":data.get("size_bytes")})
	if spec.is_empty() or not data.get("url") is String or not initial_url_allowed(data["url"],kind):return {}
	spec["url"]=data["url"]
	return spec

static func manifest_from_bytes(body:PackedByteArray,channel:String="stable")->Dictionary:
	if body.is_empty() or body.size()>MAX_MANIFEST:return bad("Недопустимый размер манифеста обновления.")
	var parser:=JSON.new()
	if parser.parse(body.get_string_from_utf8())!=OK or not parser.data is Dictionary:return bad("Некорректный JSON манифеста.")
	var data:Dictionary=parser.data
	if not _keys_allowed(data,["schema","version","game","launcher","changelog","published_at"]):return bad("Неизвестные поля манифеста обновления.")
	if not (data.get("schema") is int or data.get("schema") is float) or data["schema"]!=1:return bad("Неподдерживаемая версия манифеста.")
	if data.has("version") and not valid_version(data["version"]):return bad("Некорректная версия релиза.")
	if data.has("published_at") and (not data["published_at"] is String or data["published_at"].length()>64):return bad("Некорректная дата релиза.")
	var game:Dictionary=asset_spec(data.get("game"),"game")
	var launcher:Dictionary=asset_spec(data.get("launcher"),"launcher")
	if game.is_empty() or launcher.is_empty():return bad("Манифест содержит неверную версию, ссылку, размер или SHA-256.")
	if not channel in ["stable","beta"]:return bad("Неизвестный канал обновлений.")
	var game_pre:bool=not _version_parts(game["version"])["pre"].is_empty()
	var launcher_pre:bool=not _version_parts(launcher["version"])["pre"].is_empty()
	if (channel=="stable" and (game_pre or launcher_pre)) or (channel=="beta" and (not game_pre or not launcher_pre)):
		return bad("Версии релиза не относятся к выбранному каналу обновлений.")
	var news:Array=[]
	var changes:Variant=data.get("changelog",[])
	if not changes is Array or changes.size()>30:return bad("Недопустимый формат новостей релиза.")
	for row in changes:
		if not row is Dictionary or not _keys_allowed(row,["title","body","date"]):return bad("Некорректная запись новостей релиза.")
		if not row.get("title") is String or not row.get("body") is String or not row.get("date","") is String:return bad("Некорректные поля новости.")
		if str(row["title"]).length()>160 or str(row["body"]).length()>5000 or str(row.get("date","")).length()>64:return bad("Слишком длинная запись новости.")
		news.append({"title":row["title"],"body":row["body"],"date":row.get("date","")})
	return {"ok":true,"game":game,"launcher":launcher,"news":news}

static func _has_control(value:String)->bool:
	for c in value:
		if c.unicode_at(0)<32:return true
	return false

static func clean_root(root:String)->String:
	var path:String=root.replace("\\","/")
	if path.ends_with("/") and path.length()>3:path=path.trim_suffix("/")
	if path.is_empty() or not path.is_absolute_path() or path.begins_with("//") or path.contains("//")  or _has_control(path):return ""
	if path.simplify_path()!=path:return ""
	if path=="/" or (path.length()==3 and path.ends_with(":/")):return ""
	# Only native absolute disk paths; no Godot res://, user:// or URI scheme.
	if path.contains(":") and not (path.length()>=4 and path[1]==":" and path[2]=="/" and _chars_only(path[0],"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz") and not path.substr(2).contains(":")):return ""
	return path

static func safe_root(root:String)->bool:
	var clean:String=clean_root(root)
	if clean.is_empty() or not DirAccess.dir_exists_absolute(clean):return false
	# Check every existing path component for symlink/junction redirection.
	var cursor:String=clean
	while true:
		var parent:String=cursor.get_base_dir()
		if parent.is_empty() or parent==cursor:break
		var dir:=DirAccess.open(parent)
		if dir==null or dir.is_link(cursor.get_file()):return false
		cursor=parent
	return true

static func safe_child(root:String,name:String)->bool:
	if not safe_root(root) or name.is_empty() or name=="." or name==".." or name.contains("/") or name.contains("\\") or name.contains(":")  or _has_control(name):return false
	var dir:=DirAccess.open(root)
	return dir!=null and not dir.is_link(name)

static func file_fingerprint(path:String)->Dictionary:
	var file:=FileAccess.open(path,FileAccess.READ)
	if file==null:return {}
	var length:int=file.get_length()
	file.close()
	if size_value(length)<0:return {}
	var hash:String=FileAccess.get_sha256(path).to_lower()
	return {"size_bytes":length,"sha256":hash} if valid_hex(hash,64) else {}

static func valid_fingerprint(value:Variant)->bool:
	return value is Dictionary and size_value(value.get("size_bytes"))>=0 and valid_hex(value.get("sha256"),64)

static func same_bytes(path:String,spec:Dictionary)->bool:
	if not valid_fingerprint(spec):return false
	var file:=FileAccess.open(path,FileAccess.READ)
	if file==null:return false
	var length:int=file.get_length()
	file.close()
	return length==int(spec["size_bytes"]) and FileAccess.get_sha256(path).to_lower()==str(spec["sha256"])

static func is_windows_executable(path:String)->bool:
	# We never extract archives. Require a real x86-64 PE executable, not an
	# arbitrary ZIP/script renamed to .exe. The SHA still authenticates bytes.
	var f:=FileAccess.open(path,FileAccess.READ)
	if f==null or f.get_length()<128:return false
	if f.get_16()!=0x5a4d:return false
	f.seek(0x3c)
	var pe:int=f.get_32()
	if pe<64 or pe>16777216 or pe+26>f.get_length():return false
	f.seek(pe)
	if f.get_32()!=0x00004550 or f.get_16()!=0x8664:return false
	var sections:int=f.get_16()
	if sections<1 or sections>96:return false
	f.seek(pe+20)
	var optional_size:int=f.get_16()
	var characteristics:int=f.get_16()
	return optional_size>=2 and pe+24+optional_size<=f.get_length() and (characteristics&0x0002)!=0 and f.get_16()==0x20b
