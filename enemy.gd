extends CharacterBody2D

@onready var animated_sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var patrol_start: Marker2D = $PatrolStart
@onready var patrol_end: Marker2D = $PatrolEnd

const SPEED: float = 20.0
const REVERSAL_LEEWAY: float = 5.0

var max_health: int = 50
var current_health: int = 50
var is_dead: bool = false

var direction: float = 1.0
var target_x: float = 0.0

var start_pos_x: float = 0.0
var end_pos_x: float = 0.0

func _ready():
	start_pos_x = patrol_start.global_position.x
	end_pos_x = patrol_end.global_position.x
	
	if start_pos_x < end_pos_x:
		target_x = end_pos_x
	else:
		target_x = start_pos_x
	
	if target_x < global_position.x:
		direction = -1
		animated_sprite.flip_h = true
	else:
		direction = 1
		animated_sprite.flip_h = false

	animated_sprite.animation_finished.connect(_on_animated_sprite_animation_finished)
	# Start with the walk animation
	animated_sprite.play("walk")

func _physics_process(_delta: float):
	# 1. Stop movement and animation logic if dead or currently hurt
	if is_dead or animated_sprite.animation == "hurt":
		velocity.x = 0
		move_and_slide()
		return
		
	var distance_to_target = abs(global_position.x - target_x)
	
	if distance_to_target < REVERSAL_LEEWAY:
		
		if is_equal_approx(target_x, end_pos_x):
			target_x = start_pos_x
			direction = -1
			animated_sprite.flip_h = true
		
		elif is_equal_approx(target_x, start_pos_x):
			target_x = end_pos_x
			direction = 1
			animated_sprite.flip_h = false
	
	velocity.x = direction * SPEED
	move_and_slide()

	# 2. Ensure the "walk" animation is playing during movement
	if velocity.x != 0 and animated_sprite.animation != "walk":
		animated_sprite.play("walk")
	# (You can add an 'idle' state check here if your enemy sometimes stands still)

func take_damage(amount: int):
	if is_dead:
		return
		
	current_health -= amount
	
	if current_health <= 0:
		is_dead = true
		animated_sprite.play("death")
	else:
		# Play the non-looping hurt animation
		animated_sprite.play("hurt")
		
func die():
	pass

## The Fix is here:
func _on_animated_sprite_animation_finished():
	var finished_animation_name = animated_sprite.animation
	
	if finished_animation_name == "death":
		# Enemy is finished dying, remove it
		queue_free()
		
	elif finished_animation_name == "hurt" and not is_dead:
		# Hurt animation is finished, resume walking
		# Since movement in _physics_process is stopped while hurt, 
		# we restart the movement animation here.
		if direction != 0:
			animated_sprite.play("walk")
		else:
			# Use "idle" if the enemy wasn't moving (e.g., if target_x == global_position.x)
			animated_sprite.play("idle")
