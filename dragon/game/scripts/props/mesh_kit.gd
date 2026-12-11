class_name MeshKit
## Small procedural geometry helpers for the placeholder art (rounded, low-poly, clockwise front faces).


## Surface of revolution around +Y. `profile` holds (radius, height) points; walk it so that the OUTSIDE is on the
## right of the direction of travel (bottom-centre -> out along the base -> up the side -> in across the top), and
## the normals come out right. `smooth` averages normals at profile points (rounded look); repeat a point to keep a
## sharp crease there. Vertex colours: `colors` (optional, one per profile point).
static func lathe(profile: PackedVector2Array, segments: int, smooth := true, colors := PackedColorArray()) -> ArrayMesh:
	var n := profile.size()
	# Normal of each profile segment in the (r, y) plane: (dy, -dr).
	var seg_n: Array[Vector2] = []
	for i in n - 1:
		var d := profile[i + 1] - profile[i]
		seg_n.append(Vector2(d.y, -d.x).normalized() if d.length() > 1e-6 else Vector2.ZERO)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in n - 1:
		var a := profile[i]
		var b := profile[i + 1]
		if (b - a).length() < 1e-6:
			continue
		var na := seg_n[i]
		var nb := seg_n[i]
		if smooth:
			if i > 0 and seg_n[i - 1] != Vector2.ZERO and profile[i - 1].distance_to(a) > 1e-6:
				na = (seg_n[i - 1] + seg_n[i]).normalized()
			if i + 1 < n - 1 and seg_n[i + 1] != Vector2.ZERO:
				nb = (seg_n[i] + seg_n[i + 1]).normalized()
		var ca := colors[i] if colors.size() > i else Color.WHITE
		var cb := colors[i + 1] if colors.size() > i + 1 else Color.WHITE
		for s in segments:
			var t0 := TAU * s / segments
			var t1 := TAU * (s + 1) / segments
			var a0 := Vector3(cos(t0) * a.x, a.y, sin(t0) * a.x)
			var a1 := Vector3(cos(t1) * a.x, a.y, sin(t1) * a.x)
			var b0 := Vector3(cos(t0) * b.x, b.y, sin(t0) * b.x)
			var b1 := Vector3(cos(t1) * b.x, b.y, sin(t1) * b.x)
			var na0 := Vector3(cos(t0) * na.x, na.y, sin(t0) * na.x)
			var na1 := Vector3(cos(t1) * na.x, na.y, sin(t1) * na.x)
			var nb0 := Vector3(cos(t0) * nb.x, nb.y, sin(t0) * nb.x)
			var nb1 := Vector3(cos(t1) * nb.x, nb.y, sin(t1) * nb.x)
			_v(st, b1, nb1, cb)
			_v(st, b0, nb0, cb)
			_v(st, a0, na0, ca)
			_v(st, b1, nb1, cb)
			_v(st, a0, na0, ca)
			_v(st, a1, na1, ca)
	return st.commit()


## Points on the lathe (for a ConvexPolygonShape3D around it).
static func lathe_points(profile: PackedVector2Array, segments: int) -> PackedVector3Array:
	var pts := PackedVector3Array()
	for p in profile:
		if p.x < 1e-5:
			pts.append(Vector3(0.0, p.y, 0.0))
			continue
		for s in segments:
			var t := TAU * s / segments
			pts.append(Vector3(cos(t) * p.x, p.y, sin(t) * p.x))
	return pts


## Flat-shaded convex mesh from faces, each a clockwise (seen from outside) polygon of points.
static func faceted(faces: Array, color := Color.WHITE) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for f in faces:
		var poly: PackedVector3Array = f
		var nrm := (poly[2] - poly[0]).cross(poly[1] - poly[0]).normalized()
		for k in range(1, poly.size() - 1):
			_v(st, poly[0], nrm, color)
			_v(st, poly[k], nrm, color)
			_v(st, poly[k + 1], nrm, color)
	return st.commit()


## Flat-shaded convex hull of a small point set (gems, shards; <= ~16 points). Brute force: keeps every
## triangle whose plane has all the other points behind it.
static func hull_mesh(points: PackedVector3Array, color := Color.WHITE) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := points.size()
	var centre := Vector3.ZERO
	for p in points:
		centre += p
	centre /= n
	var seen := {}
	for i in n:
		for j in range(i + 1, n):
			for k in range(j + 1, n):
				var a := points[i]
				var b := points[j]
				var c := points[k]
				var nrm := (b - a).cross(c - a)
				if nrm.length() < 1e-9:
					continue
				nrm = nrm.normalized()
				if nrm.dot(a - centre) < 0.0:
					nrm = -nrm
					var tmp := b
					b = c
					c = tmp
				var ok := true
				for m in n:
					if m != i and m != j and m != k and nrm.dot(points[m] - a) > 1e-6:
						ok = false
						break
				if not ok:
					continue
				var key := "%d_%d_%d" % [i, j, k]
				if seen.has(key):
					continue
				seen[key] = true
				# Clockwise seen from outside (along -nrm): a, c, b when (b-a)x(c-a) points outward.
				_v(st, a, nrm, color)
				_v(st, c, nrm, color)
				_v(st, b, nrm, color)
	return st.commit()


static func _v(st: SurfaceTool, p: Vector3, n: Vector3, c: Color) -> void:
	st.set_color(c)
	st.set_normal(n)
	st.add_vertex(p)
