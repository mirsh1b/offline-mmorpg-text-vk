extends RefCounted
## Pure, seeded combat. Actors and equipped items are input-only dictionaries.
## A single engine resolves player/NPC fights. Detailed event capture never uses RNG.

const Economy = preload("res://scripts/economy.gd")
const WeaponUpgradeVisual = preload("res://scripts/weapon_upgrade_visual.gd")
const STAT_KEYS = ["hp", "atk", "matk", "def", "speed", "crit", "crit_dmg", "dodge", "lifesteal"]
const MAX_ACTIONS: int = 72
const BERSERKER_RAGE_MAX: int = 3
const BERSERKER_PEN: float = 0.26
const BERSERKER_EXPOSURE: float = 0.18
const BERSERKER_SWEEP: float = 1.45
const BERSERKER_SPLASH: float = 0.65
const BERSERKER_BURST: float = 1.75
const BERSERKER_BURST_CRIT: float = 0.18
const CLASS_DATA = {
	"warrior": {
		"name": "Воин", "hp": 167.0, "atk": 30.0, "matk": 8.0, "def": 18.0, "speed": 98.0,
		"crit": 0.06, "crit_dmg": 1.65, "dodge": 0.035, "lifesteal": 0.025,
		"growth": [21.0, 4.6, 1.4, 2.3, 0.65],
		"skills": [
			{"name": "Щитовой удар", "type": "active", "description": "Доступно с третьей атаки, восстановление 3 хода: наносит 130% урона и с шансом 70% оглушает врага на один ход."},
			{"name": "Стальная стойка", "type": "active", "description": "Доступно с пятой атаки, восстановление 5 ходов: создаёт защитную стойку, на время уменьшающую входящий урон на 24%."},
			{"name": "Шипастый доспех", "type": "passive", "description": "Отражает 10% полученного от прямой атаки урона."},
		],
	},
	"assassin": {
		"name": "Убийца", "hp": 125.0, "atk": 30.0, "matk": 8.0, "def": 10.0, "speed": 121.0,
		"crit": 0.15, "crit_dmg": 1.85, "dodge": 0.12, "lifesteal": 0.025,
		"growth": [17.0, 5.0, 1.4, 1.6, 0.9],
		"skills": [
			{"name": "Скрытый клинок", "type": "active", "description": "Доступно с третьей атаки, восстановление 3 хода: наносит 120% урона и вызывает кровотечение в течение двух ходов врага."},
			{"name": "Шаг в тень", "type": "active", "description": "Доступно с пятой атаки, восстановление 5 ходов: повышает шанс уклонения на 18 п.п. до следующего хода."},
			{"name": "Хладнокровие", "type": "passive", "description": "На 12% больше прямого урона по врагам, у которых меньше 30% здоровья."},
		],
	},
	"mage": {
		"name": "Маг", "hp": 130.0, "atk": 10.0, "matk": 36.0, "def": 11.0, "speed": 103.0,
		"crit": 0.09, "crit_dmg": 1.70, "dodge": 0.06, "lifesteal": 0.02,
		"growth": [18.0, 1.6, 5.3, 1.7, 0.8],
		"skills": [
			{"name": "Огненная волна", "type": "active", "description": "Доступно с третьей атаки, восстановление 3 хода: наносит 150% магического урона, поджигает цель и усиливается против группы врагов."},
			{"name": "Чародейский щит", "type": "active", "description": "Доступно с пятой атаки, восстановление 5 ходов: создаёт щит на 20% максимального здоровья."},
			{"name": "Чародейское проникновение", "type": "passive", "description": "Магические атаки игнорируют 28% защиты противника."},
		],
	},
	"berserker": {
		"name": "Берсерк", "hp": 153.0, "atk": 38.0, "matk": 6.0, "def": 13.0, "speed": 98.0,
		"crit": 0.13, "crit_dmg": 1.80, "dodge": 0.045, "lifesteal": 0.025,
		"growth": [19.0, 5.4, 1.3, 1.85, 0.7],
		"skills": [
			{"name": "Рассекающий удар", "type": "active", "description": "С третьей атаки, восстановление 3 хода: 145% физического урона (+25% за каждого дополнительного живого врага в стае) и 65% по двум ближайшим доступным целям в переднем ряду. Не достаёт защищённый тыл."},
			{"name": "Кровавый натиск", "type": "active", "description": "С пятой атаки, восстановление 5 ходов: тратит 3 ярости, наносит 175% физического урона с +18 п.п. к шансу критического удара. До окончания следующего своего хода получает на 18% больше прямого урона."},
			{"name": "Ярость берсерка", "type": "passive", "description": "Двуручный меч игнорирует 26% защиты врага. Обычная атака и прямое попадание по собственному здоровью дают по 1 ярости (до 3); щита и защитной стойки нет."},
		],
	},
}
# stage numbers in the external API are 1-based. Loot tiers are item levels,
# weights are relative in common..mythic order. Stage metadata is freely mutable by callers.
const DUNGEONS = [
	{
		"id": 0, "name": "Лес гоблинов", "min_level": 1, "description": "В густом лесу разбойничьи отряды заняли старую сторожевую башню.",
		"stages": [
			{"name": "Лесная тропа", "enemy": "Гоблины-разведчики", "art_variant": "goblin", "class_id": "assassin", "group_size": 2, "min_level": 1, "level": 1, "hp_scale": 0.63, "attack_scale": 0.63, "gold": 42, "xp": 48, "loot_tier": 1, "loot_chance": 0.78, "loot_weights": [78, 18, 3.8, 0.19, 0.009, 0.001]},
			{"name": "Лесная засада", "enemy": "Гоблин-лучник", "art_variant": "goblin_archer", "class_id": "assassin", "group_size": 1, "min_level": 1, "level": 1, "hp_scale": 0.75, "attack_scale": 0.76, "gold": 52, "xp": 62, "loot_tier": 1, "loot_chance": 0.80, "loot_weights": [73, 22, 4.75, 0.24, 0.009, 0.001]},
			{"name": "Круг шамана", "enemy": "Гоблин-шаман", "art_variant": "goblin_shaman", "class_id": "mage", "group_size": 1, "min_level": 2, "level": 2, "hp_scale": 1.00, "attack_scale": 0.96, "gold": 65, "xp": 87, "loot_tier": 2, "loot_chance": 0.88, "loot_weights": [69, 24, 6.6, 0.38, 0.019, 0.001]},
			{"name": "Сторожевая башня", "enemy": "Вождь Кривоклык", "art_variant": "goblin_boss", "class_id": "warrior", "boss": true, "group_size": 1, "min_level": 3, "level": 3, "hp_scale": 1.76, "attack_scale": 1.25, "gold": 105, "xp": 121, "loot_tier": 3, "loot_chance": 1.0, "loot_weights": [35, 45, 18.9, 1.05, 0.049, 0.001], "unique_item": "Печать Кривоклыка"},
		],
	},
	{
		"id": 1, "name": "Заброшенные шахты", "min_level": 4, "description": "В заброшенных штольнях проснулись каменные стражи и проклятые шахтёры.",
		"stages": [
			{"name": "Покинутая штольня", "enemy": "Рой пещерных крыс", "art_variant": "mine_rat", "class_id": "assassin", "group_size": 3, "min_level": 4, "level": 4, "hp_scale": 1.02, "attack_scale": 0.90, "gold": 88, "xp": 109, "loot_tier": 4, "loot_chance": 0.80, "loot_weights": [66, 25, 8.5, 0.46, 0.039, 0.001]},
			{"name": "Старые вагонетки", "enemy": "Проклятый шахтёр", "art_variant": "miner", "class_id": "warrior", "group_size": 1, "min_level": 4, "level": 5, "hp_scale": 1.16, "attack_scale": 1.06, "gold": 104, "xp": 132, "loot_tier": 5, "loot_chance": 0.84, "loot_weights": [60, 28, 11.2, 0.75, 0.049, 0.001]},
			{"name": "Зал кристаллов", "enemy": "Кристальный голем", "art_variant": "golem", "class_id": "warrior", "group_size": 1, "min_level": 5, "level": 6, "hp_scale": 1.24, "attack_scale": 1.09, "gold": 127, "xp": 163, "loot_tier": 6, "loot_chance": 0.90, "loot_weights": [55, 31, 13.2, 0.75, 0.049, 0.001]},
			{"name": "Затопленный трон", "enemy": "Гранитный Исполин", "art_variant": "mine_boss", "class_id": "warrior", "boss": true, "group_size": 1, "min_level": 6, "level": 7, "hp_scale": 1.65, "attack_scale": 1.22, "gold": 185, "xp": 210, "loot_tier": 7, "loot_chance": 1.0, "loot_weights": [30, 42, 25, 2.7, 0.295, 0.005], "unique_item": "Сердце гранита"},
		],
	},
	{
		"id": 2, "name": "Склеп мёртвых", "min_level": 8, "description": "Ночной колокол разбудил легион мёртвых, а древний лич ждёт в глубине.",
		"stages": [
			{"name": "Кладбище", "enemy": "Скелеты-стражники", "art_variant": "skeleton", "class_id": "warrior", "group_size": 3, "min_level": 8, "level": 8, "hp_scale": 1.15, "attack_scale": 1.00, "gold": 148, "xp": 164, "loot_tier": 8, "loot_chance": 0.83, "loot_weights": [55, 33, 11.0, 0.95, 0.049, 0.001]},
			{"name": "Коридор костей", "enemy": "Голодный упырь", "art_variant": "ghoul", "class_id": "assassin", "group_size": 1, "min_level": 9, "level": 9, "hp_scale": 1.25, "attack_scale": 1.12, "gold": 165, "xp": 190, "loot_tier": 9, "loot_chance": 0.87, "loot_weights": [51, 35, 12.9, 1.04, 0.059, 0.001]},
			{"name": "Ритуальный зал", "enemy": "Некромант Мглы", "art_variant": "necromancer", "class_id": "mage", "group_size": 1, "min_level": 10, "level": 11, "hp_scale": 1.20, "attack_scale": 1.16, "gold": 192, "xp": 226, "loot_tier": 11, "loot_chance": 0.92, "loot_weights": [46, 36, 16.6, 1.32, 0.078, 0.002]},
			{"name": "Гробница", "enemy": "Лич Безмолвный", "art_variant": "lich", "class_id": "mage", "boss": true, "group_size": 1, "min_level": 11, "level": 12, "hp_scale": 1.85, "attack_scale": 1.31, "gold": 273, "xp": 298, "loot_tier": 12, "loot_chance": 1.0, "loot_weights": [23, 39, 33, 4.6, 0.39, 0.01], "unique_item": "Филактерия Безмолвия"},
		],
	},
	{
		"id": 3, "name": "Вулканическая крепость", "min_level": 13, "description": "Магма разливается по бастионам огненных рыцарей. Сожжённый король не намерен уступать свой трон.",
		"stages": [
			{"name": "Пепельная долина", "enemy": "Стая огненных бесов", "art_variant": "fire_imp", "class_id": "mage", "group_size": 3, "min_level": 13, "level": 13, "hp_scale": 1.22, "attack_scale": 1.09, "gold": 228, "xp": 258, "loot_tier": 13, "loot_chance": 0.86, "loot_weights": [43, 37, 18, 1.88, 0.118, 0.002]},
			{"name": "Магмовые ворота", "enemy": "Пламенный гончий", "art_variant": "fire_hound", "class_id": "assassin", "group_size": 1, "min_level": 14, "level": 14, "hp_scale": 1.32, "attack_scale": 1.16, "gold": 255, "xp": 286, "loot_tier": 14, "loot_chance": 0.90, "loot_weights": [39, 37, 21.8, 2.05, 0.147, 0.003]},
			{"name": "Бастион", "enemy": "Страж обсидиана", "art_variant": "sentinel", "class_id": "warrior", "group_size": 1, "min_level": 15, "level": 16, "hp_scale": 1.32, "attack_scale": 1.16, "gold": 281, "xp": 327, "loot_tier": 16, "loot_chance": 0.94, "loot_weights": [36, 39, 22.7, 2.14, 0.157, 0.003]},
			{"name": "Огненный престол", "enemy": "Сожжённый Король", "art_variant": "fire_boss", "class_id": "warrior", "boss": true, "group_size": 1, "min_level": 16, "level": 18, "hp_scale": 1.90, "attack_scale": 1.37, "gold": 395, "xp": 430, "loot_tier": 18, "loot_chance": 1.0, "loot_weights": [18, 35, 38, 8, 0.98, 0.02], "unique_item": "Корона пепла"},
		],
	},
	{
		"id": 4, "name": "Логово древнего дракона", "min_level": 19, "description": "За разломом времени скрывается древнее логово, где чешуя дракона тверже стали.",
		"stages": [
			{"name": "Разлом", "enemy": "Стая молодых драконов", "art_variant": "drake", "class_id": "assassin", "group_size": 3, "min_level": 19, "level": 19, "hp_scale": 1.28, "attack_scale": 1.11, "gold": 345, "xp": 388, "loot_tier": 19, "loot_chance": 0.89, "loot_weights": [34, 40, 23.5, 2.35, 0.146, 0.004]},
			{"name": "Зал клятвы", "enemy": "Драконий страж", "art_variant": "dragon_guard", "class_id": "warrior", "group_size": 1, "min_level": 20, "level": 21, "hp_scale": 1.37, "attack_scale": 1.18, "gold": 382, "xp": 452, "loot_tier": 21, "loot_chance": 0.92, "loot_weights": [31, 41, 25.2, 2.63, 0.165, 0.005]},
			{"name": "Печать стихий", "enemy": "Алый архимаг", "art_variant": "dragon_mage", "class_id": "mage", "group_size": 1, "min_level": 22, "level": 23, "hp_scale": 1.42, "attack_scale": 1.28, "gold": 432, "xp": 510, "loot_tier": 23, "loot_chance": 0.96, "loot_weights": [28, 42, 26.8, 3, 0.19, 0.01]},
			{"name": "Драконье сердце", "enemy": "Азартес, Древний дракон", "art_variant": "dragon_boss", "class_id": "mage", "boss": true, "group_size": 1, "min_level": 23, "level": 26, "hp_scale": 2.45, "attack_scale": 1.45, "gold": 620, "xp": 690, "loot_tier": 26, "loot_chance": 1.0, "loot_weights": [12, 30, 43, 12, 2.95, 0.05], "unique_item": "Сердце Азартеса"},
		],
	},
]

# Fixed end-game encounters, never dynamically leveled to a player. The mode gate
# requires actual completed maps and a minimum character level.
const TRAIT_NAMES={
	"bulwark":"Оплот: начинает со щитом на 22% максимального здоровья (три хода).",
	"fury":"Ярость: ниже половины здоровья наносит на 25% больше урона.",
	"thorns":"Шипы: отражает дополнительные 8% прямого полученного урона.",
	"withering":"Проклятие: каждая четвёртая атака при попадании вдвое ослабляет исцеление цели на два её хода.",
	"phase":"Вторая фаза: один раз ниже половины здоровья создаёт щит на 16% максимального HP.",
	"stone_skin":"Каменная кожа: снижает на 35% часть сильного попадания сверх 15% максимального HP.",
	"cinder":"Угли: каждая вторая атака при попадании поджигает цель на два хода.",
	"precision":"Меткость: вдвое снижает эффективный шанс уклонения цели.",
	"tenacity":"Несгибаемый: шанс оглушения от щитового удара снижен с 70% до 35%.",
}
const ENDGAME = {
	"elite":{
		"label":"Элита","min_level":30,
		"dungeon_names":["Лес изгнанников","Глубинный рудник","Некрополь тумана","Сердце вулкана","Драконий разлом"],
		"levels":[[30,31,32,34],[38,39,41,43],[46,47,49,51],[54,55,57,59],[62,64,67,70]],
		"stage_names":[["Тропа изгнанников","Логово ловчих","Круг крови","Трон Чёрноклыка"],["Нижние штольни","Проклятый подъёмник","Каменная кузня","Сердце руды"],["Врата катакомб","Склеп голода","Алтарь теней","Престол Владыки"],["Обсидиановая тропа","Огненная резня","Печь титанов","Корона Магмы"],["Разлом крыльев","Чёрная клятва","Печать Разлома","Сердце Бури"]],
		"enemy_names":[["Изгнанные гоблины","Чёрный охотник","Шаман крови","Чёрноклык, Вождь изгнанников"],["Кристальные паразиты","Молотобоец рудника","Голем глубин","Залдор, Сердце руды"],["Костяной легион","Упырь Вечной Ночи","Жрец могил","Тарвак, Владыка мёртвых"],["Пепельные бесы","Обсидиановый гончий","Страж кузни","Вулканор, Король магмы"],["Драконы разлома","Чешуйчатый полководец","Архимаг Углей","Наргас, Сердце Бури"]],
		"traits":[[["fury"],["precision"],["withering"],["fury","phase"]],[["thorns"],["bulwark"],["stone_skin"],["stone_skin","tenacity"]],[["thorns"],["withering"],["cinder"],["withering","phase"]],[["cinder"],["fury","precision"],["bulwark"],["cinder","fury"]],[["precision","fury"],["stone_skin"],["withering","cinder"],["phase","tenacity","fury"]]],
		"hp_base":1.45,"atk_base":1.22,"boss_hp":3.10,"boss_atk":1.60,
		"gold_mult":1.0,"xp_mult":1.0,"set_chance":0.08,"boss_set_chance":0.15,
		"weights":[16,36,43,4.8,0.195,0.005],"boss_weights":[6,26,54,12,1.95,0.05],
	},
	"heroic":{
		"label":"Героический","min_level":75,
		"dungeon_names":["Чёрный лес","Шахты расколотого мира","Склеп бессмертия","Пылающий предел","Цитадель Азартеса"],
		"levels":[[75,76,78,79],[80,81,82,84],[85,86,87,89],[90,91,92,94],[95,96,98,100]],
		"stage_names":[["Мёртвая чаща","Охота призраков","Ритуал Кровавой Луны","Престол Ночи"],["Разлом глубин","Осколки памяти","Проклятая кузня","Ядро мира"],["Переход бессмертных","Зал чёрных костей","Проклятье вечности","Престол Лича"],["Пепел миров","Мост над бездной","Последняя кузня","Пылающий трон"],["Врата Азартеса","Стражи начала","Сумерки стихий","Последний рубеж"]],
		"enemy_names":[["Стая ночных хищников","Призрачный охотник","Ведьма Кровавой Луны","Крагар, Престол Ночи"],["Разломные твари","Проклятый страж","Гранитный фантом","Поглотитель миров"],["Бессмертные скелеты","Пожиратель душ","Лич-пророк","Владыка вечности"],["Бесы конца света","Гончий Предела","Титан последней кузни","Король пылающего трона"],["Драконы начала","Паладин Азартеса","Маг стихий","Азартес, Последнее пламя"]],
		"traits":[[["fury","precision"],["precision","thorns"],["withering","phase"],["fury","phase","precision"]],[["thorns","fury"],["bulwark","thorns"],["stone_skin","bulwark"],["stone_skin","phase","tenacity"]],[["thorns","withering"],["withering","precision"],["withering","cinder"],["withering","phase","tenacity"]],[["cinder","precision"],["cinder","fury"],["bulwark","stone_skin"],["cinder","fury","phase"]],[["fury","precision","cinder"],["stone_skin","bulwark"],["withering","cinder","precision"],["phase","fury","tenacity","precision"]]],
		"hp_base":1.80,"atk_base":1.37,"boss_hp":3.60,"boss_atk":1.78,
		"gold_mult":1.35,"xp_mult":1.28,"set_chance":0.12,"boss_set_chance":0.18,
		"weights":[4,26,53,15.9,1.05,0.05],"boss_weights":[0,12,58,25,4.9,0.1],
	},
}
static var _endgame_cache: Dictionary={}

static func progress_key(difficulty: String, dungeon_id: int)->String:
	return str(dungeon_id) if difficulty=="normal" else "%s_%d" % [difficulty,dungeon_id]

static func mode_restriction(actor: Dictionary,difficulty: String)->String:
	if difficulty=="normal":return ""
	if not ENDGAME.has(difficulty):return "Неизвестный режим сложности."
	var minimum: int=int(ENDGAME[difficulty]["min_level"])
	if int(actor.get("level",1))<minimum:return "Требуется %d уровень." % minimum
	if difficulty=="heroic" and not mode_unlocked(actor,"elite"):
		return "Сначала откройте элитный режим."
	var required_mode: String="normal" if difficulty=="elite" else "elite"
	var progress: Dictionary=actor.get("progress",{})
	for id in range(DUNGEONS.size()):
		if int(progress.get(progress_key(required_mode,id),0))<DUNGEONS[id]["stages"].size():
			return "Пройдите все пять %s подземелий." % ("обычных" if required_mode=="normal" else "элитных")
	return ""

static func mode_unlocked(actor: Dictionary,difficulty: String)->bool:
	return mode_restriction(actor,difficulty).is_empty()

static func available_difficulties(actor: Dictionary)->Array:
	var result: Array=["normal"]
	for mode in ["elite","heroic"]:
		if mode_unlocked(actor,mode):result.append(mode)
	return result

static func trait_description(traits: Array)->String:
	var lines: PackedStringArray=[]
	for tag in traits:
		if TRAIT_NAMES.has(tag):lines.append(str(TRAIT_NAMES[tag]))
	return " • ".join(lines)

static func _catalog(difficulty: String)->Array:
	if difficulty=="normal":return DUNGEONS
	if not ENDGAME.has(difficulty):return []
	if _endgame_cache.has(difficulty):return _endgame_cache[difficulty]
	var config: Dictionary=ENDGAME[difficulty]
	var result: Array=[]
	for id in range(DUNGEONS.size()):
		var d: Dictionary=DUNGEONS[id].duplicate(true)
		d["name"]=str(config["dungeon_names"][id])
		d["difficulty"]=difficulty
		d["min_level"]=int(config["levels"][id][0])
		d["description"]="%s: новые постоянные механики противников и редкие предметы комплектов. Сложность фиксирована, а не подстроена под героя." % config["label"]
		for i in range(d["stages"].size()):
			var stage: Dictionary=d["stages"][i]
			var boss: bool=bool(stage.get("boss",false))
			var minimum: int=int(config["levels"][id][i])
			var level: int=mini(100,minimum+((2+id%2) if boss else i/2))
			stage["name"]=str(config["stage_names"][id][i])
			stage["enemy"]=str(config["enemy_names"][id][i])
			stage["difficulty"]=difficulty
			stage["min_level"]=minimum
			stage["level"]=level
			stage["traits"]=config["traits"][id][i].duplicate()
			stage["trait_description"]=trait_description(stage["traits"])
			stage["source"]="%s · %s" % [config["label"],d["name"]]
			# End-game foes are fixed stronger encounters. Traits are real combat
			# mechanics, and gear/level choice determines whether the player beats them.
			stage["hp_scale"]=float(config["boss_hp"])+0.10*id if boss else float(config["hp_base"])+0.09*i+0.07*id
			stage["attack_scale"]=float(config["boss_atk"])+0.035*id if boss else float(config["atk_base"])+0.07*i+0.025*id
			if int(stage.get("group_size",1))>1:
				stage["group_size"]=mini(5,int(stage["group_size"])+(1 if difficulty=="elite" else 2))
				stage["hp_scale"]=float(stage["hp_scale"])*1.12
			var boss_mult: float=1.65 if boss else 1.0
			stage["gold"]=roundi((170.0+float(minimum)*23.0+float(i)*90.0)*float(config["gold_mult"])*boss_mult)
			stage["xp"]=roundi((260.0+float(minimum)*43.0+float(i)*180.0)*float(config["xp_mult"])*boss_mult)
			stage["loot_tier"]=level
			stage["loot_chance"]=1.0 if boss else 0.92
			stage["loot_weights"]=(config["boss_weights"] if boss else config["weights"]).duplicate()
			stage["set_chance"]=float(config["boss_set_chance"] if boss else config["set_chance"])
			# Old classes retain their original fixed farm targets. Berserkers
			# can target their own set on stage three; callers choose the family
			# per actual reward recipient (including party/NPC rewards).
			stage["set_family"]=["vanguard","shadow","arcanum",difficulty][i]
			stage["set_description"]="Комплект: %s" % ["Авангард","Тень","Арканум / Клятва сокрушителя (Берсерк)","любой из четырёх"][i]
			if i==2:stage["set_families"]=["arcanum","berserker"]
			if boss:stage["unique_item"]="Печать: "+str(stage["enemy"])
		result.append(d)
	_endgame_cache[difficulty]=result
	return result

static func _class_id(value: Variant) -> String:
	var candidate: String = str(value).to_lower()
	return candidate if CLASS_DATA.has(candidate) else "warrior"

static func class_name_ru(class_id: String) -> String:
	return str(CLASS_DATA[_class_id(class_id)]["name"])

static func skills(class_id: String) -> Array:
	return CLASS_DATA[_class_id(class_id)]["skills"].duplicate(true)

static func base_stats(class_id: String, level: int) -> Dictionary:
	var source: Dictionary = CLASS_DATA[_class_id(class_id)]
	var result: Dictionary = {}
	var growth: Array = source["growth"]
	var growth_factor: float = pow(float(clampi(level, 1, 100) - 1), 1.10)
	for i in range(STAT_KEYS.size()):
		var key: String = STAT_KEYS[i]
		result[key] = float(source[key])
		if i < 4:
			result[key] = float(result[key]) + float(growth[i]) * growth_factor
		elif i == 4:
			result[key] = float(result[key]) + float(growth[4]) * float(clampi(level, 1, 100) - 1)
	return result

static func stats(actor: Dictionary) -> Dictionary:
	var out: Dictionary = base_stats(str(actor.get("class_id", "warrior")), int(actor.get("level", 1)))
	var overrides: Variant = actor.get("base_stats", {})
	if overrides is Dictionary:
		for key in STAT_KEYS:
			if overrides.has(key):
				out[key] = float(overrides[key])
	var equipment: Variant = actor.get("equipment", actor.get("equipped", {}))
	if equipment is Dictionary:
		for slot in equipment.values():
			if not slot is Dictionary:
				continue
			var item_stats: Variant = slot.get("stats", {})
			if not item_stats is Dictionary:
				continue
			for key in STAT_KEYS:
				out[key] = float(out[key]) + float(item_stats.get(key, 0.0))
	# Matching equipped sets grant the same actual bonuses for player and NPC.
	var set_bonus: Dictionary=Economy.set_bonuses(actor)
	for key in STAT_KEYS:
		out[key]=float(out[key])+float(set_bonus.get(key,0.0))
	# Equipment enhancement is already included by the economy layer in Item.stats.
	out["hp"] = maxi(1, roundi(float(out["hp"])))
	out["atk"] = maxf(1.0, float(out["atk"]))
	out["matk"] = maxf(1.0, float(out["matk"]))
	out["def"] = maxf(0.0, float(out["def"]))
	out["speed"] = clampf(float(out["speed"]), 30.0, 320.0)
	out["crit"] = clampf(float(out["crit"]), 0.0, 0.65)
	out["crit_dmg"] = clampf(float(out["crit_dmg"]), 1.25, 3.5)
	out["dodge"] = clampf(float(out["dodge"]), 0.0, 0.50)
	out["lifesteal"] = clampf(float(out["lifesteal"]), 0.0, 0.45)
	return out

static func power(actor: Dictionary) -> int:
	return _power_from_stats(actor,stats(actor))

static func _power_from_stats(actor:Dictionary,st:Dictionary)->int:
	var cls: String = _class_id(actor.get("class_id", "warrior"))
	var attack: float = float(st["matk"] if cls == "mage" else st["atk"])
	var level: int = maxi(1, int(actor.get("level", 1)))
	var expected_dps: float = attack * (float(st["speed"]) / 100.0) * (1.0 + float(st["crit"]) * (float(st["crit_dmg"]) - 1.0))
	var effective_hp: float = float(st["hp"]) * (1.0 + float(st["def"]) * 1.7 / (110.0 + float(level) * 7.0)) / (1.0 - float(st["dodge"]) * 0.75)
	var sustain: float = 1.0 + float(st["lifesteal"]) * 0.85
	# Approximate extra encounter mechanics in the displayed power, without
	# substituting power for the actual deterministic combat outcome.
	var tags: Array=actor.get("traits",[])
	if "bulwark" in tags:effective_hp*=1.15
	if "phase" in tags:effective_hp*=1.12
	if "stone_skin" in tags:effective_hp*=1.06
	if "tenacity" in tags:effective_hp*=1.03
	if "fury" in tags:expected_dps*=1.11
	if "precision" in tags:expected_dps*=1.05
	if "cinder" in tags:expected_dps*=1.08
	if "thorns" in tags:expected_dps*=1.06
	if "withering" in tags:sustain*=1.03
	return maxi(1, roundi(sqrt(expected_dps * effective_hp) * 10.0 * sustain))

static func dungeons(difficulty: String = "normal") -> Array:
	return _catalog(difficulty).duplicate(true)

static func stage_info(dungeon_id: int, stage: int, difficulty: String = "normal") -> Dictionary:
	var catalog: Array=_catalog(difficulty)
	if dungeon_id<0 or dungeon_id>=catalog.size():return {}
	var stages: Array=catalog[dungeon_id]["stages"]
	if stage<1 or stage>stages.size():return {}
	var result: Dictionary=stages[stage-1].duplicate(true)
	result["difficulty"]=difficulty
	result["source"]=str(result.get("source",catalog[dungeon_id]["name"]))
	return result

static func enemy(dungeon_id: int, stage: int, difficulty: String = "normal") -> Dictionary:
	var data: Dictionary=stage_info(dungeon_id,stage,difficulty)
	if data.is_empty():return {}
	var prefix: String="dungeon" if difficulty=="normal" else difficulty
	var actor: Dictionary=_make_enemy("%s_%d_%d" % [prefix,dungeon_id,stage],data)
	actor["dungeon_id"]=dungeon_id
	actor["stage"]=stage
	actor["difficulty"]=difficulty
	return actor

static func tower_enemy(floor: int) -> Dictionary:
	floor = clampi(floor, 1, 100)
	var classes: Array = ["warrior", "assassin", "mage"]
	var cls: String = classes[(floor - 1) % classes.size()]
	var elite: bool = floor % 5 == 0
	var level: int = maxi(1, ceili(float(floor) * 0.8))
	var data: Dictionary = {
		"enemy": ("Судья башни — %d" if elite else "Страж испытания — %d") % floor,
		"class_id": cls, "level": level, "art_variant": "tower_guard", "boss": elite,
		"hp_scale": 1.22 if elite else 0.82 + minf(float(floor) * 0.013, 0.7),
		"attack_scale": 1.10 if elite else 0.80 + minf(float(floor) * 0.012, 0.6),
		"group_size": 1,
	}
	var actor: Dictionary = _make_enemy("tower_%d" % floor, data)
	actor["floor"] = floor
	return actor

static func tower_reward(floor: int) -> Dictionary:
	floor = clampi(floor, 1, 100)
	var elite: bool = floor % 5 == 0
	return {
		"gold": 35 + floor * 17 + (floor * 8 if elite else 0),
		"xp": 40 + floor * 13 + (floor * 6 if elite else 0),
		"loot_tier": maxi(1, ceili(float(floor) * 0.8)),
		"loot_chance": 1.0 if elite else 0.7,
		"loot_weights": [35, 40, 22, 2.85, 0.145, 0.005] if elite else [65, 27, 7.5, 0.45, 0.049, 0.001],
	}

static func world_boss(level: int = 12) -> Dictionary:
	level = clampi(level, 1, 100)
	return _make_enemy("world_boss", {
		"enemy": "Крагнор, Древний дракон", "class_id": "mage", "level": level,
		"art_variant": "world_boss", "boss": true, "hp_scale": 3.3, "attack_scale": 1.04, "group_size": 1,
	})

static func _make_enemy(actor_id: String, data: Dictionary) -> Dictionary:
	var level: int = int(data.get("level", 1))
	var cls: String = _class_id(data.get("class_id", "warrior"))
	var elite: bool = bool(data.get("boss", false))
	var st: Dictionary = base_stats(cls, level)
	st["hp"] = float(st["hp"]) * float(data.get("hp_scale", 1.0))
	st["atk"] = float(st["atk"]) * float(data.get("attack_scale", 1.0))
	st["matk"] = float(st["matk"]) * float(data.get("attack_scale", 1.0))
	st["def"] = float(st["def"]) * (1.12 if elite else 0.83)
	st["speed"] = float(st["speed"]) * (0.90 if elite else 0.93)
	st["crit"] = float(st["crit"]) * (0.9 if elite else 0.7)
	st["dodge"] = float(st["dodge"]) * 0.7
	st["lifesteal"] = float(st["lifesteal"]) * 0.5
	return {
		"id": actor_id, "nick": str(data.get("enemy", "Чудовище")), "class_id": cls, "level": level,
		"avatar": 0, "equipment": {}, "base_stats": st, "boss": elite, "is_enemy": true,
		"art_variant": str(data.get("art_variant", "goblin")), "group_size": maxi(1, int(data.get("group_size", 1))),
		"traits":data.get("traits",[]).duplicate(),"difficulty":str(data.get("difficulty","normal")),
	}

static func _summary(actor: Dictionary, st: Dictionary, include_visuals: bool=true) -> Dictionary:
	var nick: String = str(actor.get("nick", actor.get("name", "Неизвестный")))
	return {
		"id": actor.get("id", ""), "nick": nick, "name": nick, "class_id": _class_id(actor.get("class_id", "warrior")),
		"level": maxi(1, int(actor.get("level", 1))), "avatar": int(actor.get("avatar", 0)),
		"art_variant": str(actor.get("art_variant", "")), "is_enemy": bool(actor.get("is_enemy", false)),
		"boss": bool(actor.get("boss", false)), "group_size": maxi(1, int(actor.get("group_size", 1))),
		"traits":actor.get("traits",[]).duplicate(),"difficulty":str(actor.get("difficulty","normal")),
		"combat_formation":str(actor.get("combat_formation","auto")) if str(actor.get("combat_formation","auto")) in ["auto","front","back"] else "auto",
		"cosmetic_visuals":Economy.cosmetic_visuals(actor) if include_visuals else {},
		"weapon_upgrade":WeaponUpgradeVisual.level(actor),
		"gear_score":Economy.gear_score(actor),"power":_power_from_stats(actor,st),"gear_visual_tier":Economy.gear_visual_tier(actor),
		"stats": st.duplicate(true),
	}

static func _state(actor: Dictionary, st: Dictionary, initiative: float, include_visuals: bool=true) -> Dictionary:
	var result: Dictionary = {
		"summary": _summary(actor, st, include_visuals), "stats": st, "hp": int(st["hp"]), "max_hp": int(st["hp"]),
		"next_time": initiative, "actions": 0, "next_primary":3, "next_utility":5, "side":0,
		"shield": roundi(float(st["hp"])*0.22) if "bulwark" in actor.get("traits",[]) else 0,
		"shield_turns": 3 if "bulwark" in actor.get("traits",[]) else 0, "bleed_turns": 0,"phase_used":false,"wither_turns":0,
		"bleed_damage": 0, "bleed_source":-1, "burn_turns": 0, "burn_damage": 0, "burn_source":-1, "stun_turns": 0, "guard_turns": 0,
		"shadow_turns":0,"damage_done":0,"healing_done":0,
		"damage_taken":0,"shield_absorbed":0,"shield_damage":0,
		"shield_granted":roundi(float(st["hp"])*0.22) if "bulwark" in actor.get("traits",[]) else 0,
		"armor_prevented":0,"overkill":0,"lifesteal_healed":0,"heals":0,
		"attacks":0,"hits":0,"misses":0,"dodges":0,"crits":0,"crit_damage":0,
		"cc_applied":0,"cc_turns":0,"cc_received":0,"bleeds":0,"burns":0,"withers":0,"stun_source":-1,
		"turns_taken":0,"turns_skipped":0,"kills":0,"deaths":0,"formation_row":0,"formation_col":0,
	}
	if result["summary"]["class_id"]=="berserker":
		result.merge({"rage":0,"rage_gained":0,"rage_spent":0,"exposed_turns":0,"cleave_hits":0,"cleave_damage":0},true)
	return result

static func _is_berserker(fighter:Dictionary)->bool:
	return str(fighter["summary"]["class_id"])=="berserker"

static func _gain_rage(fighter:Dictionary)->void:
	if not _is_berserker(fighter) or int(fighter["hp"])<=0:return
	var previous:int=int(fighter.get("rage",0))
	fighter["rage"]=mini(BERSERKER_RAGE_MAX,previous+1)
	fighter["rage_gained"]=int(fighter.get("rage_gained",0))+int(fighter["rage"])-previous

static func _rage_view(fighter:Dictionary,row:Dictionary)->void:
	# Extra state is intentionally class-only: old v4 sessions and compact
	# rows for the original three classes keep their exact previous schema.
	if _is_berserker(fighter):
		row["rage"]=int(fighter.get("rage",0))
		row["rage_max"]=BERSERKER_RAGE_MAX
		row["exposed"]=int(fighter.get("exposed_turns",0))>0

static func _alive_count(fighter: Dictionary) -> int:
	if int(fighter["hp"]) <= 0:
		return 0
	var group_size: int = int(fighter["summary"]["group_size"])
	return clampi(ceili(float(fighter["hp"]) * group_size / maxf(1.0, float(fighter["max_hp"]))), 1, group_size)

static func _trait(fighter: Dictionary,name: String)->bool:
	return name in fighter["summary"].get("traits",[])

static func _effects(fighter: Dictionary) -> Array:
	var result: Array = []
	if int(fighter["shield"]) > 0:
		result.append("Щит")
	if int(fighter["guard_turns"]) > 0:
		result.append("Стальная стойка")
	if int(fighter["shadow_turns"]) > 0:
		result.append("Тень")
	if int(fighter["bleed_turns"]) > 0:
		result.append("Кровотечение")
	if int(fighter["burn_turns"]) > 0:
		result.append("Горение")
	if int(fighter["stun_turns"]) > 0:
		result.append("Оглушение")
	if int(fighter.get("wither_turns",0))>0:result.append("Ослабление")
	if _trait(fighter,"fury") and int(fighter["hp"])>0 and float(fighter["hp"])<float(fighter["max_hp"])*0.50:result.append("Ярость")
	if _trait(fighter,"stone_skin"):result.append("Каменная кожа")
	if _is_berserker(fighter) and int(fighter["hp"])>0:
		if int(fighter.get("rage",0))>0:result.append("Ярость %d/%d" % [fighter["rage"],BERSERKER_RAGE_MAX])
		if int(fighter.get("exposed_turns",0))>0:result.append("Уязвимость")
	return result

# Unit indices are stable throughout a battle. Events carry exact snapshots, allowing
# playback of any team size without rerunning the engine or inventing animations' outcomes.
static func _unit_row(fighter: Dictionary, index: int, include_stats: bool = false) -> Dictionary:
	var summary: Dictionary=fighter["summary"]
	var row: Dictionary={
		"index":index,"side":int(fighter.get("side",0)),"formation_row":int(fighter.get("formation_row",0)),"formation_col":int(fighter.get("formation_col",0)), "id":summary.get("id",""),"nick":summary["nick"],"name":summary["nick"],
		"class_id":summary["class_id"],"level":summary["level"],"avatar":summary["avatar"],"art_variant":summary["art_variant"],
		"boss":summary["boss"],"is_enemy":summary["is_enemy"],"group_size":summary["group_size"],
		"traits":summary.get("traits",[]),"difficulty":summary.get("difficulty","normal"),
		"cosmetic_visuals":summary.get("cosmetic_visuals",{}),"weapon_upgrade":int(summary.get("weapon_upgrade",0)),"gear_score":int(summary.get("gear_score",0)),"power":int(summary.get("power",0)),"gear_visual_tier":int(summary.get("gear_visual_tier",0)),
		"hp":int(fighter["hp"]),"max_hp":int(fighter["max_hp"]),"shield":int(fighter["shield"]),
		"effects":_effects(fighter),"alive":int(fighter["hp"])>0,"alive_count":_alive_count(fighter),
	}
	_rage_view(fighter,row)
	if include_stats:
		row["stats"]=summary["stats"].duplicate(true)
		row["report"]=_fighter_report(fighter,index,-1)
	return row

static func _unit_rows(ctx: Dictionary, include_stats: bool = false) -> Array:
	var result: Array=[]
	var fighters: Array=ctx["fighters"]
	for i in range(fighters.size()):
		result.append(_unit_row(fighters[i],i,include_stats))
	return result

# Static names, gear/cosmetics and visual identity are transmitted once in
# initial_units. A massive replay transmits only exact mutable row values.
static func _compact_row(fighter:Dictionary,index:int)->Dictionary:
	var row:Dictionary={"index":index,"side":int(fighter["side"]),"hp":int(fighter["hp"]),"max_hp":int(fighter["max_hp"]),
		"shield":int(fighter["shield"]),"effects":_effects(fighter),"alive":int(fighter["hp"])>0,
		"alive_count":_alive_count(fighter),"formation_row":int(fighter["formation_row"]),"formation_col":int(fighter["formation_col"])}
	_rage_view(fighter,row)
	return row

static func _side_stats(ctx: Dictionary, side: int) -> Dictionary:
	var result: Dictionary={"hp":0,"max_hp":0,"shield":0,"alive_count":0,"alive_units":0,"unit_count":0,"damage":0,"healing":0,"effects":[]}
	for a in ctx["fighters"]:
		if int(a.get("side",0))!=side:continue
		result["unit_count"]+=1
		result["hp"]+=int(a["hp"])
		result["max_hp"]+=int(a["max_hp"])
		result["shield"]+=int(a["shield"])
		result["alive_count"]+=_alive_count(a)
		result["alive_units"]+=1 if int(a["hp"])>0 else 0
		result["damage"]+=int(a["damage_done"])
		result["healing"]+=int(a["healing_done"])
		for effect in _effects(a):
			if not result["effects"].has(effect): result["effects"].append(effect)
	return result

static func _event(ctx: Dictionary, actor: int, target: int, kind: String, skill: String, amount: int, crit: bool, message: String, absorbed: int = 0) -> void:
	if not bool(ctx["detailed"]):
		return
	var fighters: Array=ctx["fighters"]
	var a: Dictionary=_side_stats(ctx,0)
	var b: Dictionary=_side_stats(ctx,1)
	var full: bool=not bool(ctx.get("mass_mode",false)) or ctx["events"].size()%30==0
	var snapshots: Array=[]
	if bool(ctx.get("mass_mode",false)):
		if full:
			for i in range(fighters.size()):snapshots.append(_compact_row(fighters[i],i))
		else:
			snapshots.append(_compact_row(fighters[actor],actor))
			if target!=actor:snapshots.append(_compact_row(fighters[target],target))
	else:
		snapshots=_unit_rows(ctx)
	ctx["events"].append({
		"round":ctx["round"],"time":ctx["time"],"actor":actor,"target":target,
		"actor_side":int(fighters[actor].get("side",0)),"target_side":int(fighters[target].get("side",0)),
		"kind":kind,"skill":skill,"amount":amount,"damage":amount if kind in ["attack","dot","reflect"] else 0,
		"crit":crit,"absorbed":absorbed,"text":message,
		"a_hp":a["hp"],"b_hp":b["hp"],"a_shield":a["shield"],"b_shield":b["shield"],
		"a_effects":a["effects"],"b_effects":b["effects"],"a_alive":a["alive_count"],"b_alive":b["alive_count"],
		"units":snapshots,"full_snapshot":full,"compact":bool(ctx.get("mass_mode",false)),
	})

static func _nick(fighter: Dictionary) -> String:
	return str(fighter["summary"]["nick"])

static func _deal(ctx: Dictionary, source_id: int, target_id: int, points: int, kind: String, skill: String, crit: bool = false) -> int:
	var fighters: Array = ctx["fighters"]
	var source: Dictionary = fighters[source_id]
	var target: Dictionary = fighters[target_id]
	var amount: int = maxi(0, points)
	var blocked: int = mini(int(target["shield"]), amount)
	if blocked > 0:
		target["shield"] = int(target["shield"]) - blocked
		if int(target["shield"]) <= 0:
			target["shield_turns"] = 0
	var before_hp:int=int(target["hp"])
	var dealt:int=mini(before_hp,amount-blocked)
	target["hp"]=before_hp-dealt
	# Only actual direct HP damage grants rage; shield absorption, dodged hits,
	# DoTs, and retaliation are not a second source of the resource.
	if kind=="attack" and dealt>0:_gain_rage(target)
	source["damage_done"]+=dealt
	target["damage_taken"]+=dealt
	source["shield_damage"]+=blocked
	target["shield_absorbed"]+=blocked
	source["overkill"]+=maxi(0,amount-blocked-dealt)
	if before_hp>0 and int(target["hp"])==0:
		source["kills"]+=1
		target["deaths"]+=1
	var suffix: String = ""
	if crit:
		suffix += " (критический)"
	if blocked > 0:
		suffix += " · щит поглотил %d" % blocked
	var msg: String = "%s: %s → %s: %d урона%s" % [_nick(source), skill, _nick(target), dealt, suffix]
	_event(ctx, source_id, target_id, kind, skill, dealt, crit, msg, blocked)
	if _trait(target,"phase") and not bool(target.get("phase_used",false)) and int(target["hp"])>0 and float(target["hp"])<=float(target["max_hp"])*0.50:
		target["phase_used"]=true
		var barrier: int=roundi(float(target["max_hp"])*0.16)
		var old_shield:int=int(target["shield"])
		target["shield"]=maxi(old_shield,barrier)
		target["shield_granted"]+=int(target["shield"])-old_shield
		target["shield_turns"]=3
		_event(ctx,target_id,target_id,"shield","Вторая фаза",barrier,false,"%s переходит во вторую фазу; щит %d." % [_nick(target),barrier])
	return dealt

static func _status(ctx: Dictionary, source: int, target: int, skill: String, message: String) -> void:
	_event(ctx, source, target, "status", skill, 0, false, message)

static func _heal(ctx: Dictionary, actor_id: int, amount: int) -> void:
	var actor: Dictionary = ctx["fighters"][actor_id]
	if int(actor["hp"]) <= 0:
		return
	# Healing sustains the remaining members of a pack; it never resurrects a defeated mob.
	if int(actor.get("wither_turns",0))>0:amount=roundi(float(amount)*0.50)
	var group_size: int = int(actor["summary"]["group_size"])
	var hp_cap: int = floori(float(actor["max_hp"]) * _alive_count(actor) / float(group_size))
	var healed: int = mini(maxi(0, amount), maxi(0, hp_cap - int(actor["hp"])))
	if healed == 0:
		return
	actor["hp"] = int(actor["hp"]) + healed
	actor["healing_done"]+=healed
	actor["lifesteal_healed"]+=healed
	actor["heals"]+=1
	_event(ctx, actor_id, actor_id, "heal", "Вампиризм", healed, false, "%s восстанавливает %d здоровья." % [_nick(actor), healed])

static func _age_buffs(ctx: Dictionary, actor_id: int) -> void:
	var actor: Dictionary = ctx["fighters"][actor_id]
	for key in ["guard_turns", "shadow_turns", "shield_turns"]:
		if int(actor[key]) > 0:
			actor[key] = int(actor[key]) - 1
			if int(actor[key]) != 0:
				continue
			match key:
				"shield_turns":
					actor["shield"] = 0
					_status(ctx, actor_id, actor_id, "Щит рассеялся", "Чародейский щит %s рассеялся." % _nick(actor))
				"guard_turns":
					_status(ctx, actor_id, actor_id, "Стойка завершена", "%s выходит из защитной стойки." % _nick(actor))
				"shadow_turns":
					_status(ctx, actor_id, actor_id, "Выход из тени", "%s выходит из тени." % _nick(actor))
	if int(actor.get("exposed_turns",0))>0:
		actor["exposed_turns"]-=1
		if int(actor["exposed_turns"])==0:
			_status(ctx,actor_id,actor_id,"Уязвимость прошла","%s возвращает меч в боевую позицию." % _nick(actor))

static func _enemy_indices(ctx: Dictionary, actor_id: int, alive_only: bool = true) -> Array:
	var result: Array=[]
	var fighters: Array=ctx["fighters"]
	var side: int=int(fighters[actor_id]["side"])
	for i in range(fighters.size()):
		if int(fighters[i]["side"])!=side and (not alive_only or int(fighters[i]["hp"])>0):
			result.append(i)
	return result

static func _dot_source(ctx: Dictionary, target_id: int, key: String) -> int:
	var actor: Dictionary=ctx["fighters"][target_id]
	var source: int=int(actor.get(key,-1))
	if source>=0 and source<ctx["fighters"].size() and int(ctx["fighters"][source]["side"])!=int(actor["side"]):
		return source
	var opponents: Array=_enemy_indices(ctx,target_id,false)
	return int(opponents[0]) if not opponents.is_empty() else target_id

static func _start_turn(ctx: Dictionary, actor_id: int) -> bool:
	var actor: Dictionary=ctx["fighters"][actor_id]
	if int(actor.get("wither_turns",0))>0:
		actor["wither_turns"]-=1
		if int(actor["wither_turns"])==0:_status(ctx,actor_id,actor_id,"Ослабление спало","Проклятие с %s рассеялось." % _nick(actor))
	if int(actor["bleed_turns"])>0:
		actor["bleed_turns"]-=1
		_deal(ctx,_dot_source(ctx,actor_id,"bleed_source"),actor_id,int(actor["bleed_damage"]),"dot","Кровотечение")
	if int(actor["hp"])<=0:return false
	if int(actor["burn_turns"])>0:
		actor["burn_turns"]-=1
		_deal(ctx,_dot_source(ctx,actor_id,"burn_source"),actor_id,int(actor["burn_damage"]),"dot","Горение")
	if int(actor["hp"])<=0:return false
	if int(actor["stun_turns"])>0:
		actor["stun_turns"]-=1
		_count_skip(ctx,actor_id)
		_age_buffs(ctx,actor_id)
		return false
	return true

static func _count_skip(ctx: Dictionary, actor_id: int) -> void:
	var actor: Dictionary=ctx["fighters"][actor_id]
	actor["turns_skipped"]+=1
	var source:int=int(actor.get("stun_source",-1))
	if source>=0 and source<ctx["fighters"].size():
		ctx["fighters"][source]["cc_turns"]+=1
	_event(ctx,actor_id,actor_id,"stun","Оглушение",0,false,"%s пропускает ход." % _nick(actor))

static func _basic_name(cls: String) -> String:
	match cls:
		"assassin":return "Быстрый клинок"
		"mage":return "Магический снаряд"
		"berserker":return "Размашистый удар"
		_:return "Удар"

static func _utility_ready(actor:Dictionary)->bool:
	return int(actor["actions"])+1>=int(actor.get("next_utility",5)) and (not _is_berserker(actor) or int(actor.get("rage",0))>=BERSERKER_RAGE_MAX)

static func _legal_skills(actor: Dictionary) -> Array:
	var cls: String=str(actor["summary"]["class_id"])
	var class_skills: Array=CLASS_DATA[cls]["skills"]
	var count: int=int(actor["actions"])+1
	var result: Array=[{"id":"basic","name":_basic_name(cls),"description":"Обычная атака. Активные способности восстанавливаются."}]
	if count>=int(actor.get("next_primary",3)):
		result.append({"id":"primary","name":class_skills[0]["name"],"description":class_skills[0]["description"]})
	if _utility_ready(actor):
		result.append({"id":"utility","name":class_skills[1]["name"],"description":class_skills[1]["description"]})
	return result

static func _auto_skill(actor: Dictionary) -> String:
	var count: int=int(actor["actions"])+1
	if _utility_ready(actor):return "utility"
	if count>=int(actor.get("next_primary",3)):return "primary"
	return "basic"

static func _legal_targets(ctx:Dictionary,actor_id:int,skill_id:String)->Array:
	var all:Array=_enemy_indices(ctx,actor_id)
	if all.is_empty() or not bool(ctx.get("formation_enabled",ctx.get("mass_mode",false))):return all
	var actor:Dictionary=ctx["fighters"][actor_id]
	var cls:String=actor["summary"]["class_id"]
	var chosen:String=_auto_skill(actor) if skill_id=="auto" else skill_id
	if cls=="mage" or (cls=="assassin" and chosen=="primary"):return all
	var front:int=99
	for id in all:front=mini(front,int(ctx["fighters"][id].get("formation_row",0)))
	var result:Array=[]
	for id in all:
		if int(ctx["fighters"][id].get("formation_row",0))==front:result.append(id)
	return result

static func _formation(fighters:Array)->void:
	for side in [0,1]:
		var ordered:Array=[]
		for i in range(fighters.size()):
			if int(fighters[i]["side"])!=side:continue
			var cls:String=fighters[i]["summary"]["class_id"]
			var priority:int=0 if cls=="warrior" else (1 if cls=="berserker" else (2 if cls=="assassin" else 3))
			var preference:String=str(fighters[i]["summary"].get("combat_formation","auto"))
			if preference=="front":priority=-1
			elif preference=="back":priority=4
			ordered.append({"index":i,"priority":priority,"def":float(fighters[i]["stats"]["def"]),"hp":float(fighters[i]["max_hp"])})
		ordered.sort_custom(func(a,b):
			if a["priority"]!=b["priority"]:return int(a["priority"])<int(b["priority"])
			if not is_equal_approx(float(a["def"]),float(b["def"])):return float(a["def"])>float(b["def"])
			if not is_equal_approx(float(a["hp"]),float(b["hp"])):return float(a["hp"])>float(b["hp"])
			return int(a["index"])<int(b["index"]))
		var width:int=maxi(1,ceili(float(ordered.size())/3.0))
		for pos in range(ordered.size()):
			var f:Dictionary=fighters[int(ordered[pos]["index"])]
			# In a small formation the last actual member is on the protected
			# rear row even for two/four actors. No synthetic empty combatants.
			var row:int=floori(float(pos)/float(width))
			var col:int=pos%width
			if ordered.size() in [2,4] and pos==ordered.size()-1:row=2;col=0
			elif ordered.size()==5 and pos>=3:row=2;col=pos-3
			f["formation_row"]=row
			f["formation_col"]=col

static func _ai_target(ctx: Dictionary, actor_id: int,skill_id:String="auto") -> int:
	if ctx["fighters"].size()==2:
		var other: int=1-actor_id
		return other if int(ctx["fighters"][other]["hp"])>0 else -1
	var possible: Array=_legal_targets(ctx,actor_id,skill_id)
	if possible.is_empty():return -1
	if possible.size()==1:return int(possible[0])
	var actor: Dictionary=ctx["fighters"][actor_id]
	var cls: String=str(actor["summary"]["class_id"])
	var best: int=int(possible[0])
	var best_score: float=-INF
	for id in possible:
		var t: Dictionary=ctx["fighters"][id]
		var hp_ratio: float=float(t["hp"])/maxf(1.0,float(t["max_hp"]))
		var threat: float=maxf(float(t["stats"]["atk"]),float(t["stats"]["matk"]))*float(t["stats"]["speed"])/100.0
		var score: float
		match cls:
			"assassin":score=(1.0-hp_ratio)*2.0+1.0/(1.0+float(t["stats"]["def"])*0.04)+threat*0.003
			"mage":score=(1.0-hp_ratio)*1.25+threat*0.005
			_:score=threat*0.008+(1.0-hp_ratio)*0.65
		if score>best_score:
			best_score=score
			best=int(id)
	return best

static func _strike(ctx: Dictionary, actor_id: int, target_id: int, rng: RandomNumberGenerator, skill: String, multiplier: float, ability: String, effect_scale: float = 1.0) -> void:
	var actor: Dictionary=ctx["fighters"][actor_id]
	var target: Dictionary=ctx["fighters"][target_id]
	if int(actor["hp"])<=0 or int(target["hp"])<=0:return
	actor["attacks"]+=1
	var st: Dictionary=actor["stats"]
	var dst: Dictionary=target["stats"]
	var cls: String=actor["summary"]["class_id"]
	var magical: bool=cls=="mage"
	if cls=="assassin" and float(target["hp"])/float(target["max_hp"])<0.30:
		multiplier*=1.12
	if _trait(actor,"fury") and float(actor["hp"])<float(actor["max_hp"])*0.50:multiplier*=1.25
	var dodge: float=float(dst["dodge"])+(0.18 if int(target["shadow_turns"])>0 else 0.0)
	if _trait(actor,"precision"):dodge*=0.50
	if rng.randf()<clampf(dodge,0.0,0.64):
		actor["misses"]+=1
		target["dodges"]+=1
		_event(ctx,actor_id,target_id,"miss",skill,0,false,"%s уклоняется от атаки %s." % [_nick(target),_nick(actor)])
		return
	var base: float=float(st["matk"] if magical else st["atk"])
	var group_ratio: float=float(_alive_count(actor))/float(actor["summary"]["group_size"])
	var defense: float=float(dst["def"])*(0.72 if magical else (1.0-BERSERKER_PEN if cls=="berserker" else 1.0))
	var armor_scale: float=110.0+7.0*float(target["summary"]["level"])
	var reduction: float=armor_scale/(armor_scale+1.7*defense)
	if int(target["guard_turns"])>0:reduction*=0.76
	actor["hits"]+=1
	var crit_chance:float=float(st["crit"])
	if cls=="berserker" and ability=="rage_burst":crit_chance=minf(0.83,crit_chance+BERSERKER_BURST_CRIT)
	var crit: bool=rng.randf()<crit_chance
	var random_roll:float=rng.randf_range(0.90,1.10)
	var before_mitigation:float=base*multiplier*random_roll*group_ratio
	var rolled_damage:float=base*multiplier*random_roll*reduction*group_ratio
	if crit:
		actor["crits"]+=1
		rolled_damage*=float(st["crit_dmg"])
		before_mitigation*=float(st["crit_dmg"])
	if _trait(target,"stone_skin"):
		var threshold: float=float(target["max_hp"])*0.15
		if rolled_damage>threshold:rolled_damage=threshold+(rolled_damage-threshold)*0.65
	target["armor_prevented"]+=maxi(0,roundi(before_mitigation)-maxi(1,roundi(rolled_damage)))
	# Vulnerability is applied to incoming direct damage after mitigation.
	# It does not change armor_prevented or amplify reflected damage or DoTs.
	if int(target.get("exposed_turns",0))>0:rolled_damage*=1.0+BERSERKER_EXPOSURE
	var dealt:int=_deal(ctx,actor_id,target_id,maxi(1,roundi(rolled_damage)),"attack",skill,crit)
	if cls=="berserker" and ability=="cleave":
		actor["cleave_hits"]=int(actor.get("cleave_hits",0))+1
		actor["cleave_damage"]=int(actor.get("cleave_damage",0))+dealt
	if crit:actor["crit_damage"]+=dealt
	if dealt>0:_heal(ctx,actor_id,roundi(float(dealt)*float(st["lifesteal"])))
	var reflection: float=0.10 if str(target["summary"]["class_id"])=="warrior" else 0.0
	if _trait(target,"thorns"):reflection+=0.08
	if int(target["hp"])>0 and dealt>0 and reflection>0.0:
		_deal(ctx,target_id,actor_id,maxi(1,roundi(float(dealt)*reflection)),"reflect","Шипы" if _trait(target,"thorns") else "Шипастый доспех")
	if int(target["hp"])<=0 or int(actor["hp"])<=0:return
	match ability:
		"stun":
			if int(target["stun_turns"])==0 and rng.randf()<(0.35 if _trait(target,"tenacity") else 0.70):
				target["stun_turns"]=1
				target["stun_source"]=actor_id
				actor["cc_applied"]+=1
				target["cc_received"]+=1
				_status(ctx,actor_id,target_id,"Оглушение","%s оглушён на один ход." % _nick(target))
		"bleed":
			if dealt>0:
				target["bleed_turns"]=2
				target["bleed_damage"]=maxi(1,roundi(base*0.26*group_ratio*effect_scale))
				target["bleed_source"]=actor_id
				actor["bleeds"]+=1
				_status(ctx,actor_id,target_id,"Кровотечение","%s истекает кровью." % _nick(target))
		"burn":
			if dealt>0:
				target["burn_turns"]=2
				target["burn_damage"]=maxi(1,roundi(base*0.18*group_ratio*effect_scale))
				target["burn_source"]=actor_id
				actor["burns"]+=1
				_status(ctx,actor_id,target_id,"Горение","%s охвачен пламенем." % _nick(target))
	if dealt>0 and _trait(actor,"withering") and int(actor["actions"])%4==0:
		target["wither_turns"]=3
		actor["withers"]+=1
		_status(ctx,actor_id,target_id,"Ослабление","%s проклят: исцеление вдвое слабее." % _nick(target))
	if dealt>0 and _trait(actor,"cinder") and int(actor["actions"])%2==0:
		var burn: int=maxi(1,roundi(base*0.14*group_ratio))
		if int(target["burn_turns"])==0 or burn>=int(target["burn_damage"]):
			target["burn_damage"]=burn
			target["burn_turns"]=2
			target["burn_source"]=actor_id
			actor["burns"]+=1
			_status(ctx,actor_id,target_id,"Угли","%s охвачен тлеющими углями." % _nick(target))

static func _act(ctx: Dictionary, actor_id: int, rng: RandomNumberGenerator, target_id: int, selected: String) -> void:
	var actor: Dictionary=ctx["fighters"][actor_id]
	var target: Dictionary=ctx["fighters"][target_id]
	var cls: String=actor["summary"]["class_id"]
	var choice: String=selected if selected!="auto" else _auto_skill(actor)
	actor["actions"]+=1
	var count: int=int(actor["actions"])
	if choice=="primary":actor["next_primary"]=count+3
	if choice=="utility":actor["next_utility"]=count+5
	var skill: String=_basic_name(cls)
	var multiplier: float=1.0
	var ability: String=""
	if cls=="warrior":
		if choice=="utility":
			skill="Стальная стойка"
			multiplier=0.82
			actor["guard_turns"]=3
			_status(ctx,actor_id,actor_id,skill,"%s занимает защитную стойку." % _nick(actor))
		elif choice=="primary":
			skill="Щитовой удар"
			multiplier=1.30
			ability="stun"
	elif cls=="assassin":
		if choice=="utility":
			skill="Шаг в тень"
			multiplier=1.08
			actor["shadow_turns"]=2
			_status(ctx,actor_id,actor_id,skill,"%s растворяется в тени." % _nick(actor))
		elif choice=="primary":
			skill="Скрытый клинок"
			multiplier=1.20
			ability="bleed"
	elif cls=="berserker":
		match choice:
			"basic":
				_gain_rage(actor)
			"primary":
				skill="Рассекающий удар"
				multiplier=BERSERKER_SWEEP*(1.0+0.25*float(maxi(0,_alive_count(target)-1)))
			"utility":
				actor["rage"]=int(actor.get("rage",0))-BERSERKER_RAGE_MAX
				actor["rage_spent"]=int(actor.get("rage_spent",0))+BERSERKER_RAGE_MAX
				actor["exposed_turns"]=2 # aged at the end of this action and the next
				skill="Кровавый натиск"
				multiplier=BERSERKER_BURST
				ability="rage_burst"
				_status(ctx,actor_id,actor_id,skill,"%s тратит %d ярости и раскрывает защиту до следующего хода." % [_nick(actor),BERSERKER_RAGE_MAX])
	else:
		if choice=="utility":
			skill="Чародейский щит"
			multiplier=0.62
			var shield: int=roundi(float(actor["max_hp"])*0.20)
			var old_shield:int=int(actor["shield"])
			actor["shield"]=maxi(old_shield,shield)
			actor["shield_granted"]+=int(actor["shield"])-old_shield
			actor["shield_turns"]=3
			_event(ctx,actor_id,actor_id,"shield",skill,shield,false,"%s создаёт щит на %d." % [_nick(actor),shield])
		elif choice=="primary":
			skill="Огненная волна"
			multiplier=1.50*(1.0+0.34*float(maxi(0,_alive_count(target)-1)))
			ability="burn"
	# Every target is its own actual fighter with distinct rolls, armor, HP,
	# status timers and initiative. Splash effects are a separate real hit.
	var secondary_targets: Array=[]
	if choice=="primary" and cls=="berserker" and bool(ctx.get("team_mode",false)):
		# A physical sweep cannot reach a protected row. Determine its at most
		# two splash targets before the main strike, so killing a tank does
		# not grant a mid-action shortcut through the formation.
		for i in _legal_targets(ctx,actor_id,"primary"):
			if int(i)!=target_id:secondary_targets.append(i)
		var col:int=int(target["formation_col"])
		var fighters:Array=ctx["fighters"]
		secondary_targets.sort_custom(func(x,y):
			var dx:int=absi(int(fighters[int(x)]["formation_col"])-col)
			var dy:int=absi(int(fighters[int(y)]["formation_col"])-col)
			return dx<dy if dx!=dy else int(x)<int(y))
		if secondary_targets.size()>2:secondary_targets.resize(2)
	elif choice=="primary" and bool(ctx.get("team_mode",false)) and (cls=="mage" or bool(actor["summary"]["boss"])):
		for i in _enemy_indices(ctx,actor_id):
			if int(i)!=target_id:secondary_targets.append(i)
		if bool(ctx.get("mass_mode",false)):
			var row:int=int(target["formation_row"])
			var col:int=int(target["formation_col"])
			var fighters:Array=ctx["fighters"]
			secondary_targets.sort_custom(func(x,y):
				var fx:Dictionary=fighters[int(x)];var fy:Dictionary=fighters[int(y)]
				var dx:int=absi(int(fx["formation_row"])-row)*12+absi(int(fx["formation_col"])-col)
				var dy:int=absi(int(fy["formation_row"])-row)*12+absi(int(fy["formation_col"])-col)
				return dx<dy if dx!=dy else int(x)<int(y))
			if secondary_targets.size()>3:secondary_targets.resize(3)
	_strike(ctx,actor_id,target_id,rng,skill,multiplier,ability)
	for alt in secondary_targets:
		if int(actor["hp"])<=0:break
		if int(ctx["fighters"][alt]["hp"])<=0:continue
		if cls=="mage":
			var splash: float=0.95*(1.0+0.34*float(maxi(0,_alive_count(ctx["fighters"][alt])-1)))
			_strike(ctx,actor_id,int(alt),rng,"Огненная волна",splash,"burn",0.55)
		elif cls=="berserker":
			_strike(ctx,actor_id,int(alt),rng,"Рассекающий удар",BERSERKER_SPLASH,"cleave")
		else:
			_strike(ctx,actor_id,int(alt),rng,"Ударная волна",0.72,"",0.0)
	_age_buffs(ctx,actor_id)

static func _finish_if_needed(ctx: Dictionary, rng: RandomNumberGenerator) -> bool:
	if bool(ctx.get("finished",false)):return true
	var left_hp: int=0
	var right_hp: int=0
	var left_max: int=0
	var right_max: int=0
	for fighter in ctx["fighters"]:
		if int(fighter["side"])==0:
			left_hp+=int(fighter["hp"])
			left_max+=int(fighter["max_hp"])
		else:
			right_hp+=int(fighter["hp"])
			right_max+=int(fighter["max_hp"])
	var winner: int=-1
	var reason: String="knockout"
	if left_hp<=0:winner=1
	elif right_hp<=0:winner=0
	elif int(ctx["round"])>=int(ctx["max_actions"]):
		reason="decision"
		if str(ctx.get("rule","normal"))=="raid":
			winner=1
		else:
			var a_ratio: float=float(left_hp)/maxf(1.0,float(left_max))
			var b_ratio: float=float(right_hp)/maxf(1.0,float(right_max))
			winner=(0 if a_ratio>b_ratio else 1) if not is_equal_approx(a_ratio,b_ratio) else rng.randi_range(0,1)
	if winner<0:return false
	ctx["winner"]=winner
	ctx["reason"]=reason
	ctx["pending_actor"]=-1
	ctx["finished"]=true
	return true

static func _advance_battle(ctx: Dictionary, rng: RandomNumberGenerator) -> void:
	while not _finish_if_needed(ctx,rng):
		if int(ctx.get("pending_actor",-1))>=0:
			break
		var fighters: Array=ctx["fighters"]
		var actor_id: int=-1
		var time: float=INF
		for i in range(fighters.size()):
			if int(fighters[i]["hp"])>0 and float(fighters[i]["next_time"])<time:
				time=float(fighters[i]["next_time"])
				actor_id=i
		if actor_id<0:break
		var actor: Dictionary=fighters[actor_id]
		ctx["round"]+=1
		actor["turns_taken"]+=1
		ctx["time"]=time
		actor["next_time"]=time+100.0/float(actor["stats"]["speed"])
		if not _start_turn(ctx,actor_id):
			continue
		# A human-controlled actor reaches a real unfinished turn. Do not select
		# the hit or roll a die for it until the controller provides a legal choice.
		if str(actor["summary"]["id"]) in ctx["controlled_ids"]:
			ctx["pending_actor"]=actor_id
			break
		var target_id: int=_ai_target(ctx,actor_id)
		if target_id>=0:
			_act(ctx,actor_id,rng,target_id,_auto_skill(actor))
	ctx["rng_state"]=rng.state

static func begin_battle(left: Array, right: Array, rng: RandomNumberGenerator, controlled_ids: Array = [], detailed: bool = true, rule: String = "normal", starting_hp: Array = []) -> Dictionary:
	if left.is_empty() or right.is_empty() or left.size()>30 or right.size()>30:
		return {"ok":false,"error":"Нужны два отряда по 1–30 бойцов.","finished":true}
	# Group scoreboards and settlements must refer to one real identity each;
	# reject duplicates before initiative/RNG or any simulated fight starts.
	if left.size()>1 or right.size()>1:
		var seen:Dictionary={}
		for team in [left,right]:
			for actor in team:
				var id:String=str(actor.get("id",""))
				if id.is_empty() or seen.has(id):return {"ok":false,"error":"В групповом бою нужны уникальные реальные бойцы.","finished":true}
				seen[id]=true
	var fighters: Array=[]
	for side in [0,1]:
		var team: Array=left if side==0 else right
		for actor in team:
			var st: Dictionary=stats(actor)
			var state: Dictionary=_state(actor,st,100.0/float(st["speed"])+rng.randf_range(0.0,0.035),detailed)
			state["side"]=side
			var index: int=fighters.size()
			if index<starting_hp.size() and int(starting_hp[index])>=0:
				state["hp"]=clampi(int(starting_hp[index]),0,int(state["max_hp"]))
			fighters.append(state)
	_formation(fighters)
	var ctx: Dictionary={
		"ok":true,"error":"","fighters":fighters,"left_size":left.size(),"right_size":right.size(),
		"events":[],"detailed":detailed,"round":0,"time":0.0,"winner":-1,"reason":"",
		"pending_actor":-1,"finished":false,"controlled_ids":controlled_ids.duplicate(),
		"team_mode":left.size()>1 or right.size()>1,"mass_mode":left.size()>12 or right.size()>12,"formation_enabled":left.size()>1 or right.size()>1,"rule":rule,
		"max_actions":MAX_ACTIONS*maxi(1,ceili(float(fighters.size())/2.0)),
		"rng_state":rng.state,"rng_seed":rng.seed,
	}
	ctx["initial_units"]=_unit_rows(ctx,true)
	_advance_battle(ctx,rng)
	return ctx

static func battle_choice(session: Dictionary) -> Dictionary:
	if bool(session.get("finished",true)) or int(session.get("pending_actor",-1))<0:
		return {"waiting":false,"skills":[],"targets":[]}
	var actor_id: int=int(session["pending_actor"])
	var actor: Dictionary=session["fighters"][actor_id]
	var targets: Array=[]
	for i in _enemy_indices(session,actor_id):
		targets.append(_unit_row(session["fighters"][i],int(i)))
	var skills:Array=_legal_skills(actor)
	for skill in skills:skill["target_indices"]=_legal_targets(session,actor_id,str(skill["id"]))
	var recommended:String=_auto_skill(actor)
	var choice:Dictionary={
		"waiting":true,"actor_index":actor_id,"actor_id":str(actor["summary"]["id"]),
		"actor_name":_nick(actor),"targets":targets,"skills":skills,
		"recommended_target":_ai_target(session,actor_id,recommended),"recommended_skill":recommended,
	}
	_rage_view(actor,choice)
	return choice

static func _restore_battle_rng(session: Dictionary) -> RandomNumberGenerator:
	var rng:=RandomNumberGenerator.new()
	rng.seed=int(session.get("rng_seed",0))
	rng.state=int(session.get("rng_state",0))
	return rng

static func battle_step(session: Dictionary, target_index: int, skill_id: String) -> Dictionary:
	var choice: Dictionary=battle_choice(session)
	if not bool(choice["waiting"]):
		return {"ok":false,"error":"Нет ожидающего хода.","finished":bool(session.get("finished",false))}
	var actor_id: int=int(choice["actor_index"])
	if not target_index in _enemy_indices(session,actor_id):
		return {"ok":false,"error":"Эта цель недоступна.","finished":false}
	var legal: bool=false
	for skill in choice["skills"]:
		if str(skill["id"])==skill_id:
			legal=true
			break
	if not legal:return {"ok":false,"error":"Способность ещё восстанавливается.","finished":false}
	if not target_index in _legal_targets(session,actor_id,skill_id):
		return {"ok":false,"error":"Эта цель за защищённой линией. Выберите доступную цель или дальний навык.","finished":false}
	var rng: RandomNumberGenerator=_restore_battle_rng(session)
	session["pending_actor"]=-1
	_act(session,actor_id,rng,target_index,skill_id)
	_advance_battle(session,rng)
	return {"ok":true,"error":"","finished":bool(session["finished"]),"choice":battle_choice(session)}

static func battle_auto(session: Dictionary) -> Dictionary:
	if not bool(session.get("ok",false)):
		return {"ok":false,"error":str(session.get("error","Нет боя."))}
	var rng: RandomNumberGenerator=_restore_battle_rng(session)
	session["controlled_ids"]=[]
	var actor_id: int=int(session.get("pending_actor",-1))
	if actor_id>=0 and not bool(session.get("finished",false)):
		var target_id: int=_ai_target(session,actor_id)
		session["pending_actor"]=-1
		if target_id>=0:
			_act(session,actor_id,rng,target_id,_auto_skill(session["fighters"][actor_id]))
	_advance_battle(session,rng)
	return battle_result(session)

static func battle_forfeit(session: Dictionary) -> Dictionary:
	if not bool(session.get("ok",false)):
		return {"ok":false,"error":"Нет активного боя."}
	if not bool(session.get("finished",false)):
		var actor_id: int=maxi(0,int(session.get("pending_actor",-1)))
		_event(session,actor_id,actor_id,"forfeit","Сдача",0,false,"Отряд покидает бой.")
		session["winner"]=1
		session["reason"]="forfeit"
		session["finished"]=true
		session["pending_actor"]=-1
	return battle_result(session)

static func battle_snapshot(session: Dictionary) -> Dictionary:
	if not bool(session.get("ok",false)):return {}
	var a: Dictionary=_side_stats(session,0)
	var b: Dictionary=_side_stats(session,1)
	return {
		"ok":true,"units":_unit_rows(session,true),"initial_units":session["initial_units"].duplicate(true),
		"events":session["events"].duplicate(true),"waiting":int(session.get("pending_actor",-1))>=0,
		"finished":bool(session.get("finished",false)),"choice":battle_choice(session),"rounds":int(session["round"]),
		"team_mode":bool(session["team_mode"]),"mass_mode":bool(session.get("mass_mode",false)),"formation_enabled":bool(session.get("formation_enabled",session.get("mass_mode",false))),"a_hp":a["hp"],"b_hp":b["hp"],"a_max_hp":a["max_hp"],"b_max_hp":b["max_hp"],
	}

static func _fighter_report(f:Dictionary,index:int,winner:int)->Dictionary:
	var side:int=int(f["side"])
	var won:bool=winner>=0 and side==winner
	var report:Dictionary={
		"id":str(f["summary"]["id"]),"nick":_nick(f),"name":_nick(f),"side":side,"index":index,
		"class_id":str(f["summary"]["class_id"]),"gear_score":int(f["summary"].get("gear_score",0)),"power":int(f["summary"].get("power",0)),"damage":int(f["damage_done"]),"healing":int(f["healing_done"]),
		"bouts":1,"wins":1 if won else 0,"losses":1 if winner>=0 and not won else 0,
		"rounds":int(f["actions"]),"turns":int(f.get("turns_taken",0)),"actions":int(f["actions"]),
		"final_hp":int(f["hp"]),"max_hp":int(f["max_hp"]),"survived":int(f["hp"])>0,
		"result":("Победа" if won else "Поражение") if winner>=0 else "В бою",
	}
	for key in ["damage_taken","shield_absorbed","shield_damage","shield_granted","armor_prevented","overkill","lifesteal_healed","heals","attacks","hits","misses","dodges","crits","crit_damage","cc_applied","cc_turns","cc_received","bleeds","burns","withers","turns_skipped","kills","deaths"]:
		report[key]=int(f.get(key,0))
	report["damage_received"]=report["damage_taken"]
	report["absorbed"]=report["shield_absorbed"]
	report["crit_hits"]=report["crits"]
	report["tanking"]=int(report["damage_taken"])+int(report["shield_absorbed"])
	if _is_berserker(f):
		for key in ["rage_gained","rage_spent","cleave_hits","cleave_damage"]:report[key]=int(f.get(key,0))
		_rage_view(f,report)
	return report

static func _mvp(rows:Array,side:int)->Dictionary:
	var result:Dictionary={}
	for metric in ["damage","tank","heal","cc"]:
		var key:String={"damage":"damage","tank":"tanking","heal":"healing","cc":"cc_turns"}[metric]
		var best:Dictionary={}
		var high:int=-1
		for row in rows:
			if int(row["side"])!=side:continue
			var value:int=int(row.get(key,0))
			if value>high:
				high=value;best={"id":row["id"],"nick":row["nick"],"index":row["index"],"value":value}
		result[metric]=best
	return result

static func battle_result(session: Dictionary) -> Dictionary:
	if not bool(session.get("ok",false)):
		return {"ok":false,"error":str(session.get("error","Нет боя."))}
	if not bool(session.get("finished",false)):
		return {}
	var fighters: Array=session["fighters"]
	var units: Array=_unit_rows(session,true)
	var a_stats: Dictionary=_side_stats(session,0)
	var b_stats: Dictionary=_side_stats(session,1)
	var left: Array=[]
	var right: Array=[]
	var contributions: Dictionary={}
	var scoreboard:Array=[]
	var winner: int=int(session["winner"])
	for i in range(fighters.size()):
		var f: Dictionary=fighters[i]
		var side: int=int(f["side"])
		(left if side==0 else right).append(units[i])
		var id:String=str(f["summary"]["id"])
		var report:Dictionary=_fighter_report(f,i,winner)
		scoreboard.append(report)
		contributions[id]=report
		units[i]["report"]=report
	var first_a: Dictionary=fighters[0]
	var first_b: Dictionary=fighters[int(session["left_size"])]
	var result: Dictionary={
		"ok":true,"error":"","winner":winner,"won":winner==0,"reason":str(session["reason"]),"forfeit":str(session["reason"])=="forfeit",
		"rounds":int(session["round"]),"turns":int(session["round"]),"duration":float(session["time"]),
		"events":session["events"],"a":first_a["summary"],"b":first_b["summary"],"a_name":_nick(first_a),"b_name":_nick(first_b),
		"a_hp":a_stats["hp"],"b_hp":b_stats["hp"],"a_max_hp":a_stats["max_hp"],"b_max_hp":b_stats["max_hp"],
		"a_shield":a_stats["shield"],"b_shield":b_stats["shield"],"a_damage":a_stats["damage"],"b_damage":b_stats["damage"],
		"a_healing":a_stats["healing"],"b_healing":b_stats["healing"],
		"team_mode":bool(session["team_mode"]),"mass_mode":bool(session.get("mass_mode",false)),"formation_enabled":bool(session.get("formation_enabled",session.get("mass_mode",false))),"units":units,"initial_units":session["initial_units"],
		"scoreboard":scoreboard,"mvp":{"0":_mvp(scoreboard,0),"1":_mvp(scoreboard,1),"left":_mvp(scoreboard,0),"right":_mvp(scoreboard,1)},
		"left":left,"right":right,"left_size":left.size(),"right_size":right.size(),
		"left_defeated":int(a_stats["unit_count"])-int(a_stats["alive_units"]),"right_defeated":int(b_stats["unit_count"])-int(b_stats["alive_units"]),
		"left_remaining":a_stats["alive_units"],"right_remaining":b_stats["alive_units"],"contributions":contributions,
	}
	var start_a: int=0
	var start_b: int=0
	for unit in session["initial_units"]:
		if int(unit["side"])==0:start_a+=int(unit["hp"])
		else:start_b+=int(unit["hp"])
	result["a_start_hp"]=start_a
	result["b_start_hp"]=start_b
	if str(session["rule"])=="raid":
		result["boss_hp"]=b_stats["hp"]
		result["boss_max_hp"]=b_stats["max_hp"]
		result["boss_name"]=_nick(first_b)
		result["damage"]=a_stats["damage"]
		result["participants_fought"]=left.size()
	return result

static func fight(a: Dictionary,b: Dictionary,rng: RandomNumberGenerator,detailed: bool=true,a_start_hp: int=-1,b_start_hp: int=-1)->Dictionary:
	# Player PvP/PvE and NPC fights use precisely the same session engine.
	return battle_result(begin_battle([a],[b],rng,[],detailed,"normal",[a_start_hp,b_start_hp]))

static func team_fight(left: Array,right: Array,rng: RandomNumberGenerator,detailed: bool=false)->Dictionary:
	return battle_result(begin_battle(left,right,rng,[],detailed))

static func raid_boss(config: Dictionary) -> Dictionary:
	return _make_enemy("raid_%s" % str(config.get("id",0)),{
		"enemy":str(config.get("boss_name","Хранитель рейда")),"class_id":str(config.get("boss_class","warrior")),
		"level":int(config.get("boss_level",1)),"art_variant":str(config.get("art_variant","world_boss")),
		"boss":true,"group_size":1,"hp_scale":float(config.get("boss_hp_scale",4.0)),
		"attack_scale":float(config.get("boss_attack_scale",1.3)),
		"traits":config.get("boss_traits",[]),"difficulty":"raid",
	})

static func raid_fight(members: Array,boss: Dictionary,rng: RandomNumberGenerator,detailed: bool=false)->Dictionary:
	if boss.is_empty():return {"ok":false,"error":"Рейдовый босс не найден."}
	return battle_result(begin_battle(members,[boss],rng,[],detailed,"raid"))

## Fixed group dungeon encounter at the same actual level/prerequisite as its
## corresponding solo stage. No enemy is generated to match a player's power.
static func party_encounter(dungeon_id: int,stage: int,difficulty: String="normal")->Array:
	var cfg: Dictionary=stage_info(dungeon_id,stage,difficulty)
	if cfg.is_empty():return []
	var main: Dictionary=enemy(dungeon_id,stage,difficulty)
	main["id"]="party_%s_%d_%d_main" % [difficulty,dungeon_id,stage]
	main["group_size"]=1
	main["base_stats"]["hp"]=float(main["base_stats"]["hp"])*(1.25 if cfg.get("boss",false) else 1.10)
	main["base_stats"]["atk"]=float(main["base_stats"]["atk"])*1.12
	main["base_stats"]["matk"]=float(main["base_stats"]["matk"])*1.12
	var result: Array=[main]
	var count: int=2 if stage>=2 else 1
	var supporting_classes: Array=["warrior","assassin","mage"]
	var names: Array=["Страж","Ловчий","Чародей"]
	for i in range(count):
		var ci: int=(dungeon_id+stage+i)%3
		var tags: Array=[]
		var existing: Array=cfg.get("traits",[])
		if not existing.is_empty():tags.append(existing[(i+stage)%existing.size()])
		var level: int=maxi(1,int(cfg["level"])-(2 if cfg.get("boss",false) else 0))
		var support: Dictionary=_make_enemy("party_%s_%d_%d_%d" % [difficulty,dungeon_id,stage,i],{
			"enemy":"%s · %s" % [names[ci],cfg["name"]],
			"class_id":supporting_classes[ci],"level":level,"art_variant":cfg.get("art_variant","goblin"),
			"group_size":1,"hp_scale":0.95 if difficulty=="normal" else (1.45 if difficulty=="elite" else 1.65),
			"attack_scale":0.90 if difficulty=="normal" else (1.15 if difficulty=="elite" else 1.25),
			"traits":tags,"difficulty":difficulty,
		})
		result.append(support)
	return result
