extends TextureProgressBar

# Expose the player node slot in the inspector.
@export var player: CharacterBody2D

func _ready():
	# If the player was not manually set in the editor (via drag-and-drop), 
	# attempt to find them using the "player" group. This is the most robust method.
	if not is_instance_valid(player):
		player = get_tree().get_first_node_in_group("player") as CharacterBody2D
			
	# Proceed only if a valid player node exists.
	if is_instance_valid(player):
		# CRITICAL FIX: Use call_deferred to wait until the Player's @onready 
		# health variables are fully initialized, preventing timing errors.
		call_deferred("_initialize_bar")

func _initialize_bar():
	# This function runs on the next frame, guaranteeing the Player's state is ready.
	
	if not is_instance_valid(player):
		return
		
	# Set the health bar's maximum value to the player's maximum health
	max_value = player.maxHealth
	
	# Set the initial value immediately
	value = player.currentHealth
	
	# Connect to the signal in the Player script
	if not player.healthChanged.is_connected(_on_player_health_changed):
		player.healthChanged.connect(_on_player_health_changed)


func _on_player_health_changed():
	if not is_instance_valid(player):
		return

	# Set the health bar's current value directly to the player's current health
	value = player.currentHealth
