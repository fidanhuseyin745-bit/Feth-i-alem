extends RefCounted

## Takımdaki üç kahraman ve element tepkimeleri.

const LIST: Array[Dictionary] = [
	{"id": "mete", "name": "Mete Han", "model": "mete", "height": 2.1, "tint": Color(0.95, 0.76, 0.48),
		"element": "gok", "hp": 130.0, "damage": 24.0, "ranged": false, "cooldown": 0.42,
		"skill": "Gök Darbesi", "skill_cd": 6.0, "burst": "Yada Fırtınası"},
	{"id": "umay", "name": "Umay", "model": "umay", "height": 1.95, "tint": Color(1.0, 0.86, 0.8),
		"element": "od", "hp": 95.0, "damage": 20.0, "ranged": true, "cooldown": 0.6,
		"skill": "Od Çemberi", "skill_cd": 7.0, "burst": "Gök Taşı"},
	{"id": "asena", "name": "Asena", "model": "asena", "height": 2.0, "tint": Color(0.78, 0.95, 0.8),
		"element": "yel", "hp": 105.0, "damage": 17.0, "ranged": true, "cooldown": 0.45,
		"skill": "Yel Kasırgası", "skill_cd": 8.0, "burst": "Ok Yağmuru"},
]

const COLORS: Dictionary = {
	"gok": Color(0.55, 0.75, 1.0),
	"od": Color(1.0, 0.5, 0.18),
	"yel": Color(0.45, 0.95, 0.7),
}

# İki farklı element üst üste gelince ek hasar
const REACTIONS: Dictionary = {
	"gok+od": "PATLAMA",
	"od+yel": "HARLAMA",
	"gok+yel": "BORAN",
}
const REACTION_BONUS: float = 1.7


static func reaction(a: String, b: String) -> String:
	var pair: Array[String] = [a, b]
	pair.sort()
	return str(REACTIONS.get(pair[0] + "+" + pair[1], ""))
