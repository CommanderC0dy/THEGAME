extends Area2D

@onready var timer = $Timer

func _on_body_entered(body):
	if body.is_in_group("player"):  # Make sure only the player triggers it
		print("You died")
		body._die()  # Call the player's death function

		Engine.time_scale = 0.5
		timer.start()

func _on_timer_timeout() -> void:
	Engine.time_scale = 1
	get_tree().reload_current_scene()
