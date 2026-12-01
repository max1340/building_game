class_name PlayerController
extends CharacterBody2D

const MAX_SPEED: float = 148.0
const ACCEL: float = 950.0
const FRICTION: float = 1150.0
const CHARGE_RATE: float = 25.0
const DARK_DRAIN_RATE: float = 3.5
const MAG_DRAIN_RATE: float = 9.0
const STEAM_DAMAGE: float = 25.0
const EVAC_DURATION: float = 10.0

signal suit_evacuated()
signal steam_hit_taken(intensity: float)
signal low_charge_warning()

var suit_charge: float = 100.0
var evac_lock_timer: float = 0.0
var steam_invuln_timer: float = 0.0
var knockback_velocity: Vector2 = Vector2.ZERO
var aim_angle: float = 0.0

var in_safe_light: bool = true
var in_mag_zone: bool = false
var mining_active: bool = false
var mining_target_world: Vector2 = Vector2.ZERO

var _personal_light: PointLight2D
var _flashlight: PointLight2D
var _low_warn_timer: float = 0.0


func _ready() -> void:
	collision_layer = 2
	collision_mask = 1
	z_index = 4

	var shape_node: CollisionShape2D = CollisionShape2D.new()
	var circle: CircleShape2D = CircleShape2D.new()
	circle.radius = 10.0
	shape_node.shape = circle
	add_child(shape_node)


func setup_lights(assets: ProceduralAssets) -> void:
	_personal_light = PointLight2D.new()
	_personal_light.texture = assets.light_radial
	_personal_light.color = Color("#FFE6C2")
	_personal_light.energy = 0.55
	_personal_light.texture_scale = 0.55
	_personal_light.shadow_enabled = false
	add_child(_personal_light)

	_flashlight = PointLight2D.new()
	_flashlight.texture = assets.light_cone
	_flashlight.offset = Vector2(108.0, 0.0)
	_flashlight.color = Color("#FFE0A8")
	_flashlight.energy = 1.35
	_flashlight.texture_scale = 1.0
	_flashlight.shadow_enabled = true
	_flashlight.shadow_color = Color(0.0, 0.0, 0.0, 0.85)
	_flashlight.shadow_filter = Light2D.SHADOW_FILTER_PCF5
	add_child(_flashlight)


func _get_move_input() -> Vector2:
	var dir: Vector2 = Vector2.ZERO
	if Input.is_physical_key_pressed(KEY_W):
		dir.y -= 1.0
	if Input.is_physical_key_pressed(KEY_S):
		dir.y += 1.0
	if Input.is_physical_key_pressed(KEY_A):
		dir.x -= 1.0
	if Input.is_physical_key_pressed(KEY_D):
		dir.x += 1.0
	if dir.length_squared() > 1.0:
		dir = dir.normalized()
	return dir


func _physics_process(delta: float) -> void:
	if steam_invuln_timer > 0.0:
		steam_invuln_timer = maxf(0.0, steam_invuln_timer - delta)

	# Aim flashlight toward cursor smoothly
	var target_angle: float = (get_global_mouse_position() - global_position).angle()
	aim_angle = lerp_angle(aim_angle, target_angle, minf(1.0, 14.0 * delta))
	if _flashlight != null:
		_flashlight.rotation = aim_angle

	if evac_lock_timer > 0.0:
		evac_lock_timer = maxf(0.0, evac_lock_timer - delta)
		velocity = Vector2.ZERO
		knockback_velocity = Vector2.ZERO
		queue_redraw()
		return

	var input_dir: Vector2 = _get_move_input()
	if input_dir != Vector2.ZERO:
		velocity = velocity.move_toward(input_dir * MAX_SPEED, ACCEL * delta)
	else:
		velocity = velocity.move_toward(Vector2.ZERO, FRICTION * delta)

	if knockback_velocity.length_squared() > 4.0:
		velocity += knockback_velocity
		knockback_velocity = knockback_velocity.move_toward(Vector2.ZERO, 900.0 * delta)
	else:
		knockback_velocity = Vector2.ZERO

	move_and_slide()

	# Suit charge update
	var prev_charge: float = suit_charge
	if in_safe_light:
		suit_charge = minf(100.0, suit_charge + CHARGE_RATE * delta)
	elif in_mag_zone:
		suit_charge = maxf(0.0, suit_charge - MAG_DRAIN_RATE * delta)
	else:
		suit_charge = maxf(0.0, suit_charge - DARK_DRAIN_RATE * delta)

	if suit_charge < 25.0 and suit_charge < prev_charge:
		_low_warn_timer -= delta
		if _low_warn_timer <= 0.0:
			_low_warn_timer = 1.6
			low_charge_warning.emit()
	else:
		_low_warn_timer = 0.0

	if _flashlight != null:
		var charge_factor: float = 0.45 + 0.55 * clampf(suit_charge / 35.0, 0.0, 1.0)
		_flashlight.energy = 1.35 * charge_factor

	if suit_charge <= 0.0:
		suit_charge = 50.0
		evac_lock_timer = EVAC_DURATION
		velocity = Vector2.ZERO
		knockback_velocity = Vector2.ZERO
		mining_active = false
		suit_evacuated.emit()

	queue_redraw()


func apply_steam_hit(push_dir: Vector2) -> bool:
	if steam_invuln_timer > 0.0 or evac_lock_timer > 0.0:
		return false
	steam_invuln_timer = 0.75
	suit_charge = maxf(0.0, suit_charge - STEAM_DAMAGE)
	var dir: Vector2 = push_dir.normalized() if push_dir.length_squared() > 0.01 else Vector2(0.0, 1.0)
	knockback_velocity = dir * 250.0
	steam_hit_taken.emit(1.0)
	if suit_charge <= 0.0:
		suit_charge = 50.0
		evac_lock_timer = EVAC_DURATION
		velocity = Vector2.ZERO
		knockback_velocity = Vector2.ZERO
		mining_active = false
		suit_evacuated.emit()
	return true


func _draw() -> void:
	# Mining beam if active
	if mining_active:
		var local_target: Vector2 = to_local(mining_target_world)
		draw_line(Vector2.ZERO, local_target, Color("#FFCF87", 0.75), 2.5)
		draw_circle(local_target, 4.0, Color("#FFE7B3", 0.9))

	# Shadow under suit
	draw_circle(Vector2(0.0, 3.0), 10.5, Color(0.0, 0.0, 0.0, 0.38))

	# Engineer suit torso + shoulders oriented along aim_angle
	var fwd: Vector2 = Vector2.RIGHT.rotated(aim_angle)
	var side: Vector2 = fwd.orthogonal()

	# Backpack unit behind engineer
	draw_circle(-fwd * 4.5, 6.0, Color("#3E4750"))
	draw_circle(-fwd * 4.5, 4.2, Color("#56626E"))

	# Shoulders
	draw_circle(side * 5.5, 4.5, Color("#525B63"))
	draw_circle(-side * 5.5, 4.5, Color("#525B63"))

	# Helmet / head
	draw_circle(Vector2.ZERO, 7.2, Color("#7D8791"))
	draw_circle(fwd * 2.5, 4.5, Color("#242B33"))
	# Visor amber reflection & headlamp
	draw_circle(fwd * 4.0, 2.2, Color("#FFCF87"))

	if evac_lock_timer > 0.0:
		draw_arc(Vector2.ZERO, 15.0, 0.0, TAU * (evac_lock_timer / EVAC_DURATION), 24, Color("#D9644A", 0.9), 2.5)
