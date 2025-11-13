extends CharacterBody2D

# ------------------------------------------------------------------------------
# 1. CONSTANTS & EXPORTS
# ------------------------------------------------------------------------------

const GRAVITY := 600.0
const SPEED := 28.0
const REVERSAL_LEEWAY := 5.0
const ATTACK_COOLDOWN := 0.5 # Time required between attacks (post-attack)
const ATTACK_TIMEOUT := 1.5	 # Failsafe: force reset if attack never finishes
const ATTACK_RANGE := 20.0 	# How close enemy gets before attacking
const MELEE_DAMAGE := 1
const JUMP_VELOCITY := -170.0

var max_health := 130
var current_health := 130

# ------------------------------------------------------------------------------
# 2. NODES & ONREADY
# ------------------------------------------------------------------------------
@onready var souls = preload("res://Scenes/Soul.tscn")
@onready var hearts = preload("res://Scenes/Heart.tscn")
@onready var animated_sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var patrol_start: Marker2D = $PatrolStart
@onready var patrol_end: Marker2D = $PatrolEnd
@onready var sword_collision: Area2D = $AnimatedSprite2D/MelleArea
@onready var sword_collision2: Area2D = $AnimatedSprite2D/MelleArea2
@onready var hurt_timer: Timer = $HurtTimer
@onready var wall_check: RayCast2D = $AnimatedSprite2D/WallCheck
@onready var attack_cooldown_timer: Timer = $AttackCooldownTimer

# ------------------------------------------------------------------------------
# 3. STATE MACHINE & VARIABLES
# ------------------------------------------------------------------------------

# FSM states - now they are constant and clear
enum State {
	STATE_PATROL,
	STATE_CHASE,
	STATE_ATTACK,
	STATE_HURT,
	STATE_DEAD
}
var current_state: State = State.STATE_PATROL:
	set(new_state):
		if current_state != new_state:
			_exit_state(current_state)
			current_state = new_state
			_enter_state(current_state)

var is_attacking := false		 # True only during the attack animation
var has_hit_this_attack := false # Used to prevent multiple hits per animation
var is_dead := false

var direction := 1.0
var target_x := 0.0
var player: Node2D = null
var bodies_in_melee_hitbox: Array[Node2D] = []
var attack_elapsed := 0.0

# Patrol positions
var start_pos_x: float
var end_pos_x: float

# ------------------------------------------------------------------------------
# 4. INITIALIZATION (READY)
# ------------------------------------------------------------------------------

func _ready():
	# Setup patrol boundaries
	start_pos_x = patrol_start.global_position.x
	end_pos_x = patrol_end.global_position.x
	target_x = end_pos_x if start_pos_x < end_pos_x else start_pos_x
	_set_direction(target_x - global_position.x)

	# Connect signals
	if is_instance_valid(animated_sprite):
		animated_sprite.frame_changed.connect(_on_animated_sprite_frame_changed)
		animated_sprite.animation_finished.connect(_on_animated_sprite_animation_finished)

	if is_instance_valid(sword_collision):
		sword_collision.body_exited.connect(_on_melle_area_body_exited)
	hurt_timer.timeout.connect(_on_hurt_timer_timeout)
	hurt_timer.wait_time = 0.4
	hurt_timer.one_shot = true # 🚨 FIX 1: Ensure hurt timer is one-shot to prevent repeats.


	attack_cooldown_timer.wait_time = ATTACK_COOLDOWN
	attack_cooldown_timer.one_shot = true
	# Initial state setup
	_enter_state(current_state) # Explicitly enter initial state

# ------------------------------------------------------------------------------
# 5. PHYSICS PROCESS (MAIN LOOP)
# ------------------------------------------------------------------------------

func _physics_process(delta):
	if is_dead:
		return

	# Apply gravity
	if not is_on_floor():
		velocity.y += GRAVITY * delta
	elif current_state != State.STATE_HURT: # Stop vertical movement only when not hurt/knocked up
		velocity.y = 0

	# State-specific logic
	_process_state(delta)
	
	move_and_slide()

# ------------------------------------------------------------------------------
# 6. STATE MACHINE CORE (ENTER/PROCESS/EXIT)
# ------------------------------------------------------------------------------

## ➡️ Enter State Logic
func _enter_state(state: State):
	# print("➡️ ENTERING STATE: ", State.keys()[state])
	match state:
		State.STATE_PATROL:
			_play_animation("walk")
		State.STATE_CHASE:
			_play_animation("walk")
		State.STATE_ATTACK:
			# State.ATTACK is entered via start_attack() which handles all setup
			pass
		State.STATE_HURT:
			velocity = Vector2.ZERO # Stop all movement
			_play_animation("hurt")
			hurt_timer.start()
		State.STATE_DEAD:
			
			velocity = Vector2.ZERO
			_play_animation("death")

## 🔄 Process State Logic (Replaces the large 'match' block)
func _process_state(delta):
	match current_state:
		State.STATE_PATROL:
			_state_patrol_process(delta)
		State.STATE_CHASE:
			_state_chase_process(delta)
		State.STATE_ATTACK:
			_state_attack_process(delta)
		# STATE_HURT and STATE_DEAD have no per-frame movement logic
		# since they rely on timers/animation completion.

## ⬅️ Exit State Logic
func _exit_state(state: State):
	# print("⬅️ EXITING STATE: ", State.keys()[state])
	match state:
		State.STATE_ATTACK:
			is_attacking = false
			attack_elapsed = 0.0
			
		State.STATE_HURT:
			# Cooldown timer is allowed to progress during hurt
			pass

# ------------------------------------------------------------------------------
# 7. STATE SPECIFIC PROCESS FUNCTIONS
# ------------------------------------------------------------------------------

func _state_patrol_process(_delta):
	var dist = abs(global_position.x - target_x)
	if dist < REVERSAL_LEEWAY:
		target_x = end_pos_x if is_equal_approx(target_x, start_pos_x) else start_pos_x
		_set_direction(target_x - global_position.x)

	velocity.x = direction * SPEED

func _state_chase_process(_delta):
	if not is_instance_valid(player):
		current_state = State.STATE_PATROL
		return

	var dx = player.global_position.x - global_position.x
	var dist = abs(dx)
	_set_direction(dx)

	# Jump check (simplified for robustness)
	if is_on_floor():
		wall_check.target_position.x = abs(wall_check.target_position.x) * direction
		wall_check.force_raycast_update()
		if wall_check.is_colliding():
			velocity.y = JUMP_VELOCITY
			# No movement on X for a brief moment after jump initiation
			return
	
	if dist <= ATTACK_RANGE:
		if attack_cooldown_timer.is_stopped() and not is_attacking:
			# 🔍 DEBUG: Print before starting the attack
			# print("⚔️ ATTACK CONDITION MET: Starting attack from CHASE.")
			start_attack()
		else:
			# Stop movement *while* waiting for the cooldown/attack to finish
			velocity.x = 0 
	else:
		velocity.x = direction * SPEED
		_play_animation_if_not("walk")

func _state_attack_process(delta):
	velocity.x = 0
	attack_elapsed += delta
	
	if attack_elapsed > ATTACK_TIMEOUT:
		# print("❌ ATTACK TIMEOUT: Attack lasted too long, resetting.")
		# Force transition, which will call _exit_state(STATE_ATTACK)
		current_state = State.STATE_CHASE if is_instance_valid(player) else State.STATE_PATROL
		_play_animation("walk")


# ------------------------------------------------------------------------------
# 8. PUBLIC ACTIONS & HELPERS
# ------------------------------------------------------------------------------

## ⚔️ ATTACK
func start_attack():
	if current_state in [State.STATE_HURT, State.STATE_DEAD, State.STATE_ATTACK]:
		# print("🚫 FAILED TO START ATTACK: Already attacking, dead, or hurt (State: ", State.keys()[current_state], ").")
		return
	if not attack_cooldown_timer.is_stopped():
		# print("🚫 FAILED TO START ATTACK: On cooldown.")
		return
		
	# print("⚔️ STARTING ATTACK SEQUENCE.")
	is_attacking = true
	has_hit_this_attack = false
	attack_elapsed = 0.0
	current_state = State.STATE_ATTACK # Calls _enter_state(STATE_ATTACK)
	velocity.x = 0
	var chance = randf()
	if chance < 0.5:
		_play_animation("attack1")
	else:
		_play_animation("attack2")

## 🤕 DAMAGE
func take_damage(amount: int):
	if is_dead or current_state == State.STATE_DEAD:
		# print("🚫 DAMAGE REJECTED: Already dead.")
		return
		
	# 🔍 DEBUG: Log health and damage clearly
	# print("🤕 RECEIVED DAMAGE: ", amount, " | HP before: ", current_health)
	current_health -= amount
	# print("🤕 CURRENT HEALTH: ", current_health)

	if current_health <= 0:
		# 🔍 DEBUG: Transition log
		# print("💀 TRANSITION TO: STATE_DEAD")
		current_state = State.STATE_DEAD
	else:
		# Immediately stop attack and start hurt state
		if current_state == State.STATE_ATTACK:
			# Ensures attack cleanup runs if interrupted
			# print("🚨 ATTACK INTERRUPTED: Exiting ATTACK state before going to HURT.")
			_exit_state(State.STATE_ATTACK)	
			
		# 🔍 DEBUG: Transition log
		# print("🚨 TRANSITION TO: STATE_HURT (Starting invulnerability timer)")
		current_state = State.STATE_HURT
		# Cooldown is NOT reset; it continues to tick down even if enemy is hurt.

## 🎨 ANIMATION HELPERS
func _set_direction(xdiff: float):
	direction = sign(xdiff)
	var sx = abs(animated_sprite.scale.x)
	animated_sprite.scale.x = sx * direction
	wall_check.scale.x = direction

func _play_animation(anim: String):
	if animated_sprite.animation != anim:
		animated_sprite.play(anim)

func _play_animation_if_not(anim: String):
	if is_attacking or is_dead or current_state == State.STATE_HURT:
		return
	if animated_sprite.animation != anim and animated_sprite.animation != "jump":
		animated_sprite.play(anim)

# ------------------------------------------------------------------------------
# 9. SIGNAL HANDLERS
# ------------------------------------------------------------------------------

## ⏳ HURT TIMER
func _on_hurt_timer_timeout():
	if is_dead:
		return
	
	hurt_timer.stop() # 🚨 FIX 2: Stop the timer immediately to prevent it from re-triggering and interrupting the new state.

	# Transition out of HURT state
	var next_state = State.STATE_CHASE if is_instance_valid(player) else State.STATE_PATROL
	
	# === FIX: Prevent immediate re-attack after recovering from HURT ===
	# If the enemy is ready to attack (timer stopped) upon leaving HURT,
	# force a new cooldown period to give the player a chance.
	if (next_state == State.STATE_CHASE or next_state == State.STATE_PATROL) and attack_cooldown_timer.is_stopped():
		attack_cooldown_timer.start()
		# print("🚨 COOLDOWN ENFORCED: Starting attack cooldown (", ATTACK_COOLDOWN, "s) after exiting HURT state.")
	# =================================================================

	# 🔍 DEBUG: Log the decision
	# print("⏳ HURT TIMER ENDED. Deciding next state: ", State.keys()[next_state])
	current_state = next_state
	_play_animation("walk")

## 🎬 ANIMATION END
func _on_animated_sprite_animation_finished():
	# print("🟢 SIGNAL TRIGGERED: animation finished → ", animated_sprite.animation)
	match animated_sprite.animation:
		"death":
			queue_free()
			drop_soul()
			var chance = randf()
			if chance < 0.1:
				drop_heart()
		"attack1":
			# print("🎬 ATTACK ANIMATION FINISHED. Starting cooldown timer.")
			
			# Since we are exiting attack state, start the cooldown
			attack_cooldown_timer.start()
			
			# Transition out of ATTACK state
			if not is_dead and current_state == State.STATE_ATTACK:
				current_state = State.STATE_CHASE if is_instance_valid(player) else State.STATE_PATROL
		"attack2":
			sword_collision2.monitoring = false  # make sure it’s off again
			attack_cooldown_timer.start()
			if not is_dead and current_state == State.STATE_ATTACK:
				current_state = State.STATE_CHASE if is_instance_valid(player) else State.STATE_PATROL

## 🔪 ATTACK FRAME HITBOX
func _on_animated_sprite_frame_changed():
	if animated_sprite.animation == "attack1":
		# Only check for hit if currently in the attack state
		if current_state != State.STATE_ATTACK:
			return
			
		var frame = animated_sprite.frame
		if (frame == 3 or frame == 4) and not has_hit_this_attack:
			deal_melee_damage_to_targets()
			has_hit_this_attack = true
			
			
	if animated_sprite.animation == "attack2":
		var frame = animated_sprite.frame

		if (frame != 1 or frame != 10):
			if not sword_collision2.monitoring:
				sword_collision2.monitoring = true
				deal_melee_damage_to_targets()
		else:
			sword_collision2.monitoring = false

## 🎯 DETECTION AREAS
func _on_attack_range_body_entered(body: Node2D) -> void:
	if body.is_in_group("Player"):
		player = body
		# print("🎯 PLAYER DETECTED: ", player.name)
		
		if current_state == State.STATE_PATROL:
			current_state = State.STATE_CHASE


func _on_attack_range_body_exited(body: Node2D) -> void:
	if body.is_in_group("Player"):
		# print("🏃‍♂️ PLAYER EXITED RANGE.")
		player = null # Remove reference to player


func _on_melle_area_body_entered(body: Node2D) -> void:
	if body.is_in_group("Player") and not bodies_in_melee_hitbox.has(body):
		bodies_in_melee_hitbox.append(body)

		if is_attacking and sword_collision2.monitoring and not has_hit_this_attack:
			deal_melee_damage_to_targets()
			has_hit_this_attack = true


func _on_melle_area_body_exited(body: Node2D) -> void:
	bodies_in_melee_hitbox.erase(body)

## 💥 DAMAGE HANDLER
func deal_melee_damage_to_targets():
	# 🔍 DEBUG: Log target count
	# print("💥 DEALING MELEE DAMAGE. Targets in range: ", bodies_in_melee_hitbox.size())
	for body in bodies_in_melee_hitbox:
		if is_instance_valid(body):
			# Added check to ensure the enemy isn't checking itself (though group check should handle it)
			if body == self:
				# print("	> ERROR: Attempted to check self in melee range! Skipping.")
				continue
				
			if body.is_in_group("Player") and body.has_method("take_damage"):
				body.take_damage(MELEE_DAMAGE)
				# 🔍 DEBUG: Log successful hit
				# print("	> Damage dealt successfully to Player: ", body.name)
			#else:
				# 🔍 DEBUG: Log why a body was skipped
				# print("	> Skipping body (Not Player or missing 'take_damage'): ", body.name)


func _on_attack_cooldown_timer_timeout() -> void:
	print("✅ ATTACK COOLDOWN FINISHED. Ready to attack again.")
	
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
