# HealthPickup.gd
extends Area2D

@export var heal_amount := 1

#func _ready():
	#connect("body_entered", Callable(self, "_on_body_entered"))

func _on_body_entered(body):
	if body.is_in_group("player"):  # safer than checking by name
		if body.has_method("add_health"):
			body.add_health(heal_amount)
		queue_free()
