extends Node

@onready var enemies_container = $Enemies

func _ready():
	# Count how many enemies are in this level
	var enemy_count = enemies_container.get_child_count()

	# Set the soul requirement in the global GameManager
	GameManager.souls_required = enemy_count
	GameManager.reset_souls()

	# Connect to the souls_filled signal if not already connected
	if not GameManager.is_connected("souls_filled", Callable(self, "_on_souls_filled")):
		GameManager.connect("souls_filled", Callable(self, "_on_souls_filled"))

func _on_souls_filled():
	print("All souls collected! Proceeding to next level...")
	# Example:
	#get_tree().change_scene_to_file("res://Levels/Level2.tscn")
