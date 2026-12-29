extends CharacterBody3D

signal eliminated(bot, attacker)

var game: Node
var team_id := 1
var bot_name := "RAIDER"
var health := 100.0
var alive := true
var speed := 3.2
var attack_timer := 0.0
var strafe_sign := 1.0
var health_tag: Label3D

func initialize(manager: Node, team: int, label: String) -> void:
	game = manager
	team_id = team
	bot_name = label
	position = Vector3.ZERO

func _ready() -> void:
	add_to_group("combatants")
	_build_body()
	strafe_sign = -1.0 if randf() < 0.5 else 1.0

func _build_body() -> void:
	var collision := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.34
	capsule.height = 1.8
	collision.shape = capsule
	collision.position.y = 0.9
	add_child(collision)

	var uniform := Color(0.17, 0.22, 0.18) if team_id == 0 else Color(0.30, 0.20, 0.14)
	var armor := Color(0.085, 0.11, 0.10) if team_id == 0 else Color(0.16, 0.13, 0.10)
	var webbing := Color(0.30, 0.27, 0.19)
	var skin := Color(0.43, 0.33, 0.25)
	var boot := Color(0.065, 0.07, 0.065)

	# Combat uniform and plate carrier.
	_part(CapsuleMesh.new(), Vector3(0, 1.02, 0), Vector3(0.82, 1.0, 0.72), uniform)
	_part(BoxMesh.new(), Vector3(0, 1.12, -0.035), Vector3(0.72, 0.62, 0.43), armor)
	_part(BoxMesh.new(), Vector3(0, 1.32, -0.255), Vector3(0.48, 0.28, 0.045), webbing)
	for side in [-1.0, 1.0]:
		_part(BoxMesh.new(), Vector3(side * 0.22, 1.03, -0.27), Vector3(0.16, 0.22, 0.08), webbing)
		_part(BoxMesh.new(), Vector3(side * 0.40, 1.31, 0), Vector3(0.22, 0.28, 0.30), armor)
		_part(CapsuleMesh.new(), Vector3(side * 0.43, 0.88, -0.02), Vector3(0.55, 0.76, 0.55), uniform)
		_part(CapsuleMesh.new(), Vector3(side * 0.44, 0.52, -0.10), Vector3(0.40, 0.65, 0.42), uniform)
		_part(BoxMesh.new(), Vector3(side * 0.18, 0.40, -0.02), Vector3(0.24, 0.72, 0.30), armor)
		_part(BoxMesh.new(), Vector3(side * 0.18, 0.12, -0.10), Vector3(0.27, 0.22, 0.40), boot)
		_part(BoxMesh.new(), Vector3(side * 0.18, 0.47, -0.19), Vector3(0.29, 0.17, 0.09), armor)
		_part(BoxMesh.new(), Vector3(side * 0.43, 0.48, -0.16), Vector3(0.18, 0.16, 0.16), armor)

	# Neck, head, helmet, goggles and headset.
	_part(CylinderMesh.new(), Vector3(0, 1.72, 0), Vector3(0.24, 0.16, 0.24), skin)
	_part(SphereMesh.new(), Vector3(0, 1.91, -0.015), Vector3(0.68, 0.76, 0.66), skin)
	_part(SphereMesh.new(), Vector3(0, 2.04, 0.01), Vector3(0.76, 0.46, 0.74), armor)
	_part(BoxMesh.new(), Vector3(0, 1.96, -0.30), Vector3(0.50, 0.13, 0.045), Color(0.045, 0.07, 0.075))
	_part(BoxMesh.new(), Vector3(0, 2.20, 0.02), Vector3(0.58, 0.10, 0.54), uniform)
	_part(BoxMesh.new(), Vector3(0, 2.27, 0.02), Vector3(0.38, 0.06, 0.36), armor)
	_part(CylinderMesh.new(), Vector3(-0.36, 1.92, 0), Vector3(0.11, 0.20, 0.11), armor)
	_part(CylinderMesh.new(), Vector3(0.36, 1.92, 0), Vector3(0.11, 0.20, 0.11), armor)

	# Backpack, radio antenna, utility belt and knee protection.
	_part(BoxMesh.new(), Vector3(0, 1.18, 0.29), Vector3(0.48, 0.58, 0.24), uniform)
	_part(BoxMesh.new(), Vector3(0, 0.77, -0.015), Vector3(0.70, 0.12, 0.43), webbing)
	_part(CylinderMesh.new(), Vector3(0.25, 1.72, 0.27), Vector3(0.018, 0.46, 0.018), armor)
	_part(BoxMesh.new(), Vector3(-0.29, 1.08, -0.30), Vector3(0.15, 0.20, 0.10), webbing)
	_part(BoxMesh.new(), Vector3(0.29, 1.08, -0.30), Vector3(0.15, 0.20, 0.10), webbing)

	# Compact rifle silhouette held across the chest.
	_part(BoxMesh.new(), Vector3(0.18, 1.18, -0.43), Vector3(0.11, 0.10, 0.82), Color(0.055, 0.065, 0.06))
	_part(BoxMesh.new(), Vector3(0.18, 1.13, -0.34), Vector3(0.12, 0.22, 0.18), armor)
	_part(BoxMesh.new(), Vector3(0.18, 1.28, -0.48), Vector3(0.14, 0.08, 0.22), armor)
	_part(CylinderMesh.new(), Vector3(0.18, 1.18, -0.88), Vector3(0.035, 0.28, 0.035), Color(0.045, 0.05, 0.045))
	health_tag = Label3D.new()
	health_tag.text = bot_name
	health_tag.position = Vector3(0, 2.55, 0)
	health_tag.font_size = 24
	health_tag.pixel_size = 0.006
	health_tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	health_tag.modulate = Color(0.9, 0.92, 0.82)
	add_child(health_tag)
func _material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.8
	return material

func _part(mesh_resource: Resource, pos: Vector3, scale_value: Vector3, color: Color) -> void:
	var mesh := MeshInstance3D.new()
	mesh.mesh = mesh_resource
	mesh.position = pos
	mesh.scale = scale_value
	mesh.material_override = _material(color)
	add_child(mesh)

func _physics_process(delta: float) -> void:
	if not alive or game == null:
		return
	attack_timer = maxf(0.0, attack_timer - delta)
	var target: Node3D = game.call("find_target_for", self)
	if target == null or not is_instance_valid(target):
		velocity.x = move_toward(velocity.x, 0.0, speed * delta)
		velocity.z = move_toward(velocity.z, 0.0, speed * delta)
	else:
		var offset := target.global_position - global_position
		var flat := Vector3(offset.x, 0.0, offset.z)
		var distance := flat.length()
		if distance > 0.1:
			look_at(Vector3(target.global_position.x, global_position.y, target.global_position.z), Vector3.UP)
		var visible: bool = game.call("has_line_of_sight", self, target)
		if distance > 12.0 or not visible:
			var direction := flat.normalized()
			if not visible:
				var side := Vector3(-direction.z, 0, direction.x) * strafe_sign
				direction = (direction * 0.65 + side * 0.75).normalized()
			velocity.x = direction.x * speed
			velocity.z = direction.z * speed
		else:
			var direction := flat.normalized()
			var side := Vector3(-direction.z, 0, direction.x) * strafe_sign
			velocity.x = side.x * speed * 0.55
			velocity.z = side.z * speed * 0.55
			if attack_timer <= 0.0:
				game.call("bot_attack", self, target)
				attack_timer = randf_range(0.65, 1.15)
	if not is_on_floor():
		velocity.y -= 22.0 * delta
	else:
		velocity.y = -0.4
	move_and_slide()

func take_damage(amount: float, attacker: Node3D = null) -> void:
	if not alive:
		return
	health -= amount
	if is_instance_valid(health_tag):
		health_tag.text = "%s  %d" % [bot_name, int(maxf(0.0, health))]
	if health <= 0.0:
		alive = false
		eliminated.emit(self, attacker)
		queue_free()
