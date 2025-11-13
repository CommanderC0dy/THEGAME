extends Area2D

@onready var animation_player: AnimationPlayer = $AnimationPlayer

func _on_body_entered(_body):
	GameManager.double_jump_unlocked = true
	animation_player.play("pickup")
	queue_free()
	$"../../StaticBody2D".queue_free()
