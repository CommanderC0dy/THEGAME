# Bullet.gd
extends CharacterBody2D

var speed = 1500.0
var damage = 10
var direction_vector = Vector2.ZERO 

# This function is called by the Player script when the bullet is spawned
func set_initial_direction(facing_direction: float):
	# Sets the travel direction (e.g., Vector2(1, 0) or Vector2(-1, 0))
	direction_vector = Vector2(facing_direction, 0)

func _physics_process(_delta):
	velocity = direction_vector * speed
	
	var collision_count = move_and_slide()

	for i in range(collision_count):
		var collision_data = get_slide_collision(i)
		var body = collision_data.get_collider()
		
		# Assuming enemies have a 'take_damage' method
		if body.has_method("take_damage"):
			body.take_damage(damage)
		
		# Destroy the bullet after hitting anything solid/damagable
		queue_free()
		return
