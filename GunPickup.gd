extends Area2D

const FLOAT_HEIGHT: float = 5.0
const FLOAT_DURATION: float = 1.0

func _ready():
	# 1. Create a persistent Tween
	var tween = create_tween()
	
	# Set the loop mode to make it repeat indefinitely
	tween.set_loops()
	
	# 2. Animate DOWN (from resting position to FLOAT_HEIGHT below)
	tween.tween_property(
		$Sprite2D,             # Target the Sprite2D child for movement
		"position:y",          # Animate the local Y position
		FLOAT_HEIGHT,          # Move down by FLOAT_HEIGHT pixels
		FLOAT_DURATION         # Time to complete the DOWN movement
	).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	
	# 3. Animate UP (from FLOAT_HEIGHT back to the original resting position of 0)
	tween.tween_property(
		$Sprite2D,             # Target the Sprite2D child
		"position:y",          # Animate the local Y position
		0.0,                   # Move back up to 0 (the starting position)
		FLOAT_DURATION         # Time to complete the UP movement
	).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	
	
func _on_body_entered(body: Node2D) -> void:

	if body.is_in_group("player"):
		
		# 1. Call the equip function on the player
		if body.has_method("equip_weapon"):
			body.equip_weapon()
			
			# 2. Remove the pickup item from the world
			queue_free()
