@tool
extends ShapeCast3D
class_name ClimbConeShape
## Cone-shaped climb probe owned by the ShapeCast3D node itself.
##
## Builds a solid convex cone (apex at the local origin, wide base facing local -Z) and
## keeps it current live: being a @tool script it also runs in the editor, so the cone
## exists the moment the scene is opened and rebuilds as soon as any export below is
## tweaked in the Inspector. Query config (collision_mask, max_results, target_position,
## enabled) uses ShapeCast3D's own exported properties and is stored on the scene.
## Attached to: ClimbProbe/GripShapeCast and ClimbProbe/SecondaryDetectClimbable.

@export_group("Cone Shape")
## Apex-to-base distance along local -Z.
@export var cone_height: float = 0.35:
	set(value):
		cone_height = value
		_rebuild_cone()
## Radius of the wide base ring in the local XY plane.
@export var cone_radius: float = 0.18:
	set(value):
		cone_radius = value
		_rebuild_cone()
## Ring segments of the base (higher = rounder, slightly costlier).
@export_range(3, 64, 1) var ring_segments: int = 12:
	set(value):
		ring_segments = value
		_rebuild_cone()


func _ready() -> void:
	# _ready() also runs in the editor for tool scripts: the cone is built when the scene
	# is opened, and rebuilt again here in case scene-loaded values arrived after the
	# setters were guarded out (values are assigned after object init, before _ready).
	_rebuild_cone()


## Build a solid cone as a ConvexPolygonShape3D from a point cloud: apex at the local
## origin, base ring of `ring_segments` points at z = -cone_height, radius `cone_radius`
## in the XY plane. The apex + ring ARE the convex hull of a cone, so this is a valid
## convex polyhedron. The wide base faces local -Z (toward the surface, since ClimbProbe
## aims -Z at the wall). Adapted from the community snippet for the grip/support shape casts.
func _rebuild_cone() -> void:
	if not is_inside_tree():
		# Setters can fire while the scene is still loading, before the node enters the
		# tree. _ready() rebuilds once the node is placed, so skipping here is safe.
		return
	var points := PackedVector3Array()
	points.append(Vector3.ZERO)
	for i in range(ring_segments):
		var angle: float = (float(i) / float(ring_segments)) * TAU
		points.append(Vector3(cos(angle) * cone_radius, sin(angle) * cone_radius, -cone_height))
	var cone := ConvexPolygonShape3D.new()
	cone.points = points
	shape = cone
