extends Node3D

## Köylü: yanına gidince konuşulur; bekleyen görev varsa başında "!" görünür.

const CharModel = preload("res://scripts/core/char_model.gd")

var npc_id: String
var model_name: String
var title: String
var reach: float = 3.2
var _model: CharModel
var _mark: Label3D
var _tick: float = 0.0


func _ready() -> void:
	add_to_group("interactables")
	add_to_group("npcs")
	_model = CharModel.new()
	add_child(_model)
	_model.setup(model_name, 1.9)
	for mi: Node in _model.find_children("*", "GeometryInstance3D", true, false):
		(mi as GeometryInstance3D).visibility_range_end = 70.0
	var name_label := Label3D.new()
	name_label.text = title
	name_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	name_label.font_size = 40
	name_label.outline_size = 10
	name_label.pixel_size = 0.007
	name_label.position.y = 2.25
	name_label.visibility_range_end = 30.0
	add_child(name_label)
	_mark = Label3D.new()
	_mark.text = "!"
	_mark.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_mark.font_size = 150
	_mark.outline_size = 28
	_mark.pixel_size = 0.007
	_mark.modulate = Color(1.0, 0.84, 0.25)
	_mark.position.y = 2.9
	_mark.visible = false
	add_child(_mark)


func _process(delta: float) -> void:
	_tick += delta
	if _tick < 0.3:
		return
	_tick = 0.0
	_mark.visible = Progress.story_ready(npc_id)
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player != null:
		var to: Vector3 = player.global_position - global_position
		if Vector2(to.x, to.z).length() < 9.0:
			_model.rotation.y = atan2(-to.x, -to.z)


func prompt() -> String:
	return "Konuş"


func interact(hud: Node) -> void:
	_model.act("Interact", 1.2)
	var talk: Dictionary = Progress.talk(npc_id)
	hud.call("open_talk", title, talk["lines"])
