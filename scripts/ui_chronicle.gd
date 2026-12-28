extends RefCounted

const SocialSkin=preload("res://scripts/ui_social_skin.gd")
const GOLD=Color("e4c28a")
const IVORY=Color("eee9df")
const MUTED=Color("adb8bd")
const EDGE=Color("485751")
const PAGE_SIZE=16
var ui
var filter="Всё"
var page=0
var expanded=""

static func category(event:Dictionary)->String:
	var raw=str(event.get("category","Мир"))
	var low=(raw+" "+str(event.get("text",""))).to_lower()
	if raw.to_lower().contains("vip") or raw.to_lower().contains("донат"):return "VIP"
	if raw.to_lower().contains("арен") or raw.to_lower().contains("рейтинг"):return "Арена"
	if raw.to_lower().contains("гильд") or raw.to_lower().contains("рейд") or raw.to_lower().contains("войн"):return "Гильдии"
	if raw.to_lower().contains("аукцион") or raw.to_lower().contains("торгов"):return "Торговля"
	if raw.to_lower().contains("босс") or raw.to_lower().contains("башн") or raw.to_lower().contains("подзем"):return "PvE"
	if event.has("items") or low.contains("мифич") or low.contains("легендар") or low.contains("редкий предмет"):return "Лут"
	if raw.to_lower().contains("сервер") or raw.to_lower().contains("сезон"):return "Сервер"
	return "Мир"

static func significant(event:Dictionary)->bool:
	if event.has("important"):return bool(event.get("important",false))
	var cat=category(event)
	var words=str(event.get("text","")).to_lower()
	if str(event.get("category",""))=="Автофарм":return false
	if cat in ["VIP","Лут","Сервер"]:return true
	if cat=="Арена":return words.contains("место") or words.contains("лигу") or words.contains("легенд") or words.contains("вас")
	if cat=="Гильдии":return words.contains("рейд") or words.contains("войн") or words.contains("основал")
	if cat=="PvE":return words.contains("босс") or words.contains("дракон") or words.contains("полностью")
	if cat=="Торговля":return words.contains("мифич") or words.contains("легендар")
	return false

static func filtered(events:Array,kind:String)->Array:
	var out:Array=[]
	var batches:Dictionary={}
	for i in range(events.size()-1,-1,-1):
		var e=events[i]
		if not e is Dictionary:continue
		if kind=="Важное" and not significant(e):continue
		if kind not in ["Всё","Важное"] and category(e)!=kind:continue
		var batch=str(e.get("batch_id",""))
		if not batch.is_empty():
			if batches.has(batch):continue
			batches[batch]=true
		out.append(e)
	return out

func render(owner)->void:
	ui=owner
	ui._heading(ui.center,"Хроника мира","События происходят только из действительной симуляции. Один пакет наград — одна запись; трофеи доступны в деталях.")
	var controls=ui._h(SocialSkin.surface(ui,ui.center,GOLD,4),7)
	var options=OptionButton.new()
	var filters=["Всё","Важное","Лут","Арена","VIP","Гильдии","Торговля","PvE","Сервер","Мир"]
	for k in filters:options.add_item(k)
	options.select(maxi(0,filters.find(filter)))
	options.item_selected.connect(func(idx):filter=filters[idx];page=0;ui._render_center())
	controls.add_child(options)
	ui._button(controls,"Обновить",ui._render_center,118,39)
	var all=filtered(ui.game.events,filter)
	ui._text(controls,"%d записей" % all.size(),17,MUTED).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var pages=maxi(1,ceili(float(all.size())/PAGE_SIZE))
	page=clampi(page,0,pages-1)
	_page(pages)
	if all.is_empty():ui._text(ui.center,"Нет событий выбранной категории.",18,MUTED)
	for index in range(page*PAGE_SIZE,mini(all.size(),(page+1)*PAGE_SIZE)):
		var e=all[index]
		var cat=category(e)
		var key=str([e.get("time",0),e.get("batch_id",""),e.get("text","")])
		var accent:Color={"Арена":Color("d8ac69"),"Гильдии":Color("c5b194"),"Лут":Color("c0a3de"),"Торговля":Color("8abf96"),"PvE":Color("69bfc4"),"VIP":Color("d8ac69"),"Сервер":Color("69bfc4")}.get(cat,MUTED)
		var card=SocialSkin.surface(ui,ui.center,accent,4);card.set_meta("social_chronicle_event",key)
		var v=ui._v(card,3)
		var row=ui._h(v,8)
		var stamp_col=ui._v(row,0);stamp_col.custom_minimum_size.x=110
		ui._text(stamp_col,cat,15,accent)
		ui._text(stamp_col,ui._short_time(float(e.get("time",0))),14,MUTED)
		ui._text(row,str(e.get("text","")),16,IVORY,true).size_flags_horizontal=Control.SIZE_EXPAND_FILL
		var items=e.get("items",[])
		if items is Array and not items.is_empty():
			var count=int(e.get("count",items.size()))
			var caption="Трофеи (%d из %d)" % [items.size(),count] if count>items.size() else "Трофеи (%d)" % items.size()
			ui._button(row,("Скрыть" if expanded==key else caption),func():expanded="" if expanded==key else key;ui._render_center(true),145,33)
			if expanded==key:
				if count>items.size():ui._text(v,"Записано %d подробностей из %d реальных трофеев." % [items.size(),count],14,MUTED,true)
				var grid=GridContainer.new()
				grid.columns=3
				grid.add_theme_constant_override("h_separation",6)
				v.add_child(grid)
				for item in items:
					if not item is Dictionary:continue
					var box=ui._h(grid,5)
					ui._item_icon(box,item,37)
					var title=ui._text(box,str(item.get("name","Предмет")),15,ui._rarity_color(ui._rarity(item)),true)
					title.tooltip_text=ui._item_details(item)
		var actor_id=str(e.get("actor_id",""))
		if not actor_id.is_empty() and not ui._find_actor(actor_id).is_empty():
			ui._button(row,"Профиль",func():ui._profile(actor_id),92,33)
		if ui.chat_ui!=null and not actor_id.is_empty() and ui.game.has_method("chat_replies"):
			ui._button(row,"Ответить",func():ui.chat_ui.select_context(e);ui._go("chat"),100,33)
	_page(pages)

func _page(pages:int)->void:
	var row=ui._h(ui.center,6)
	var prev=ui._button(row,"‹ Назад",func():page-=1;ui._render_center(),95,34)
	prev.disabled=page<=0
	var label=ui._text(row,"Страница %d / %d" % [page+1,pages],16,MUTED)
	label.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	var next=ui._button(row,"Далее ›",func():page+=1;ui._render_center(),95,34)
	next.disabled=page>=pages-1
