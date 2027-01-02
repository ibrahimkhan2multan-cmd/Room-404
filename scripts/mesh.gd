# Walls, floors and ceilings: boxes with real-world UVs and soft shading painted into the vertices.
class_name RoomMesh
extends RefCounted

const STEP := 0.75

# shade(point, normal) -> 0..1
static func box(size: Vector3, center: Vector3, tile: float, shade: Callable) -> ArrayMesh:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var tangents := PackedFloat32Array()
	var uvs := PackedVector2Array()
	var colors := PackedColorArray()
	var idx := PackedInt32Array()
	var h := size / 2.0
	# normal, u axis, v axis (v points down the texture)
	var faces := [
		[Vector3.RIGHT, Vector3.FORWARD, Vector3.DOWN], [Vector3.LEFT, Vector3.BACK, Vector3.DOWN],
		[Vector3.BACK, Vector3.RIGHT, Vector3.DOWN], [Vector3.FORWARD, Vector3.LEFT, Vector3.DOWN],
		[Vector3.UP, Vector3.RIGHT, Vector3.BACK], [Vector3.DOWN, Vector3.RIGHT, Vector3.FORWARD],
	]
	for f in faces:
		var n: Vector3 = f[0]
		var u: Vector3 = f[1]
		var v: Vector3 = f[2]
		var su: float = absf(u.dot(size))
		var sv: float = absf(v.dot(size))
		var nu := maxi(1, ceili(su / STEP))
		var nv := maxi(1, ceili(sv / STEP))
		# extra rows near the floor and ceiling so the contact shadow stays narrow
		var us := _cuts(su, nu)
		var vs := _cuts(sv, nv)
		var base := verts.size()
		for b in vs:
			for a in us:
				var p: Vector3 = n * absf(n.dot(h)) + u * (a - su / 2.0) + v * (b - sv / 2.0)
				var world := p + center
				verts.append(p)
				normals.append(n)
				tangents.append_array(PackedFloat32Array([u.x, u.y, u.z, 1.0]))
				uvs.append(Vector2(u.dot(world), v.dot(world)) / tile)
				var s: float = shade.call(world, n)
				colors.append(Color(s, s, s))
		for j in vs.size() - 1:
			for i in us.size() - 1:
				var k := base + j * us.size() + i
				idx.append_array(PackedInt32Array([k, k + 1, k + us.size(), k + 1, k + us.size() + 1, k + us.size()]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TANGENT] = tangents
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

static func _cuts(length: float, n: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for i in n + 1:
		out.append(length * i / n)
	if length > 0.9:
		out.append(0.28)
		out.append(length - 0.28)
	out.sort()
	var clean := PackedFloat32Array([out[0]])
	for x in out:
		if x - clean[clean.size() - 1] > 0.02:
			clean.append(x)
	return clean
