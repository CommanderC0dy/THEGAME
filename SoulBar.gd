extends TextureProgressBar

@onready var game_manager = GameManager

func _ready():
	call_deferred("_initialize_bar")

func _initialize_bar():
	if not is_instance_valid(game_manager):
		return

	max_value = 100
	value = 0

	if not game_manager.souls_changed.is_connected(_on_souls_changed):
		game_manager.souls_changed.connect(_on_souls_changed)
	if not game_manager.souls_filled.is_connected(_on_souls_filled):
		game_manager.souls_filled.connect(_on_souls_filled)

func _on_souls_changed(_current: int, percent: float):
	value = percent * max_value

func _on_souls_filled():
	modulate = Color(1, 0.9, 0.6)
	await get_tree().create_timer(0.5).timeout
	modulate = Color(1, 1, 1)
