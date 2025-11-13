extends TextureProgressBar

@export var player: CharacterBody2D

func _ready():
	if not is_instance_valid(player):
		player = get_tree().get_first_node_in_group("player") as CharacterBody2D

	if is_instance_valid(player):
		call_deferred("_initialize_bar")

func _initialize_bar():
	if not is_instance_valid(player):
		return

	max_value = player.maxStamina
	value = player.currentStamina

	if not player.staminaChanged.is_connected(_on_player_stamina_changed):
		player.staminaChanged.connect(_on_player_stamina_changed)

func _on_player_stamina_changed():
	if not is_instance_valid(player):
		return
	value = player.currentStamina
