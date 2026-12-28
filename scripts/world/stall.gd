extends Node3D

## Pazar tezgâhı: alım satım.

var village: String
var reach: float = 4.5


func _ready() -> void:
	add_to_group("interactables")


func prompt() -> String:
	return "Pazar"


func interact(hud: Node) -> void:
	hud.call("open_market", village)
