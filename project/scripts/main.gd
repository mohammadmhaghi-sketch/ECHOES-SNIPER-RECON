extends Node3D

const BOT_SCRIPT = preload("res://scripts/bot.gd")
const PLAYER_TEAM = 0

var player: CharacterBody3D
var camera: Camera3D
var weapon_root: Node3D
var magazine_visual: MeshInstance3D
var hud: Control
var health_label: Label
var ammo_label: Label
var score_label: Label
var status_label: Label
var weapon_label: Label
var mode_button: Button
var bots: Array = []
var weapon_index := 0
var weapons := [
	{"name":"M4A1", "role":"ASSAULT", "damage":28.0, "rpm":690.0, "mag_size":30, "ammo":30, "reserve":120, "auto":true, "reload":1.8, "range":85.0, "spread":0.009},
	{"name":"Viper-9", "role":"SMG", "damage":21.0, "rpm":900.0, "mag_size":36, "ammo":36, "reserve":144, "auto":true, "reload":1.5, "range":55.0, "spread":0.015},
	{"name":"M200", "role":"SNIPER", "damage":95.0, "rpm":48.0, "mag_size":5, "ammo":5, "reserve":35, "auto":false, "reload":2.5, "range":150.0, "spread":0.001},
	{"name":"Breacher", "role":"SHOTGUN", "damage":11.0, "rpm":75.0, "mag_size":8, "ammo":8, "reserve":48, "auto":false, "reload":2.1, "range":28.0, "spread":0.075},
	{"name":"Raven-46", "role":"LMG", "damage":25.0, "rpm":760.0, "mag_size":60, "ammo":60, "reserve":180, "auto":true, "reload":3.0, "range":90.0, "spread":0.018},
	{"name":"Sidekick", "role":"PISTOL", "damage":34.0, "rpm":320.0, "mag_size":15, "ammo":15, "reserve":75, "auto":false, "reload":1.2, "range":45.0, "spread":0.012}
]
var mode := "TDM"
var mode_cycle := ["TDM", "FFA", "SURVIVAL"]
var yaw := 0.0
var pitch := 0.0
var fire_cooldown := 0.0
var reloading := false
var aiming := false
var touch_fire := false
var jump_requested := false
var move_touch := -1
var look_touch := -1
var move_origin := Vector2.ZERO
var move_vector := Vector2.ZERO
var player_health := 100.0
var player_score := 0
var enemy_score := 0
var match_target := 15
var match_finished := false
var wave := 1
var grenades := 2
var respawn_protection := 0.0
var weapon_home := Vector3(0.34, -0.28, -0.62)
var rng := RandomNumberGenerator.new()
var shot_audio: AudioStreamPlayer
var reload_audio: AudioStreamPlayer
var boom_audio: AudioStreamPlayer

func _ready() -> void:
	rng.randomize()
	_build_environment()
	_build_arena()
	_build_player()
	_build_hud()
	_build_audio()
	_build_weapon()
	_start_match("TDM")
	if not DisplayServer.is_touchscreen_available():
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

func _process(delta: float) -> void:
	fire_cooldown = maxf(0.0, fire_cooldown - delta)
	respawn_protection = maxf(0.0, respawn_protection - delta)
	if touch_fire and weapons[weapon_index]["auto"] and fire_cooldown <= 0.0:
		_fire_weapon()
	_update_hud()

func _physics_process(delta: float) -> void:
	if not is_instance_valid(player) or match_finished:
		return
	var input_vector := Vector2.ZERO
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		input_vector.x -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		input_vector.x += 1.0
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		input_vector.y -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		input_vector.y += 1.0
	if move_touch >= 0:
		input_vector = move_vector
	input_vector = input_vector.limit_length(1.0)
	var direction := player.global_transform.basis * Vector3(input_vector.x, 0.0, input_vector.y)
	direction.y = 0.0
	direction = direction.normalized()
	var speed := 7.0 if Input.is_key_pressed(KEY_SHIFT) else 4.5
	if aiming:
		speed *= 0.72
	player.velocity.x = direction.x * speed
	player.velocity.z = direction.z * speed
	if not player.is_on_floor():
		player.velocity.y -= 22.0 * delta
	else:
		player.velocity.y = -0.4
	if (Input.is_key_pressed(KEY_SPACE) or jump_requested) and player.is_on_floor():
		player.velocity.y = 6.4
	jump_requested = false
	player.rotation.y = yaw
	camera.rotation.x = pitch
	player.move_and_slide()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_apply_look(event.relative)
	elif event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
				Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
			_fire_weapon()
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			_set_aim(event.pressed)
	elif event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_R: _reload_weapon()
			KEY_Q: _switch_weapon()
			KEY_G: _throw_grenade()
			KEY_ESCAPE: Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
			KEY_1: _select_weapon(0)
			KEY_2: _select_weapon(1)
			KEY_3: _select_weapon(2)
			KEY_4: _select_weapon(3)
			KEY_5: _select_weapon(4)
			KEY_6: _select_weapon(5)
	elif event is InputEventScreenTouch:
		if event.pressed:
			if event.position.x < get_viewport().get_visible_rect().size.x * 0.43 and move_touch == -1:
				move_touch = event.index
				move_origin = event.position
				move_vector = Vector2.ZERO
			elif look_touch == -1:
				look_touch = event.index
		else:
			if event.index == move_touch:
				move_touch = -1
				move_vector = Vector2.ZERO
			if event.index == look_touch:
				look_touch = -1
	elif event is InputEventScreenDrag:
		if event.index == move_touch:
			move_vector = ((event.position - move_origin) / 72.0).limit_length(1.0)
		elif event.index == look_touch:
			_apply_look(event.relative)

func _apply_look(delta: Vector2) -> void:
	yaw -= delta.x * 0.0032
	pitch = clampf(pitch - delta.y * 0.0032, -1.22, 1.22)

func _build_environment() -> void:
	var world := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color(0.10, 0.18, 0.25)
	sky_material.sky_horizon_color = Color(0.56, 0.52, 0.43)
	sky_material.ground_bottom_color = Color(0.07, 0.08, 0.08)
	sky_material.ground_horizon_color = Color(0.32, 0.30, 0.25)
	sky.sky_material = sky_material
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.52, 0.58, 0.64)
	environment.ambient_light_energy = 0.65
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.glow_enabled = true
	world.environment = environment
	add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48.0, -28.0, 0.0)
	sun.light_energy = 1.25
	sun.shadow_enabled = true
	add_child(sun)

func _mat(color: Color, metal: float = 0.0, rough: float = 0.8) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.metallic = metal
	material.roughness = rough
	return material

func _box(label: String, pos: Vector3, size: Vector3, color: Color, solid: bool = true) -> Node3D:
	var root: Node3D = StaticBody3D.new() if solid else Node3D.new()
	root.name = label
	root.position = pos
	add_child(root)
	var mesh := MeshInstance3D.new()
	var shape_mesh := BoxMesh.new()
	shape_mesh.size = size
	mesh.mesh = shape_mesh
	mesh.material_override = _mat(color)
	root.add_child(mesh)
	if solid:
		var collision := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = size
		collision.shape = shape
		root.add_child(collision)
	return root

func _cylinder(label: String, pos: Vector3, radius: float, height: float, color: Color) -> Node3D:
	var root := StaticBody3D.new()
	root.name = label
	root.position = pos
	add_child(root)
	var mesh := MeshInstance3D.new()
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = radius
	cylinder.bottom_radius = radius
	cylinder.height = height
	mesh.mesh = cylinder
	mesh.material_override = _mat(color, 0.25, 0.55)
	root.add_child(mesh)
	var collision := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = radius
	shape.height = height
	collision.shape = shape
	root.add_child(collision)
	return root

func _build_arena() -> void:
	_box("Asphalt", Vector3(0, -0.55, 0), Vector3(92, 1, 92), Color(0.16, 0.18, 0.18))
	for x in [-46.0, 46.0]:
		_box("Perimeter wall", Vector3(x, 2.2, 0), Vector3(1.2, 4.4, 92), Color(0.27, 0.30, 0.30))
	for z in [-46.0, 46.0]:
		_box("Perimeter wall", Vector3(0, 2.2, z), Vector3(92, 4.4, 1.2), Color(0.27, 0.30, 0.30))
	_box("West service block", Vector3(-29, 4.5, -24), Vector3(18, 9, 15), Color(0.34, 0.36, 0.34))
	_box("East service block", Vector3(29, 4.5, 24), Vector3(18, 9, 15), Color(0.34, 0.36, 0.34))
	_box("East warehouse", Vector3(29, 4.5, -24), Vector3(18, 9, 15), Color(0.30, 0.33, 0.34))
	_box("West warehouse", Vector3(-29, 4.5, 24), Vector3(18, 9, 15), Color(0.30, 0.33, 0.34))
	for z in [-30.0, -18.0, 18.0, 30.0]:
		_box("Facade window", Vector3(-19.8, 4.4, z), Vector3(0.12, 1.5, 3.2), Color(0.07, 0.12, 0.15), false)
		_box("Facade window", Vector3(19.8, 4.4, z), Vector3(0.12, 1.5, 3.2), Color(0.07, 0.12, 0.15), false)
	_box("Blue shipping container", Vector3(-12, 1.45, -3), Vector3(10, 2.9, 3.2), Color(0.12, 0.25, 0.34))
	_box("Rust shipping container", Vector3(14, 1.45, 5), Vector3(9, 2.9, 3.2), Color(0.40, 0.22, 0.14))
	_box("Concrete cover A", Vector3(-3, 0.7, 10), Vector3(8, 1.4, 1.2), Color(0.39, 0.40, 0.37))
	_box("Concrete cover B", Vector3(8, 0.7, -10), Vector3(8, 1.4, 1.2), Color(0.39, 0.40, 0.37))
	_box("Concrete cover C", Vector3(-19, 0.7, 5), Vector3(6, 1.4, 1.2), Color(0.36, 0.38, 0.37))
	_box("Concrete cover D", Vector3(20, 0.7, -5), Vector3(6, 1.4, 1.2), Color(0.36, 0.38, 0.37))
	for i in range(10):
		var x := float((i % 5) * 11 - 22)
		var z := float(14 + int(i / 5) * 7)
		_box("Supply crate", Vector3(x, 0.7, z), Vector3(1.5, 1.4, 1.5), Color(0.35, 0.28, 0.18))
	for pos in [Vector3(-8, 0.9, -17), Vector3(8, 0.9, 18), Vector3(25, 0.9, 2), Vector3(-25, 0.9, 2)]:
		_cylinder("Fuel drum", pos, 0.55, 1.8, Color(0.32, 0.25, 0.14))
	for x in [-38.0, 38.0]:
		_cylinder("Light pole", Vector3(x, 4.2, 0), 0.12, 8.4, Color(0.12, 0.14, 0.15))
		_box("Lamp housing", Vector3(x, 8.4, 0), Vector3(1.1, 0.25, 0.7), Color(0.8, 0.72, 0.48), false)
	_box("Raised loading dock", Vector3(0, 0.45, -37), Vector3(24, 0.9, 5), Color(0.34, 0.36, 0.34))
	_box("Ramp", Vector3(0, 0.2, -33.2), Vector3(10, 0.4, 2.8), Color(0.28, 0.30, 0.29))

	# Layered industrial set dressing: cover lanes, cable drums and loading equipment.
	for i in range(6):
		var px := -34.0 + float(i) * 13.5
		_box("Roadside Jersey Barrier", Vector3(px, 0.62, 16.0), Vector3(4.2, 1.24, 0.72), Color(0.38, 0.39, 0.35))
		_box("Barrier Stripe", Vector3(px, 1.02, 15.62), Vector3(1.0, 0.12, 0.035), Color(0.72, 0.56, 0.25), false)
	for i in range(5):
		var pz := -26.0 + float(i) * 12.0
		_box("Pallet Stack", Vector3(34.0, 0.48, pz), Vector3(2.4, 0.96, 2.0), Color(0.27, 0.22, 0.16))
		_box("Pallet Top Slat", Vector3(34.0, 1.02, pz), Vector3(2.7, 0.12, 2.2), Color(0.39, 0.31, 0.22))
	for pos in [Vector3(-17, 0.85, -16), Vector3(17, 0.85, 16), Vector3(-34, 0.85, 28), Vector3(34, 0.85, -28)]:
		_cylinder("Cable Reel", pos, 0.82, 1.7, Color(0.25, 0.22, 0.17))
		_cylinder("Cable Reel Hub", pos + Vector3(0, 0, -0.88), 0.22, 0.12, Color(0.10, 0.11, 0.10))
	for x in [-12.0, 12.0]:
		for z in [-22.0, 22.0]:
			_box("Steel Support", Vector3(x, 2.0, z), Vector3(0.22, 4.0, 0.22), Color(0.13, 0.16, 0.16))
			_box("Overhead Beam", Vector3(x, 4.0, z), Vector3(5.5, 0.18, 0.22), Color(0.16, 0.18, 0.17))

func _build_player() -> void:
	player = CharacterBody3D.new()
	player.name = "Player"
	var collision := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.36
	capsule.height = 1.8
	collision.shape = capsule
	collision.position.y = 0.9
	player.add_child(collision)
	player.position = Vector3(0, 0, 31)
	add_child(player)
	camera = Camera3D.new()
	camera.position = Vector3(0, 1.58, 0)
	camera.fov = 76.0
	camera.current = true
	player.add_child(camera)

func _piece(parent: Node3D, size: Vector3, pos: Vector3, color: Color, metal: float = 0.15) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	var shape := BoxMesh.new()
	shape.size = size
	mesh.mesh = shape
	mesh.position = pos
	mesh.material_override = _mat(color, metal, 0.45)
	parent.add_child(mesh)
	return mesh

func _build_weapon() -> void:
	if is_instance_valid(weapon_root):
		weapon_root.queue_free()
	weapon_root = Node3D.new()
	weapon_root.name = "FirstPersonWeapon"
	weapon_root.position = weapon_home
	camera.add_child(weapon_root)
	var data: Dictionary = weapons[weapon_index]
	var base := Color(0.075, 0.085, 0.082)
	var polymer := Color(0.19, 0.21, 0.19)
	var metal := Color(0.105, 0.12, 0.12)
	var grip := Color(0.11, 0.12, 0.105)
	var barrel_length := 0.72
	if data["role"] == "SNIPER":
		barrel_length = 1.18
	elif data["role"] == "SHOTGUN":
		barrel_length = 0.55
	elif data["role"] == "PISTOL":
		barrel_length = 0.30

	# Receiver, handguard and stock.
	_piece(weapon_root, Vector3(0.19, 0.17, 0.54), Vector3(0, 0, -0.02), base, 0.55)
	_piece(weapon_root, Vector3(0.145, 0.12, 0.42), Vector3(0, -0.015, -0.43), polymer)
	_piece(weapon_root, Vector3(0.15, 0.16, 0.32), Vector3(0, 0.015, 0.30), polymer)
	_piece(weapon_root, Vector3(0.125, 0.25, 0.14), Vector3(0, -0.19, 0.04), grip)
	_piece(weapon_root, Vector3(0.12, 0.10, 0.22), Vector3(0, -0.29, 0.22), polymer)
	_piece(weapon_root, Vector3(0.055, 0.045, 0.24), Vector3(0, 0.105, -0.40), metal)
	_piece(weapon_root, Vector3(0.24, 0.035, 0.42), Vector3(0, 0.105, -0.36), base)
	_piece(weapon_root, Vector3(0.035, 0.045, 0.36), Vector3(0, 0.145, -0.38), metal)

	# Barrel, muzzle device and front sight.
	var barrel := MeshInstance3D.new()
	var barrel_mesh := CylinderMesh.new()
	barrel_mesh.top_radius = 0.027
	barrel_mesh.bottom_radius = 0.036
	barrel_mesh.height = barrel_length
	barrel.mesh = barrel_mesh
	barrel.rotation.x = PI / 2.0
	barrel.position = Vector3(0, 0.015, -0.57 - barrel_length * 0.48)
	barrel.material_override = _mat(Color(0.045, 0.052, 0.05), 0.82, 0.24)
	weapon_root.add_child(barrel)
	_piece(weapon_root, Vector3(0.075, 0.075, 0.11), Vector3(0, 0.015, -0.57 - barrel_length), metal, 0.75)
	_piece(weapon_root, Vector3(0.055, 0.11, 0.06), Vector3(0, 0.14, -0.68), base)
	_piece(weapon_root, Vector3(0.055, 0.11, 0.06), Vector3(0, 0.14, 0.02), base)

	# Magazine with visible base plate and ribs.
	magazine_visual = _piece(weapon_root, Vector3(0.125, 0.28, 0.16), Vector3(0, -0.31, -0.13), Color(0.065, 0.075, 0.07), 0.35)
	_piece(weapon_root, Vector3(0.14, 0.035, 0.18), Vector3(0, -0.455, -0.13), metal, 0.7)
	for rib in range(3):
		_piece(weapon_root, Vector3(0.132, 0.012, 0.012), Vector3(0, -0.25 - float(rib) * 0.055, -0.215), polymer)

	# Optic and rail details vary by weapon class.
	if data["role"] == "SNIPER":
		_piece(weapon_root, Vector3(0.12, 0.15, 0.40), Vector3(0, 0.20, -0.12), base, 0.65)
		_piece(weapon_root, Vector3(0.09, 0.10, 0.11), Vector3(0, 0.24, -0.34), metal, 0.8)
		_piece(weapon_root, Vector3(0.09, 0.10, 0.11), Vector3(0, 0.24, 0.10), metal, 0.8)
		_piece(weapon_root, Vector3(0.12, 0.09, 0.20), Vector3(0, 0.32, -0.12), polymer)
	elif data["role"] == "SHOTGUN":
		_piece(weapon_root, Vector3(0.075, 0.075, 0.48), Vector3(0.075, 0.065, -0.52), metal, 0.7)
	elif data["role"] in ["ASSAULT", "SMG", "LMG"]:
		_piece(weapon_root, Vector3(0.16, 0.13, 0.22), Vector3(0, 0.22, -0.10), base)
		_piece(weapon_root, Vector3(0.12, 0.08, 0.12), Vector3(0, 0.30, -0.10), metal, 0.8)
		_piece(weapon_root, Vector3(0.045, 0.055, 0.20), Vector3(0, 0.17, -0.40), metal, 0.8)

	# First-person forearms, gloves and support hand.
	var sleeve_mat := _mat(Color(0.20, 0.23, 0.20), 0.0, 0.95)
	var glove_mat := _mat(Color(0.075, 0.085, 0.075), 0.0, 0.9)
	var left_arm := MeshInstance3D.new()
	var arm_mesh := CapsuleMesh.new()
	arm_mesh.radius = 0.105
	arm_mesh.height = 0.72
	left_arm.mesh = arm_mesh
	left_arm.position = Vector3(-0.31, -0.39, -0.28)
	left_arm.rotation.z = -0.78
	left_arm.rotation.x = -0.18
	left_arm.material_override = sleeve_mat
	weapon_root.add_child(left_arm)
	var right_arm := MeshInstance3D.new()
	var right_mesh := CapsuleMesh.new()
	right_mesh.radius = 0.11
	right_mesh.height = 0.62
	right_arm.mesh = right_mesh
	right_arm.position = Vector3(0.27, -0.39, 0.16)
	right_arm.rotation.z = 0.58
	right_arm.rotation.x = -0.12
	right_arm.material_override = sleeve_mat
	weapon_root.add_child(right_arm)
	_piece(weapon_root, Vector3(0.17, 0.12, 0.19), Vector3(-0.17, -0.29, -0.49), Color(0.085, 0.095, 0.08))
	_piece(weapon_root, Vector3(0.15, 0.13, 0.16), Vector3(0.17, -0.30, 0.02), Color(0.085, 0.095, 0.08))
	var glove_detail := _piece(weapon_root, Vector3(0.16, 0.035, 0.08), Vector3(-0.17, -0.225, -0.49), Color(0.16, 0.17, 0.14))
	glove_detail.rotation.z = -0.12

	# Sniper rifle gets a longer stock and a distinct cheek rest.
	if data["role"] == "SNIPER":
		_piece(weapon_root, Vector3(0.17, 0.20, 0.40), Vector3(0, -0.02, 0.39), polymer)
		_piece(weapon_root, Vector3(0.19, 0.07, 0.18), Vector3(0, 0.13, 0.24), base)
func _build_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	hud = Control.new()
	hud.anchor_right = 1.0
	hud.anchor_bottom = 1.0
	layer.add_child(hud)
	health_label = _label("HEALTH 100", Vector2(24, 20), 24, Color(0.85, 0.94, 0.88))
	ammo_label = _label("30 / 120", Vector2(0, 0), 26, Color(1.0, 0.86, 0.55))
	ammo_label.anchor_left = 1.0
	ammo_label.anchor_right = 1.0
	ammo_label.offset_left = -220
	ammo_label.offset_right = -24
	ammo_label.offset_top = -76
	ammo_label.offset_bottom = -42
	ammo_label.anchor_top = 1.0
	ammo_label.anchor_bottom = 1.0
	score_label = _label("BLUE 0  |  RED 0", Vector2(24, 54), 19, Color(0.82, 0.88, 0.93))
	status_label = _label("SECURE THE COMPOUND", Vector2(0, 18), 20, Color(0.9, 0.85, 0.65))
	status_label.anchor_left = 0.5
	status_label.anchor_right = 0.5
	status_label.offset_left = -220
	status_label.offset_right = 220
	weapon_label = _label("M4A1  |  ASSAULT", Vector2(24, 92), 18, Color(0.75, 0.82, 0.84))
	var cross_h := ColorRect.new()
	cross_h.color = Color(0.85, 0.94, 0.91, 0.9)
	cross_h.anchor_left = 0.5
	cross_h.anchor_right = 0.5
	cross_h.anchor_top = 0.5
	cross_h.anchor_bottom = 0.5
	cross_h.offset_left = -9
	cross_h.offset_right = 9
	cross_h.offset_top = -1
	cross_h.offset_bottom = 1
	hud.add_child(cross_h)
	var cross_v := ColorRect.new()
	cross_v.color = cross_h.color
	cross_v.anchor_left = 0.5
	cross_v.anchor_right = 0.5
	cross_v.anchor_top = 0.5
	cross_v.anchor_bottom = 0.5
	cross_v.offset_left = -1
	cross_v.offset_right = 1
	cross_v.offset_top = -9
	cross_v.offset_bottom = 9
	hud.add_child(cross_v)
	mode_button = _button("MODE: TDM", 24, 24, Vector2(142, 48), _cycle_mode)
	mode_button.anchor_top = 0.0
	mode_button.anchor_bottom = 0.0
	mode_button.offset_top = 20
	mode_button.offset_bottom = 68
	var restart_button := _button("RESTART", 180, 24, Vector2(112, 48), _restart_match)
	restart_button.anchor_top = 0.0
	restart_button.anchor_bottom = 0.0
	restart_button.offset_top = 20
	restart_button.offset_bottom = 68
	var fire_button := _button("FIRE", 24, 24, Vector2(124, 124), _fire_weapon)
	fire_button.button_down.connect(_fire_down)
	fire_button.button_up.connect(_fire_up)
	_button("AIM", 164, 34, Vector2(94, 62), func(): _set_aim(not aiming))
	_button("RELOAD", 164, 108, Vector2(94, 62), _reload_weapon)
	_button("SWAP", 164, 182, Vector2(94, 62), _switch_weapon)
	_button("GRENADE", 24, 164, Vector2(124, 62), _throw_grenade)
	_button("JUMP", 24, 238, Vector2(124, 62), func(): jump_requested = true)
	_label("WASD MOVE  |  MOUSE LOOK  |  SHIFT SPRINT  |  R RELOAD  |  Q SWAP", Vector2(24, 0), 13, Color(0.72, 0.77, 0.78)).anchor_top = 1.0
	var hint := hud.get_child(hud.get_child_count() - 1) as Label
	hint.anchor_bottom = 1.0
	hint.offset_top = -32
	hint.offset_bottom = -8

func _label(text_value: String, pos: Vector2, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text_value
	label.position = pos
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	label.add_theme_constant_override("shadow_offset_x", 1)
	label.add_theme_constant_override("shadow_offset_y", 1)
	hud.add_child(label)
	return label

func _button(text_value: String, right_margin: float, bottom_margin: float, size: Vector2, callback: Callable) -> Button:
	var button := Button.new()
	button.text = text_value
	button.custom_minimum_size = size
	button.anchor_left = 1.0
	button.anchor_right = 1.0
	button.anchor_top = 1.0
	button.anchor_bottom = 1.0
	button.offset_left = -right_margin - size.x
	button.offset_right = -right_margin
	button.offset_top = -bottom_margin - size.y
	button.offset_bottom = -bottom_margin
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_size_override("font_size", 17)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.035, 0.06, 0.075, 0.84)
	style.border_color = Color(0.28, 0.68, 0.72, 0.9)
	style.set_border_width_all(2)
	style.corner_radius_top_left = 12
	style.corner_radius_top_right = 12
	style.corner_radius_bottom_left = 12
	style.corner_radius_bottom_right = 12
	button.add_theme_stylebox_override("normal", style)
	button.add_theme_color_override("font_color", Color(0.9, 0.95, 0.93))
	button.pressed.connect(callback)
	hud.add_child(button)
	return button

func _build_audio() -> void:
	shot_audio = AudioStreamPlayer.new()
	shot_audio.stream = _wave(4800, 95.0, 0.0011, 0.75)
	shot_audio.volume_db = -6.0
	add_child(shot_audio)
	reload_audio = AudioStreamPlayer.new()
	reload_audio.stream = _wave(2600, 520.0, 0.002, 0.12)
	reload_audio.volume_db = -12.0
	add_child(reload_audio)
	boom_audio = AudioStreamPlayer.new()
	boom_audio.stream = _wave(12000, 55.0, 0.00055, 0.85)
	boom_audio.volume_db = -4.0
	add_child(boom_audio)

func _wave(count: int, frequency: float, decay: float, noise: float) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(count * 2)
	for i in range(count):
		var envelope := exp(-float(i) * decay)
		var tone := sin(TAU * frequency * float(i) / 22050.0) * 0.65
		var sample := clampf((tone + rng.randf_range(-1.0, 1.0) * noise) * envelope, -1.0, 1.0)
		bytes.encode_s16(i * 2, int(sample * 32767.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = 22050
	stream.stereo = false
	stream.data = bytes
	return stream

func _current_weapon() -> Dictionary:
	return weapons[weapon_index]

func _fire_weapon() -> void:
	if match_finished or reloading or fire_cooldown > 0.0:
		return
	var data: Dictionary = _current_weapon()
	if int(data["ammo"]) <= 0:
		_reload_weapon()
		return
	data["ammo"] = int(data["ammo"]) - 1
	weapons[weapon_index] = data
	fire_cooldown = 60.0 / float(data["rpm"])
	if is_instance_valid(shot_audio):
		shot_audio.play()
	_play_recoil()
	_muzzle_flash()
	var pellets := 7 if data["role"] == "SHOTGUN" else 1
	for i in range(pellets):
		var spread := float(data["spread"])
		var offset := Vector2(rng.randf_range(-spread, spread), rng.randf_range(-spread, spread))
		var direction := (camera.global_transform.basis * Vector3(offset.x, offset.y, -1.0)).normalized()
		var origin := camera.global_position
		var end := origin + direction * float(data["range"])
		var query := PhysicsRayQueryParameters3D.create(origin, end)
		query.exclude = [player.get_rid()]
		var hit := get_world_3d().direct_space_state.intersect_ray(query)
		if not hit.is_empty():
			end = hit.position
			var target = hit.collider
			if target != null and target.has_method("take_damage") and int(target.get("team_id")) != PLAYER_TEAM:
				var damage := float(data["damage"])
				if hit.position.y > target.global_position.y + 1.35:
					damage *= 1.7
				target.call("take_damage", damage, player)
				_hit_feedback()
		_tracer(origin, end)

func _tracer(start: Vector3, finish: Vector3) -> void:
	var immediate := ImmediateMesh.new()
	var material := _mat(Color(1.0, 0.72, 0.34), 0.0, 0.2)
	immediate.surface_begin(Mesh.PRIMITIVE_LINES, material)
	immediate.surface_add_vertex(start)
	immediate.surface_add_vertex(finish)
	immediate.surface_end()
	var instance := MeshInstance3D.new()
	instance.mesh = immediate
	add_child(instance)
	get_tree().create_timer(0.07).timeout.connect(instance.queue_free)

func _play_recoil() -> void:
	if not is_instance_valid(weapon_root):
		return
	weapon_root.position = weapon_home + Vector3(0, 0, 0.11)
	var tween := create_tween()
	tween.tween_property(weapon_root, "position", weapon_home, 0.12).set_trans(Tween.TRANS_SINE)

func _muzzle_flash() -> void:
	var light := OmniLight3D.new()
	light.position = Vector3(0.28, -0.18, -1.0)
	light.light_color = Color(1.0, 0.62, 0.28)
	light.light_energy = 2.8
	light.omni_range = 4.0
	camera.add_child(light)
	var tween := create_tween()
	tween.tween_property(light, "light_energy", 0.0, 0.07)
	tween.tween_callback(light.queue_free)

func _hit_feedback() -> void:
	status_label.text = "HIT"
	status_label.add_theme_color_override("font_color", Color(1.0, 0.82, 0.38))
	get_tree().create_timer(0.18).timeout.connect(func(): status_label.text = "SECURE THE COMPOUND")

func _reload_weapon() -> void:
	if reloading or match_finished:
		return
	var data: Dictionary = _current_weapon()
	if int(data["ammo"]) >= int(data["mag_size"]) or int(data["reserve"]) <= 0:
		return
	reloading = true
	if is_instance_valid(reload_audio):
		reload_audio.play()
	if is_instance_valid(magazine_visual):
		var tween := create_tween()
		tween.tween_property(magazine_visual, "position:y", -0.52, 0.22)
		tween.tween_property(magazine_visual, "position:y", -0.30, 0.25).set_delay(0.2)
	await get_tree().create_timer(float(data["reload"])).timeout
	var updated: Dictionary = weapons[weapon_index]
	var needed := int(updated["mag_size"]) - int(updated["ammo"])
	var loaded := mini(needed, int(updated["reserve"]))
	updated["ammo"] = int(updated["ammo"]) + loaded
	updated["reserve"] = int(updated["reserve"]) - loaded
	weapons[weapon_index] = updated
	reloading = false

func _switch_weapon() -> void:
	_select_weapon((weapon_index + 1) % weapons.size())

func _select_weapon(index: int) -> void:
	weapon_index = clampi(index, 0, weapons.size() - 1)
	reloading = false
	_build_weapon()

func _set_aim(value: bool) -> void:
	aiming = value
	if is_instance_valid(camera):
		camera.fov = 48.0 if aiming else 76.0
	if is_instance_valid(weapon_root):
		var target := Vector3(0.12, -0.22, -0.48) if aiming else weapon_home
		create_tween().tween_property(weapon_root, "position", target, 0.12)

func _fire_down() -> void:
	touch_fire = true
	_fire_weapon()

func _fire_up() -> void:
	touch_fire = false

func _throw_grenade() -> void:
	if grenades <= 0 or match_finished:
		return
	grenades -= 1
	var grenade := RigidBody3D.new()
	grenade.position = camera.global_position + -camera.global_transform.basis.z * 0.8
	var mesh := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.16
	sphere.height = 0.32
	mesh.mesh = sphere
	mesh.material_override = _mat(Color(0.20, 0.28, 0.18), 0.35, 0.5)
	grenade.add_child(mesh)
	var collision := CollisionShape3D.new()
	var shape := SphereShape3D.new()
	shape.radius = 0.16
	collision.shape = shape
	grenade.add_child(collision)
	add_child(grenade)
	grenade.linear_velocity = -camera.global_transform.basis.z * 13.0 + Vector3.UP * 5.0
	get_tree().create_timer(2.0).timeout.connect(func(): _explode_grenade(grenade))

func _explode_grenade(grenade: RigidBody3D) -> void:
	if not is_instance_valid(grenade):
		return
	var position := grenade.global_position
	grenade.queue_free()
	if is_instance_valid(boom_audio):
		boom_audio.play()
	for bot in bots.duplicate():
		if is_instance_valid(bot) and bot.global_position.distance_to(position) < 8.0 and int(bot.get("team_id")) != PLAYER_TEAM:
			bot.call("take_damage", 120.0, player)
	var flash := OmniLight3D.new()
	flash.global_position = position
	flash.light_color = Color(1.0, 0.48, 0.18)
	flash.light_energy = 4.0
	flash.omni_range = 10.0
	add_child(flash)
	var tween := create_tween()
	tween.tween_property(flash, "light_energy", 0.0, 0.3)
	tween.tween_callback(flash.queue_free)

func _start_match(selected_mode: String) -> void:
	mode = selected_mode
	match_finished = false
	player_score = 0
	enemy_score = 0
	player_health = 100.0
	grenades = 2
	wave = 1
	match_target = 15 if mode == "TDM" else 12
	for bot in bots:
		if is_instance_valid(bot):
			bot.queue_free()
	bots.clear()
	player.global_position = Vector3(0, 0, 31)
	player.velocity = Vector3.ZERO
	if mode == "TDM":
		_spawn_bot(0, Vector3(-5, 0, 27), "ALLY 01")
		_spawn_bot(0, Vector3(5, 0, 27), "ALLY 02")
		_spawn_bot(1, Vector3(-35, 0, -8), "RAIDER 01")
		_spawn_bot(1, Vector3(-22, 0, -10), "RAIDER 02")
		_spawn_bot(1, Vector3(0, 0, -35), "RAIDER 03")
		_spawn_bot(1, Vector3(22, 0, -10), "RAIDER 04")
		_spawn_bot(1, Vector3(35, 0, -8), "RAIDER 05")
	elif mode == "FFA":
		var points := [Vector3(-36,0,-8), Vector3(-14,0,-36), Vector3(14,0,-36), Vector3(36,0,-8), Vector3(36,0,14), Vector3(-36,0,14)]
		for i in range(points.size()):
			_spawn_bot(i + 1, points[i], "OPERATOR %02d" % (i + 1))
	else:
		_spawn_survival_wave()
	status_label.text = "MODE: %s  |  ELIMINATE HOSTILES" % mode
	_update_hud()

func _spawn_survival_wave() -> void:
	var points := [Vector3(-36,0,-8), Vector3(-36,0,12), Vector3(36,0,-8), Vector3(36,0,12), Vector3(-14,0,-38), Vector3(14,0,-38), Vector3(-14,0,38), Vector3(14,0,38)]
	for i in range(mini(3 + wave, points.size())):
		_spawn_bot(1, points[i], "WAVE %02d" % wave)

func _spawn_bot(team: int, position: Vector3, bot_name: String) -> void:
	var bot := CharacterBody3D.new()
	bot.set_script(BOT_SCRIPT)
	bot.call("initialize", self, team, bot_name)
	bot.position = position
	add_child(bot)
	bot.connect("eliminated", _on_bot_eliminated)
	bots.append(bot)

func find_target_for(bot: Node3D) -> Node3D:
	var best: Node3D = null
	var best_distance := INF
	if player_health > 0.0 and int(bot.get("team_id")) != PLAYER_TEAM:
		best = player
		best_distance = bot.global_position.distance_to(player.global_position)
	for other in bots:
		if not is_instance_valid(other) or other == bot or not bool(other.get("alive")):
			continue
		if mode == "SURVIVAL" and int(other.get("team_id")) == 1:
			continue
		if int(other.get("team_id")) == int(bot.get("team_id")):
			continue
		var distance := bot.global_position.distance_to(other.global_position)
		if distance < best_distance:
			best = other
			best_distance = distance
	return best

func has_line_of_sight(source: Node3D, target: Node3D) -> bool:
	var start := source.global_position + Vector3.UP * 1.35
	var finish := target.global_position + Vector3.UP * 1.25
	var query := PhysicsRayQueryParameters3D.create(start, finish)
	query.exclude = [source.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return hit.is_empty() or hit.get("collider") == target

func bot_attack(attacker: Node3D, target: Node3D) -> void:
	if match_finished or not is_instance_valid(target):
		return
	var damage := 9.0 if mode == "TDM" else 11.0
	_damage_target(target, damage, attacker)

func _damage_target(target: Node3D, amount: float, attacker: Node3D) -> void:
	if target == player:
		if respawn_protection > 0.0 or player_health <= 0.0:
			return
		player_health -= amount
		if player_health <= 0.0:
			_player_eliminated()
	elif target.has_method("take_damage"):
		target.call("take_damage", amount, attacker)

func _player_eliminated() -> void:
	player_health = 0.0
	enemy_score += 1
	if mode == "SURVIVAL":
		match_finished = true
		status_label.text = "MISSION FAILED  |  WAVE %d" % wave
		return
	if mode == "TDM" and enemy_score >= match_target:
		_end_match(false)
		return
	status_label.text = "DOWN  |  RESPAWNING"
	await get_tree().create_timer(2.0).timeout
	if not match_finished:
		player.global_position = Vector3(0, 0, 31)
		player.velocity = Vector3.ZERO
		player_health = 100.0
		respawn_protection = 1.5

func _on_bot_eliminated(bot: Node3D, attacker: Node3D) -> void:
	bots.erase(bot)
	if mode == "TDM":
		if int(bot.get("team_id")) == PLAYER_TEAM:
			enemy_score += 1
		elif attacker == player or (is_instance_valid(attacker) and int(attacker.get("team_id")) == PLAYER_TEAM):
			player_score += 1
	elif mode == "FFA":
		if attacker == player:
			player_score += 1
	elif mode == "SURVIVAL":
		if attacker == player:
			player_score += 1
		if bots.is_empty():
			wave += 1
			status_label.text = "WAVE %d INCOMING" % wave
			get_tree().create_timer(2.0).timeout.connect(_spawn_survival_wave)
	if mode == "TDM":
		if player_score >= match_target:
			_end_match(true)
		elif enemy_score >= match_target:
			_end_match(false)
	elif mode == "FFA" and player_score >= match_target:
		_end_match(true)

func _end_match(victory: bool) -> void:
	match_finished = true
	status_label.text = "MISSION COMPLETE" if victory else "MISSION FAILED"
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

func _cycle_mode() -> void:
	var index := mode_cycle.find(mode)
	_start_match(mode_cycle[(index + 1) % mode_cycle.size()])

func _restart_match() -> void:
	_start_match(mode)

func _update_hud() -> void:
	if not is_instance_valid(hud):
		return
	health_label.text = "HEALTH %03d" % int(maxf(0.0, player_health))
	score_label.text = "BLUE %02d  |  RED %02d" % [player_score, enemy_score]
	var data: Dictionary = _current_weapon()
	ammo_label.text = "%02d / %03d" % [int(data["ammo"]), int(data["reserve"])]
	weapon_label.text = "%s  |  %s  |  GRENADES %d" % [data["name"], data["role"], grenades]
	mode_button.text = "MODE: " + mode

