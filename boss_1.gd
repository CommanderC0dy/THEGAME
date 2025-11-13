extends CharacterBody2D

# --- FSM States & AttackType (MUST be declared before use) ---
enum { STATE_IDLE, STATE_ATTACK, STATE_HURT, STATE_DEAD, STATE_CHARGE }
enum AttackType { Bite, Swing, BigSwing }
@onready var souls = preload("res://Scenes/Soul.tscn")
@onready var hearts = preload("res://Scenes/Heart.tscn")
# --- Nodes ---
@onready var animated_sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var attack_area: Area2D = $AnimatedSprite2D/AttackArea
@onready var attack_shape: CollisionShape2D = $AnimatedSprite2D/AttackArea/CollisionShape2D
@onready var hurt_timer: Timer = $HurtTimer
@export var player: Node2D
@export var min_attack_distance := 40
@export var max_attack_distance := 65
@export var reposition_speed := 60
@onready var charge_area: Area2D = $AnimatedSprite2D/ChargeArea
@onready var charge_shape: CollisionShape2D = $AnimatedSprite2D/ChargeArea/CollisionShape2D

# --- Stats ---
var current_health := 300
var is_dead := false
var current_state := STATE_IDLE
var current_attack = null
var CHARGE_SPEED = 200
var charge_direction = Vector2.ZERO
var charge_duration = 1.0
var charge_timer = 0.0
var IDLE_SPEED = 80
var charge_recovery_time = 2.5
var charge_recovery_timer = 0.0
var charge_cooldown := 2.0
var charge_cooldown_timer := 0.0

# --- Attack Probabilities ---
@export var always_charge_chance := 0.3
@export var bite_chance := 2.5
@export var swing_chance := 2.5
@export var big_swing_chance := 0.2
@export var post_attack_delay := 0.75
var post_attack_timer := 0.0
@export var charge_chance := 0.2
const GRAVITY := 1600.0
const ATTACK_RANGE := 50
const CHARGE_RANGE := 100

var attack_data = {
	AttackType.Bite: {"damage": 1, "size": Vector2(20, 20), "offset": Vector2(20, 0), "frames": [4, 5]},
	AttackType.Swing: {"damage": 1, "size": Vector2(32, 50), "offset": Vector2(30, -20), "frames": [4, 5, 6]},
	AttackType.BigSwing: {"damage": 1, "size": Vector2(87, 30), "offset": Vector2(0, -10), "frames": [6, 8]},
}
var charge_data = {
	"damage": 1,
	"size": Vector2(30, 20),
	"offset": Vector2(5, 0)
}


# --- READY / PHYSICS ---
func _ready():
	hurt_timer.timeout.connect(_on_hurt_timer_timeout)
	animated_sprite.frame_changed.connect(_on_animated_sprite_frame_changed)
	animated_sprite.animation_finished.connect(_on_animated_sprite_animation_finished)
	_disable_attack_area()
	charge_area.body_entered.connect(_on_charge_area_body_entered)

func _physics_process(delta):
	if is_dead:
		return

	# Flip towards player
	if player:
		animated_sprite.flip_h = player.global_position.x < global_position.x

	apply_gravity(delta)
	state_machine(delta)
	move_and_slide()

# --- State Machine ---
func state_machine(delta):
	match current_state:
		STATE_IDLE: _state_idle(delta)
		STATE_ATTACK: _state_attack(delta)
		STATE_HURT: _state_hurt(delta)
		STATE_DEAD: _state_dead(delta)
		STATE_CHARGE: _state_charge(delta)

# --- States ---
func _state_idle(delta):
	if not player:
		return

	var dist = global_position.distance_to(player.global_position)

	# Reduce charge cooldown
	if charge_cooldown_timer > 0:
		charge_cooldown_timer = max(0.0, charge_cooldown_timer - delta)

	# --- Repositioning ---
	if dist < min_attack_distance:
		var dir = (global_position - player.global_position).normalized()
		velocity.x = dir.x * reposition_speed
		_play_animation("walk")
	elif dist > max_attack_distance:
		var dir = (player.global_position - global_position).normalized()
		velocity.x = dir.x * IDLE_SPEED
		_play_animation("walk")
	else:
		velocity.x = 0
		_play_animation("idle")
		change_state(STATE_ATTACK)
		return

	# --- Charge opportunity ---
	var can_charge = false
	if dist > CHARGE_RANGE and charge_cooldown_timer <= 0:
		can_charge = randf() < charge_chance
	if randf() < always_charge_chance and charge_cooldown_timer <= 0:
		can_charge = true

	if can_charge:
		change_state(STATE_CHARGE)
		charge_cooldown_timer = charge_cooldown

func _state_attack(delta):
	velocity.x = 0
	if not animated_sprite.is_playing():
		post_attack_timer -= delta
		if post_attack_timer <= 0:
			change_state(STATE_IDLE)

func _state_hurt(_delta):
	velocity.x = 0

func _state_dead(_delta):
	velocity = Vector2.ZERO

func _state_charge(delta):
	if charge_timer > 0:

		charge_timer -= delta
		velocity.x = charge_direction.x * CHARGE_SPEED
		if not is_on_floor():
			velocity.y += GRAVITY * delta
		else:
			velocity.y = 0
	elif charge_recovery_timer <= 0:
		charge_recovery_timer = charge_recovery_time
		velocity = Vector2.ZERO
		_disable_attack_area()
		current_attack = null
		_play_animation("idle")
	else:
		charge_recovery_timer -= delta
		velocity = Vector2.ZERO
		if charge_recovery_timer <= 0:
			change_state(STATE_IDLE)

# --- State Management ---
func change_state(new_state):
	if current_state == new_state:
		return
	_exit_state(current_state)
	current_state = new_state
	_enter_state(new_state)

func _choose_attack():
	var roll = randf()
	if roll < bite_chance:
		return AttackType.Bite
	elif roll < bite_chance + swing_chance:
		return AttackType.Swing
	else:
		return AttackType.BigSwing

func _enter_state(state):
	match state:
		STATE_ATTACK:
			current_attack = _choose_attack()
			_setup_attack_area()
			_play_animation(_get_attack_animation(current_attack))
			post_attack_timer = post_attack_delay
		STATE_HURT:
			_disable_attack_area()
			current_attack = null
			_play_animation("hurt")
			hurt_timer.start()
		STATE_DEAD:
			_disable_attack_area()
			current_attack = null
			_play_animation("death")
			drop_soul()
			drop_heart()
		STATE_IDLE:
			current_attack = null
			_play_animation("idle")
		STATE_CHARGE:
			if player:
				charge_direction = (player.global_position - global_position).normalized()
			charge_timer = charge_duration
			_play_animation("walk")
			_setup_charge_hitbox()
			_enable_charge_hitbox()

func _exit_state(state):
	if state == STATE_CHARGE:
		_disable_charge_hitbox()
		current_attack = null

# --- Attacks ---
func _get_attack_animation(type):
	match type:
		AttackType.Bite: return "attack1"
		AttackType.Swing: return "attack2"
		AttackType.BigSwing: return "attack3"

func _setup_attack_area():
	if current_attack == null:
		return
	var data = attack_data[current_attack]
	var shape = RectangleShape2D.new()
	shape.size = data.size
	attack_shape.shape = shape
	var offset = data.offset
	attack_area.position = Vector2(-offset.x, offset.y) if animated_sprite.flip_h else offset

	if current_state == STATE_CHARGE:
		_enable_attack_area()
	else:
		_disable_attack_area()

func _on_animated_sprite_frame_changed():
	# Only enable hitbox for active attack animation frames
	if current_state not in [STATE_ATTACK, STATE_CHARGE] or current_attack == null or not animated_sprite.is_playing():
		_disable_attack_area()
		return

	var data = attack_data[current_attack]
	var offset = data.offset
	attack_area.position = Vector2(-offset.x, offset.y) if animated_sprite.flip_h else offset

	if animated_sprite.frame in data.frames:
		_enable_attack_area()
	else:
		_disable_attack_area()

	# Telegraph first frame
	if animated_sprite.frame == 0 and current_state == STATE_ATTACK:
		animated_sprite.stop()
		await get_tree().create_timer(0.25).timeout
		animated_sprite.play()

func _enable_attack_area():
	if not is_instance_valid(attack_shape):
		return
	if attack_shape.disabled:
		call_deferred("_deferred_enable_attack_area")

func _disable_attack_area():
	if not is_instance_valid(attack_shape):
		return
	if not attack_shape.disabled:
		call_deferred("_deferred_disable_attack_area")

func _deferred_enable_attack_area():
	attack_shape.disabled = false

func _deferred_disable_attack_area():
	attack_shape.disabled = true

# --- Damage & Health ---
func take_damage(amount):
	if is_dead or current_state == STATE_HURT:
		return

	current_health -= amount
	hurt_timer.stop()

	if current_health <= 0:
		_die()
	else:
		change_state(STATE_HURT)

func _die():
	is_dead = true
	_disable_attack_area()
	current_attack = null
	collision_layer = 0
	collision_mask = 0
	change_state(STATE_DEAD)

func _on_hurt_timer_timeout():
	if current_state == STATE_HURT:
		change_state(STATE_IDLE)

# --- Helpers ---
func apply_gravity(delta):
	if not is_on_floor():
		velocity.y += GRAVITY * delta
	else:
		velocity.y = 0

func _play_animation(anim):
	animated_sprite.play(anim)

# --- Damage Handling ---
func _on_attack_area_body_entered(body):
	if not (current_state in [STATE_ATTACK, STATE_CHARGE]):
		return
	if body != player or not body.has_method("take_damage") or current_attack == null:
		return

	body.take_damage(attack_data[current_attack]["damage"])

	if current_state == STATE_CHARGE:
		_disable_attack_area()
		velocity = Vector2.ZERO
		charge_timer = 0
		current_attack = null
		change_state(STATE_IDLE)

func _on_animated_sprite_animation_finished():
	if current_state == STATE_ATTACK:
		_play_animation("idle")
		current_attack = null
		await get_tree().create_timer(0.75).timeout
		change_state(STATE_IDLE)
func drop_soul():
	call_deferred("_drop_soul_safe")

func _drop_soul_safe():
	var soul = souls.instantiate()
	soul.global_position = global_position
	get_tree().get_root().add_child(soul)
	
func drop_heart():
	call_deferred("_drop_heart_safe")
	
func _drop_heart_safe():
	var heart = hearts.instantiate()
	heart.global_position = global_position
	get_tree().get_root().add_child(heart)
	
func _enable_charge_hitbox():
	if not is_instance_valid(charge_area) or not is_instance_valid(charge_shape):
		return
	call_deferred("_deferred_enable_charge_hitbox")

func _deferred_enable_charge_hitbox():
	charge_shape.disabled = false
	charge_area.monitoring = true




func _disable_charge_hitbox():
	if not is_instance_valid(charge_area) or not is_instance_valid(charge_shape):
		return
	call_deferred("_deferred_disable_charge_hitbox")

func _deferred_disable_charge_hitbox():
	charge_shape.disabled = true
	charge_area.monitoring = false

func _setup_charge_hitbox():
	var shape = RectangleShape2D.new()
	shape.size = charge_data.size
	charge_shape.shape = shape
	var offset = charge_data.offset
	charge_area.position = Vector2(-offset.x, offset.y) if animated_sprite.flip_h else offset
func _on_charge_area_body_entered(body):
	if current_state != STATE_CHARGE:
		return
	if body != player or not body.has_method("take_damage"):
		return

	body.take_damage(charge_data.damage)
	_disable_charge_hitbox()
	velocity = Vector2.ZERO
	change_state(STATE_IDLE)
