extends Node3D

# ECHOES: a compact, touch-friendly vertical-slice prototype.
# Controls: drag right side to aim, tap FIRE, tap OPTICS to zoom.
# Desktop testing: mouse drag + left click; WASD to move.

var camera: Camera3D
var player: CharacterBody3D
var target: Node3D
var target_mesh: MeshInstance3D
var hud: CanvasLayer
var aim_label: Label
var mission_label: Label
var status_label: Label
var fire_button: Button
var optics_button: Button
var move_left := false
var move_right := false
var move_forward := false
var move_back := false
var dragging := false
var last_pointer := Vector2.ZERO
var yaw := 0.0
var pitch := -0.08
var zoomed := false
var shot_cooldown := 0.0
var target_phase := 0.0
var objective_complete := false
var base_fov := 72.0
var weapon_root: Node3D
var bolt_carrier: Node3D
var bolt_handle: Node3D
var reload_button: Button
var ammo := 5
var reloading := false
var weapon_home := Vector3(0.34, -0.31, -0.78)

func _ready() -> void:
    _build_world()
    _build_player()
    _build_weapon()
    _build_target()
    _build_hud()
    Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _build_world() -> void:
    var world_env := WorldEnvironment.new()
    var env := Environment.new()
    env.background_mode = Environment.BG_SKY
    var sky := Sky.new()
    var sky_mat := ProceduralSkyMaterial.new()
    sky_mat.sky_top_color = Color(0.035, 0.07, 0.12)
    sky_mat.sky_horizon_color = Color(0.72, 0.43, 0.27)
    sky_mat.ground_bottom_color = Color(0.035, 0.045, 0.05)
    sky_mat.ground_horizon_color = Color(0.18, 0.14, 0.12)
    sky.sky_material = sky_mat
    env.sky = sky
    env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    env.ambient_light_color = Color(0.48, 0.52, 0.6)
    env.ambient_light_energy = 0.55
    env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
    env.glow_enabled = true
    env.glow_intensity = 0.35
    world_env.environment = env
    add_child(world_env)

    var sun := DirectionalLight3D.new()
    sun.rotation_degrees = Vector3(-38, -28, 0)
    sun.light_energy = 1.25
    sun.shadow_enabled = true
    add_child(sun)

    _make_box("Ground", Vector3(0, -0.55, -28), Vector3(100, 1, 100), Color(0.16, 0.18, 0.17), true)

    # Rooftop firing position and layered city blocks.
    _make_box("Rooftop", Vector3(0, -0.05, 0), Vector3(15, 0.5, 13), Color(0.22, 0.23, 0.23), true)
    _make_box("Parapet", Vector3(0, 0.55, -6.2), Vector3(15, 1.2, 0.35), Color(0.31, 0.31, 0.29), true)
    _make_box("Left parapet", Vector3(-7.3, 0.45, -1), Vector3(0.35, 1, 10), Color(0.27, 0.28, 0.27), true)
    _make_box("Right parapet", Vector3(7.3, 0.45, -1), Vector3(0.35, 1, 10), Color(0.27, 0.28, 0.27), true)

    var rng := RandomNumberGenerator.new()
    rng.seed = 47
    for i in range(24):
        var x := rng.randf_range(-42, 42)
        var z := rng.randf_range(-65, -17)
        if abs(x) < 10 and z > -32:
            x += 16 if x >= 0 else -16
        var h := rng.randf_range(5, 22)
        var w := rng.randf_range(5, 11)
        var d := rng.randf_range(5, 12)
        var tint := rng.randf_range(0.72, 1.15)
        var col := Color(0.24 * tint, 0.27 * tint, 0.29 * tint)
        _make_box("City block %02d" % i, Vector3(x, h * 0.5 - 0.5, z), Vector3(w, h, d), col, true)
        # Sparse warm window strips add scale and depth without expensive geometry.
        if i % 2 == 0:
            _make_box("Window band", Vector3(x, h * 0.55, z - d * 0.505), Vector3(w * 0.72, 0.12, 0.08), Color(0.72, 0.43, 0.19), false)

    # Atmospheric distant ridge.
    _make_box("Distant skyline", Vector3(0, 5, -82), Vector3(120, 12, 2), Color(0.12, 0.15, 0.18), false)

func _make_box(label: String, pos: Vector3, size: Vector3, color: Color, collision: bool) -> Node3D:
    var root := StaticBody3D.new() if collision else Node3D.new()
    root.name = label
    root.position = pos
    var mesh := MeshInstance3D.new()
    var box := BoxMesh.new()
    box.size = size
    mesh.mesh = box
    var mat := StandardMaterial3D.new()
    mat.albedo_color = color
    mat.roughness = 0.78
    mesh.material_override = mat
    root.add_child(mesh)
    if collision:
        var shape := CollisionShape3D.new()
        var box_shape := BoxShape3D.new()
        box_shape.size = size
        shape.shape = box_shape
        root.add_child(shape)
    add_child(root)
    return root

func _build_player() -> void:
    player = CharacterBody3D.new()
    player.position = Vector3(0, 0.85, 3.5)
    add_child(player)
    var collision := CollisionShape3D.new()
    var capsule := CapsuleShape3D.new()
    capsule.radius = 0.35
    capsule.height = 1.7
    collision.shape = capsule
    player.add_child(collision)

    camera = Camera3D.new()
    camera.position = Vector3(0, 0.25, 0)
    camera.fov = base_fov
    camera.current = true
    player.add_child(camera)

func _build_target() -> void:
    target = Node3D.new()
    target.name = "ReconContact"
    target.position = Vector3(5.5, 0.0, -37.0)
    add_child(target)

    var torso := MeshInstance3D.new()
    var capsule := CapsuleMesh.new()
    capsule.radius = 0.38
    capsule.height = 1.45
    torso.mesh = capsule
    torso.position.y = 0.95
    var uniform := StandardMaterial3D.new()
    uniform.albedo_color = Color(0.19, 0.24, 0.22)
    uniform.roughness = 0.88
    torso.material_override = uniform
    target.add_child(torso)

    var head := MeshInstance3D.new()
    var sphere := SphereMesh.new()
    sphere.radius = 0.22
    sphere.height = 0.44
    head.mesh = sphere
    head.position.y = 1.82
    var skin := StandardMaterial3D.new()
    skin.albedo_color = Color(0.34, 0.27, 0.22)
    head.material_override = skin
    target.add_child(head)

    var marker := MeshInstance3D.new()
    var ring := TorusMesh.new()
    ring.inner_radius = 0.42
    ring.outer_radius = 0.48
    marker.mesh = ring
    marker.position.y = 2.35
    var glow_mat := StandardMaterial3D.new()
    glow_mat.albedo_color = Color(0.85, 0.38, 0.16)
    glow_mat.emission_enabled = true
    glow_mat.emission = Color(0.65, 0.12, 0.035)
    marker.material_override = glow_mat
    target.add_child(marker)

func _build_hud() -> void:
    hud = CanvasLayer.new()
    add_child(hud)

    var panel := ColorRect.new()
    panel.position = Vector2(18, 18)
    panel.size = Vector2(360, 104)
    panel.color = Color(0.025, 0.035, 0.045, 0.78)
    hud.add_child(panel)

    mission_label = Label.new()
    mission_label.position = Vector2(34, 27)
    mission_label.text = "ECHOES  /  OPERATION: DUSKLINE"
    mission_label.add_theme_font_size_override("font_size", 18)
    mission_label.add_theme_color_override("font_color", Color(0.9, 0.78, 0.58))
    hud.add_child(mission_label)

    status_label = Label.new()
    status_label.position = Vector2(34, 58)
    status_label.text = "OBJECTIVE: Identify the contact before engaging"
    status_label.add_theme_font_size_override("font_size", 14)
    status_label.add_theme_color_override("font_color", Color(0.77, 0.82, 0.83))
    hud.add_child(status_label)

    aim_label = Label.new()
    aim_label.anchor_left = 0.5
    aim_label.anchor_top = 0.5
    aim_label.position = Vector2(-110, 28)
    aim_label.size = Vector2(220, 30)
    aim_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    aim_label.text = "+"
    aim_label.add_theme_font_size_override("font_size", 30)
    aim_label.add_theme_color_override("font_color", Color(0.9, 0.85, 0.7, 0.85))
    hud.add_child(aim_label)

    var fire := _make_button("FIRE", Vector2(-150, -112), Vector2(118, 76), Color(0.45, 0.12, 0.08, 0.92))
    fire.anchor_left = 1.0
    fire.anchor_top = 1.0
    fire.anchor_right = 1.0
    fire.anchor_bottom = 1.0
    fire.pressed.connect(_fire)
    fire_button = fire

    var reload_btn := _make_button("CYCLE BOLT", Vector2(-292, -164), Vector2(126, 48), Color(0.18, 0.16, 0.11, 0.94))
    reload_btn.anchor_left = 1.0
    reload_btn.anchor_top = 1.0
    reload_btn.anchor_right = 1.0
    reload_btn.anchor_bottom = 1.0
    reload_btn.pressed.connect(_reload_weapon)
    reload_button = reload_btn

    var optics := _make_button("OPTICS  x4", Vector2(-292, -98), Vector2(126, 58), Color(0.08, 0.16, 0.19, 0.92))
    optics.anchor_left = 1.0
    optics.anchor_top = 1.0
    optics.anchor_right = 1.0
    optics.anchor_bottom = 1.0
    optics.pressed.connect(_toggle_zoom)
    optics_button = optics

    var info := Label.new()
    info.anchor_left = 0.0
    info.anchor_top = 1.0
    info.position = Vector2(22, -72)
    info.text = "DRAG TO AIM  •  WASD / LEFT STICK TO REPOSITION"
    info.add_theme_font_size_override("font_size", 13)
    info.add_theme_color_override("font_color", Color(0.72, 0.77, 0.78, 0.9))
    hud.add_child(info)

    var decision := _make_button("OBSERVE", Vector2(20, 138), Vector2(130, 48), Color(0.08, 0.18, 0.16, 0.92))
    decision.pressed.connect(_observe_target)

func _make_button(text_value: String, pos: Vector2, size_value: Vector2, color: Color) -> Button:
    var b := Button.new()
    b.text = text_value
    b.position = pos
    b.size = size_value
    b.add_theme_font_size_override("font_size", 16)
    b.add_theme_color_override("font_color", Color(0.95, 0.94, 0.88))
    var style := StyleBoxFlat.new()
    style.bg_color = color
    style.corner_radius_top_left = 8
    style.corner_radius_top_right = 8
    style.corner_radius_bottom_left = 8
    style.corner_radius_bottom_right = 8
    style.border_width_left = 1
    style.border_width_right = 1
    style.border_width_top = 1
    style.border_width_bottom = 1
    style.border_color = Color(0.75, 0.65, 0.48, 0.5)
    b.add_theme_stylebox_override("normal", style)
    b.add_theme_stylebox_override("hover", style)
    b.add_theme_stylebox_override("pressed", style)
    hud.add_child(b)
    return b

func _unhandled_input(event: InputEvent) -> void:
    if event is InputEventScreenTouch:
        if event.pressed:
            dragging = true
            last_pointer = event.position
        else:
            dragging = false
    elif event is InputEventScreenDrag:
        if dragging:
            _aim_by(event.relative)
    elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
        if event.pressed:
            dragging = true
            last_pointer = event.position
        else:
            dragging = false
    elif event is InputEventMouseMotion and dragging:
        _aim_by(event.relative)
    elif event is InputEventKey and event.pressed:
        if event.keycode == KEY_ESCAPE:
            get_tree().quit()
        elif event.keycode == KEY_R:
            _reload_weapon()

func _aim_by(delta: Vector2) -> void:
    yaw -= delta.x * 0.0025
    pitch -= delta.y * 0.0022
    pitch = clamp(pitch, -0.72, 0.42)
    player.rotation.y = yaw
    camera.rotation.x = pitch

func _physics_process(delta: float) -> void:
    shot_cooldown = maxf(0.0, shot_cooldown - delta)
    target_phase += delta
    if not objective_complete:
        target.position.x = 5.5 + sin(target_phase * 0.24) * 1.2

    var move := Vector3.ZERO
    if Input.is_key_pressed(KEY_W): move.z -= 1
    if Input.is_key_pressed(KEY_S): move.z += 1
    if Input.is_key_pressed(KEY_A): move.x -= 1
    if Input.is_key_pressed(KEY_D): move.x += 1
    move = move.normalized()
    var direction := (player.transform.basis * move).normalized()
    player.velocity.x = lerpf(player.velocity.x, direction.x * 2.0, delta * 5.0)
    player.velocity.z = lerpf(player.velocity.z, direction.z * 2.0, delta * 5.0)
    player.velocity.y = 0
    player.move_and_slide()

func _toggle_zoom() -> void:
    zoomed = not zoomed
    camera.fov = 24.0 if zoomed else base_fov
    optics_button.text = "OPTICS  x8" if zoomed else "OPTICS  x4"

func _observe_target() -> void:
    if objective_complete:
        return
    var distance := camera.global_position.distance_to(target.global_position + Vector3.UP)
    status_label.text = "CONTACT: movement pattern logged  /  range %.0fm" % distance

func _fire() -> void:
    if shot_cooldown > 0.0 or objective_complete or reloading:
        return
    if ammo <= 0:
        status_label.text = "MAGAZINE EMPTY  /  Cycle the bolt and reload"
        return
    ammo -= 1
    _weapon_recoil()
    shot_cooldown = 0.65
    var from := camera.global_position
    var to := from + (-camera.global_transform.basis.z) * 120.0
    var query := PhysicsRayQueryParameters3D.create(from, to)
    query.collide_with_areas = true
    var hit := get_world_3d().direct_space_state.intersect_ray(query)

    # Aim tolerance around the moving contact creates a readable mobile prototype.
    var target_center := target.global_position + Vector3.UP * 1.0
    var aim_dir := (target_center - from).normalized()
    var view_dir := (-camera.global_transform.basis.z).normalized()
    var alignment := aim_dir.dot(view_dir)
    if alignment > 0.997:
        objective_complete = true
        status_label.text = "OBJECTIVE COMPLETE  /  CONTACT NEUTRALIZED"
        mission_label.text = "ECHOES  /  DUSKLINE COMPLETE"
        target.visible = false
        aim_label.text = "✓"
        aim_label.add_theme_color_override("font_color", Color(0.5, 0.9, 0.65))
    else:
        status_label.text = "SHOT MISSED  /  Reassess, observe, and adjust"
        aim_label.text = "·"
        await get_tree().create_timer(0.22).timeout
        aim_label.text = "+"


func _build_weapon() -> void:
    # First-person rifle silhouette, built from lightweight meshes for mobile.
    weapon_root = Node3D.new()
    weapon_root.name = "FirstPersonRifle"
    weapon_root.position = weapon_home
    camera.add_child(weapon_root)

    var dark := Color(0.075, 0.085, 0.09)
    var metal := Color(0.19, 0.21, 0.22)
    var polymer := Color(0.12, 0.13, 0.12)
    var accent := Color(0.34, 0.27, 0.18)

    _weapon_box(weapon_root, "Stock", Vector3(0, -0.015, 0.30), Vector3(0.13, 0.17, 0.48), polymer)
    _weapon_box(weapon_root, "Receiver", Vector3(0, 0.015, -0.02), Vector3(0.16, 0.13, 0.38), metal)
    _weapon_box(weapon_root, "Fore-end", Vector3(0, -0.015, -0.36), Vector3(0.13, 0.13, 0.42), polymer)
    _weapon_cylinder(weapon_root, "Barrel", Vector3(0, 0.025, -0.69), 0.027, 0.68, dark)
    _weapon_cylinder(weapon_root, "Suppressor", Vector3(0, 0.025, -1.08), 0.043, 0.22, metal)
    _weapon_box(weapon_root, "Scope tube", Vector3(0, 0.13, -0.12), Vector3(0.095, 0.095, 0.39), dark)
    _weapon_cylinder(weapon_root, "Scope front ring", Vector3(0, 0.13, -0.34), 0.073, 0.055, metal)
    _weapon_cylinder(weapon_root, "Scope rear ring", Vector3(0, 0.13, 0.09), 0.064, 0.05, metal)
    _weapon_box(weapon_root, "Scope glass", Vector3(0, 0.13, -0.372), Vector3(0.07, 0.07, 0.008), Color(0.12, 0.25, 0.29))

    # Bolt carrier moves rearward; handle pivots up, then down to lock.
    bolt_carrier = Node3D.new()
    bolt_carrier.name = "BoltCarrier"
    bolt_carrier.position = Vector3(0.105, 0.105, 0.045)
    weapon_root.add_child(bolt_carrier)
    _weapon_cylinder(bolt_carrier, "Bolt body", Vector3(0, 0, 0), 0.026, 0.19, metal)
    bolt_handle = Node3D.new()
    bolt_handle.name = "BoltHandlePivot"
    bolt_carrier.add_child(bolt_handle)
    _weapon_cylinder(bolt_handle, "Bolt stem", Vector3(0.055, 0, 0), 0.012, 0.11, accent, Vector3(0, 0, 90))
    _weapon_sphere(bolt_handle, "Bolt knob", Vector3(0.115, 0, 0), 0.028, metal)

    _weapon_box(weapon_root, "Trigger guard", Vector3(0, -0.12, 0.13), Vector3(0.10, 0.018, 0.13), accent)
    _weapon_box(weapon_root, "Magazine", Vector3(0, -0.14, -0.015), Vector3(0.105, 0.17, 0.12), dark)

func _weapon_material(color: Color, roughness_value: float = 0.42) -> StandardMaterial3D:
    var mat := StandardMaterial3D.new()
    mat.albedo_color = color
    mat.metallic = 0.55 if roughness_value < 0.5 else 0.12
    mat.roughness = roughness_value
    return mat

func _weapon_box(parent: Node3D, part_name: String, pos: Vector3, dimensions: Vector3, color: Color) -> MeshInstance3D:
    var node := MeshInstance3D.new()
    node.name = part_name
    var mesh := BoxMesh.new()
    mesh.size = dimensions
    node.mesh = mesh
    node.position = pos
    node.material_override = _weapon_material(color)
    parent.add_child(node)
    return node

func _weapon_cylinder(parent: Node3D, part_name: String, pos: Vector3, radius: float, height: float, color: Color, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
    var node := MeshInstance3D.new()
    node.name = part_name
    var mesh := CylinderMesh.new()
    mesh.top_radius = radius
    mesh.bottom_radius = radius
    mesh.height = height
    mesh.radial_segments = 12
    node.mesh = mesh
    node.position = pos
    node.rotation_degrees = rot_deg
    node.material_override = _weapon_material(color)
    parent.add_child(node)
    return node

func _weapon_sphere(parent: Node3D, part_name: String, pos: Vector3, radius: float, color: Color) -> MeshInstance3D:
    var node := MeshInstance3D.new()
    node.name = part_name
    var mesh := SphereMesh.new()
    mesh.radius = radius
    mesh.height = radius * 2.0
    mesh.radial_segments = 12
    mesh.rings = 8
    node.mesh = mesh
    node.position = pos
    node.material_override = _weapon_material(color)
    parent.add_child(node)
    return node

func _weapon_recoil() -> void:
    var tw := create_tween()
    tw.tween_property(weapon_root, "position:z", weapon_home.z + 0.075, 0.055).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
    tw.parallel().tween_property(weapon_root, "rotation:x", -0.045, 0.055)
    tw.tween_property(weapon_root, "position:z", weapon_home.z, 0.24).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
    tw.parallel().tween_property(weapon_root, "rotation:x", 0.0, 0.24)

func _reload_weapon() -> void:
    if reloading or objective_complete:
        return
    reloading = true
    reload_button.disabled = true
    fire_button.disabled = true
    status_label.text = "MANUAL ACTION  /  Cycling bolt..."
    var tw := create_tween()
    tw.set_trans(Tween.TRANS_SINE)
    # Lift the bolt handle to unlock.
    tw.tween_property(bolt_handle, "rotation:z", -0.95, 0.22)
    # Pull the bolt fully rearward with a short, deliberate pause.
    tw.tween_property(bolt_carrier, "position:z", 0.235, 0.34).set_ease(Tween.EASE_OUT)
    tw.tween_interval(0.18)
    # Push forward and rotate down to lock.
    tw.tween_property(bolt_carrier, "position:z", 0.045, 0.30).set_ease(Tween.EASE_IN_OUT)
    tw.tween_property(bolt_handle, "rotation:z", 0.0, 0.24).set_ease(Tween.EASE_IN_OUT)
    tw.tween_callback(func():
        ammo = 5
        reloading = false
        reload_button.disabled = false
        fire_button.disabled = false
        status_label.text = "CHAMBER READY  /  5 ROUND CAPACITY"
    )
