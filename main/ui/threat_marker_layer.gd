extends Control

## Subtle edge markers for off-screen enemies: small amber chevrons with a
## dark halo, only for the closest few targets.

const MAX_MARKERS := 6
const EDGE_MARGIN := 96.0
const VIEW_SAFE_MARGIN := 0.72
const MAX_DISTANCE := 70.0
const MARKER_RADIUS := 15.0
const MARKER_COLOR := Color(1.0, 0.74, 0.4, 0.88)
const HALO_COLOR := Color(0.04, 0.06, 0.11, 0.5)

var _camera: XRCamera3D


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_camera = get_tree().get_first_node_in_group("xr_camera") as XRCamera3D


func _process(_delta: float) -> void:
	if visible and _camera != null:
		queue_redraw()


func _draw() -> void:
	if _camera == null:
		return
	var layer_size := size
	if layer_size.x <= 1.0 or layer_size.y <= 1.0:
		return
	var center := layer_size * 0.5
	var inv_camera := _camera.global_transform.affine_inverse()
	var tan_v := tan(deg_to_rad(_camera.fov * 0.5))
	var aspect := layer_size.x / layer_size.y
	var tan_h := tan_v * aspect
	var candidates: Array[Dictionary] = []

	for node in get_tree().get_nodes_in_group("enemies"):
		var enemy := node as Enemy
		if enemy == null or not enemy.is_alive():
			continue
		var world_pos := enemy.global_position + Vector3(0.0, 0.85, 0.0)
		var local := inv_camera * world_pos
		var depth := -local.z
		var on_screen := false
		if depth > 0.05:
			var nx := local.x / (depth * tan_h)
			var ny := local.y / (depth * tan_v)
			on_screen = absf(nx) <= VIEW_SAFE_MARGIN and absf(ny) <= VIEW_SAFE_MARGIN
		if on_screen:
			continue
		var distance := enemy.global_position.distance_to(_camera.global_position)
		if distance > MAX_DISTANCE:
			continue
		var direction := Vector2(local.x, -local.y)
		if direction.length_squared() < 0.0001:
			direction = Vector2(0.0, 1.0)
		candidates.append({
			"direction": direction.normalized(),
			"distance": distance,
		})

	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["distance"]) < float(b["distance"])
	)
	var half := center - Vector2(EDGE_MARGIN, EDGE_MARGIN)
	var now := Time.get_ticks_msec() / 1000.0
	var count := mini(candidates.size(), MAX_MARKERS)
	for i in count:
		var direction: Vector2 = candidates[i]["direction"]
		var distance: float = candidates[i]["distance"]
		var scale_x := half.x / maxf(absf(direction.x), 0.0001)
		var scale_y := half.y / maxf(absf(direction.y), 0.0001)
		var edge_pos := center + direction * minf(scale_x, scale_y)
		var perpendicular := Vector2(-direction.y, direction.x)
		var pulse := 0.65 + 0.25 * sin(now * 4.0 + float(i) * 1.3)
		var distance_fade := clampf(1.15 - distance / 80.0, 0.5, 1.0)
		var color := Color(MARKER_COLOR.r, MARKER_COLOR.g, MARKER_COLOR.b, pulse * distance_fade)
		draw_circle(edge_pos, MARKER_RADIUS, HALO_COLOR)
		draw_arc(edge_pos, MARKER_RADIUS, 0.0, TAU, 24, Color(color.r, color.g, color.b, color.a * 0.35), 1.5, true)
		var tip := edge_pos + direction * 5.0
		var wing_a := edge_pos - direction * 4.5 + perpendicular * 5.5
		var wing_b := edge_pos - direction * 4.5 - perpendicular * 5.5
		draw_polyline(PackedVector2Array([wing_a, tip, wing_b]), color, 3.0, true)
		draw_circle(edge_pos, 2.0, color)
