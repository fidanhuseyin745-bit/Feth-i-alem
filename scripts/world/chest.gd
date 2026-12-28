extends Node3D

## Haritaya saklanmış hazine sandığı.

const Build = preload("res://scripts/world/build.gd")

var index: int
var reach: float = 3.0
var _spark: Label3D


func _ready() -> void:
	Build.place(self, "hazine", Vector3.ZERO, 4.0, float(index), false)
	if Progress.chests.has(index):
		visible = false
		return
	add_to_group("interactables")
	_spark = Label3D.new()
	_spark.text = "✦"
	_spark.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_spark.font_size = 96
	_spark.outline_size = 16
	_spark.pixel_size = 0.009
	_spark.modulate = Color(1.0, 0.84, 0.3)
	_spark.position.y = 1.7
	_spark.visibility_range_end = 70.0
	add_child(_spark)


func prompt() -> String:
	return "Aç"


func interact(_hud: Node) -> void:
	Progress.open_chest(index)
	Sfx.play("zafer", -8.0, 0.0)
	remove_from_group("interactables")
	visible = false
