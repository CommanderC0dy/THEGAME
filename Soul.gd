extends Area2D

func _on_body_entered(_body):
	GameManager.add_soul(1)
	queue_free()
