extends RefCounted
## Distances are measured along the horizontal route centreline.

const STAGES := [
	{
		"title": "Лесной кордон", "length": 3860.0, "rain": false, "seed": 46219,
		"checkpoints": [0.0, 560.0, 1120.0, 1750.0, 2240.0, 2850.0, 3360.0],
		"rivers": [Vector2(203, 218), Vector2(389, 411), Vector2(1777, 1791), Vector2(3020, 3037)],
		"wood": 389.0, "barn": 104.0, "pine": 1110.0,
		"crests": [332.0, 1470.0, 2692.0], "gravel": [94.0, 520.0, 1480.0, 2520.0, 3430.0],
		# Centre, half-length, peak curvature (1/m). Trapezoids have smooth ramps.
		"turns": [
			Vector3(163, 25, 0.013), Vector3(266, 32, -0.027), Vector3(447, 27, 0.022),
			Vector3(616, 22, 0.018), Vector3(711, 24, -0.022), Vector3(838, 23, -0.046),
			Vector3(918, 26, 0.030), Vector3(1085, 35, 0.019), Vector3(1252, 31, -0.023),
			Vector3(1366, 23, 0.018), Vector3(1568, 34, -0.021), Vector3(1670, 29, 0.023),
			Vector3(1846, 28, 0.023), Vector3(1980, 28, -0.039), Vector3(2086, 22, 0.026),
			Vector3(2246, 27, -0.014), Vector3(2358, 30, 0.026), Vector3(2473, 21, -0.027),
			Vector3(2646, 28, 0.023), Vector3(2787, 32, -0.024), Vector3(2928, 24, 0.016),
			Vector3(3141, 26, -0.025), Vector3(3251, 25, 0.026), Vector3(3387, 24, 0.028),
			Vector3(3520, 30, -0.027), Vector3(3636, 22, -0.019), Vector3(3721, 25, 0.025),
		],
		"forks": [
			{"at": 831.0, "from": 815.0, "side": 1.0, "length": 35.0, "cliff": true, "gate": 855.0},
			{"at": 1981.0, "from": 1952.0, "side": 1.0, "length": 30.0, "cliff": false},
		],
		"marks": [
			[0.0, "start", "Старт", "Прямо от старта"],
			[104.0, "barn", "Красный амбар", "Мимо красного амбара"],
			[203.0, "ford", "Лесной брод", "Сбрось перед бродом"],
			[389.0, "bridge", "Деревянный мост", "Мост узкий, держись середины"],
			[831.0, "fork", "Гребень кордона", "Острый левый через шлагбаум. Прямо обрыв!"],
			[1110.0, "pine", "Старая сосна", "Старая сосна у обочины"],
			[1777.0, "ford", "Каменистый брод", "Брод, рыхлые края"],
			[1981.0, "fork", "Лесовозный съезд", "Лево по трассе. Прямо лесовозный тупик"],
			[3020.0, "ford", "Дальний брод", "Отпусти газ перед бродом"],
			[3860.0, "finish", "Финиш", "Финиш прямо"],
		],
	},
	{
		"title": "Мокрая просека", "length": 3620.0, "rain": true, "seed": 79087,
		"checkpoints": [0.0, 510.0, 970.0, 1510.0, 2160.0, 2660.0, 3200.0],
		"rivers": [Vector2(340, 355), Vector2(1124, 1143), Vector2(2340, 2362), Vector2(3160, 3174)],
		"wood": 2340.0, "barn": 1230.0, "pine": 2750.0,
		"crests": [542.0, 1370.0, 2920.0], "gravel": [174.0, 548.0, 1308.0, 2698.0, 3230.0],
		"turns": [
			Vector3(92, 30, -0.015), Vector3(228, 26, 0.023), Vector3(390, 24, -0.026),
			Vector3(597, 23, 0.045), Vector3(691, 27, -0.024), Vector3(821, 31, -0.023),
			Vector3(947, 21, 0.028), Vector3(1040, 23, 0.017), Vector3(1190, 25, -0.023),
			Vector3(1322, 26, 0.022), Vector3(1459, 23, -0.028), Vector3(1578, 29, 0.026),
			Vector3(1728, 24, 0.030), Vector3(1831, 27, -0.024), Vector3(1955, 25, -0.027),
			Vector3(2073, 30, 0.027), Vector3(2218, 26, -0.019), Vector3(2414, 27, 0.028),
			Vector3(2519, 22, -0.039), Vector3(2618, 26, 0.025), Vector3(2760, 25, 0.021),
			Vector3(2865, 25, -0.024), Vector3(3005, 26, -0.021), Vector3(3093, 24, 0.028),
			Vector3(3255, 30, -0.025), Vector3(3406, 26, 0.027), Vector3(3504, 24, -0.019),
		],
		"forks": [
			{"at": 591.0, "from": 574.0, "side": -1.0, "length": 36.0, "cliff": true, "gate": 615.0},
			{"at": 2522.0, "from": 2494.0, "side": 1.0, "length": 33.0, "cliff": false},
		],
		"marks": [
			[0.0, "start", "Старт", "Дождь, держи запас на торможение"],
			[340.0, "ford", "Затопленная колея", "Вода в колее, держи ровно"],
			[591.0, "fork", "Вырубка на гребне", "Острый правый через шлагбаум. Прямо обрыв!"],
			[1124.0, "ford", "Брод у низины", "Перед бродом сбрось, выход скользкий"],
			[1230.0, "barn", "Лесная сторожка", "Мимо тёмной сторожки"],
			[2340.0, "bridge", "Мокрый мост", "Мокрый настил, строго по центру"],
			[2522.0, "fork", "Дорога к штабелям", "Острый левый, прямо закрытый лесовозный съезд"],
			[2750.0, "pine", "Высокая ель", "Высокая ель у обочины"],
			[3160.0, "ford", "Излучина ручья", "Последний брод, выход по центру"],
			[3620.0, "finish", "Финиш", "Финиш прямо"],
		],
	},
]

static var active_id := 0


static func select_stage(id: int) -> void:
	if id >= 0 and id < STAGES.size():
		active_id = id


static func config(id := -1) -> Dictionary:
	return STAGES[active_id if id < 0 else clampi(id, 0, STAGES.size() - 1)]


static func length_m(id := -1) -> float:
	return config(id).length


static func title(id := -1) -> String:
	return config(id).title


static func rain(id := -1) -> bool:
	return config(id).rain


static func notes(id := -1) -> Array[Dictionary]:
	var data := config(id)
	var result: Array[Dictionary] = []
	for mark: Array in data.marks:
		result.append({"at": mark[0], "kind": mark[1], "label": mark[2], "call": mark[3]})
	for turn: Vector3 in data.turns:
		var at := turn.x - turn.y
		var near_landmark := false
		for mark: Array in data.marks:
			if absf(float(mark[0]) - at) < 34.0:
				near_landmark = true
				break
		if near_landmark:
			continue
		var side := "Правый" if turn.z > 0.0 else "Левый"
		var severity := "пологий" if absf(turn.z) < 0.022 else "крутой"
		if absf(turn.z) >= 0.036:
			severity = "острый"
		var call := "%s %s" % [side, severity]
		result.append({"at": at, "kind": "right" if turn.z > 0.0 else "left", "label": call, "call": call})
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.at < b.at)
	return result


static func checkpoints(id := -1) -> Array:
	return config(id).checkpoints


static func road_half_width(metres: float, id := -1) -> float:
	var bridge := float(config(id).wood)
	var pinch := smoothstep(bridge - 9.0, bridge, metres) * (1.0 - smoothstep(bridge + 24.0, bridge + 32.0, metres))
	var width := 3.30 + 0.22 * sin(metres * 0.015) + 0.16 * sin(metres * 0.051)
	return lerpf(width, 2.65, pinch)


static func surface_at(metres: float, id := -1) -> String:
	var data := config(id)
	for interval: Vector2 in data.rivers:
		if metres >= interval.x and metres < interval.y:
			return "wood" if interval.x == data.wood else "water"
		if interval.x != data.wood and metres >= interval.y and metres < interval.y + 60.0:
			return "mud"
	if data.rain and sin(metres * 0.014 + 0.65) > 0.37:
		return "mud"
	return "gravel"
