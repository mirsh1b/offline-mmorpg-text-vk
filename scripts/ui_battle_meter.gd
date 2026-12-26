extends PanelContainer
## Optional live/replay HUD. Pure presentation over the already displayed
## canonical event prefix, plus exact same-boundary authoritative snapshots.
## NEVER reads future events, launches Combat, reads a game clock or awards
## anything. Renderer supplies actual canonical events/visible boundary.
signal expanded_changed(expanded:bool)
const Scheduler=preload("res://scripts/activity_scheduler.gd")
const GOLD=Color("e4c28a")
const IVORY=Color("eee9df")
const MUTED=Color("a7b5bc")
const TEAL=Color("7dc5c8")
const RED=Color("ea9b8a")
const PANEL=Color("19252e")
const INNER=Color("111b24")
const EDGE=Color("415560")
const EVENT_KEYS=["damage","damage_taken","shield_damage","shield_absorbed","healing","lifesteal_healed","heals","attacks","hits","misses","dodges","crits","crit_damage","turns_skipped","cc_applied","cc_received"]
const SNAPSHOT_KEYS=["damage","damage_taken","shield_damage","shield_absorbed","shield_granted","armor_prevented","overkill","healing","lifesteal_healed","heals","attacks","hits","misses","dodges","crits","crit_damage","cc_applied","cc_turns","cc_received","turns","turns_skipped","actions","kills","deaths"]
const KINDS=["attack","dot","reflect","heal","shield","status","miss","stun","forfeit"]
const SORT_KEYS=["dps","damage","damage_taken","shield_absorbed","armor_prevented","cc_turns","cc_applied","lifesteal_healed"]
const NAMES={"dps":"DPS · урон/с","damage":"Нанесено HP","damage_taken":"Получено HP","shield_absorbed":"Поглощено","armor_prevented":"Митигировано","cc_turns":"Ходов контроля","cc_applied":"Оглушений","lifesteal_healed":"Вампиризм"}
const TOP_COUNT=3
const REFRESH_MS=100
var _roster:Array=[]
var _prefix:Array=[]
var _exact:Array=[]
var _detailed:bool=false
var _cursor:int=0
var _elapsed:int=0
var _last_time:float=0.0
var _last_round:int=0
var _last_boundary:Dictionary={}
var _has_snapshot:bool=false
var _sort:String="dps"
var _expanded:bool=false
var _mass_compact:bool=false
var _heading:Label
var _options:HBoxContainer
var _built:bool=false
var _dirty:bool=false
var _timer:Timer
var _sort_option:OptionButton
var _mode_label:Label
var _toggle:Button
var _top_cards:Array=[]
var _top_rows:Array=[]
var _large:Tree
var _detail_note:Label
var _header:HBoxContainer
var _compact:VBoxContainer
var _root:VBoxContainer

func _ready()->void:_build()
func _box(bg:Color,edge:Color=EDGE,pad:int=6)->StyleBoxFlat:
	var st:=StyleBoxFlat.new();st.bg_color=bg;st.border_color=edge;st.set_border_width_all(1);st.set_corner_radius_all(6)
	st.content_margin_left=pad;st.content_margin_right=pad;st.content_margin_top=pad;st.content_margin_bottom=pad;return st
func _v(parent:Node,gap:int=3)->VBoxContainer:
	var v:=VBoxContainer.new();v.add_theme_constant_override("separation",gap);v.size_flags_horizontal=Control.SIZE_EXPAND_FILL;parent.add_child(v);return v
func _h(parent:Node,gap:int=5)->HBoxContainer:
	var h:=HBoxContainer.new();h.add_theme_constant_override("separation",gap);h.size_flags_horizontal=Control.SIZE_EXPAND_FILL;parent.add_child(h);return h
func _label(parent:Node,text:String="",size_px:int=14,color:Color=IVORY)->Label:
	var l:=Label.new();l.text=text;l.add_theme_color_override("font_color",color);l.add_theme_font_size_override("font_size",size_px)
	l.clip_text=true;l.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS;l.size_flags_horizontal=Control.SIZE_EXPAND_FILL;parent.add_child(l);return l
func _build()->void:
	if _built:return
	_built=true;add_theme_stylebox_override("panel",_box(PANEL,EDGE,7));custom_minimum_size.x=344
	_root=_v(self,5);_header=_h(_root,5)
	_heading=_label(_header,"БОЕВЫЕ ПОКАЗАТЕЛИ",16,GOLD)
	_toggle=Button.new();_toggle.text="Все бойцы";_toggle.custom_minimum_size=Vector2(103,31);_header.add_child(_toggle);_toggle.pressed.connect(func():set_expanded(not _expanded))
	var options:=_h(_root,4);_options=options;_mode_label=_label(options,"0,000 с · данных нет",13,MUTED)
	_sort_option=OptionButton.new();_sort_option.custom_minimum_size=Vector2(142,31)
	for k in SORT_KEYS:_sort_option.add_item(str(NAMES[k]))
	options.add_child(_sort_option);_sort_option.item_selected.connect(func(i):
		if i in range(SORT_KEYS.size()):set_sort_metric(str(SORT_KEYS[i])))
	_compact=_v(_root,4)
	for side in 2:
		var card:=PanelContainer.new();card.add_theme_stylebox_override("panel",_box(INNER,TEAL.darkened(0.55) if side==0 else RED.darkened(0.55),5));_compact.add_child(card);_top_cards.append(card)
		var v:=_v(card,2);_label(v,"Сторона I" if side==0 else "Сторона II",14,TEAL if side==0 else RED)
		_top_rows.append(_v(v,1))
	_large=Tree.new();_large.name="MeterFullRoster";_large.hide_root=true;_large.columns=10;_large.column_titles_visible=true;_large.select_mode=Tree.SELECT_ROW
	_large.add_theme_stylebox_override("panel",_box(INNER,EDGE,3));_large.add_theme_font_size_override("font_size",14)
	var headers:Array=["Боец","Стор.","Урон","DPS","Получ.","Щит","Броня","Огл.","КК ходы","Вамп."]
	var widths:Array=[135,40,78,70,78,70,74,60,78,72]
	for i in headers.size():
		_large.set_column_title(i,headers[i]);_large.set_column_custom_minimum_width(i,widths[i]);_large.set_column_expand(i,i==0)
	_large.custom_minimum_size=Vector2(0,245);_large.size_flags_horizontal=Control.SIZE_EXPAND_FILL;_root.add_child(_large);_large.hide()
	_detail_note=_label(_root,"—  показатель ещё не записан",12,MUTED);_detail_note.tooltip_text="DPS = фактический урон по HP / прошедшие канонические секунды боя. Скорость анимации и ожидание решения не учитываются."
	_timer=Timer.new();_timer.one_shot=true;_timer.wait_time=float(REFRESH_MS)/1000.0;add_child(_timer);_timer.timeout.connect(_refresh)
	_refresh()
func _count(v:Variant)->bool:return v is int and int(v)>=0
func _num(v:Variant)->bool:return (v is int or v is float) and is_finite(float(v)) and float(v)>=0.0
func _blank_rows()->Array:
	var out:Array=[]
	for i in _roster.size():
		var m:Dictionary={}
		if _detailed:
			for k in EVENT_KEYS:m[k]=0
		out.append(m)
	return out
# Only actual initial identities; report/stat/HP/equipment fields deliberately
# not copied. In a silent battle no event counter exists until exact snapshot.
func begin(initial_units:Array,detailed:bool=true)->bool:
	_build()
	if initial_units.size()<2 or initial_units.size()>60:return false
	var seen:Dictionary={};var rows:Array=[];var counts:Array=[0,0]
	for i in initial_units.size():
		var row:Variant=initial_units[i]
		if not row is Dictionary or row.get("index")!=i or not row.get("side") is int or int(row["side"]) not in [0,1] or not row.get("id") is String or str(row["id"]).is_empty() or seen.has(row["id"]):return false
		seen[row["id"]]=true;counts[row["side"]]+=1
		rows.append({"id":row["id"],"index":i,"side":row["side"],"nick":str(row.get("nick",row["id"]))})
	if counts[0]<1 or counts[1]<1 or counts[0]>30 or counts[1]>30:return false
	_roster=rows;_detailed=detailed;_prefix=_blank_rows();_exact=[];_has_snapshot=false;_cursor=0;_elapsed=0;_last_time=0.0;_last_round=0;_last_boundary={};_queue_refresh(true);return true
func _inc(rows:Array,index:int,key:String,amount:int)->void:rows[index][key]=int(rows[index].get(key,0))+amount
func _valid_event(e:Variant,last_time:float,last_round:int)->bool:
	if not e is Dictionary or not e.get("actor") is int or not e.get("target") is int or not int(e["actor"]) in range(_roster.size()) or not int(e["target"]) in range(_roster.size()):return false
	if not _num(e.get("time")) or float(e["time"])<last_time or not e.get("round") is int or int(e["round"])<last_round or not e.get("kind") in KINDS or not e.get("skill") is String or not e.get("crit") is bool:return false
	for k in ["damage","amount","absorbed"]:
		if not _count(e.get(k)):return false
	if e.has("actor_side") and e["actor_side"]!=_roster[e["actor"]]["side"]:return false
	if e.has("target_side") and e["target_side"]!=_roster[e["target"]]["side"]:return false
	var damaging:bool=e["kind"] in ["attack","dot","reflect"]
	return e["damage"]==(e["amount"] if damaging else 0) and (damaging or int(e["absorbed"])==0)
func _boundary(e:Dictionary)->Dictionary:
	# Bounded fingerprint of previously observed event, not future data.
	var out:Dictionary={}
	for k in ["round","time","actor","target","kind","skill","amount","damage","absorbed","crit"]:out[k]=e[k]
	return out
func _observe(rows:Array,e:Dictionary)->void:
	var ai:int=e["actor"];var ti:int=e["target"];var amount:int=e["damage"];var kind:String=e["kind"]
	if kind in ["attack","dot","reflect"]:
		_inc(rows,ai,"damage",amount);_inc(rows,ti,"damage_taken",amount)
		_inc(rows,ai,"shield_damage",e["absorbed"]);_inc(rows,ti,"shield_absorbed",e["absorbed"])
	match kind:
		"attack":
			_inc(rows,ai,"attacks",1);_inc(rows,ai,"hits",1)
			if e["crit"]:_inc(rows,ai,"crits",1);_inc(rows,ai,"crit_damage",amount)
		"miss":
			_inc(rows,ai,"attacks",1);_inc(rows,ai,"misses",1);_inc(rows,ti,"dodges",1)
		"heal":
			_inc(rows,ai,"healing",e["amount"]);_inc(rows,ai,"heals",1)
			if e["skill"]=="Вампиризм":_inc(rows,ai,"lifesteal_healed",e["amount"])
		"stun":_inc(rows,ai,"turns_skipped",1)
		"status":
			# Actual engine emits exactly this status when it increments
			# cc_applied/cc_received. The skipped turn's credited controller
			# is NOT known from that later event; no cc_turns inferred.
			if e["skill"]=="Оглушение":_inc(rows,ai,"cc_applied",1);_inc(rows,ti,"cc_received",1)

# Accept raw Combat events or equivalent recorded report frames. The caller
# may hold a full auto result, but ONLY [0,visible_count) is ever inspected.
# Prefix cursor can rewind; same immutable stream is required between begin
# calls. No per-event growth of a second stored log, only <=60 counters.
func set_prefix(events:Array,visible_count:int,reset_boundary:bool=false)->bool:
	if _roster.is_empty() or visible_count<0 or visible_count>events.size() or (not _detailed and visible_count>0):return false
	var rewind:bool=reset_boundary or visible_count<_cursor
	# Detect source switch/alteration of last observed boundary. Do not
	# inspect a previously unshown event, including while seeking backward.
	if not rewind and _cursor>0:
		var observed:Variant=events[_cursor-1]
		if not observed is Dictionary or not _valid_event(observed,0.0,0) or _boundary(observed)!=_last_boundary:return false
	if not rewind and visible_count==_cursor:return true
	var rows:Array=_blank_rows() if rewind else _prefix.duplicate(true)
	var start:int=0 if rewind else _cursor;var time:float=0.0 if rewind else _last_time;var round_no:int=0 if rewind else _last_round
	var last:Dictionary={} if rewind else _last_boundary
	for i in range(start,visible_count):
		var raw:Variant=events[i]
		if not _valid_event(raw,time,round_no):return false
		var event:Dictionary=raw;_observe(rows,event);time=float(event["time"]);round_no=int(event["round"]);last=_boundary(event)
	_prefix=rows;_cursor=visible_count;_last_time=time;_last_round=round_no;_last_boundary=last
	# Actual engine initiative unit = 1000 canonical ms. No render delays,
	# animation speed, update cadence, or manual decision waits in this.
	_elapsed=0 if time<=0.0 else ceili(time*float(Scheduler.MS_PER_INITIATIVE))
	_exact=[];_has_snapshot=false;_queue_refresh();return true

# Actual Combat.battle_snapshot(session) or raw completed result once it
# reaches the DISPLAYED boundary, not the precomputed future result. Caller
# supplies the exact canonical ms already displayed. This API never
# inspects snapshots with additional hidden events or a later logical time.
func apply_authoritative_snapshot(snapshot:Dictionary,visible_ms:int)->bool:
	if _roster.is_empty() or visible_ms<0 or visible_ms<_elapsed or not snapshot.get("ok",false) or not snapshot.get("events") is Array or snapshot["events"].size()!=_cursor:return false
	var logical:Variant=snapshot.get("canonical_duration",snapshot.get("duration"))
	if not _num(logical):return false
	var ms:int=0 if float(logical)==0.0 and not snapshot.has("winner") else Scheduler.duration_ms(snapshot)
	if ms!=visible_ms or ms<0 or not snapshot.get("units") is Array or snapshot["units"].size()!=_roster.size():return false
	if _cursor>0:
		var last:Variant=snapshot["events"][_cursor-1]
		if not last is Dictionary or not _valid_event(last,0.0,0) or _boundary(last)!=_last_boundary:return false
	var actual:Array=[]
	for i in _roster.size():
		var unit:Variant=snapshot["units"][i]
		if not unit is Dictionary or unit.get("index")!=i or unit.get("id")!=_roster[i]["id"] or unit.get("side")!=_roster[i]["side"] or not unit.get("report") is Dictionary:return false
		var source:Dictionary=unit["report"];var row:Dictionary=_prefix[i].duplicate()
		if source.get("id")!=_roster[i]["id"] or source.get("index")!=i or source.get("side")!=_roster[i]["side"]:return false
		for k in SNAPSHOT_KEYS:
			if not source.has(k):continue
			if not _count(source[k]):return false
			# Every actually event-derived counter must agree with the
			# snapshot before attaching additional authoritative fields.
			if _detailed and row.has(k) and row[k]!=source[k]:return false
			row[k]=source[k]
		actual.append(row)
	_exact=actual;_has_snapshot=true;_elapsed=visible_ms;_queue_refresh();return true
func _rows()->Array:
	var out:Array=[]
	for i in _roster.size():
		var row:Dictionary=_roster[i].duplicate();var metrics:Dictionary=(_exact[i] if _has_snapshot else _prefix[i]).duplicate()
		row["metrics"]=metrics
		if _elapsed>0 and metrics.has("damage"):
			row["dps"]=float(metrics["damage"])*1000.0/float(_elapsed)
		out.append(row)
	return out
func meter_snapshot()->Dictionary:
	# No source array/session or future counters returned.
	return {"visible_events":_cursor,"canonical_elapsed_ms":_elapsed,"authoritative":_has_snapshot,"detailed":_detailed,"rows":_rows()}
func _sorted(rows:Array,side:int=-1)->Array:
	var out:Array=[]
	for row in rows:
		if side<0 or row["side"]==side:out.append(row)
	out.sort_custom(func(a,b):
		var ma:Variant=a.get("dps") if _sort=="dps" else a["metrics"].get(_sort)
		var mb:Variant=b.get("dps") if _sort=="dps" else b["metrics"].get(_sort)
		if (ma==null)!=(mb==null):return ma!=null
		if ma!=null and mb!=null and float(ma)!=float(mb):return float(ma)>float(mb)
		return int(a["index"])<int(b["index"]))
	return out
func set_sort_metric(key:String)->bool:
	if not key in SORT_KEYS:return false
	_sort=key;_sort_option.select(SORT_KEYS.find(key));_queue_refresh(true);return true
func set_mass_compact(enabled:bool)->void:
	_mass_compact=enabled
	_apply_density()

func _apply_density()->void:
	custom_minimum_size.x=790 if _expanded else (276 if _mass_compact else 344)
	if is_instance_valid(_heading):
		_heading.text="ПОКАЗАТЕЛИ" if _mass_compact and not _expanded else "БОЕВЫЕ ПОКАЗАТЕЛИ"
		_heading.add_theme_font_size_override("font_size",15 if _mass_compact and not _expanded else 16)
		_mode_label.add_theme_font_size_override("font_size",14 if _mass_compact and not _expanded else 13)
		_detail_note.add_theme_font_size_override("font_size",13 if _mass_compact and not _expanded else 12)
		_toggle.custom_minimum_size.x=84 if _mass_compact and not _expanded else 103
		_sort_option.custom_minimum_size.x=122 if _mass_compact and not _expanded else 142
		size_flags_vertical=Control.SIZE_SHRINK_BEGIN if _mass_compact and not _expanded else Control.SIZE_FILL
		_toggle.text="Свернуть" if _expanded else ("Все %d"%_roster.size() if _mass_compact else "Все бойцы")
		if _mass_compact and not _expanded:
			if _mode_label.get_parent()!=_root:
				_mode_label.reparent(_root,false);_root.move_child(_mode_label,_options.get_index())
			_sort_option.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		else:
			if _mode_label.get_parent()!=_options:
				_mode_label.reparent(_options,false);_options.move_child(_mode_label,0)
			_sort_option.size_flags_horizontal=Control.SIZE_FILL
	_queue_refresh(true)

func set_expanded(enabled:bool)->void:
	_expanded=enabled;_compact.visible=not enabled;_large.visible=enabled;_apply_density();expanded_changed.emit(enabled)
func _queue_refresh(now:bool=false)->void:
	if not _built:return
	_dirty=true
	if now or not is_inside_tree():
		if not _timer.is_stopped():_timer.stop()
		_refresh();return
	if _timer.is_stopped():_timer.start()
func _clear(node:Node)->void:
	for child in node.get_children():node.remove_child(child);child.queue_free()
func _format(v:Variant)->String:return "—" if v==null else str(int(v))
func _dps(row:Dictionary)->String:return ("%.1f"%float(row["dps"])).replace(".",",") if row.has("dps") else "—"
func _refresh()->void:
	_dirty=false
	if not _built:return
	if _mass_compact and not _expanded:_toggle.text="Все %d"%_roster.size()
	var rows:Array=_rows()
	_mode_label.text=("%.3f с"% (float(_elapsed)/1000.0)).replace(".",",")+(" · точный снимок" if _has_snapshot else (" · события" if _detailed else " · данных нет"))
	for side in 2:
		_clear(_top_rows[side])
		var sorted:Array=_sorted(rows,side)
		for a in sorted.slice(0,mini(TOP_COUNT,sorted.size())):
			var line:=_h(_top_rows[side],5);var who:=_label(line,str(a["nick"]),14 if _mass_compact and not _expanded else 13,IVORY);who.tooltip_text=str(a["nick"])
			var m:Dictionary=a["metrics"]
			var values:String=_format(m.get("damage"))+"  |  "+_dps(a)
			var tip:String="Урон по HP "+_format(m.get("damage"))+" · DPS "+_dps(a)
			if not _sort in ["damage","dps"]:values+="  |  "+_format(m.get(_sort));tip+=" · "+str(NAMES[_sort])+" "+_format(m.get(_sort))
			var val:=_label(line,values,14 if _mass_compact and not _expanded else 13,TEAL if side==0 else RED);val.custom_minimum_size.x=185 if not _sort in ["damage","dps"] else 130;val.size_flags_horizontal=Control.SIZE_SHRINK_END;val.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT;val.tooltip_text=tip
		if sorted.is_empty():_label(_top_rows[side],"Нет данных.",13,MUTED)
	_large.clear()
	if _expanded:
		var root:=_large.create_item()
		for a in _sorted(rows):
			var item:=_large.create_item(root);var m:Dictionary=a["metrics"]
			item.set_text(0,str(a["nick"]));item.set_tooltip_text(0,str(a["nick"]));item.set_metadata(0,a["id"]);item.set_text(1,"I" if a["side"]==0 else "II");item.set_custom_color(1,TEAL if a["side"]==0 else RED)
			var values:Array=[_format(m.get("damage")),_dps(a),_format(m.get("damage_taken")),_format(m.get("shield_absorbed")),_format(m.get("armor_prevented")),_format(m.get("cc_applied")),_format(m.get("cc_turns")),_format(m.get("lifesteal_healed"))]
			for i in values.size():
				item.set_text(i+2,values[i]);item.set_text_alignment(i+2,HORIZONTAL_ALIGNMENT_RIGHT)
				if values[i]=="—":item.set_custom_color(i+2,MUTED)
	_detail_note.text="Урон | DPS · без анимации" if _mass_compact and not _expanded else ("Урон | DPS | "+str(NAMES[_sort]) if not _sort in ["damage","dps"] else "Урон | DPS")+"  ·  — нет записи; без учёта анимации"
