extends AnimatedSprite2D

func _ready():
	# Play the animation
	play("FireSlashAttack1")

	# Connect to the animation_finished signal to delete the node when done
	animation_finished.connect(self._on_animation_finished)

func _on_animation_finished():
	# Delete the node after the animation finishes
	queue_free()
