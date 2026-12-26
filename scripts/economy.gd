extends RefCounted
## Local economy shared by the human and every persistent virtual actor.
## No network, external payments, special NPC rewards, or simulated/faked drops.

const SLOTS: Array[String] = ["weapon", "helmet", "chest", "gloves", "boots", "ring", "amulet"]
const SLOT_NAMES: Dictionary = {
	"weapon": "Оружие", "helmet": "Шлем", "chest": "Нагрудник", "gloves": "Перчатки",
	"boots": "Сапоги", "ring": "Кольцо", "amulet": "Амулет"
}
const RARITY_NAMES: Array[String] = ["Обычная", "Необычная", "Редкая", "Эпическая", "Легендарная", "Мифическая"]
const RARITY_COLORS: Array[String] = ["a7afba", "70c760", "59a9f6", "bc78fa", "ffc548", "ff536a"]
const STAT_NAMES: Dictionary = {
	"hp": "Здоровье", "atk": "Физ. атака", "matk": "Маг. атака", "def": "Защита",
	"speed": "Скорость", "crit": "Шанс крита", "crit_dmg": "Крит. урон",
	"dodge": "Уклонение", "lifesteal": "Вампиризм"
}
const STAT_KEYS: Array[String] = ["hp", "atk", "matk", "def", "speed", "crit", "crit_dmg", "dodge", "lifesteal"]
const FRACTION_STATS: Array[String] = ["crit", "crit_dmg", "dodge", "lifesteal"]
const RARITY_SCALE: Array[float] = [1.0, 1.33, 1.75, 2.45, 3.55, 5.2]
const AFFIX_COUNT: Array[int] = [1, 1, 2, 2, 3, 4]
# Conditional probability that a rolled item gains a named exceptional affix.
const SPECIAL_AFFIX_CHANCES: Array[float] = [0.0,0.0,0.0002,0.001,0.005,0.02]
const SPECIAL_AFFIX_NAMES: Dictionary = {
	"hp":"Кровь титана", "atk":"Ярость рассвета", "matk":"Эхо разлома", "def":"Панцирь гранита",
	"speed":"Наследие ветров", "crit":"Глаз охотника", "crit_dmg":"Клятва убийцы",
	"dodge":"Тень фантома", "lifesteal":"Поцелуй Бездны"
}
const SET_DEFINITIONS: Dictionary = {
	"vanguard":{"name":"Стражи гранита","description":"Доспехи стойкого защитника. Здоровье, защита и восстановление.","class":"warrior",
		"tiers":{2:{"hp":16.0,"def":3.0},4:{"def":5.5,"lifesteal":0.012},6:{"hp":36.0,"atk":5.0,"dodge":0.014}}},
	"shadow":{"name":"Клятва теней","description":"Скорость, критические удары и уклонение для охотника.","class":"assassin",
		"tiers":{2:{"speed":2.5,"crit":0.010},4:{"atk":5.5,"dodge":0.016},6:{"speed":5.0,"crit_dmg":0.055,"lifesteal":0.012}}},
	"arcanum":{"name":"Печать арканума","description":"Магическая сила, критический урон и выживание чародея.","class":"mage",
		"tiers":{2:{"matk":4.5,"hp":9.0},4:{"matk":6.0,"crit_dmg":0.040},6:{"matk":9.0,"hp":24.0,"crit":0.017}}},
	"berserker":{"name":"Клятва сокрушителя","description":"Тяжёлая экипировка берсерка. Физическая сила, критические удары и стойкость в ближнем бою.","class":"berserker",
		"tiers":{2:{"atk":4.5,"hp":9.0},4:{"atk":5.5,"crit_dmg":0.040},6:{"atk":8.0,"hp":24.0,"crit":0.016}}},
	"archer":{"name":"Клятва следопыта","description":"Снаряжение лучника. Физическая атака, скорость и точные критические выстрелы.","class":"archer",
		"tiers":{2:{"atk":3.5,"speed":1.5},4:{"atk":5.0,"crit":0.012},6:{"hp":16.0,"speed":3.0,"crit_dmg":0.040}}}
}
const SET_IDS: Array[String] = ["vanguard","shadow","arcanum","berserker","archer"]
const COLLECTIONS: Array = [
	{"id":"boss_relics","name":"Хранитель реликвий","description":"Найдите все пять сверхредких именных трофеев финальных боссов.","kind":"unique","total":5,"gold":1200,"crystals":250,"keys":{"legendary":1}},
	{"id":"vanguard_collection","name":"Клятва защитника","description":"Откройте предмет комплекта «Стражи гранита» в каждом из семи слотов.","kind":"set","set_id":"vanguard","total":7,"gold":1000,"crystals":120,"keys":{"elite":1}},
	{"id":"shadow_collection","name":"Ловец теней","description":"Откройте предмет комплекта «Клятва теней» в каждом из семи слотов.","kind":"set","set_id":"shadow","total":7,"gold":1000,"crystals":120,"keys":{"elite":1}},
	{"id":"arcanum_collection","name":"Мастер арканума","description":"Откройте предмет комплекта «Печать арканума» в каждом из семи слотов.","kind":"set","set_id":"arcanum","total":7,"gold":1000,"crystals":120,"keys":{"elite":1}},
	{"id":"berserker_collection","name":"Сокрушитель Рубежа","description":"Откройте предмет комплекта «Клятва сокрушителя» в каждом из семи слотов.","kind":"set","set_id":"berserker","total":7,"gold":1000,"crystals":120,"keys":{"elite":1}},
	{"id":"archer_collection","name":"Следопыт Рубежа","description":"Откройте предмет комплекта «Клятва следопыта» в каждом из семи слотов.","kind":"set","set_id":"archer","total":7,"gold":1000,"crystals":120,"keys":{"elite":1}},
	{"id":"legendary_wardrobe","name":"Легенда Рубежа","description":"Получите легендарный или мифический предмет в каждом из семи слотов.","kind":"legendary","total":7,"gold":2000,"crystals":200,"keys":{"legendary":1}},
	{"id":"special_affixes","name":"Знаток древних","description":"Получите три разных сверхредких именных свойства предметов.","kind":"special","total":3,"gold":800,"crystals":100,"keys":{"elite":1}}
]
const TOWER_MILESTONES: Array = [
	{"floor":10,"gold":250,"crystals":30,"keys":{"normal":1},"title":""},
	{"floor":20,"gold":500,"crystals":60,"keys":{"elite":1},"title":""},
	{"floor":30,"gold":800,"crystals":80,"keys":{"elite":1},"title":""},
	{"floor":40,"gold":1200,"crystals":100,"keys":{"elite":1},"title":""},
	{"floor":50,"gold":1800,"crystals":150,"keys":{"legendary":1},"title":"Страж пятидесяти этажей"},
	{"floor":60,"gold":2400,"crystals":180,"keys":{"elite":1},"title":""},
	{"floor":70,"gold":3200,"crystals":220,"keys":{"legendary":1},"title":""},
	{"floor":80,"gold":4200,"crystals":260,"keys":{"legendary":1},"title":""},
	{"floor":90,"gold":5500,"crystals":350,"keys":{"legendary":1},"title":""},
	{"floor":100,"gold":8000,"crystals":500,"keys":{"mythic":1},"title":"Покоритель башни"}
]
const COSMETIC_SLOTS: Array[String] = ["wing","aura","weapon_skin","frame"]
const COSMETIC_DEFS: Array = [
	{"id":"wing_none","slot":"wing","name":"Без крыльев","style":"none","color":"#000000","prestige":0,"rule":"none","requirement":"Доступно всем"},
	{"id":"wing_vip5","slot":"wing","name":"Алые крылья покровителя","style":"crimson","color":"#f36964","prestige":3,"rule":"vip","threshold":5,"requirement":"VIP 5 от реальных виртуальных трат"},
	{"id":"wing_vip8","slot":"wing","name":"Крылья золотого феникса","style":"sunfire","color":"#ffcb64","prestige":6,"rule":"vip","threshold":8,"requirement":"VIP 8 от реальных виртуальных трат"},
	{"id":"wing_vip10","slot":"wing","name":"Крылья короны Бездны","style":"void","color":"#bd70f9","prestige":8,"rule":"vip","threshold":10,"requirement":"VIP 10 от реальных виртуальных трат"},
	{"id":"wing_raid","slot":"wing","name":"Грозовые крылья рейдера","style":"storm","color":"#76c5ff","prestige":5,"rule":"raid","requirement":"10 побед в рейдах, включая Кузницу Пепла или выше"},
	{"id":"wing_elite","slot":"wing","name":"Крылья вечного инея","style":"frost","color":"#88eef5","prestige":7,"rule":"elite","requirement":"Покорить все пять элитных подземелий"},
	{"id":"wing_tower","slot":"wing","name":"Крылья небесного стража","style":"celestial","color":"#e7e7ff","prestige":9,"rule":"tower","threshold":100,"requirement":"Покорить 100-й этаж башни"},
	{"id":"wing_season","slot":"wing","name":"Крылья победителя сезона","style":"sovereign","color":"#f4b154","prestige":10,"rule":"season_top10","requirement":"Завершить сезон в топ-10, не менее 20 побед"},
	{"id":"wing_heroic","slot":"wing","name":"Астральные крылья Последнего рубежа","style":"astral","color":"#e6a3ff","prestige":11,"rule":"heroic","requirement":"Покорить все пять героических подземелий"},
	{"id":"aura_none","slot":"aura","name":"Без ауры","style":"none","color":"#000000","prestige":0,"rule":"none","requirement":"Доступно всем"},
	{"id":"aura_vip3","slot":"aura","name":"Аура пламени покровителя","style":"ember","color":"#f18a5d","prestige":2,"rule":"vip","threshold":3,"requirement":"VIP 3 от виртуальных трат"},
	{"id":"aura_vip8","slot":"aura","name":"Солнечная мантия","style":"sunfire","color":"#ffd261","prestige":6,"rule":"vip","threshold":8,"requirement":"VIP 8 от виртуальных трат"},
	{"id":"aura_set","slot":"aura","name":"Аура завершённого комплекта","style":"arcane","color":"#b58dff","prestige":5,"rule":"set","requirement":"Завершить одну коллекцию из семи предметов комплекта"},
	{"id":"aura_elite","slot":"aura","name":"Аура вечной стужи","style":"frost","color":"#6edcee","prestige":7,"rule":"elite","requirement":"Покорить все пять элитных подземелий"},
	{"id":"aura_relic","slot":"aura","name":"Наследие древних реликвий","style":"relic","color":"#ffad77","prestige":8,"rule":"boss_collection","requirement":"Завершить коллекцию пяти именных босс-трофеев"},
	{"id":"aura_season","slot":"aura","name":"Аура сезонного гладиатора","style":"sovereign","color":"#e6c286","prestige":6,"rule":"season_top100","requirement":"Завершить сезон в топ-100, не менее 10 побед"},
	{"id":"aura_heroic","slot":"aura","name":"Астральный ореол","style":"astral","color":"#dea3ff","prestige":10,"rule":"heroic","requirement":"Покорить все пять героических подземелий"},
	{"id":"weapon_skin_none","slot":"weapon_skin","name":"Обычное оружие","style":"none","color":"#000000","prestige":0,"rule":"none","requirement":"Доступно всем"},
	{"id":"weapon_vip6","slot":"weapon_skin","name":"Пламя золотого клинка","style":"flame","color":"#ff9461","prestige":4,"rule":"vip","threshold":6,"requirement":"VIP 6 от виртуальных трат"},
	{"id":"weapon_legendary","slot":"weapon_skin","name":"Свечение легендарной Бездны","style":"abyss","color":"#c879ff","prestige":7,"rule":"legendary_collection","requirement":"Завершить легендарную коллекцию семи слотов"},
	{"id":"weapon_relic","slot":"weapon_skin","name":"Огонь древних реликвий","style":"relic","color":"#f7b76f","prestige":8,"rule":"boss_collection","requirement":"Завершить коллекцию пяти именных босс-трофеев"},
	{"id":"weapon_tower","slot":"weapon_skin","name":"Ледяное сияние башни","style":"frost","color":"#83efff","prestige":9,"rule":"tower","threshold":100,"requirement":"Покорить 100-й этаж башни"},
	{"id":"weapon_heroic","slot":"weapon_skin","name":"Астральная грань","style":"astral","color":"#ea94ff","prestige":11,"rule":"heroic","requirement":"Покорить все пять героических подземелий"},
	{"id":"frame_none","slot":"frame","name":"Обычная рамка","style":"none","color":"#8a806f","prestige":0,"rule":"none","requirement":"Доступно всем"},
	{"id":"frame_vip2","slot":"frame","name":"Бронзовая рамка покровителя","style":"bronze","color":"#d99d72","prestige":2,"rule":"vip","threshold":2,"requirement":"VIP 2 от виртуальных трат"},
	{"id":"frame_vip8","slot":"frame","name":"Золотой герб покровителя","style":"gold","color":"#ffd169","prestige":6,"rule":"vip","threshold":8,"requirement":"VIP 8 от виртуальных трат"},
	{"id":"frame_raid","slot":"frame","name":"Рамка рейдового ветерана","style":"storm","color":"#75c2ff","prestige":5,"rule":"raid","requirement":"10 побед в рейдах, включая Кузницу Пепла или выше"},
	{"id":"frame_elite","slot":"frame","name":"Рамка стража инея","style":"frost","color":"#8ee9f0","prestige":7,"rule":"elite","requirement":"Покорить все пять элитных подземелий"},
	{"id":"frame_season","slot":"frame","name":"Рамка победителя сезона","style":"sovereign","color":"#f9ce79","prestige":9,"rule":"season_top10","requirement":"Завершить сезон в топ-10, не менее 20 побед"},
	{"id":"frame_heroic","slot":"frame","name":"Астральный герб Последнего рубежа","style":"astral","color":"#f1a7ff","prestige":11,"rule":"heroic","requirement":"Покорить все пять героических подземелий"}
]
const VIP_THRESHOLDS: Array[int] = [0, 99, 299, 999, 1999, 4999, 9999, 19999, 49995, 99990, 249975]
const VIP_COLORS: Array[String] = ["d8dce2", "b2c7d7", "a7dca1", "83d9ec", "7aaef0", "b095f3", "d994ef", "f9d277", "ffc85c", "ff967c", "ff6b92"]
const BUDGET_MODES: Dictionary = {"f2p": 0, "small": 3000, "medium": 18000, "whale": 300000, "sandbox": -1}
const BUDGET_NAMES: Dictionary = {"f2p": "F2P", "small": "Небольшой донатер", "medium": "Средний донатер", "whale": "Кит", "sandbox": "Песочница"}
const UNIQUE_BOSS_CHANCE: float = 0.01
const UNIQUE_BOSS_ITEMS: Dictionary = {
	"Печать Кривоклыка":{"slot":"ring","stat":"crit"},
	"Сердце гранита":{"slot":"amulet","stat":"def"},
	"Филактерия Безмолвия":{"slot":"amulet","stat":"matk"},
	"Корона пепла":{"slot":"helmet","stat":"hp"},
	"Сердце Азартеса":{"slot":"amulet","stat":"lifesteal"}
}
const MAX_LEVEL: int = 100
const MAX_UPGRADE: int = 10
# Chances for attaining the next rank. The first three are safe; risk
# consumes only ordinary earned gold, never gear, rank, or combat stats.
const UPGRADE_CHANCES: Array[float] = [1.0,1.0,1.0,0.95,0.85,0.75,0.60,0.42,0.24,0.12]
# Far below both int64 overflow and exact integer loss when exporting JSON.
const MAX_BALANCE: int = 1000000000000
const MAX_KEYS: int = 10000
const MAX_PURCHASE_COUNT: int = 1000
const MINUTES_PER_DAY: float = 1440.0
const PACKS: Array = [
	{"id":"free", "name":"Бесплатный сундук", "currency":"free", "price":0, "weights":[70, 25, 4.8, 0.19, 0.009, 0.001], "pity_threshold":14, "pity_rarity":2, "description":"Ежедневный подарок. VIP увеличивает количество бесплатных открытий."},
	{"id":"normal", "name":"Обычный пак", "currency":"gold", "price":110, "weights":[60, 30, 9, 0.95, 0.049, 0.001], "pity_threshold":20, "pity_rarity":2, "description":"За игровое золото. Надёжный способ улучшить снаряжение без доната."},
	{"id":"elite", "name":"Элитный пак", "currency":"crystals", "price":180, "weights":[0, 45, 43, 11, 0.95, 0.05], "pity_threshold":18, "pity_rarity":3, "description":"Необычная и выше. Эпическое снаряжение гарантируется серией открытий."},
	{"id":"legendary", "name":"Легендарный пак", "currency":"crystals", "price":650, "weights":[0, 0, 50, 42, 7.8, 0.2], "pity_threshold":25, "pity_rarity":4, "description":"Редкая и выше. Легендарный предмет или лучше в гарантированной серии."},
	{"id":"mythic", "name":"Мифический пак", "currency":"crystals", "price":1800, "weights":[0, 0, 35, 51.5, 12, 1.5], "pity_threshold":80, "pity_rarity":5, "description":"Редкая и выше. Мифический предмет — 1,5% обычного шанса, гарант не позднее 80-го открытия без мифического."}
]
# Fixed simulated RUB prices, inspired by plausible 2026 game-store tiers.
# These are fictional in-game offers, not actual commerce or a payment system.
const OFFERS: Array = [
	{"id":"small", "name":"Горсть кристаллов", "price":99, "rubles":99, "crystals":110},
	{"id":"mini", "name":"Малый мешочек", "price":299, "rubles":299, "crystals":335},
	{"id":"standard", "name":"Кошель кристаллов", "price":499, "rubles":499, "crystals":570},
	{"id":"medium", "name":"Сумка кристаллов", "price":999, "rubles":999, "crystals":1160},
	{"id":"plus", "name":"Большая сумка", "price":1999, "rubles":1999, "crystals":2360},
	{"id":"large", "name":"Сундук кристаллов", "price":4999, "rubles":4999, "crystals":6050},
	{"id":"whale", "name":"Сокровищница кристаллов", "price":9999, "rubles":9999, "crystals":12300},
	{"id":"mega", "name":"Королевская сокровищница", "price":19999, "rubles":19999, "crystals":24900}
]
const ACTIVITY_CRYSTAL_CAP: int = 20
const ACTIVITY_CRYSTAL_RATES: Dictionary = {"dungeon":2,"party_dungeon":2,"tower":2,"boss":5,"arena":3,"raid":4,"war":4}
# Base gear contribution at item level 1, common rarity, before variation/affixes.
const SLOT_BASE: Dictionary = {
	"weapon": {"atk":7.0,"matk":7.0},
	"helmet": {"hp":14.0,"def":3.0},
	"chest": {"hp":24.0,"def":5.0},
	"gloves": {"atk":2.0,"matk":2.0,"speed":1.0},
	"boots": {"speed":2.0,"def":2.0,"dodge":0.008},
	"ring": {"atk":2.0,"matk":2.0,"crit":0.012},
	"amulet": {"hp":10.0,"atk":1.5,"matk":1.5,"lifesteal":0.006}
}
const AFFIX_BASE: Dictionary = {
	"hp":5.0, "atk":1.4, "matk":1.4, "def":1.2, "speed":0.8, "crit":0.006,
	"crit_dmg":0.016, "dodge":0.005, "lifesteal":0.004
}
const GEAR_NAMES: Dictionary = {
	"weapon": ["Деревянный клинок", "Стальной клинок", "Клинок арканиста", "Клинок грозы", "Клинок Рассвета", "Клинок Бездны"],
	"helmet": ["Кожаный шлем", "Шлем разведчика", "Шлем стража", "Шлем сумрака", "Корона Дозора", "Венец Бездны"],
	"chest": ["Походный доспех", "Кольчуга путника", "Доспех титана", "Панцирь тьмы", "Латы Рассвета", "Сердце Бездны"],
	"gloves": ["Кожаные перчатки", "Перчатки ловчего", "Перчатки чародея", "Рукавицы шторма", "Длани героев", "Длани Бездны"],
	"boots": ["Походные сапоги", "Сапоги следопыта", "Сапоги дозора", "Сапоги ветров", "След Рассвета", "Шаг Бездны"],
	"ring": ["Медное кольцо", "Кольцо следопыта", "Перстень стража", "Кольцо стихий", "Перстень солнца", "Око Бездны"],
	"amulet": ["Деревянный амулет", "Амулет путника", "Амулет мудреца", "Амулет грозы", "Слеза Рассвета", "Талисман Бездны"]
}
const WEAPON_MAGE_NAMES: Array[String] = ["Посох ученика", "Посох искателя", "Жезл стихий", "Посох шторма", "Посох Рассвета", "Посох Разлома"]
const WEAPON_ASSASSIN_NAMES: Array[String] = ["Нож путника", "Кинжал ловчего", "Кинжал теней", "Кинжал грозы", "Кинжал затмения", "Кинжал Ночного Предела"]
const WEAPON_BERSERKER_NAMES: Array[String] = ["Двуручный меч путника", "Двуручный меч дружинника", "Двуручный меч сокрушителя", "Двуручный меч бури", "Двуручный меч Рассвета", "Двуручный меч Горнила"]
const WEAPON_ARCHER_NAMES: Array[String] = ["Лук путника", "Лук дозорного", "Лук следопыта", "Лук ветров", "Лук Рассвета", "Лук Небесного Предела"]
const WEAPON_AFFINITIES: Array[String] = ["warrior", "assassin", "mage", "berserker", "archer"]
const DUNGEON_TITLE: Dictionary = {
	"goblin_forest":"Леса", "forest":"Леса", "лес гоблинов":"Леса",
	"abandoned_mines":"Рудника", "mines":"Рудника", "заброшенные шахты":"Рудника",
	"crypt":"Склепа", "undead_crypt":"Склепа", "склеп мёртвых":"Склепа",
	"volcano":"Вулкана", "volcanic_fortress":"Вулкана", "вулканическая крепость":"Вулкана",
	"dragon":"Дракона", "dragon_lair":"Дракона", "логово древнего дракона":"Дракона"
}

static func _rng(existing: RandomNumberGenerator = null) -> RandomNumberGenerator:
	if existing != null:
		return existing
	var random := RandomNumberGenerator.new()
	random.randomize()
	return random

static func _failure(message: String) -> Dictionary:
	return {"ok": false, "error": message, "items":[]}

static func _success(data: Dictionary = {}) -> Dictionary:
	data["ok"] = true
	data["error"] = ""
	return data

static func _safe_add(value: int, delta: int, limit: int = MAX_BALANCE) -> int:
	# Clamp operands before addition rather than detecting already-wrapped sums.
	return mini(limit, clampi(value, 0, limit) + clampi(delta, 0, limit))

# A canonical in-flight economic interaction owns its deducted input and
# exact promised output headroom. Passive credits must not consume reserved
# cap space; old saves and actors without a hold retain identical rules.
static func _activity_reserved_capacity(p: Dictionary, key: String, pack_id: String = "") -> int:
	var marker: Variant = p.get("activity_economy_hold",{})
	if not marker is Dictionary: return 0
	var reserve: Variant = marker.get("reserve",{})
	var incoming: Variant = marker.get("incoming",{})
	if not reserve is Dictionary or not incoming is Dictionary: return 0
	if not pack_id.is_empty():
		var a: Variant = reserve.get("keys",{})
		var b: Variant = incoming.get("keys",{})
		if not a is Dictionary or not b is Dictionary: return 0
		return mini(MAX_KEYS,clampi(int(a.get(pack_id,0)),0,MAX_KEYS)+clampi(int(b.get(pack_id,0)),0,MAX_KEYS))
	return mini(MAX_BALANCE,clampi(int(reserve.get(key,0)),0,MAX_BALANCE)+clampi(int(incoming.get(key,0)),0,MAX_BALANCE))

static func _credit(p: Dictionary, key: String, delta: int) -> int:
	var before: int = clampi(int(p.get(key, 0)), 0, MAX_BALANCE)
	var limit: int = MAX_BALANCE-_activity_reserved_capacity(p,key)
	var added: int = mini(clampi(delta,0,MAX_BALANCE),maxi(0,limit-before))
	p[key] = before+added
	return added

static func _credit_key(p: Dictionary, pack_id: String, delta: int) -> int:
	var before: int = clampi(int(p["keys"].get(pack_id, 0)), 0, MAX_KEYS)
	var limit: int = MAX_KEYS-_activity_reserved_capacity(p,"keys",pack_id)
	var added: int = mini(clampi(delta,0,MAX_KEYS),maxi(0,limit-before))
	p["keys"][pack_id] = before+added
	return added

static func _assign_owned_id(p: Dictionary, item: Dictionary) -> void:
	# Persist the serial with the actor. Resetting/reusing the RNG cannot create
	# duplicate inventory IDs inside a saved character.
	p["item_seq"] = _safe_add(int(p.get("item_seq", 0)), 1)
	var owner_id: String = str(p.get("id", ""))
	item["origin_raw_id"] = str(item["id"])
	item["origin_owner"] = owner_id
	item["owner_id"] = owner_id
	item["ownership_assigned"] = true
	item["id"] = "%s:%d:%s" % [owner_id, int(p["item_seq"]), str(item["id"])]
	if p.has("class_id") and p.has("equipment"):
		_record_discovery(p,item)

static func _has_owned_id(owner: Dictionary, item_id: String) -> bool:
	var inventory: Variant = owner.get("inventory", [])
	if inventory is Array:
		for item in inventory:
			if item is Dictionary and str(item.get("id", "")) == item_id:
				return true
	var equipment: Variant = owner.get("equipment", {})
	if equipment is Dictionary:
		for item in equipment.values():
			if item is Dictionary and str(item.get("id", "")) == item_id:
				return true
	return false

static func assign_reward_item(owner: Dictionary, item: Dictionary, receipt_id: String = "") -> Dictionary:
	# Guild banks use an explicit adapter with id/inventory/item_seq. This
	# mutates the original item and original bank array, no duplicate() call.
	if str(owner.get("id", "")).is_empty() or not owner.get("inventory") is Array:
		return _failure("Некорректный владелец награды.")
	var raw_id: String = str(item.get("id", ""))
	if raw_id.is_empty() or not str(item.get("slot", "")) in SLOTS or not item.get("stats") is Dictionary or int(item.get("rarity", -1)) < 0 or int(item.get("rarity", -1)) > 5 or int(item.get("level", 0)) < 1 or int(item.get("level", 0)) > MAX_LEVEL:
		return _failure("Некорректный предмет награды.")
	if bool(item.get("ownership_assigned", false)) or ":" in raw_id:
		return _failure("Предмет уже принадлежит владельцу.")
	if int(owner.get("item_seq", 0)) < 0 or int(owner.get("item_seq", 0)) >= MAX_BALANCE:
		return _failure("Лимит идентификаторов владельца.")
	# Persist optional stable reward receipt IDs even after the item leaves the
	# bank. A caller with a multi-item event supplies one receipt per item.
	var receipt_data: Variant = owner.get("reward_receipts", {})
	if not receipt_data is Dictionary:
		return _failure("Некорректный реестр наград.")
	var receipts: Dictionary = receipt_data
	var receipt_key: String = receipt_id if not receipt_id.is_empty() else raw_id
	if receipts.has(receipt_key) or receipts.has(raw_id):
		return _failure("Эта награда уже была выдана.")
	var inventory: Array = owner["inventory"]
	var existing_items: Array = inventory.duplicate()
	var existing_gear: Variant = owner.get("equipment", {})
	if existing_gear is Dictionary:
		existing_items.append_array(existing_gear.values())
	for existing in existing_items:
		if existing is Dictionary and (is_same(existing, item) or str(existing.get("origin_raw_id", existing.get("id", ""))) == raw_id):
			return _failure("Этот предмет награды уже получен.")
	_assign_owned_id(owner, item)
	inventory.append(item)
	receipts[receipt_key] = item["id"]
	receipts[raw_id] = item["id"]
	owner["reward_receipts"] = receipts
	if owner.has("total_items"):
		_credit(owner, "total_items", 1)
	return _success({"item": item, "items":[item], "count":1, "id":item["id"], "receipt":receipt_key})

static func transfer_owned_item(source: Dictionary, dest: Dictionary, item_id: String) -> Dictionary:
	# This is a move, never a copy or regenerate. Authorization belongs to
	# the guild module; economy enforces ownership and atomic unique IDs.
	var source_id: String = str(source.get("id", ""))
	var dest_id: String = str(dest.get("id", ""))
	if item_id.is_empty() or source_id.is_empty() or dest_id.is_empty() or source_id == dest_id:
		return _failure("Некорректные владельцы передачи.")
	if not source.get("inventory") is Array or not dest.get("inventory") is Array:
		return _failure("Недоступен инвентарь для передачи.")
	var from_items: Array = source["inventory"]
	var to_items: Array = dest["inventory"]
	if is_same(from_items, to_items) or _has_owned_id(dest, item_id):
		return _failure("Предмет уже находится у получателя.")
	var index: int = -1
	for i in range(from_items.size()):
		var candidate: Variant = from_items[i]
		if candidate is Dictionary and str(candidate.get("id", "")) == item_id:
			if index >= 0:
				return _failure("Дублированный идентификатор в источнике.")
			index = i
	if index < 0:
		return _failure("Предмет не принадлежит источнику или экипирован.")
	var source_gear: Variant = source.get("equipment", {})
	if source_gear is Dictionary:
		for equipped in source_gear.values():
			if equipped is Dictionary and str(equipped.get("id", "")) == item_id:
				return _failure("Идентификатор также присутствует в экипировке источника.")
	var item: Dictionary = from_items[index]
	if item.has("owner_id"):
		if str(item["owner_id"]) != source_id:
			return _failure("Идентификатор владельца предмета не совпадает.")
	elif not item_id.begins_with(source_id + ":"):
		# Legacy owned items used owner-prefixed IDs already. A raw generated
		# item without ownership registration cannot be transferred.
		return _failure("Предмет не зарегистрирован у источника.")
	from_items.remove_at(index)
	item["owner_id"] = dest_id
	to_items.append(item)
	if dest.has("class_id") and dest.has("equipment"):
		_record_discovery(dest,item)
	if source.has("total_items"):
		_credit(source, "items_transferred_out", 1)
	if dest.has("total_items"):
		_credit(dest, "items_transferred_in", 1)
	return _success({"item":item, "items":[item], "count":1, "id":item_id, "from":source_id, "to":dest_id})

static func _default_cosmetic(slot: String) -> String:
	return slot+"_none"

static func _cosmetic_definition(id: String) -> Dictionary:
	for definition in COSMETIC_DEFS:
		if str(definition["id"]) == id:
			return definition
	return {}

static func _ensure_cosmetics(actor: Dictionary) -> void:
	for key in ["cosmetic_equipped","cosmetic_unlocks","cosmetic_achievements"]:
		if not actor.get(key) is Dictionary:
			actor[key] = {}
	for slot in COSMETIC_SLOTS:
		if not actor["cosmetic_equipped"].has(slot):
			actor["cosmetic_equipped"][slot] = _default_cosmetic(slot)
	var proof: Dictionary = actor["cosmetic_achievements"]
	var needs_season_migration: bool = not proof.get("season_receipts") is Dictionary
	for receipt_key in ["raid_receipts","season_receipts"]:
		if not proof.get(receipt_key) is Dictionary:
			proof[receipt_key] = {}
	if needs_season_migration:
		# Older saves may contain legitimate finalized standings before the
		# cosmetic feature existed. Preserve those exact proofs before the
		# public bounded history eventually rotates.
		for result in actor.get("season_history",[]):
			if not result is Dictionary:
				continue
			var index: int = int(result.get("index",-1))
			var rank: int = int(result.get("rank",0))
			var wins: int = int(result.get("wins",0))
			if index>=0 and rank>0 and wins>=0:
				proof["season_receipts"][str(index)] = {"rank":rank,"wins":wins}

static func _difficulty_cleared(actor: Dictionary, difficulty: String) -> bool:
	var level: int = int(actor.get("level",1))
	if difficulty=="elite" and level<30:
		return false
	if difficulty=="heroic" and level<75:
		return false
	var progress: Dictionary = actor.get("progress",{})
	for i in range(5):
		if int(progress.get(str(i),0)) < 4 or int(progress.get("elite_%d" % i,0)) < 4:
			return false
		if difficulty=="heroic" and int(progress.get("heroic_%d" % i,0)) < 4:
			return false
	return true

static func _earned_collection(actor: Dictionary,id: String) -> bool:
	if not bool(actor.get("collection_claimed",{}).get(id,false)):
		return false
	for definition in COLLECTIONS:
		if str(definition["id"])==id:
			return _collection_progress(actor,definition)>=int(definition["total"])
	return false

static func _raid_cosmetic_earned(actor: Dictionary) -> bool:
	var proof: Dictionary = actor.get("cosmetic_achievements",{})
	var receipts: Dictionary = proof.get("raid_receipts",{})
	var highest: int = -1
	for value in receipts.values():
		highest = maxi(highest,int(value))
	# Existing NPCs have actual cumulative combat metrics; player receives
	# durable receipt IDs from the same real won raid completion path.
	var wins: int = maxi(receipts.size(),int(actor.get("metrics",{}).get("raid_wins",0)))
	return wins>=10 and highest>=2

static func _season_cosmetic_earned(actor: Dictionary, rank_limit: int, win_minimum: int) -> bool:
	var proof: Dictionary = actor.get("cosmetic_achievements",{})
	for result in proof.get("season_receipts",{}).values():
		var rank: int = int(result.get("rank",0))
		if rank>0 and rank<=rank_limit and int(result.get("wins",0))>=win_minimum:
			return true
	# Timed seasons explicitly record active wins; passive defense wins do not
	# earn this cosmetic. Existing finalized legacy rows retain their proof.
	for result in actor.get("season_history",[]):
		var rank: int = int(result.get("rank",0))
		if rank>0 and rank<=rank_limit and int(result.get("active_arena_wins",result.get("wins",0)))>=win_minimum:
			return true
	return false

static func _cosmetic_earned(actor: Dictionary, definition: Dictionary) -> bool:
	match str(definition.get("rule","")):
		"none":
			return true
		"vip":
			# Never trust an isolated VIP flag as proof of virtual spending.
			return vip_for_spending(int(actor.get("donated",0))) >= int(definition["threshold"])
		"elite":
			return _difficulty_cleared(actor,"elite")
		"heroic":
			return _difficulty_cleared(actor,"heroic")
		"tower":
			return int(actor.get("tower",0))>=int(definition.get("threshold",100))
		"raid":
			return _raid_cosmetic_earned(actor)
		"season_top100":
			return _season_cosmetic_earned(actor,100,10)
		"season_top10":
			return _season_cosmetic_earned(actor,10,20)
		"set":
			return _earned_collection(actor,"vanguard_collection") or _earned_collection(actor,"shadow_collection") or _earned_collection(actor,"arcanum_collection") or _earned_collection(actor,"berserker_collection") or _earned_collection(actor,"archer_collection")
		"boss_collection":
			return _earned_collection(actor,"boss_relics")
		"legendary_collection":
			return _earned_collection(actor,"legendary_wardrobe")
	return false

static func record_raid_achievement(actor: Dictionary, raid_id: int, receipt_id: String = "") -> bool:
	# Called only by the actual won raid's combat-participant settlement.
	# A stable completion receipt is mandatory; replay cannot inflate wins.
	if raid_id<0 or raid_id>6 or receipt_id.is_empty():
		return false
	_ensure_cosmetics(actor)
	var receipts: Dictionary = actor["cosmetic_achievements"]["raid_receipts"]
	if receipts.has(receipt_id):
		return false
	receipts[receipt_id] = raid_id
	return true

static func record_season_achievement(actor: Dictionary, index: int, rank: int, wins: int) -> bool:
	# Final standings, not an ephemeral top spot. Keep durable proof even
	# when the bounded visible season history drops old records.
	if index<0 or rank<1 or wins<0:
		return false
	_ensure_cosmetics(actor)
	var receipts: Dictionary = actor["cosmetic_achievements"]["season_receipts"]
	var key: String = str(index)
	if receipts.has(key):
		return false
	# Keep the immutable result even when it didn't qualify. A second call
	# cannot rewrite a completed weak season into a top finish.
	receipts[key] = {"rank":rank,"wins":wins}
	return rank<=100 and wins>=10

static func _refresh_cosmetics(actor: Dictionary) -> void:
	_ensure_cosmetics(actor)
	var unlocked: Dictionary = {}
	for definition in COSMETIC_DEFS:
		if _cosmetic_earned(actor,definition):
			unlocked[str(definition["id"])] = true
	actor["cosmetic_unlocks"] = unlocked
	for slot in COSMETIC_SLOTS:
		var selected: String = str(actor["cosmetic_equipped"].get(slot,_default_cosmetic(slot)))
		var definition: Dictionary = _cosmetic_definition(selected)
		if definition.is_empty() or str(definition["slot"])!=slot or not unlocked.has(selected):
			actor["cosmetic_equipped"][slot] = _default_cosmetic(slot)

static func cosmetics_catalog(actor: Dictionary) -> Array:
	_refresh_cosmetics(actor)
	var result: Array = []
	for definition in COSMETIC_DEFS:
		var row: Dictionary = definition.duplicate(true)
		row["description"] = "Только внешний вид, боевые характеристики не меняются."
		row["unlocked"] = actor["cosmetic_unlocks"].has(str(row["id"]))
		row["equipped"] = str(actor["cosmetic_equipped"].get(str(row["slot"]),"")) == str(row["id"])
		result.append(row)
	return result

static func cosmetic_status(actor: Dictionary) -> Array:
	return cosmetics_catalog(actor)

static func equip_cosmetic(actor: Dictionary, slot: String, id: String) -> Dictionary:
	_ensure_cosmetics(actor)
	var definition: Dictionary = _cosmetic_definition(id)
	if slot not in COSMETIC_SLOTS or definition.is_empty() or str(definition["slot"])!=slot:
		return _failure("Неизвестный вид украшения.")
	if not _cosmetic_earned(actor,definition):
		return _failure("Украшение ещё не заслужено: "+str(definition["requirement"]))
	_refresh_cosmetics(actor)
	actor["cosmetic_equipped"][slot] = id
	return _success({"slot":slot,"id":id,"name":definition["name"]})

static func cosmetic_visuals(actor: Dictionary) -> Dictionary:
	# Used by art/combat summaries. Validate the selected ID against actual
	# achievement evidence, never trusting a cached unlocked flag. Pure read.
	var result: Dictionary = {}
	var selected: Dictionary = actor.get("cosmetic_equipped",{})
	for slot in COSMETIC_SLOTS:
		var definition: Dictionary = _cosmetic_definition(str(selected.get(slot,_default_cosmetic(slot))))
		if definition.is_empty() or str(definition["slot"])!=slot or not _cosmetic_earned(actor,definition):
			definition = _cosmetic_definition(_default_cosmetic(slot))
		result[slot] = definition.duplicate(true)
	return result

static func auto_cosmetics(actor: Dictionary) -> Dictionary:
	if str(actor.get("id","")) == "player":
		return _failure("Внешний вид игрок выбирает сам.")
	_refresh_cosmetics(actor)
	var best: Dictionary = {}
	for definition in COSMETIC_DEFS:
		var id: String = str(definition["id"])
		if not actor["cosmetic_unlocks"].has(id):
			continue
		var slot: String = str(definition["slot"])
		if not best.has(slot) or int(definition["prestige"])>int(best[slot]["prestige"]):
			best[slot] = definition
	for slot in COSMETIC_SLOTS:
		actor["cosmetic_equipped"][slot] = str(best[slot]["id"]) if best.has(slot) else _default_cosmetic(slot)
	return _success({"equipped":actor["cosmetic_equipped"].duplicate()})

static func day_index(now: float) -> int:
	return floori(maxf(0.0, now) / MINUTES_PER_DAY)

static func slot_name(slot: String) -> String:
	return str(SLOT_NAMES.get(slot, slot))

static func rarity_name(rarity: int) -> String:
	return RARITY_NAMES[clampi(rarity, 0, 5)]

static func rarity_color(rarity: int) -> Color:
	return Color.html(RARITY_COLORS[clampi(rarity, 0, 5)])

static func stat_name(key: String) -> String:
	return str(STAT_NAMES.get(key, key))

static func format_stat(key: String, value: float) -> String:
	if key in FRACTION_STATS:
		return "%.1f%%" % (value * 100.0)
	if is_equal_approx(value, roundf(value)):
		return str(int(roundf(value)))
	return "%.1f" % value

static func _rounded_stat(key: String, value: float) -> float:
	if key in FRACTION_STATS:
		# Keep precision for small low-level affixes.
		return snappedf(value, 0.0001)
	return snappedf(value, 0.1)

static func _ensure_actor(p: Dictionary, mode: String = "f2p") -> void:
	var defaults: Dictionary = {
		"id": "", "nick": str(p.get("name", "Герой")), "class_id":"warrior", "level":1, "xp":0,
		"gold":300, "crystals":30, "vip":0, "budget":int(BUDGET_MODES.get(mode, 0)),
		"budget_mode":mode, "donated":0, "inventory":[], "equipment":{}, "keys":{}, "pity":{},
		"last_free_chest":-1, "free_chests_used":0, "last_daily":-1, "total_packs":0,
		"total_items":0, "gold_earned":0, "xp_earned":0, "item_seq":0,
		"budget_income":0,"budget_period":-1,"activity_crystal_day":-1,"activity_crystal_earned":0,"activity_crystal_receipts":{},"activity_crystals_total":0,"activity_receipt_highwater":0,"arena_receipt_highwater":0
	}
	for key in defaults:
		if not p.has(key):
			p[key] = defaults[key]
	if not p["inventory"] is Array:
		p["inventory"] = []
	for key in ["equipment", "keys", "pity"]:
		if not p[key] is Dictionary:
			p[key] = {}
	for pack in PACKS:
		var pack_id: String = pack["id"]
		if pack_id != "free" and not p["keys"].has(pack_id):
			p["keys"][pack_id] = 0
		if not p["pity"].has(pack_id):
			p["pity"][pack_id] = 0
		if pack_id != "free":
			p["keys"][pack_id] = clampi(int(p["keys"][pack_id]), 0, MAX_KEYS)
		p["pity"][pack_id] = clampi(int(p["pity"][pack_id]), 0, int(pack["pity_threshold"]) - 1)
	for key in ["gold", "crystals", "donated", "xp", "gold_earned", "xp_earned", "total_items", "total_packs", "item_seq", "budget_income", "activity_crystals_total", "activity_receipt_highwater", "arena_receipt_highwater"]:
		p[key] = clampi(int(p[key]), 0, MAX_BALANCE)
	p["level"] = clampi(int(p["level"]), 1, MAX_LEVEL)
	p["activity_crystal_earned"] = clampi(int(p["activity_crystal_earned"]),0,ACTIVITY_CRYSTAL_CAP)
	if not p["activity_crystal_receipts"] is Dictionary:
		p["activity_crystal_receipts"] = {}
	if int(p["budget"]) != -1 or str(p["budget_mode"]) != "sandbox":
		p["budget"] = clampi(int(p["budget"]), 0, MAX_BALANCE)
	p["vip"] = vip_for_spending(int(p["donated"]))
	_ensure_collections(p)
	_ensure_cosmetics(p)
	if not bool(p.get("collections_initialized",false)):
		for held in p["inventory"]:
			_record_discovery(p,held)
		for held in p["equipment"].values():
			_record_discovery(p,held)
		p["collections_initialized"] = true

static func init_player(p: Dictionary, mode: String = "f2p", rng: RandomNumberGenerator = null) -> Dictionary:
	_ensure_actor(p, mode)
	if bool(p.get("economy_initialized", false)):
		return p
	var random := _rng(rng)
	# Everyone starts at the same ruleset; spent budget, not creation, grants VIP.
	var gear: Dictionary = p["equipment"]
	for slot in SLOTS:
		if not gear.has(slot) or not gear[slot] is Dictionary or gear[slot].is_empty():
			var item := generate_item(int(p["level"]), [100, 0, 0, 0, 0, 0], random, "Стартовый комплект", slot, str(p["class_id"]))
			_assign_owned_id(p, item)
			gear[slot] = item
	p["economy_initialized"] = true
	return p

static func xp_needed(level: int) -> int:
	var n: int = clampi(level, 1, MAX_LEVEL) - 1
	return 105 + 38 * n + roundi(13.0 * pow(float(n), 1.5))

static func _rarity_roll(weights: Array, random: RandomNumberGenerator, minimum: int = 0) -> int:
	var floor_rarity: int = clampi(minimum, 0, 5)
	var total := 0.0
	for i in range(floor_rarity, 6):
		if i < weights.size():
			total += maxf(0.0, float(weights[i]))
	if total <= 0.0:
		return floor_rarity
	var roll := random.randf() * total
	var last: int = floor_rarity
	for i in range(floor_rarity, 6):
		if i >= weights.size():
			continue
		var weight: float = maxf(0.0, float(weights[i]))
		if weight <= 0.0:
			continue
		last = i
		if roll < weight:
			return i
		roll -= weight
	return last

static func _rarity_one_hot(rarity: int) -> Array:
	var weights: Array = [0, 0, 0, 0, 0, 0]
	weights[clampi(rarity, 0, 5)] = 100
	return weights

static func generate_item(level: int, weights: Array = [], rng: RandomNumberGenerator = null, source: String = "", slot: String = "", affinity: String = "", set_family: String = "", set_chance: float = 0.0) -> Dictionary:
	var random := _rng(rng)
	var item_level: int = clampi(level, 1, MAX_LEVEL)
	var rarity: int = _rarity_roll(weights if not weights.is_empty() else [65, 25, 9.2, 0.75, 0.049, 0.001], random)
	var item_slot: String = slot if slot in SLOTS else SLOTS[random.randi_range(0, SLOTS.size() - 1)]
	var item_name: String = str(GEAR_NAMES[item_slot][rarity])
	var level_scale: float = 1.0 + float(item_level - 1) * 0.095 + pow(float(item_level - 1), 1.35) * 0.009
	var quality: float = random.randf_range(0.90, 1.10)
	var scale: float = level_scale * RARITY_SCALE[rarity] * quality
	var item_affinity: String = ""
	if item_slot == "weapon":
		# The original classes' targeted shop still rolls usable weapons from
		# its original pool. Ordinary pack and loot rolls use all five classes.
		var last_affinity: int = 2 if affinity == "legacy_shop" else WEAPON_AFFINITIES.size()-1
		item_affinity = affinity if affinity in WEAPON_AFFINITIES else WEAPON_AFFINITIES[random.randi_range(0,last_affinity)]
	var pool: Array = STAT_KEYS.duplicate()
	var bonus_stats: Dictionary = {}
	for i in range(AFFIX_COUNT[rarity]):
		var idx: int = random.randi_range(0, pool.size() - 1)
		var key: String = str(pool.pop_at(idx))
		var growth: float = level_scale if not key in FRACTION_STATS else 1.0 + float(item_level - 1) * 0.015
		var affix_scale: float = (0.8 + float(rarity) * 0.38) * growth * random.randf_range(0.75, 1.25)
		bonus_stats[key] = _rounded_stat(key, float(AFFIX_BASE[key]) * affix_scale)
	var special_affix: Dictionary = {}
	if rarity >= 2 and random.randf() < SPECIAL_AFFIX_CHANCES[rarity]:
		var chosen: String = STAT_KEYS[random.randi_range(0, STAT_KEYS.size() - 1)]
		var rare_growth: float = level_scale if not chosen in FRACTION_STATS else 1.0 + float(item_level - 1) * 0.015
		var strength: float = _rounded_stat(chosen, float(AFFIX_BASE[chosen]) * (3.0 + float(rarity) * 0.7) * rare_growth)
		bonus_stats[chosen] = _rounded_stat(chosen, float(bonus_stats.get(chosen, 0.0)) + strength)
		special_affix = {"name":SPECIAL_AFFIX_NAMES[chosen], "stat":chosen, "bonus":strength, "chance":SPECIAL_AFFIX_CHANCES[rarity]}
	var set_id: String = ""
	# Set metadata is an independent rare+ roll. It cannot change rarity,
	# and normal drops never get an implicit set unless explicitly configured.
	var chance: float = clampf(set_chance / 100.0 if set_chance > 1.0 else set_chance,0.0,1.0)
	if rarity >= 2 and not set_family.is_empty() and chance > 0.0 and random.randf() < chance:
		set_id = set_family if SET_DEFINITIONS.has(set_family) else SET_IDS[random.randi_range(0,SET_IDS.size()-1)]
	# Global set weapon rolls preserve the original three mutually wearable
	# weapon affinities. A berserker or archer family's real weapon is its
	# own sword/bow. No extra rarity or set roll is made.
	if item_slot == "weapon" and not set_id.is_empty() and affinity not in WEAPON_AFFINITIES:
		if set_id in ["berserker","archer"]:
			item_affinity = set_id
		elif item_affinity in ["berserker","archer"]:
			item_affinity = str(SET_DEFINITIONS[set_id]["class"])
	var bases: Dictionary = SLOT_BASE[item_slot].duplicate(true)
	match item_affinity:
		"warrior":
			bases = {"atk":10.0, "matk":2.0, "def":1.0}
		"assassin":
			bases = {"atk":9.0, "matk":2.0, "crit":0.012, "speed":1.0}
			item_name = WEAPON_ASSASSIN_NAMES[rarity]
		"mage":
			bases = {"atk":2.0, "matk":11.0, "crit_dmg":0.018}
			item_name = WEAPON_MAGE_NAMES[rarity]
		"berserker":
			bases = {"atk":12.0, "crit_dmg":0.020, "crit":0.008}
			item_name = WEAPON_BERSERKER_NAMES[rarity]
		"archer":
			# Physical bow: distinct from a heavy melee sword or magic staff.
			bases = {"atk":10.0, "speed":1.35, "crit":0.014}
			item_name = WEAPON_ARCHER_NAMES[rarity]
	var title_key: String = source.to_lower()
	# Named dungeon loot remains part of the same honest rarity/affix roll.
	if DUNGEON_TITLE.has(title_key):
		item_name += " · " + str(DUNGEON_TITLE[title_key])
	if not special_affix.is_empty():
		item_name += " · " + str(special_affix["name"])
	var main_stats: Dictionary = {}
	for key in bases:
		var growth: float = scale if not key in FRACTION_STATS else RARITY_SCALE[rarity] * quality * (1.0 + float(item_level - 1) * 0.012)
		main_stats[key] = _rounded_stat(key, float(bases[key]) * growth)
	var item_id: String = "%08x-%08x" % [random.randi(), random.randi()]
	var intrinsic_sale: int = maxi(3, roundi((8.0 + sqrt(float(item_level)) * 1.8) * pow(1.95, float(rarity)) * quality))
	var item: Dictionary = {
		"id":item_id, "name":item_name, "slot":item_slot, "level":item_level, "rarity":rarity,
		"main_stats":main_stats, "bonus_stats":bonus_stats, "stats":{}, "base_main":main_stats.duplicate(true),
		"base_bonus":bonus_stats.duplicate(true), "base_sell_price":intrinsic_sale, "sell_price":intrinsic_sale,
		"upgrade":0, "icon":item_slot, "source":source,
		"affinity":item_affinity, "special_affix":special_affix,
		"set_id":set_id, "set_name":str(SET_DEFINITIONS[set_id]["name"]) if not set_id.is_empty() else "",
		"set_family":set_family if not set_id.is_empty() else ""
	}
	if item_affinity == "berserker":
		item["weapon_type"] = "two_handed_sword"
	elif item_affinity == "archer":
		item["weapon_type"] = "bow"
	_recompute_item(item)
	return item

static func _recompute_item(item: Dictionary) -> void:
	var rank: int = clampi(int(item.get("upgrade", 0)), 0, MAX_UPGRADE)
	var base_main: Dictionary = item.get("base_main", item.get("main_stats", item.get("stats", {})))
	var base_bonus: Dictionary = item.get("base_bonus", item.get("bonus_stats", {}))
	item["base_main"] = base_main
	item["base_bonus"] = base_bonus
	var coeff: float = 1.0 + 0.105 * float(rank) + 0.008 * float(rank * rank)
	var main_stats: Dictionary = {}
	var bonus_stats: Dictionary = {}
	var combined: Dictionary = {}
	for key in base_main:
		main_stats[key] = _rounded_stat(key, float(base_main[key]) * coeff)
		combined[key] = main_stats[key]
	for key in base_bonus:
		bonus_stats[key] = _rounded_stat(key, float(base_bonus[key]) * coeff)
		combined[key] = _rounded_stat(key, float(combined.get(key, 0.0)) + float(bonus_stats[key]))
	item["main_stats"] = main_stats
	item["bonus_stats"] = bonus_stats
	item["stats"] = combined
	if not item.has("base_sell_price"):
		item["base_sell_price"] = int(item.get("sell_price", 3))
	item["sell_price"] = maxi(1, roundi(float(item["base_sell_price"]) * (1.0 + 0.07 * float(rank))))

static func set_catalog() -> Array:
	var result: Array = []
	for id in SET_IDS:
		var row: Dictionary = SET_DEFINITIONS[id].duplicate(true)
		row["id"] = id
		row["total"] = SLOTS.size()
		result.append(row)
	return result

static func _set_info(equipment: Dictionary) -> Array:
	var result: Array = []
	for id in SET_IDS:
		var definition: Dictionary = SET_DEFINITIONS[id]
		var levels: Array[int] = []
		var pieces: Array = []
		for slot in SLOTS:
			var item: Variant = equipment.get(slot,{})
			if item is Dictionary and str(item.get("set_id","")) == id and int(item.get("rarity",0)) >= 2:
				levels.append(clampi(int(item.get("level",1)),1,MAX_LEVEL))
				pieces.append(slot)
		levels.sort()
		levels.reverse()
		var bonuses: Dictionary = {}
		var active_tiers: Array = []
		for threshold in [2,4,6]:
			if levels.size() < threshold:
				continue
			active_tiers.append(threshold)
			var piece_level: int = levels[threshold-1]
			var tier: Dictionary = definition["tiers"][threshold]
			for key in tier:
				var scale: float = 1.0 + float(piece_level-1) * (0.012 if key in FRACTION_STATS else 0.070)
				bonuses[key] = _rounded_stat(key,float(bonuses.get(key,0.0)) + float(tier[key])*scale)
		result.append({"id":id,"name":definition["name"],"description":definition["description"],"class":definition["class"],
			"count":levels.size(),"total":SLOTS.size(),"active_tiers":active_tiers,"bonuses":bonuses,"pieces":pieces,"tiers":definition["tiers"].duplicate(true)})
	return result

static func set_status(actor: Dictionary) -> Array:
	var equipment: Variant = actor.get("equipment",{})
	return _set_info(equipment if equipment is Dictionary else {})

static func _set_bonuses_for_equipment(equipment: Dictionary) -> Dictionary:
	var found: bool = false
	for item in equipment.values():
		if item is Dictionary and SET_DEFINITIONS.has(str(item.get("set_id",""))):
			found = true
			break
	if not found:
		return {}
	var total: Dictionary = {}
	for status in _set_info(equipment):
		for key in status["bonuses"]:
			total[key] = _rounded_stat(key,float(total.get(key,0.0)) + float(status["bonuses"][key]))
	return total

static func set_bonuses(actor: Dictionary) -> Dictionary:
	var gear: Variant = actor.get("equipment",{})
	return _set_bonuses_for_equipment(gear) if gear is Dictionary else {}

static func _ensure_collections(actor: Dictionary) -> void:
	if not actor.get("collections") is Dictionary:
		actor["collections"] = {}
	var book: Dictionary = actor["collections"]
	for key in ["unique","sets","legendary","special"]:
		if not book.get(key) is Dictionary:
			book[key] = {}
	if not actor.get("collection_claimed") is Dictionary:
		actor["collection_claimed"] = {}
	if not actor.get("tower_milestones") is Dictionary:
		actor["tower_milestones"] = {}
	if not actor.get("titles") is Array:
		actor["titles"] = []
	if not actor.has("active_title"):
		actor["active_title"] = ""

static func _record_discovery(actor: Dictionary, item: Dictionary) -> void:
	# Called only by real ownership registration/moves or by migration of
	# actually held items. Discovery persists when a real item is sold.
	_ensure_collections(actor)
	var book: Dictionary = actor["collections"]
	var slot: String = str(item.get("slot",""))
	if slot not in SLOTS:
		return
	var unique_name: String = str(item.get("name",""))
	if bool(item.get("unique",false)) and UNIQUE_BOSS_ITEMS.has(unique_name):
		book["unique"][unique_name] = true
	var set_id: String = str(item.get("set_id",""))
	if SET_DEFINITIONS.has(set_id) and int(item.get("rarity",0)) >= 2:
		if not book["sets"].get(set_id) is Dictionary:
			book["sets"][set_id] = {}
		book["sets"][set_id][slot] = true
	if int(item.get("rarity",0)) >= 4:
		book["legendary"][slot] = true
	var special: Variant = item.get("special_affix",{})
	if special is Dictionary and not str(special.get("name","")).is_empty():
		book["special"][str(special["name"])] = true

static func _collection_progress(actor: Dictionary, definition: Dictionary) -> int:
	var book: Dictionary = actor.get("collections",{})
	match str(definition["kind"]):
		"unique":
			return book.get("unique",{}).size()
		"set":
			return book.get("sets",{}).get(str(definition["set_id"]),{}).size()
		"legendary":
			return book.get("legendary",{}).size()
		"special":
			return book.get("special",{}).size()
	return 0

static func collection_catalog(actor: Dictionary) -> Array:
	var rows: Array = []
	var claimed: Dictionary = actor.get("collection_claimed",{})
	for definition in COLLECTIONS:
		var id: String = str(definition["id"])
		var progress: int = mini(int(definition["total"]),_collection_progress(actor,definition))
		var done: bool = bool(claimed.get(id,false))
		rows.append({"id":id,"name":definition["name"],"description":definition["description"],"progress":progress,
			"total":definition["total"],"claimed":done,"can_claim":progress>=int(definition["total"]) and not done,
			"rewards":{"gold":definition["gold"],"crystals":definition["crystals"],"keys":definition["keys"].duplicate(true),"title":definition["name"]}})
	return rows

static func claim_collection(actor: Dictionary, collection_id: String) -> Dictionary:
	_ensure_actor(actor)
	var definition: Dictionary = {}
	for row in COLLECTIONS:
		if str(row["id"]) == collection_id:
			definition = row
			break
	if definition.is_empty() or bool(actor["collection_claimed"].get(collection_id,false)):
		return _failure("Коллекция не найдена или награда уже получена.")
	if _collection_progress(actor,definition) < int(definition["total"]):
		return _failure("Коллекция ещё не собрана.")
	var gold: int = int(definition["gold"])
	var crystals: int = int(definition["crystals"])
	var keys: Dictionary = definition["keys"].duplicate(true)
	if int(actor["gold"]) > MAX_BALANCE-gold or int(actor["crystals"]) > MAX_BALANCE-crystals:
		return _failure("Освободите место в кошельке для награды.")
	for pack_id in keys:
		if int(actor["keys"].get(pack_id,0)) > MAX_KEYS-int(keys[pack_id]):
			return _failure("Лимит ключей; откройте накопленные сундуки.")
	_credit(actor,"gold",gold)
	_credit(actor,"crystals",crystals)
	for pack_id in keys:
		_credit_key(actor,pack_id,int(keys[pack_id]))
	var title: String = str(definition["name"])
	if not actor["titles"].has(title):
		actor["titles"].append(title)
	if str(actor.get("active_title","")).is_empty():
		actor["active_title"] = title
	actor["collection_claimed"][collection_id] = true
	return _success({"gold":gold,"crystals":crystals,"keys":keys,"title":title,"collection":collection_id})

static func tower_milestone_catalog(actor: Dictionary) -> Array:
	var result: Array = []
	var receipts: Dictionary = actor.get("tower_milestones",{})
	var cleared: int = clampi(int(actor.get("tower",0)),0,100)
	for rule in TOWER_MILESTONES:
		var floor: int = int(rule["floor"])
		var claimed: bool = bool(receipts.get(str(floor),false))
		result.append({"floor":floor,"progress":mini(cleared,floor),"total":floor,"claimed":claimed,
			"can_claim":cleared>=floor and not claimed,"rewards":{"gold":rule["gold"],"crystals":rule["crystals"],
				"keys":rule["keys"].duplicate(true),"title":rule["title"]}})
	return result

static func award_tower_milestone(actor: Dictionary, floor: int) -> Dictionary:
	_ensure_actor(actor)
	var rule: Dictionary = {}
	for candidate in TOWER_MILESTONES:
		if int(candidate["floor"]) == floor:
			rule = candidate
			break
	if rule.is_empty() or int(actor.get("tower",0)) < floor or bool(actor["tower_milestones"].get(str(floor),false)):
		return _failure("Этаж не покорён или награда уже получена.")
	var gold: int = int(rule["gold"])
	var crystals: int = int(rule["crystals"])
	var keys: Dictionary = rule["keys"].duplicate(true)
	if int(actor["gold"]) > MAX_BALANCE-gold or int(actor["crystals"]) > MAX_BALANCE-crystals:
		return _failure("Освободите место в кошельке для награды.")
	for pack_id in keys:
		if int(actor["keys"].get(pack_id,0)) > MAX_KEYS-int(keys[pack_id]):
			return _failure("Лимит ключей; откройте накопленные сундуки.")
	_credit(actor,"gold",gold)
	_credit(actor,"crystals",crystals)
	for pack_id in keys:
		_credit_key(actor,pack_id,int(keys[pack_id]))
	var title: String = str(rule["title"])
	if not title.is_empty() and not actor["titles"].has(title):
		actor["titles"].append(title)
		if str(actor.get("active_title","")).is_empty():
			actor["active_title"] = title
	actor["tower_milestones"][str(floor)] = true
	return _success({"floor":floor,"gold":gold,"crystals":crystals,"keys":keys,"title":title,"milestone":true})

# Gear score ("ГС") measures worn equipment only. It is intentionally not
# Combat.power and never includes character class, base level, VIP, appearance,
# inventory, or the activated multi-piece set bonus.
const GS_STAT_WEIGHTS: Dictionary = {
	"hp":0.20,"atk":1.55,"matk":1.55,"def":1.65,"speed":1.8,
	"crit":110.0,"crit_dmg":45.0,"dodge":115.0,"lifesteal":115.0
}

static func gear_item_score(item: Dictionary) -> int:
	if item.is_empty() or not item.get("stats") is Dictionary:
		return 0
	var level: int=clampi(int(item.get("level",1)),1,MAX_LEVEL)
	var rarity: int=clampi(int(item.get("rarity",0)),0,5)
	var rank: int=clampi(int(item.get("upgrade",0)),0,MAX_UPGRADE)
	var stats: Dictionary=item["stats"]
	var score: float=15.0+float(level)*3.0+float(rarity)*10.0+float(rank)*5.0
	for key in GS_STAT_WEIGHTS:
		var value: float=float(stats.get(key,0.0))
		if is_finite(value):
			score+=clampf(value,0.0,1000000.0)*float(GS_STAT_WEIGHTS[key])
	return maxi(1,roundi(score))

static func gear_breakdown(actor: Dictionary) -> Dictionary:
	var result: Dictionary={}
	var seen: Dictionary={}
	var equipment: Variant=actor.get("equipment",{})
	if not equipment is Dictionary:
		for slot in SLOTS:
			result[slot]=0
		return result
	for slot in SLOTS:
		var item: Variant=equipment.get(slot,{})
		var points: int=0
		if item is Dictionary and str(item.get("slot",""))==slot:
			var id: String=str(item.get("id",""))
			# One physical item cannot count twice even in inconsistent state.
			if not id.is_empty() and not seen.has(id):
				seen[id]=true
				points=gear_item_score(item)
		result[slot]=points
	return result

static func gear_score(actor: Dictionary) -> int:
	var total: int=0
	for score in gear_breakdown(actor).values():
		total+=int(score)
	return total

# Paper-doll silhouette only. Higher tiers are cumulative, from distinct
# equipped items and actual completed content; never from bag contents,
# vanity purchases, character power or a persisted visual-tier flag.
const GEAR_VISUAL_NAMES: Array[String] = ["Базовый","Усиленный","Элитный","Трофейный","Реликтовый","Легендарный","Астральный"]
const VISIBLE_GEAR_SLOTS: Array[String] = ["weapon","helmet","chest","gloves","boots"]

static func gear_visual_name(tier: int) -> String:
	return GEAR_VISUAL_NAMES[clampi(tier,0,GEAR_VISUAL_NAMES.size()-1)]

static func _any_heroic_cleared(actor: Dictionary) -> bool:
	if int(actor.get("level",1)) < 75:
		return false
	var progress: Variant = actor.get("progress",{})
	if not progress is Dictionary:
		return false
	for i in range(5):
		if int(progress.get("heroic_%d" % i,0)) >= 4:
			return true
	return false

static func gear_visual_tier(actor: Dictionary) -> int:
	var gear: Variant = actor.get("equipment",{})
	if not gear is Dictionary:
		return 0
	var seen: Dictionary = {}
	var total: Array[int] = [0,0,0,0,0,0,0]
	var visible_total: Array[int] = [0,0,0,0,0,0,0]
	var astral_mythic: int = 0
	for slot in SLOTS:
		var item: Variant = gear.get(slot,{})
		if not item is Dictionary or str(item.get("slot","")) != slot or not item.get("stats") is Dictionary:
			continue
		if item["stats"].is_empty():
			continue
		var id: String = str(item.get("id",""))
		if id.is_empty() or seen.has(id):
			continue
		seen[id] = true
		var level: int = clampi(int(item.get("level",1)),1,MAX_LEVEL)
		var rarity: int = clampi(int(item.get("rarity",0)),0,5)
		var rank: int = clampi(int(item.get("upgrade",0)),0,MAX_UPGRADE)
		var visible: bool = slot in VISIBLE_GEAR_SLOTS
		# The original thresholds for the first two developed silhouettes.
		var ornate: bool = rarity>=4 or (rarity>=3 and level>=30) or (rarity>=2 and level>=65) or rank>=9
		var qualifies: Array[bool] = [
			true,
			ornate or rarity>=2 or level>=15 or rank>=4,
			ornate,
			rarity>=3 and level>=40,
			(rarity>=4 and level>=60) or (rarity>=3 and level>=70 and rank>=6),
			rarity>=4 and level>=75 and rank>=5,
			rarity>=4 and level>=90 and rank>=8
		]
		for tier in range(1,7):
			if qualifies[tier]:
				total[tier] += 1
				if visible:
					visible_total[tier] += 1
		if qualifies[6] and rarity==5:
			astral_mythic += 1
	if total[1]<3 or visible_total[1]<2:
		return 0
	if total[2]<4 or visible_total[2]<3:
		return 1
	if total[3]<5 or visible_total[3]<3:
		return 2
	if total[4]<5 or visible_total[4]<4:
		return 3
	var elite: bool = _difficulty_cleared(actor,"elite")
	var tower: int = int(actor.get("tower",0))
	if not (elite or tower>=60):
		return 3
	if total[5]<6 or visible_total[5]<4:
		return 4
	var raid: bool = _raid_cosmetic_earned(actor)
	if not (elite and (_any_heroic_cleared(actor) or tower>=80 or raid)):
		return 4
	if total[6]<7 or visible_total[6]<5 or astral_mythic<2:
		return 5
	if _difficulty_cleared(actor,"heroic") and (tower>=100 or _season_cosmetic_earned(actor,10,20) or raid):
		return 6
	return 5

static func _weapon_compatible(class_id: String, item: Dictionary) -> bool:
	if str(item.get("slot","")) != "weapon":
		return true
	var affinity: String = str(item.get("affinity",""))
	# Old weapons without the affinity key stay wearable by the three
	# original classes. They are never retyped into a bow or sword.
	if class_id in ["berserker","archer"]:
		return affinity == class_id
	return affinity not in ["berserker","archer"]

static func equip_rejection(actor: Dictionary, item: Dictionary) -> String:
	if str(item.get("slot","")) not in SLOTS:
		return "Неизвестный слот."
	if int(item.get("level",1)) > int(actor.get("level",1)):
		return "Недостаточный уровень героя."
	var class_id: String = str(actor.get("class_id","warrior"))
	if not _weapon_compatible(class_id,item):
		if class_id == "berserker":
			return "Берсерк может надевать только двуручные мечи."
		if class_id == "archer":
			return "Лучник может надевать только луки."
		return "Лук предназначен для лучника." if str(item.get("affinity","")) == "archer" else "Двуручный меч предназначен для берсерка."
	return ""

static func can_equip_item(actor: Dictionary, item: Dictionary) -> bool:
	return equip_rejection(actor,item).is_empty()

static func item_score(item: Dictionary, class_id: String = "warrior") -> float:
	if item.is_empty() or not _weapon_compatible(class_id,item):
		return 0.0
	var weights: Dictionary = {"hp":0.24, "atk":1.9, "matk":0.18, "def":2.5, "speed":1.55,
		"crit":105.0, "crit_dmg":39.0, "dodge":120.0, "lifesteal":105.0}
	match class_id:
		"assassin":
			weights.merge({"hp":0.16, "atk":2.4, "def":1.6,"speed":2.9,"crit":150.0,"crit_dmg":54.0,"dodge":160.0}, true)
		"mage":
			weights.merge({"hp":0.20, "atk":0.2,"matk":2.5,"def":2.0,"speed":1.9,"crit":125.0, "crit_dmg":50.0}, true)
		"berserker":
			weights.merge({"hp":0.22,"atk":2.55,"matk":0.12,"def":1.75,"speed":1.7,"crit":150.0,"crit_dmg":65.0,"dodge":100.0,"lifesteal":125.0}, true)
		"archer":
			weights.merge({"hp":0.18,"atk":2.45,"matk":0.12,"def":1.65,"speed":2.35,"crit":145.0,"crit_dmg":55.0,"dodge":130.0,"lifesteal":100.0}, true)
	var score := 0.0
	var item_stats: Dictionary = item.get("stats", {})
	for key in weights:
		score += float(weights[key]) * float(item_stats.get(key, 0.0))
	return score

static func _gear_score(equipment: Dictionary, class_id: String) -> float:
	var score: float = 0.0
	for item in equipment.values():
		if item is Dictionary:
			score += item_score(item,class_id)
	score += item_score({"stats":_set_bonuses_for_equipment(equipment)},class_id)
	return score

static func compare_items(p: Dictionary, item: Dictionary) -> Dictionary:
	var equipment: Dictionary = p.get("equipment", {})
	var slot: String = str(item.get("slot", ""))
	var current: Dictionary = equipment.get(slot, {})
	var old_stats: Dictionary = current.get("stats", {})
	var new_stats: Dictionary = item.get("stats", {})
	var old_set: Dictionary = _set_bonuses_for_equipment(equipment)
	var changed: Dictionary = equipment.duplicate()
	changed[slot] = item
	var new_set: Dictionary = _set_bonuses_for_equipment(changed)
	var delta: Dictionary = {}
	var set_delta: Dictionary = {}
	for key in STAT_KEYS:
		var set_change: float = _rounded_stat(key,float(new_set.get(key,0.0))-float(old_set.get(key,0.0)))
		if not is_zero_approx(set_change):
			set_delta[key] = set_change
		var change: float = _rounded_stat(key, float(new_stats.get(key, 0.0)) - float(old_stats.get(key, 0.0)) + set_change)
		if not is_zero_approx(change):
			delta[key] = change
	var class_id: String = str(p.get("class_id", "warrior"))
	var set_score_delta: float = item_score({"stats":new_set},class_id)-item_score({"stats":old_set},class_id)
	var rejection: String = equip_rejection(p,item)
	var score_delta: float = item_score(item,class_id) - item_score(current,class_id) + set_score_delta
	# The market and NPC build logic must not treat a forbidden weapon as
	# an upgrade (including a seemingly attractive but unwearable set bonus).
	if not _weapon_compatible(class_id,item):
		score_delta = 0.0
	return {"current":current, "item":item, "delta":delta, "set_delta":set_delta,
		"score_delta":score_delta, "can_equip":rejection.is_empty(), "equip_error":rejection}

static func _item_index(p: Dictionary, item_id: String) -> int:
	var inventory: Array = p.get("inventory", [])
	for i in range(inventory.size()):
		if str(inventory[i].get("id", "")) == item_id:
			return i
	return -1

static func find_item(p: Dictionary, item_id: String) -> Dictionary:
	var index: int = _item_index(p, item_id)
	if index >= 0:
		return p["inventory"][index]
	var equipment: Dictionary = p.get("equipment", {})
	for slot in equipment:
		if str(equipment[slot].get("id", "")) == item_id:
			return equipment[slot]
	return {}

static func equip(p: Dictionary, item_id: String) -> Dictionary:
	if not p.get("inventory",[]) is Array:
		return _failure("Предмет не найден в инвентаре.")
	var index: int = _item_index(p, item_id)
	if index < 0:
		return _failure("Предмет не найден в инвентаре.")
	var item: Dictionary = p["inventory"][index]
	var slot: String = str(item.get("slot", ""))
	var rejection: String = equip_rejection(p,item)
	if not rejection.is_empty():
		return _failure(rejection)
	_ensure_actor(p)
	var old: Dictionary = p["equipment"].get(slot, {})
	p["inventory"].remove_at(index)
	p["equipment"][slot] = item
	if not old.is_empty():
		p["inventory"].append(old)
	return _success({"item":item, "old_item":old, "slot":slot, "items":[item]})

static func unequip(p: Dictionary, slot: String) -> Dictionary:
	_ensure_actor(p)
	var item: Dictionary = p["equipment"].get(slot, {})
	if item.is_empty():
		return _failure("Слот уже пуст.")
	p["inventory"].append(item)
	p["equipment"].erase(slot)
	return _success({"item":item, "slot":slot})

# NPC goals affect only decisions about actual owned or auction items. They
# never change item stats, availability, reward rolls or the player's equipment.
static func npc_protected_loot(item: Dictionary) -> bool:
	return int(item.get("rarity",0)) >= 4 or int(item.get("upgrade",0)) >= 7 or bool(item.get("unique",false)) or not item.get("special_affix",{}).is_empty() or not str(item.get("set_id","")).is_empty()

static func npc_gold_reserve(actor: Dictionary) -> int:
	var identity: Dictionary = actor.get("identity",{})
	var frugality: float = clampf(float(identity.get("frugality",0.5)),0.0,1.0)
	var reserve: int = roundi(float(shop_gear_price(actor)) * lerpf(1.5,4.0,frugality))
	var favorite: Dictionary = actor.get("equipment",{}).get(str(identity.get("favorite_slot","weapon")),{})
	# A cash goal is funding ordinary gear and the next affordable
	# enhancement, not imaginary future cash or a donation balance.
	if not favorite.is_empty():
		var cost: int = upgrade_cost(favorite)
		reserve = maxi(reserve,roundi(float(mini(cost,shop_gear_price(actor)*6))*frugality))
	return reserve

static func npc_upgrade_willing(actor: Dictionary, item: Dictionary) -> bool:
	var cost: int = upgrade_cost(item)
	var rank: int = int(item.get("upgrade",0))
	var gold: int = int(actor.get("gold",0))
	if cost <= 0 or cost > gold:
		return false
	if rank < 3:
		return true
	var profile: Dictionary = actor.get("profile",{})
	var identity: Dictionary = actor.get("identity",{})
	var kind: String = str(actor.get("archetype",""))
	var risk: float = clampf(float(profile.get("risk",0.5)),0.0,1.0)
	var ambition: float = clampf(float(identity.get("ambition",0.5)),0.0,1.0)
	var frugal: float = clampf(float(identity.get("frugality",0.5)),0.0,1.0)
	if gold-cost < npc_gold_reserve(actor):
		return false
	var level: int = int(item.get("level",1))
	var rarity: int = int(item.get("rarity",0))
	var favorite: bool = str(item.get("slot","")) == str(identity.get("favorite_slot",""))
	var durable: bool = level >= int(actor.get("level",1))-10 or (level>=70 and rarity>=4)
	# Do not risk expensive gold on an obsolete beginner piece. A long-lived
	# favorite and an aggressive builder can commit more of a real wallet.
	if rank >= 5 and not durable:
		return false
	if rank >= 7 and (level<65 or rarity<3):
		return false
	var wallet_fraction: float = lerpf(0.20,0.64,risk)*lerpf(1.0,0.70,frugal)
	if favorite and kind in ["PvP-фанат","Задрот","Оптимизатор","Кит"]:
		wallet_fraction = minf(0.82,wallet_fraction+0.18*ambition)
	if rank >= 7 and kind in ["Экономный","Казуал","Новичок"]:
		wallet_fraction *= 0.70
	# High-end risk is nonzero for every actor with the necessary real
	# resources; no NPC-only lucky rolls or honorary item ranks.
	return float(cost) <= float(gold)*wallet_fraction

static func npc_collection_interest(actor: Dictionary, item: Dictionary) -> bool:
	if str(actor.get("archetype","")) != "Коллекционер":
		return false
	var book: Dictionary = actor.get("collections",{})
	var unique_name: String = str(item.get("name",""))
	if bool(item.get("unique",false)) and UNIQUE_BOSS_ITEMS.has(unique_name) and not book.get("unique",{}).has(unique_name):
		return true
	var special_name: String = str(item.get("special_affix",{}).get("name",""))
	if not special_name.is_empty() and not book.get("special",{}).has(special_name):
		return true
	var slot: String = str(item.get("slot",""))
	var set_id: String = str(item.get("set_id",""))
	if SET_DEFINITIONS.has(set_id) and not book.get("sets",{}).get(set_id,{}).has(slot):
		return true
	return int(item.get("rarity",0)) >= 4 and not book.get("legendary",{}).has(slot)

# Conservative physical identity for an already-known protected alternative.
# A same-slot rare is not automatically equivalent to a named trophy, a
# different weapon affinity, another set piece, or a different special affix.
# Missing legacy identity is not repaired or guessed.
static func _npc_same_trophy_kind(a: Dictionary, b: Dictionary) -> bool:
	if a.is_empty() or b.is_empty() or not npc_protected_loot(a) or not npc_protected_loot(b):
		return false
	var slot: String = str(a.get("slot",""))
	if slot not in SLOTS or slot != b.get("slot","") or a.get("rarity") != b.get("rarity"):
		return false
	if slot == "weapon":
		if a.get("affinity","") not in WEAPON_AFFINITIES or a.get("affinity") != b.get("affinity"):
			return false
	if str(a.get("set_id","")) != str(b.get("set_id","")):
		return false
	if not str(a.get("set_id","")).is_empty() and not SET_DEFINITIONS.has(a["set_id"]):
		return false
	if bool(a.get("unique",false)) != bool(b.get("unique",false)):
		return false
	if bool(a.get("unique",false)) and (not UNIQUE_BOSS_ITEMS.has(a.get("name","")) or a.get("name") != b.get("name")):
		return false
	var affix_a: Variant = a.get("special_affix")
	var affix_b: Variant = b.get("special_affix")
	if not affix_a is Dictionary or not affix_b is Dictionary or affix_a.is_empty() != affix_b.is_empty():
		return false
	if not affix_a.is_empty():
		if str(affix_a.get("name","")).is_empty() or affix_a.get("stat","") not in STAT_KEYS or affix_a.get("name") != affix_b.get("name") or affix_a.get("stat") != affix_b.get("stat"):
			return false
	return true

static func _npc_stat_vector_at_least(a: Variant, b: Variant) -> bool:
	if not a is Dictionary or not b is Dictionary:
		return false
	for vector in [a,b]:
		for stat in vector:
			if stat not in STAT_KEYS or not (vector[stat] is int or vector[stat] is float) or not is_finite(float(vector[stat])):
				return false
	for stat in STAT_KEYS:
		if float(a.get(stat,0.0)) < float(b.get(stat,0.0)):
			return false
	return true

static func npc_noninferior_trophy(actor: Dictionary, alternative: Dictionary, candidate: Dictionary) -> bool:
	if not _npc_same_trophy_kind(alternative,candidate):
		return false
	# No later equip level or lower current rank. Set bonuses themselves
	# scale with actual ordered piece levels, so even a stronger lower-level
	# item is NOT a substitute for a higher-level same-family set piece.
	for field in ["level","upgrade"]:
		if not alternative.get(field) is int or not candidate.get(field) is int:
			return false
	for item in [alternative,candidate]:
		if int(item["level"])<1 or int(item["level"])>MAX_LEVEL or int(item["upgrade"])<0 or int(item["upgrade"])>MAX_UPGRADE:
			return false
	if int(alternative["level"]) > int(candidate["level"]) or int(alternative["upgrade"]) < int(candidate["upgrade"]):
		return false
	if not str(candidate.get("set_id","")).is_empty() and alternative["level"] != candidate["level"]:
		return false
	if can_equip_item(actor,candidate) and not can_equip_item(actor,alternative):
		return false
	# A scalar class score can hide a distinct build, and an incompatible
	# weapon's class score is zero. Compare actual current stats AND both
	# actual unenhanced vectors. A lower-level enhanced piece may look
	# stronger now but lose at equal maximum rank. Missing legacy bases
	# are unknown, not recoverable by dividing rounded current stats.
	for field in ["stats","base_main","base_bonus"]:
		if not _npc_stat_vector_at_least(alternative.get(field),candidate.get(field)):
			return false
	if alternative["base_main"].is_empty() or candidate["base_main"].is_empty():
		return false
	if not candidate["special_affix"].is_empty():
		var a: Variant = alternative["special_affix"].get("bonus")
		var b: Variant = candidate["special_affix"].get("bonus")
		if not (a is int or a is float) or not (b is int or b is float) or not is_finite(float(a)) or not is_finite(float(b)) or float(b)<=0.0 or float(a) < float(b):
			return false
	# Check the actual shared enhancement projection at equal maximum rank.
	# Private copies only, no upgrade action, payment, RNG or original write.
	var alt_cap: Dictionary = alternative.duplicate()
	var candidate_cap: Dictionary = candidate.duplicate()
	alt_cap["upgrade"] = MAX_UPGRADE
	candidate_cap["upgrade"] = MAX_UPGRADE
	_recompute_item(alt_cap)
	_recompute_item(candidate_cap)
	return _npc_stat_vector_at_least(alt_cap["stats"],candidate_cap["stats"])

static func _npc_owned_alternatives(actor: Dictionary) -> Array:
	# Equipment first gives an identical equipped trophy priority; bag order
	# is durable. Actual container membership, not discovery or a market ask.
	var result: Array = []
	var owner_id: String = str(actor.get("id",""))
	if owner_id.is_empty():
		return result
	var equipment: Dictionary = actor.get("equipment",{})
	for slot in SLOTS:
		var item: Variant = equipment.get(slot,{})
		if item is Dictionary and not item.is_empty() and not str(item.get("id","")).is_empty() and item.get("owner_id",owner_id) == owner_id:
			result.append(item)
	for item in actor.get("inventory",[]):
		if item is Dictionary and not str(item.get("id","")).is_empty() and item.get("owner_id",owner_id) == owner_id:
			result.append(item)
	return result

static func npc_has_physical_replacement(actor: Dictionary, candidate: Dictionary) -> bool:
	# Only an actual owned candidate can be released as duplicate. Strictly
	# dominated items may be sold; equal alternatives keep the earlier one.
	var items: Array = _npc_owned_alternatives(actor)
	var found: bool = false
	for item in items:
		if is_same(item,candidate):
			found = true
			break
	if not found:
		return false
	for item in items:
		if is_same(item,candidate):
			found = false # any equal item after this is not the keeper
			continue
		if str(item.get("id","")) == str(candidate.get("id","")):
			continue
		if npc_noninferior_trophy(actor,item,candidate):
			if found or not npc_noninferior_trophy(actor,candidate,item):
				return true
	return false

static func npc_purchase_redundant(actor: Dictionary, candidate: Dictionary, own_leading_items: Array) -> bool:
	# A genuine owned item or the NPC's own current leading bid may already
	# meet this protected purchase intention. A bid is never physical custody
	# and does not discover an item; auction filters the current lot state.
	if not npc_protected_loot(candidate):
		return false
	var collection: bool = npc_collection_interest(actor,candidate)
	for alternative in _npc_owned_alternatives(actor):
		if not npc_noninferior_trophy(actor,alternative,candidate):
			continue
		var worn: Dictionary = actor.get("equipment",{}).get(str(alternative.get("slot","")),{})
		if collection or is_same(worn,alternative) or (can_equip_item(actor,alternative) and npc_loot_intent(actor,alternative) == "equip"):
			return true
	for alternative in own_leading_items:
		if alternative is Dictionary and npc_noninferior_trophy(actor,alternative,candidate):
			if collection or (can_equip_item(actor,alternative) and npc_loot_intent(actor,alternative) == "equip"):
				return true
	return false

static func npc_loot_intent(actor: Dictionary, item: Dictionary) -> String:
	# Return an intent, not an action: "equip" is a candidate for the real
	# class/build comparison; "market" can only go through Auction custody.
	# Holding a trophy gives no combat stats and does not create duplicates.
	if item.is_empty():
		return "hold"
	if not npc_protected_loot(item):
		return "equip" if can_equip_item(actor,item) else "hold"
	var class_id: String = str(actor.get("class_id","warrior"))
	var kind: String = str(actor.get("archetype",""))
	var identity: Dictionary = actor.get("identity",{})
	var profile: Dictionary = actor.get("profile",{})
	var focus: String = str(actor.get("season",{}).get("focus",identity.get("preferred_activity","")))
	var cash_goal: bool = kind in ["Экономный","Казуал"] or focus == "Экономика"
	var cash_need: bool = int(actor.get("gold",0)) < npc_gold_reserve(actor)
	var combat_focus: bool = kind in ["PvP-фанат","Задрот","PvE-фармер"] or focus in ["Арена","Подземелья","Башня"] and not cash_goal
	var collector: bool = kind == "Коллекционер"
	var slot: String = str(item.get("slot",""))
	var current: Dictionary = actor.get("equipment",{}).get(slot,{})
	var compatible: bool = _weapon_compatible(class_id,item)
	var eligible: bool = can_equip_item(actor,item)
	var gain: float = 0.0
	if eligible:
		gain = item_score(item,class_id) - item_score(current,class_id)
		if not str(item.get("set_id","")).is_empty() or not str(current.get("set_id","")).is_empty():
			gain = float(compare_items(actor,item)["score_delta"])
	var ratio: float = gain / maxf(1.0,item_score(current,class_id))
	var trophy: bool = bool(item.get("unique",false)) or not item.get("special_affix",{}).is_empty()
	var favorite: bool = slot == str(identity.get("favorite_slot",""))
	var family: String = str(item.get("set_id",""))
	# Only an actual non-inferior same-kind trophy already in custody can
	# make this collector copy surplus. A past discovery or an active leading
	# bid is not ownership; no first item or distinct build is sacrificed.
	if collector and npc_has_physical_replacement(actor,item):
		return "market"
	# Collectors keep named/special physical trophies, even when class or
	# level prevents their use. They may wear a genuine major improvement.
	if collector and trophy:
		return "equip" if eligible and ratio > 0.10 else "hold"
	if not compatible:
		return "hold" if collector else "market"
	if not eligible:
		return "market" if not collector and cash_goal and cash_need and int(item.get("level",1)) > int(actor.get("level",1))+3 else "hold"
	# Competitive builds equip even a small real gain instead of cashing it
	# out; a cash-strapped trader sells marginal non-favorite upgrades.
	if gain > 0.001:
		var min_gain: float = lerpf(0.08,0.22,clampf(float(identity.get("frugality",0.5)),0.0,1.0))
		if cash_goal and cash_need and not collector and not favorite and ratio < min_gain:
			return "market"
		return "equip"
	if not family.is_empty():
		# Protect a legitimate prospective set bundle; quick_equip still
		# verifies that equipping a bundle makes the actual build stronger.
		if collector and not cash_need:
			return "equip"
		for worn in actor.get("equipment",{}).values():
			if str(worn.get("set_id","")) == family:
				return "equip"
		if combat_focus and float(profile.get("builds",0.5)) >= 0.72:
			return "equip"
	# Protected collection alternatives without an actual non-inferior
	# physical replacement stay held, including the first legendary in a
	# bag, a different set, and an exceptional enhanced ordinary item.
	if collector:
		return "hold"
	# Favor future use of an upgraded, long-lived favorite among builders.
	if combat_focus and favorite and int(item.get("level",1)) >= int(actor.get("level",1))-2 and ratio > -0.05:
		return "hold"
	return "market"

static func quick_equip(p: Dictionary) -> Dictionary:
	_ensure_actor(p)
	var class_id: String = str(p["class_id"])
	var equipment: Dictionary = p["equipment"]
	var independent: Dictionary = equipment.duplicate()
	var best_by_set: Dictionary = {}
	var has_set: bool = false
	for item in equipment.values():
		var set_id: String = str(item.get("set_id",""))
		var slot: String = str(item.get("slot",""))
		if SET_DEFINITIONS.has(set_id):
			has_set = true
			if not best_by_set.has(set_id):
				best_by_set[set_id] = {}
			best_by_set[set_id][slot] = item
	for item in p["inventory"]:
		if not can_equip_item(p,item):
			continue
		if p.has("archetype") and str(p.get("id","")) != "player" and npc_protected_loot(item) and npc_loot_intent(p,item) != "equip":
			continue
		var slot: String = str(item.get("slot", ""))
		var score: float = item_score(item, class_id)
		if score > item_score(independent.get(slot,{}),class_id) + 0.001:
			independent[slot] = item
		var set_id: String = str(item.get("set_id",""))
		if SET_DEFINITIONS.has(set_id):
			has_set = true
			if not best_by_set.has(set_id):
				best_by_set[set_id] = {}
			if score > item_score(best_by_set[set_id].get(slot,{}),class_id) + 0.001:
				best_by_set[set_id][slot] = item
	var best: Dictionary = independent
	if has_set:
		# Compare the current build, independent best items, and meaningful
		# 2/4/6-piece bundles. A slightly weaker single item may unlock a
		# stronger overall combat set. No simulated rarity preference.
		best = equipment.duplicate()
		var best_total: float = _gear_score(best,class_id)
		var independent_score: float = _gear_score(independent,class_id)
		if independent_score > best_total + 0.001:
			best = independent
			best_total = independent_score
		for id in best_by_set:
			var candidate_items: Dictionary = best_by_set[id]
			for threshold in [2,4,6]:
				if candidate_items.size() < threshold:
					continue
				var candidate: Dictionary = independent.duplicate()
				var already: int = 0
				var replacements: Array = []
				for slot in SLOTS:
					if str(candidate.get(slot,{}).get("set_id","")) == id:
						already += 1
						continue
					if candidate_items.has(slot):
						var preferred: Dictionary = candidate_items[slot]
						var loss: float = item_score(candidate.get(slot,{}),class_id) - item_score(preferred,class_id)
						replacements.append({"slot":slot,"item":preferred,"loss":loss})
				replacements.sort_custom(func(a,b):return float(a["loss"]) < float(b["loss"]))
				var needed: int = maxi(0,threshold-already)
				if replacements.size() < needed:
					continue
				for i in range(needed):
					candidate[replacements[i]["slot"]] = replacements[i]["item"]
				var candidate_score: float = _gear_score(candidate,class_id)
				if candidate_score > best_total + 0.001:
					best = candidate
					best_total = candidate_score
	var equipped: Array = []
	for slot in SLOTS:
		var desired: Dictionary = best.get(slot,{})
		if desired.is_empty() or str(desired.get("id","")) == str(equipment.get(slot,{}).get("id","")):
			continue
		var result := equip(p, str(desired["id"]))
		if result["ok"]:
			equipped.append(result["item"])
	return _success({"count":equipped.size(), "items":equipped})

static func sell(p: Dictionary, item_id: String) -> Dictionary:
	_ensure_actor(p)
	var index: int = _item_index(p, item_id)
	if index < 0:
		return _failure("Снять экипированный предмет перед продажей.")
	var item: Dictionary = p["inventory"][index]
	var price: int = clampi(int(item.get("sell_price", 0)), 0, MAX_BALANCE)
	if int(p["gold"]) > MAX_BALANCE - price:
		return _failure("Достигнут лимит игрового кошелька.")
	p["inventory"].remove_at(index)
	price = _credit(p, "gold", price)
	return _success({"gold":price, "count":1, "items":[item]})

static func sell_ids(p: Dictionary, item_ids: Array) -> Dictionary:
	_ensure_actor(p)
	if item_ids.is_empty(): return _success({"gold":0,"count":0,"items":[]})
	var ids: Dictionary = {}
	var sold_by_id: Dictionary = {}
	var price: int = 0
	var positions: Array[int] = []
	for id in item_ids:
		if not id is String or str(id).is_empty() or ids.has(id):return _failure("Повторяющийся предмет продажи.")
		ids[id]=true
	var inventory: Array = p["inventory"]
	for i in inventory.size():
		var item: Dictionary = inventory[i]
		var id: String = str(item.get("id",""))
		if not ids.has(id):continue
		if sold_by_id.has(id):return _failure("Повторяющийся предмет продажи.")
		var item_price: int = clampi(int(item.get("sell_price",0)),0,MAX_BALANCE)
		if int(p["gold"])+price>MAX_BALANCE-item_price:return _failure("Достигнут лимит игрового кошелька.")
		price+=item_price;sold_by_id[id]=item;positions.append(i)
	if sold_by_id.size()!=ids.size():return _failure("Предмет продажи не принадлежит инвентарю.")
	if int(p["gold"])+price>MAX_BALANCE-_activity_reserved_capacity(p,"gold"):return _failure("Достигнут лимит игрового кошелька.")
	var sold: Array=[]
	for id in item_ids:sold.append(sold_by_id[id])
	positions.reverse()
	for i in positions:inventory.remove_at(i)
	price=_credit(p,"gold",price)
	return _success({"gold":price,"count":sold.size(),"items":sold})

static func sell_rarity(p: Dictionary, rarity: int) -> Dictionary:
	_ensure_actor(p)
	if rarity < 0 or rarity >= RARITY_NAMES.size():
		return _failure("Неизвестная редкость.")
	var sold: Array = []
	var price: int = 0
	var inventory: Array = p["inventory"]
	var indices: Array[int] = []
	for i in range(inventory.size() - 1, -1, -1):
		var item: Dictionary = inventory[i]
		if int(item.get("rarity", 0)) == rarity:
			var item_price: int = clampi(int(item.get("sell_price", 0)), 0, MAX_BALANCE)
			if int(p["gold"]) + price > MAX_BALANCE - item_price:
				return _failure("Достигнут лимит игрового кошелька.")
			price += item_price
			sold.append(item)
			indices.append(i)
	for i in indices:
		inventory.remove_at(i)
	price = _credit(p, "gold", price)
	return _success({"gold":price, "count":sold.size(), "items":sold})

static func upgrade_cost(item: Dictionary) -> int:
	if item.is_empty() or int(item.get("upgrade", 0)) >= MAX_UPGRADE:
		return 0
	var rarity: int = clampi(int(item.get("rarity", 0)), 0, 5)
	var rank: int = clampi(int(item.get("upgrade", 0)), 0, MAX_UPGRADE)
	var level: int = clampi(int(item.get("level", 1)), 1, MAX_LEVEL)
	return roundi((35.0 + float(level) * 9.0) * (1.0 + float(rarity) * 0.75) * pow(1.55, float(rank)))

static func upgrade_chance(item: Dictionary) -> float:
	var rank: int = int(item.get("upgrade",0))
	if item.is_empty() or rank < 0 or rank >= MAX_UPGRADE:
		return 0.0
	return UPGRADE_CHANCES[rank]

static func upgrade(p: Dictionary, item_id: String, rng: RandomNumberGenerator = null) -> Dictionary:
	_ensure_actor(p)
	var item := find_item(p, item_id)
	if item.is_empty() or (item.has("owner_id") and str(item["owner_id"]) != str(p["id"])):
		return _failure("Предмет не найден.")
	var rank_before: int = int(item.get("upgrade",0))
	var chance: float = upgrade_chance(item)
	var cost: int = upgrade_cost(item)
	if chance <= 0.0 or cost <= 0:
		return _failure("Предмет полностью улучшен или недоступен.")
	if int(p["gold"]) < cost:
		return _failure("Недостаточно золота.")
	# Safe early ranks consume no random draw. Risky ranks require the actual
	# saved world RNG from the caller: never reroll using an ephemeral RNG.
	if chance < 1.0 and rng == null:
		return _failure("Недоступен генератор мира для заточки.")
	p["gold"] = int(p["gold"]) - cost
	var upgraded: bool = chance >= 1.0 or rng.randf() < chance
	if upgraded:
		item["upgrade"] = rank_before + 1
		_recompute_item(item)
	# A paid unsuccessful attempt is a completed economic transaction and
	# must be persisted too. Item identity, rank and stats otherwise stay exact.
	return _success({"item":item, "cost":cost, "gold":-cost, "items":[item],
		"upgraded":upgraded, "rank_before":rank_before, "rank_after":int(item["upgrade"]), "chance":chance})

static func pack_catalog() -> Array:
	return PACKS.duplicate(true)

static func crystal_offers() -> Array:
	var result: Array = OFFERS.duplicate(true)
	var baseline: float = float(OFFERS[0]["crystals"])/float(OFFERS[0]["price"])
	for offer in result:
		offer["bonus_percent"] = snappedf((float(offer["crystals"])/float(offer["price"])/baseline-1.0)*100.0,0.1)
		offer["virtual_only"] = true
	return result

static func pack_info(pack_id: String) -> Dictionary:
	for pack in PACKS:
		if str(pack["id"]) == pack_id:
			return pack.duplicate(true)
	return {}

static func vip_for_spending(donated: int) -> int:
	var level: int = 0
	for i in range(VIP_THRESHOLDS.size()):
		if donated >= VIP_THRESHOLDS[i]:
			level = i
	return level

static func vip_benefits(level: int) -> Dictionary:
	var vip: int = clampi(level, 0, 10)
	var color: String = VIP_COLORS[vip]
	return {
		"level":vip, "gold_bonus":0.04 * float(vip), "xp_bonus":0.025 * float(vip),
		"daily_gold":75 + 32 * vip, "daily_crystals":15 + 8 * vip,
		"free_chests":1 + floori(float(vip) / 3.0),
		"daily_normal_keys":1 + floori(float(vip) / 3.0),
		"daily_elite_keys":floori(float(vip) / 4.0),
		"daily_legendary_keys":floori(float(vip) / 9.0),
		"auto_farm_bonus":vip * 2, "frame":"Именная рамка VIP %d" % vip if vip > 0 else "Обычная рамка",
		"nick_color":"#" + color, "threshold":VIP_THRESHOLDS[vip],
		"next_threshold":VIP_THRESHOLDS[mini(vip + 1, 10)] if vip < 10 else 0
	}

static func vip_catalog() -> Array:
	var result: Array = []
	for level in range(11):
		result.append(vip_benefits(level))
	return result

static func buy_crystals(p: Dictionary, offer_id: String, count: int = 1) -> Dictionary:
	_ensure_actor(p)
	var offer: Dictionary = {}
	for o in OFFERS:
		if str(o["id"]) == offer_id:
			offer = o
			break
	if offer.is_empty():
		return _failure("Неизвестный набор кристаллов.")
	if count <= 0 or count > 100:
		return _failure("Недопустимое количество.")
	var cost: int = int(offer["price"]) * count
	var unlimited: bool = int(p["budget"]) == -1 and str(p["budget_mode"]) == "sandbox"
	if not unlimited and int(p["budget"]) < cost:
		return _failure("Не хватает виртуального бюджета.")
	var crystals: int = int(offer["crystals"]) * count
	if int(p["crystals"]) > MAX_BALANCE - crystals or int(p["donated"]) > MAX_BALANCE - cost:
		return _failure("Достигнут лимит игрового кошелька.")
	if not unlimited:
		p["budget"] = int(p["budget"]) - cost
	_credit(p, "crystals", crystals)
	_credit(p, "donated", cost)
	var previous: int = int(p["vip"])
	p["vip"] = vip_for_spending(int(p["donated"]))
	return _success({"crystals":crystals, "cost":cost, "vip":int(p["vip"]),
		"old_vip":previous, "vip_up":int(p["vip"]) > previous, "budget":int(p["budget"]), "virtual_only":true})

static func credit_virtual_budget(p: Dictionary, period: int, allowance: int, cap: int) -> Dictionary:
	# A finite new weekly allowance is outside-game imaginary money. It does
	# not grant crystals, VIP, gear or XP until the same actual shop purchase.
	_ensure_actor(p)
	if int(p["budget"]) < 0 or period < 0 or allowance < 0 or cap < 0 or allowance > MAX_BALANCE or cap > MAX_BALANCE:
		return _failure("Некорректный виртуальный бюджет.")
	if allowance>0 and (str(p.get("id",""))=="player" or str(p.get("mode",p.get("budget_mode","f2p")))=="f2p" or (p.has("initial_budget") and int(p["initial_budget"])==0)):
		return _failure("Этот герой не получает недельный виртуальный денежный бюджет.")
	if p.has("weekly_income") and int(p["weekly_income"])!=allowance:
		return _failure("Сумма не совпадает с личным недельным бюджетом.")
	if p.has("wallet_cap") and int(p["wallet_cap"])!=cap:
		return _failure("Лимит не совпадает с личным кошельком.")
	if period <= int(p.get("budget_period",-1)):
		return _failure("Бюджет этого периода уже учтён.")
	var current: int = int(p["budget"])
	var room: int = maxi(0,cap-current-_activity_reserved_capacity(p,"budget"))
	var credited: int = mini(allowance,room)
	if int(p["budget_income"]) > MAX_BALANCE-credited:
		return _failure("Лимит истории виртуальных поступлений.")
	p["budget"] = current+credited
	p["budget_income"] = int(p["budget_income"])+credited
	p["budget_period"] = period
	return _success({"period":period,"allowance":allowance,"credited":credited,"budget":p["budget"],"cap":cap,"virtual_only":true})

static func activity_crystal_status(p: Dictionary, now: float) -> Dictionary:
	var day: int = day_index(now)
	var saved_day: int = int(p.get("activity_crystal_day",-1))
	var earned: int = clampi(int(p.get("activity_crystal_earned",0)),0,ACTIVITY_CRYSTAL_CAP) if saved_day==day else 0
	if saved_day>day:
		earned = ACTIVITY_CRYSTAL_CAP
	return {"day":day,"earned":earned,"cap":ACTIVITY_CRYSTAL_CAP,
		"remaining":ACTIVITY_CRYSTAL_CAP-earned,"rates":ACTIVITY_CRYSTAL_RATES.duplicate(true)}

static func grant_activity_crystals(p: Dictionary, now: float, kind: String, receipt_id: String = "") -> Dictionary:
	# Called only by settlement of an actual victory, equally for real players
	# and virtual actors. No VIP multiplier, donation, or elapsed-time rewards.
	_ensure_actor(p)
	if not ACTIVITY_CRYSTAL_RATES.has(kind):
		return _failure("За это действие нет кристаллов.")
	var day: int = day_index(now)
	var saved_day: int = int(p["activity_crystal_day"])
	if day < saved_day:
		return _failure("Нельзя повторить награду прошлого дня.")
	var receipts: Dictionary = p["activity_crystal_receipts"]
	var highwater_key: String = ""
	var sequence: int = 0
	if not receipt_id.is_empty():
		var tokens: PackedStringArray = receipt_id.split(":")
		if tokens.size()==4 and tokens[0]=="activity" and tokens[1]==str(p.get("id","")) and tokens[2].is_valid_int() and (tokens[3]==kind or (kind=="dungeon" and tokens[3]=="party_dungeon")):
			highwater_key="activity_receipt_highwater"
			sequence=int(tokens[2])
		elif tokens.size()==3 and tokens[0]=="arena" and tokens[1]==str(p.get("id","")) and tokens[2].is_valid_int() and kind=="arena":
			highwater_key="arena_receipt_highwater"
			sequence=int(tokens[2])
		if (receipt_id.begins_with("activity:") or receipt_id.begins_with("arena:")) and highwater_key.is_empty():
			return _failure("Квитанция не соответствует этому герою и действию.")
		if highwater_key=="activity_receipt_highwater" and p.has("activity_receipt_seq") and sequence>int(p["activity_receipt_seq"]):
			return _failure("Такой бой ещё не зарегистрирован.")
		if highwater_key=="arena_receipt_highwater" and p.has("wins") and sequence>int(p["wins"]):
			return _failure("Такой победы на арене ещё нет.")
		if (not highwater_key.is_empty() and sequence<=int(p[highwater_key])) or receipts.has(receipt_id):
			return _success({"crystals":0,"duplicate":true,"cap":ACTIVITY_CRYSTAL_CAP,"earned":activity_crystal_status(p,now)["earned"]})
	if day > saved_day:
		p["activity_crystal_day"] = day
		p["activity_crystal_earned"] = 0
	var amount: int = mini(int(ACTIVITY_CRYSTAL_RATES[kind]),ACTIVITY_CRYSTAL_CAP-int(p["activity_crystal_earned"]))
	var credited: int = _credit(p,"crystals",amount)
	p["activity_crystal_earned"] = int(p["activity_crystal_earned"])+credited
	_credit(p,"activity_crystals_total",credited)
	if not highwater_key.is_empty():
		p[highwater_key]=sequence
	elif not receipt_id.is_empty():
		receipts[receipt_id] = day
	return _success({"crystals":credited,"earned":p["activity_crystal_earned"],"cap":ACTIVITY_CRYSTAL_CAP,
		"remaining":ACTIVITY_CRYSTAL_CAP-int(p["activity_crystal_earned"]),"kind":kind})

static func daily_available(p: Dictionary, now: float) -> bool:
	return int(p.get("last_daily", -1)) < day_index(now)

static func claim_daily(p: Dictionary, now: float) -> Dictionary:
	_ensure_actor(p)
	if not daily_available(p, now):
		return _failure("Ежедневный подарок уже получен.")
	var benefits := vip_benefits(int(p["vip"]))
	var gold: int = int(benefits["daily_gold"])
	var crystals: int = int(benefits["daily_crystals"])
	gold = _credit(p, "gold", gold)
	crystals = _credit(p, "crystals", crystals)
	var keys: Dictionary = {
		"normal":int(benefits["daily_normal_keys"]), "elite":int(benefits["daily_elite_keys"]),
		"legendary":int(benefits["daily_legendary_keys"])
	}
	for pack_id in keys:
		keys[pack_id] = _credit_key(p, pack_id, int(keys[pack_id]))
	p["last_daily"] = day_index(now)
	return _success({"gold":gold, "crystals":crystals, "keys":keys})

static func available_pack_count(p: Dictionary, pack_id: String, now: float = 0.0) -> int:
	if pack_id == "free":
		var limit: int = int(vip_benefits(int(p.get("vip", 0)))["free_chests"])
		var used: int = 0
		if int(p.get("last_free_chest", -1)) > day_index(now):
			return 0
		if int(p.get("last_free_chest", -1)) == day_index(now):
			used = maxi(0, int(p.get("free_chests_used", 0)))
		return maxi(0, limit - used)
	return clampi(int(p.get("keys", {}).get(pack_id, 0)), 0, MAX_KEYS)

static func purchase_pack(p: Dictionary, pack_id: String, count: int = 1) -> Dictionary:
	_ensure_actor(p)
	var pack := pack_info(pack_id)
	if pack.is_empty() or pack_id == "free":
		return _failure("Этот сундук нельзя купить.")
	var currency: String = str(pack["currency"])
	var unit_price: int = int(pack["price"])
	var requested: int = count
	var capacity: int = MAX_KEYS - int(p["keys"][pack_id])
	if requested == -1:
		requested = mini(capacity, mini(MAX_PURCHASE_COUNT, floori(float(int(p[currency])) / float(unit_price))))
	if requested <= 0 or requested > MAX_PURCHASE_COUNT or requested > capacity:
		return _failure("Недопустимое количество или недостаточно валюты.")
	var cost: int = unit_price * requested
	if int(p[currency]) < cost:
		return _failure("Недостаточно %s." % ("золота" if currency == "gold" else "кристаллов"))
	p[currency] = int(p[currency]) - cost
	_credit_key(p, pack_id, requested)
	return _success({"count":requested, "currency":currency, "cost":cost, "keys":int(p["keys"][pack_id]), "pack_id":pack_id})

static func effective_pack_weights(p: Dictionary, pack_id: String) -> Array:
	var pack := pack_info(pack_id)
	if pack.is_empty():
		return []
	var weights: Array = pack["weights"]
	var misses: int = int(p.get("pity", {}).get(pack_id, 0))
	if misses + 1 < int(pack["pity_threshold"]):
		return weights
	var minimum: int = int(pack["pity_rarity"])
	var total := 0.0
	for i in range(minimum, 6):
		total += float(weights[i])
	if total <= 0.0:
		return _rarity_one_hot(minimum)
	var adjusted: Array = []
	for i in range(6):
		adjusted.append(0.0 if i < minimum else float(weights[i]) * 100.0 / total)
	return adjusted

static func open_pack(p: Dictionary, pack_id: String, count: int = 1, now: float = 0.0, rng: RandomNumberGenerator = null) -> Dictionary:
	_ensure_actor(p)
	var pack := pack_info(pack_id)
	if pack.is_empty():
		return _failure("Неизвестный пак.")
	var available: int = available_pack_count(p, pack_id, now)
	var amount: int = available if count == -1 else count
	if amount <= 0:
		return _failure("Нет доступных сундуков или ключей.")
	if amount > available:
		return _failure("Недостаточно ключей.")
	var random := _rng(rng)
	var items: Array = []
	var guaranteed: Array = []
	var target: int = int(pack["pity_rarity"])
	var threshold: int = int(pack["pity_threshold"])
	var misses: int = maxi(0, int(p["pity"].get(pack_id, 0)))
	for i in range(amount):
		# Roll on the advertised weighted table; at pity threshold the same table
		# is conditioned on a rarity at/above the guarantee. No hidden VIP luck.
		var due: bool = misses + 1 >= threshold
		var rarity: int = _rarity_roll(pack["weights"], random, target if due else 0)
		var item := generate_item(int(p["level"]), _rarity_one_hot(rarity), random, str(pack["name"]))
		item["pity_guaranteed"] = due
		_assign_owned_id(p, item)
		items.append(item)
		if due:
			guaranteed.append(str(item["id"]))
		misses = 0 if rarity >= target else misses + 1
		p["inventory"].append(item)
	if pack_id == "free":
		if int(p["last_free_chest"]) != day_index(now):
			p["free_chests_used"] = 0
		p["last_free_chest"] = day_index(now)
		p["free_chests_used"] = int(p["free_chests_used"]) + amount
	else:
		p["keys"][pack_id] = available - amount
	p["pity"][pack_id] = misses
	_credit(p, "total_packs", amount)
	_credit(p, "total_items", items.size())
	return _success({"items":items, "count":items.size(), "pack_id":pack_id, "pity":misses,
		"guaranteed":guaranteed, "remaining":available_pack_count(p, pack_id, now)})

static func grant_rewards(p: Dictionary, gold: int, xp: int, loot: Dictionary = {}, rng: RandomNumberGenerator = null) -> Dictionary:
	_ensure_actor(p)
	var random := _rng(rng)
	var benefits := vip_benefits(int(p["vip"]))
	var awarded_gold: int = maxi(0, roundi(float(clampi(gold, 0, MAX_BALANCE)) * (1.0 + float(benefits["gold_bonus"]))))
	var awarded_xp: int = maxi(0, roundi(float(clampi(xp, 0, MAX_BALANCE)) * (1.0 + float(benefits["xp_bonus"]))))
	awarded_gold = _credit(p, "gold", awarded_gold)
	awarded_xp = _credit(p, "xp", awarded_xp)
	_credit(p, "gold_earned", awarded_gold)
	_credit(p, "xp_earned", awarded_xp)
	var old_level: int = int(p["level"])
	var crystals: int = 0
	var keys: Dictionary = {}
	while int(p["level"]) < MAX_LEVEL and int(p["xp"]) >= xp_needed(int(p["level"])):
		p["xp"] = int(p["xp"]) - xp_needed(int(p["level"]))
		p["level"] = int(p["level"]) + 1
		var reached: int = int(p["level"])
		# Premium currency is deliberately scarce. Normal F2P loot/gear
		# progression stays unchanged; premium milestones are long-term goals.
		crystals += 3 + floori(float(reached) / 10.0)
		if reached % 10 == 0:
			keys["elite"] = int(keys.get("elite", 0)) + 1
		if reached % 25 == 0:
			keys["legendary"] = int(keys.get("legendary", 0)) + 1
	if int(p["level"]) >= MAX_LEVEL:
		p["xp"] = mini(int(p["xp"]), xp_needed(MAX_LEVEL))
	crystals = _credit(p, "crystals", crystals)
	for pack_id in keys:
		keys[pack_id] = _credit_key(p, pack_id, int(keys[pack_id]))
	var items: Array = []
	if not loot.is_empty():
		var chance: float = float(loot.get("chance", loot.get("loot_chance", 1.0)))
		if chance > 1.0:
			chance /= 100.0
		chance = clampf(chance, 0.0, 1.0)
		var source: String = str(loot.get("source", "Награда"))
		var level: int = int(loot.get("tier", loot.get("loot_tier", loot.get("level", int(p["level"])))))
		var weights: Array = loot.get("weights", loot.get("loot_weights", []))
		var rolls: int = clampi(int(loot.get("count", 1)), 1, 20)
		for i in range(rolls):
			if random.randf() < chance:
				var family: String = str(loot.get("set_family",loot.get("set_id","")))
				# An elite/heroic targeted stage may expose the original
				# Arcanum plus the two exclusive-weapon families. Select only
				# the actual member's listed family, preserving old fallback
				# and the existing, single set chance.
				var families: Variant = loot.get("set_families",[])
				var recipient_class: String = str(p.get("class_id",""))
				if recipient_class in ["berserker","archer"] and families is Array and families.has(recipient_class):
					family = recipient_class
				var set_chance: float = float(loot.get("set_chance",0.0))
				var item := generate_item(level, weights, random, source, str(loot.get("slot", "")), "", family, set_chance)
				var unique_name: String = str(loot.get("unique_item", ""))
				# A boss roll already has its rarity. 1% of its rare+ drops are
				# distinctive named gear; the rarity odds never change.
				if int(item["rarity"]) >= 2 and UNIQUE_BOSS_ITEMS.has(unique_name) and random.randf() < UNIQUE_BOSS_CHANCE:
					var unique_rule: Dictionary = UNIQUE_BOSS_ITEMS[unique_name]
					var dropped_set: String = str(item.get("set_id",""))
					var dropped_family: String = str(item.get("set_family",""))
					item = generate_item(level, _rarity_one_hot(int(item["rarity"])), random, source, str(unique_rule["slot"]))
					if not dropped_set.is_empty():
						item["set_id"] = dropped_set
						item["set_name"] = SET_DEFINITIONS[dropped_set]["name"]
						item["set_family"] = dropped_family
					item["name"] = unique_name
					item["unique"] = true
					var bonus: Dictionary = item["base_bonus"]
					var stat: String = str(unique_rule["stat"])
					var unique_growth: float = 1.0 + float(item["level"] - 1) * (0.015 if stat in FRACTION_STATS else 0.095)
					bonus[stat] = _rounded_stat(stat, float(bonus.get(stat, 0.0)) + float(AFFIX_BASE[stat]) * 2.5 * unique_growth)
					_recompute_item(item)
				_assign_owned_id(p, item)
				p["inventory"].append(item)
				items.append(item)
	_credit(p, "total_items", items.size())
	return _success({"gold":awarded_gold, "xp":awarded_xp, "crystals":crystals, "keys":keys,
		"items":items, "level_up":int(p["level"]) - old_level, "old_level":old_level, "level":int(p["level"])})

static func shop_gear_price(p: Dictionary) -> int:
	return 220 + 18 * clampi(int(p.get("level", 1)), 1, MAX_LEVEL)

static func shop_catalog(p: Dictionary = {}) -> Array:
	var entries: Array = []
	for slot in SLOTS:
		var label: String = slot_name(slot)
		if slot == "weapon":
			match str(p.get("class_id","warrior")):
				"berserker": label="Двуручный меч"
				"archer": label="Лук"
		entries.append({"id":slot, "slot":slot, "name":"Товар: " + label, "price":shop_gear_price(p),
			"currency":"gold", "weights":[0, 70, 27, 3, 0, 0]})
	return entries

static func buy_gear(p: Dictionary, slot: String, rng: RandomNumberGenerator = null) -> Dictionary:
	_ensure_actor(p)
	if slot not in SLOTS:
		return _failure("Неизвестный товар.")
	var price: int = shop_gear_price(p)
	if int(p["gold"]) < price:
		return _failure("Недостаточно золота.")
	p["gold"] = int(p["gold"]) - price
	var class_id: String = str(p["class_id"])
	var affinity: String = class_id if class_id in ["berserker","archer"] else "legacy_shop"
	var item := generate_item(int(p["level"]), [0, 70, 27, 3, 0, 0], rng, "Магазин", slot, affinity)
	_assign_owned_id(p, item)
	p["inventory"].append(item)
	_credit(p, "total_items", 1)
	return _success({"item":item, "items":[item], "cost":price, "gold":-price})
