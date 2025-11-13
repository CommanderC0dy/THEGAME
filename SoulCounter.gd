extends Node
@onready var game_manager: Node = %GameManager
@onready var soul_label: Label = $SoulLabel

func _ready():
	game_manager.souls_changed.connect(_on_souls_changed)
	_on_souls_changed(game_manager.soul)

func _on_souls_changed(new_value: int):
	soul_label.text = str(new_value)
