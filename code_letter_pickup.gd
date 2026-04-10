extends Area3D
class_name CodeLetterPickup

@export var letter: String = "A"

@onready var label_3d: Label3D = $Label3D

func _ready() -> void:
	letter = _normalized_letter(letter)
	_refresh_label()

func _process(delta: float) -> void:
	rotate_y(delta * 1.25)

func _refresh_label() -> void:
	label_3d.text = letter

func _normalized_letter(value: String) -> String:
	var next_letter := value.strip_edges().to_upper()
	if next_letter.is_empty():
		return "A"
	return next_letter.substr(0, 1)
