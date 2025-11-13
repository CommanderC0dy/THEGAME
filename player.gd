extends CharacterBody2D

const SPEED = 120.0
const JUMP_VELOCITY = -300
const COYOTE_TIME = 0.17
const BULLET_SCENE = preload("res://Scenes/Bullet.tscn")
const RECOIL_PULLBACK: float = -10.0
const RECOIL_DURATION: float = 0.09
const GUN_OFFSET: float = 3.0
const MELEE_DAMAGE = 10
const ATTACK_SPEED_FACTOR = 0.1
const heart = 1
const DASH_SPEED = 250.0
const DASH_DURATION = 0.2
const DASH_COOLDOWN = 0
const HURT_DURATION: float = 0.35
const KNOCKBACK_FORCE: Vector2 = Vector2(-80, -80)
const SHAKE_ATTACK_1: float = 3.5 # Light shake for quick attacks
const SHAKE_ATTACK_3: float = 5 # Heavy shake for charged/powerful attacks
const SHAKE_DECAY_QUICK: float = 8.0 # Fast fade for quick hits/gunfire
const SHAKE_DECAY_HEAVY: float = 5 # Slow fade for heavy hits
const SHAKE_DECAY_HURT: float = 7.0 # Medium fade for taking damage
const BLOOD_BURST_SCENE = preload("res://Scenes/SecondBlood.tscn")
signal healthChanged
const exposion1_scene = preload("res://Scenes/explosion_1.tscn")
const FireSlashAttack1 = preload("res://Scenes/FireSlashAttack1.tscn")
const BLOCK_SPEED_FACTOR: float = 0.25  # 25% of normwal speed while blocking

@export var maxHealth: int = 3
@export var attack1_damage: int = 10
@export var attack2_damage: int = 15
@export var attack3_damage: int = 20
@export var attack3_hold_threshold: float = 0.1
@export var maxStamina: float = 100.0
@export var staminaRegenRate: float = 15.0  # per second
@onready var currentStamina: float = maxStamina

# How much stamina each action consumes
@export var dashStaminaCost: float = 30.0
@export var attackStaminaCost: float = 20.0
@export var blockStaminaCost: float = 10.0


@onready var dash_cooldown_timer = $DashCooldownTimer
@onready var currentHealth: int = maxHealth
@onready var muzzle = $Muzzle
@onready var fire_rate_timer = $FireRateTimer
@onready var equipped_gun_sprite = $Muzzle/GunSprite2D
@onready var animated_sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var sword_area: Area2D = $AnimatedSprite2D/Area2D
@onready var sword_collisions := [
	$AnimatedSprite2D/Area2D/SwordCollision,
	$AnimatedSprite2D/Area2D/SwordCollision3
]

enum {
	STATE_NORMAL,
	STATE_ATTACKING,
	STATE_HURT,
	STATE_DASHING,
	STATE_BLOCKING,
	STATE_DEAD,
	MOVE_DOWN
}

var is_blocking: bool = false
var block_damage_reduction: float = 0.7  # 70% damage reduction when blocking
enum ShakeType {
	Random,
	Noise,
	Sway
}

var state = STATE_NORMAL
var is_dashing: bool = false
var dash_velocity: Vector2 = Vector2.ZERO
var current_attack_damage: int = 0
var jump_count: int = 0
var coyote_time_remaining: float = 0.0
var has_weapon: bool = false
var direction_facing: float = 1.0
var melee_hold_time: float = 0.0
var hurt_time_remaining: float = 0.0
var camera_shake_node: Node2D = null


signal staminaChanged

func _ready() -> void:
	# connect animation signals safely
	if is_instance_valid(animated_sprite):
		animated_sprite.animation_finished.connect(_on_animated_sprite_animation_finished)
		# NOTE: The 'frame_changed' signal connection was causing an error because it was likely
		# already connected via the editor's Node panel. The manual connection has been removed 
		# to resolve the "Signal... is already connected" error.
		if animated_sprite.has_signal("frame_changed"):
			# animated_sprite.frame_changed.connect(_on_animated_sprite_2d_frame_changed) <-- Removed this line
			pass
			
	GameManager.setup_level($"../Enemies")
	# connect sword area signals
	if is_instance_valid(sword_area) and sword_area.has_signal("body_entered"):
		sword_area.body_entered.connect(_on_sword_collision_body_entered)

	# Make sure sword collisions start disabled
	disable_sword_hitbox()
	var shake_nodes = get_tree().get_nodes_in_group("camera_shake_root")
	if shake_nodes.size() > 0:
		camera_shake_node = shake_nodes[0]
	else:
		# Fallback: Try to find a node named "CameraShake" if not in a group
		camera_shake_node = get_parent().find_child("CameraShakeNode")

	if camera_shake_node == null:
		print("Warning: Camera Shake Node not found. Screen shake disabled.")
		
func _trigger_screen_shake(strength: float, shake_type_enum: int = ShakeType.Noise, decay_rate: float = -1.0) -> void:
	if is_instance_valid(camera_shake_node) and camera_shake_node.has_method("trigger_shake"):
		# Pass the new decay_rate argument to the camera's trigger_shake function
		camera_shake_node.trigger_shake(strength, shake_type_enum, decay_rate)
		
func take_damage(amount: int, attacker_global_pos: Vector2 = Vector2.ZERO) -> void:
	if state in [STATE_DEAD, STATE_DASHING]:
		return

	if state == STATE_BLOCKING:
		# Reduce damage
		amount = int(amount * (1.0 - block_damage_reduction))

		# Optional: trigger small block-hit screen shake
		if amount > 0:
			_trigger_screen_shake(2.0, ShakeType.Random, SHAKE_DECAY_QUICK)
		else:
			_trigger_screen_shake(2.0, ShakeType.Random, SHAKE_DECAY_QUICK)
	
	if amount <= 0:
		return

	currentHealth -= amount
	currentHealth = max(0, currentHealth)
	healthChanged.emit()
	
	if currentHealth <= 0:
		_die()
		return

	_trigger_screen_shake(2.0, ShakeType.Random, SHAKE_DECAY_HURT)
	_cancel_attack_immediately()

	state = STATE_HURT
	hurt_time_remaining = HURT_DURATION
	if is_instance_valid(animated_sprite):
		animated_sprite.play("hurt")

	# Apply knockback
	if attacker_global_pos != null:
		var dir = sign(global_position.x - attacker_global_pos.x)
		await get_tree().create_timer(0.15).timeout
		velocity.x = KNOCKBACK_FORCE.x * dir
		velocity.y = KNOCKBACK_FORCE.y
	else:
		await get_tree().create_timer(0.15).timeout
		velocity.x = KNOCKBACK_FORCE.x * -direction_facing
		velocity.y = KNOCKBACK_FORCE.y




func _die() -> void:
	print("Player defeated!")
	state = STATE_DEAD
	_trigger_screen_shake(2.0, ShakeType.Random, SHAKE_DECAY_HURT)

	if is_instance_valid(animated_sprite):
		animated_sprite.play("die")
	# stop movement
	velocity = Vector2.ZERO

# Called when animated sprite frame changes: enable/disable hitboxes at frames
func _on_animated_sprite_2d_frame_changed() -> void:
	if not is_instance_valid(animated_sprite):
		return
	var current_anim = animated_sprite.animation
	var current_frame = animated_sprite.frame

	match current_anim:
		"Attack1":
			# frames 2-3 are active hit frames (your original logic)
			if current_frame in [2, 3]:
				enable_sword_hitbox(attack1_damage, 0)
			if current_frame == 2:
				_trigger_screen_shake(SHAKE_ATTACK_1, ShakeType.Noise, SHAKE_DECAY_QUICK)
			else:
				disable_sword_hitbox()
		"Attack3":
			if current_frame in [7, 8]:
				enable_sword_hitbox(attack3_damage, 1)
			if current_frame == 7:
				_trigger_screen_shake(SHAKE_ATTACK_3, ShakeType.Noise, SHAKE_DECAY_HEAVY)
			else:
				disable_sword_hitbox()
		_:
			# any other animation should not have active hitbox
			# (defensive)
			# use deferred call to avoid modifying CollisionShapes during physics callback
			call_deferred("disable_sword_hitbox")

func _physics_process(delta: float) -> void:
	# Update timers and state timeouts
	if state == STATE_DEAD:
		velocity = Vector2.ZERO
		move_and_slide()
		return

	# Hurt countdown
	if state == STATE_HURT:
		hurt_time_remaining -= delta
		# During hurt, prevent player-driven horizontal movement but let physics/knockback continue
		if hurt_time_remaining <= 0.0:
			# Recover from hurt
			state = STATE_NORMAL
			disable_sword_hitbox()
			if is_on_floor():
				var dir := Input.get_axis("move_left", "move_right")
				if dir != 0.0:
					animated_sprite.play("run")
				else:
					animated_sprite.play("idle")
			else:
				animated_sprite.play("jump")

	# Gravity & coyote time
	if not is_on_floor():
		velocity += get_gravity() * delta

	if is_on_floor():
		jump_count = 0
		coyote_time_remaining = COYOTE_TIME
	else:
		coyote_time_remaining -= delta

	# Jump Input
	if Input.is_action_just_pressed("jump") and state != STATE_DEAD:
		if is_on_floor() or coyote_time_remaining > 0.0:
			velocity.y = JUMP_VELOCITY
			jump_count = 1
			coyote_time_remaining = 0.0
			$AutoClimb.disabled = true
			
	if Input.is_action_just_pressed("move_down") && is_on_floor():
		position.y += 6
		state = MOVE_DOWN
		
		
# Dash Input
	if Input.is_action_just_pressed("Dash") and state not in [STATE_HURT, STATE_DEAD, STATE_BLOCKING]:
		_dash()

	
	# --- Movement & Blocking ---
	var direction := Input.get_axis("move_left", "move_right")
	var speed_factor = ATTACK_SPEED_FACTOR if state == STATE_ATTACKING else 1.0

	if is_dashing:
		velocity.x = dash_velocity.x
		if is_on_floor():
			velocity.y = 0.0
	elif state == STATE_BLOCKING:
		# Slow movement while blocking
		if direction != 0:
			velocity.x = direction * SPEED * BLOCK_SPEED_FACTOR
			animated_sprite.flip_h = direction < 0
			direction_facing = sign(direction)
			if is_instance_valid(sword_area):
				sword_area.scale.x = direction_facing
		else:
			velocity.x = move_toward(velocity.x, 0, SPEED * BLOCK_SPEED_FACTOR * delta * 10)
	else:
		if state == STATE_HURT:
			velocity.x = move_toward(velocity.x, 0, 50 * delta)
		else:
			if direction != 0:
				velocity.x = direction * SPEED * speed_factor
				animated_sprite.flip_h = direction < 0
				$AnimatedSprite2D/StairChecker.scale.x = sign(velocity.x)
				direction_facing = sign(direction)
				if is_instance_valid(sword_area):
					sword_area.scale.x = direction_facing
				if is_on_floor() and state == STATE_NORMAL:
					animated_sprite.play("run")
			else:
				velocity.x = move_toward(velocity.x, 0, SPEED * speed_factor * delta * 10)
				if is_on_floor() and state == STATE_NORMAL:
					animated_sprite.play("idle")

	# --- Blocking Input ---
# --- Blocking Input ---
	if state not in [STATE_HURT, STATE_DEAD, STATE_DASHING, STATE_ATTACKING]:
		if Input.is_action_pressed("Block"):
			# Drain stamina per second
			if drain_stamina(blockStaminaCost * delta):
				# Only enter blocking state if not already blocking
				if state != STATE_BLOCKING:
					state = STATE_BLOCKING
					is_blocking = true
					if is_instance_valid(animated_sprite):
						animated_sprite.play("block")
			else:
				# Not enough stamina: cancel block
				if state == STATE_BLOCKING:
					state = STATE_NORMAL
					is_blocking = false
					if is_on_floor():
						animated_sprite.play("idle")
					else:
						animated_sprite.play("jump")
		else:
			# Player released the block button: cancel block
			if state == STATE_BLOCKING:
				state = STATE_NORMAL
				is_blocking = false
				if is_on_floor():
					animated_sprite.play("idle")
				else:
					animated_sprite.play("jump")


	# Weapon visuals
	if has_weapon:
		muzzle.scale.x = direction_facing
		muzzle.position.x = direction_facing * GUN_OFFSET

	# Jump animation
	if not is_on_floor() and state == STATE_NORMAL and not is_dashing:
		animated_sprite.play("jump")

	# Melee input
	if state == STATE_NORMAL:
		if Input.is_action_just_pressed("Melee1"):
			melee_hold_time = 0.0
			_start_melee_attack(3)
		elif Input.is_action_pressed("Melee1") and animated_sprite.animation == "Attack3":
			melee_hold_time += delta
		elif Input.is_action_just_pressed("Melee"):
			melee_hold_time = 0.0
			_start_melee_attack(1)

	if state == STATE_ATTACKING and animated_sprite.animation == "Attack3" and Input.is_action_just_released("Melee1"):
		if animated_sprite.frame < 1:
			animated_sprite.stop()
			_cancel_attack_immediately()
			if is_on_floor():
				animated_sprite.play("idle")
			else:
				animated_sprite.play("jump")

	# Shooting
	if Input.is_action_just_pressed("Shoot") and has_weapon and state == STATE_NORMAL:
		if fire_rate_timer.is_stopped():
			shoot()
	# Regenerate stamina every frame
	if currentStamina < maxStamina:
		currentStamina += staminaRegenRate * delta
		currentStamina = min(currentStamina, maxStamina)
		staminaChanged.emit()  # optional, to update UI

	

	move_and_slide()

	
	if direction and velocity.y >= 0.0:
		var next_tostair = not %TopCheck.is_colliding() and $%StairCheck.is_colliding()
		$AutoClimb.disabled = not next_tostair
	
	
func _start_melee_attack(attack_number := 1) -> void:
	# Check stamina first
	if not drain_stamina(attackStaminaCost):
		return  # Not enough stamina, cancel attack

	# existing code...
	state = STATE_ATTACKING
	match attack_number:
		1:
			if is_instance_valid(animated_sprite):
				animated_sprite.play("Attack1")
		3:
			if is_instance_valid(animated_sprite):
				animated_sprite.play("Attack3")


func enable_sword_hitbox(damage: int, attack_index: int) -> void:
	current_attack_damage = damage
	for i in range(sword_collisions.size()):
		var col = sword_collisions[i]
		if is_instance_valid(col):
			col.disabled = (i != attack_index)

# Disable hitbox safely
func disable_sword_hitbox() -> void:
	for collision in sword_collisions:
		if is_instance_valid(collision):
			collision.call_deferred("set_disabled", true)

# Immediately cancel attack state and hitboxes (safely)
func _cancel_attack_immediately() -> void:
	# Clear attack state if we were attacking
	if state == STATE_ATTACKING:
		state = STATE_HURT if hurt_time_remaining > 0 else STATE_NORMAL
	# Stop the attack animation to avoid stuck flags
	if is_instance_valid(animated_sprite) and (animated_sprite.animation.begins_with("Attack")):
		# stop the attack animation and defer to whatever will play (hurt or idle)
		animated_sprite.stop()
	call_deferred("disable_sword_hitbox")

func _on_animated_sprite_animation_finished() -> void:
	if not is_instance_valid(animated_sprite):
		return

	var finished_anim = animated_sprite.animation

	if finished_anim == "die":
		# reload scene or handle death end
		if get_tree().current_scene:
			get_tree().call_deferred("reload_current_scene")
		return

	# If finishing an attack, clear attack state if not hurt
	if finished_anim.begins_with("Attack"):
		# only clear attack if we are not hurt or dead (hurt overrides)
		if state != STATE_HURT and state != STATE_DEAD:
			state = STATE_NORMAL
		call_deferred("disable_sword_hitbox")

	# Finished hurt: handled in _physics_process by hurt_time_remaining
	# but ensure consistency if animation finished before timer
	if finished_anim == "hurt":
		# If hurt animation finished but hurt_time_remaining still > 0, keep state but set animation to idle/jump as appropriate
		if state != STATE_DEAD and hurt_time_remaining <= 0.0:
			state = STATE_NORMAL
			if is_on_floor():
				animated_sprite.play("idle")
			else:
				animated_sprite.play("jump")

func _on_sword_collision_body_entered(body: Node2D) -> void:
	# Only apply damage during attack state
	if state != STATE_ATTACKING:
		return
	if current_attack_damage <= 0:
		return
	if body.has_method("take_damage"):
		# Deliver current attack damage
		body.take_damage(current_attack_damage)
		
		# Spawn blood at the enemy's center instead of sword's tip
		var impact_position: Vector2 = body.global_position
		if body.has_node("CollisionShape2D"):
			var shape_node = body.get_node("CollisionShape2D") as CollisionShape2D
			impact_position = body.to_global(shape_node.position)
		
		var hit_direction = (impact_position - global_position).normalized()
		
		spawn_blood_burst(impact_position, hit_direction)

		call_deferred("disable_sword_hitbox")

func _on_fire_rate_timer_timeout() -> void:
	pass

func equip_weapon() -> void:
	has_weapon = true
	if is_instance_valid(equipped_gun_sprite):
		equipped_gun_sprite.visible = true

func shoot() -> void:
	if state in [STATE_HURT, STATE_DEAD, STATE_ATTACKING]:
		return
	var bullet = BULLET_SCENE.instantiate()
	get_tree().root.add_child(bullet)
	bullet.global_position = muzzle.global_position
	bullet.set_initial_direction(direction_facing)
	var tween = create_tween()
	tween.set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	var recoil_x = direction_facing * RECOIL_PULLBACK
	muzzle.position.x += recoil_x
	tween.tween_property(
		muzzle,
		"position",
		Vector2(direction_facing * GUN_OFFSET, muzzle.position.y),
		RECOIL_DURATION
	).set_trans(Tween.TRANS_SPRING).set_ease(Tween.EASE_OUT)
	fire_rate_timer.start()

func _dash() -> void:
	if is_dashing or not dash_cooldown_timer.is_stopped() or state in [STATE_HURT, STATE_DEAD]:
		return

	if not drain_stamina(dashStaminaCost):
		return  # Not enough stamina to dash

	# Determine dash direction
	var dash_direction: float = direction_facing
	var input_direction := Input.get_axis("move_left", "move_right")
	if input_direction != 0.0:
		dash_direction = sign(input_direction)

	is_dashing = true
	state = STATE_DASHING
	dash_velocity = Vector2(dash_direction * DASH_SPEED, 0)

	var dash_timer = get_tree().create_timer(DASH_DURATION, false)
	dash_timer.timeout.connect(_on_dash_timer_timeout)

	if is_instance_valid(dash_cooldown_timer):
		dash_cooldown_timer.start()

func _on_dash_timer_timeout() -> void:
	is_dashing = false
	dash_velocity = Vector2.ZERO
	if state == STATE_DASHING:
		state = STATE_NORMAL

func _on_dash_cooldown_timer_timeout() -> void:
	pass
	
func spawn_blood_burst(impact_position: Vector2, direction: Vector2):
	if BLOOD_BURST_SCENE == null:
		print("Blood burst scene not set!")
		return

	var blood_burst = BLOOD_BURST_SCENE.instantiate()
	get_tree().current_scene.add_child(blood_burst)
	
	blood_burst.global_position = impact_position
	
	var explosion = exposion1_scene.instantiate()
	get_tree().current_scene.add_child(explosion)
	var offset = Vector2(-2, 5)
	var random_offset = Vector2(randf_range(-1, 1), randf_range(-1, 1))
	explosion.global_position = impact_position - offset + random_offset
	explosion.scale.x = sign(direction.x)  
	
	var slash = FireSlashAttack1.instantiate()
	get_tree().current_scene.add_child(slash)
	slash.global_position = impact_position
	slash.scale.x = sign(direction.x)  
	
	
	
	var horizontal_dir = Vector2(sign(direction.x), 0)
	var rot = horizontal_dir.angle() + deg_to_rad(90)  # convert 90° to radians
	
	blood_burst.rotation = rot


	blood_burst.emitting = true

	# Debug line za to, kam gre kri, ker 3 dni ni delal
	#var line = Line2D.new()
	#line.default_color = Color.RED
	#line.width = 2.0
	#line.points = [
	#	impact_position,
	#	impact_position + horizontal_dir * 40
	#]
	#get_tree().current_scene.add_child(line)

	# Free after 0.8s
	get_tree().create_timer(0.8).timeout.connect(func():
		#if is_instance_valid(line): line.queue_free()
		if is_instance_valid(blood_burst): blood_burst.queue_free()
	)
func _on_explosion_finished(explosion):
	if is_instance_valid(explosion):
		explosion.queue_free()
		
func drain_stamina(amount: float) -> bool:
	if currentStamina >= amount:
		currentStamina -= amount
		currentStamina = max(currentStamina, 0)
		staminaChanged.emit()  # optional signal for UI
		return true
	return false
	
func add_health(amount: int) -> void:
	currentHealth = clamp(currentHealth + amount, 0, maxHealth)
	healthChanged.emit()
