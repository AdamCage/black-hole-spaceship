extends RefCounted

# The visual mesh and the collision queries share vertices, including the
# diagonal of each quad. No second approximation of the noise field on landing.
const SURFACE = preload("res://world/regolith.gdshader")
const BASE := -0.65
var axis := PackedFloat32Array()
var vertices := PackedVector3Array()
var n := 0
var highland := FastNoiseLite.new()
var detail := FastNoiseLite.new()
var craters := FastNoiseLite.new()
var grain: Texture2D
var air := true

func build(parent: Node3D, atmosphere: bool) -> void:
	air = atmosphere
	highland.seed = 7381 if air else 9654
	highland.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	highland.frequency = 0.00052 if air else .00028
	highland.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	highland.fractal_octaves = 6
	highland.fractal_gain = 0.50
	highland.domain_warp_enabled = true
	highland.domain_warp_frequency = 0.0013
	highland.domain_warp_amplitude = 80.0
	highland.domain_warp_fractal_octaves = 2
	detail.seed = 414 if air else 177
	detail.noise_type = FastNoiseLite.TYPE_SIMPLEX
	detail.frequency = 0.0048
	detail.fractal_octaves = 4
	craters.seed = 588
	craters.frequency = 0.0012
	craters.noise_type = FastNoiseLite.TYPE_CELLULAR
	craters.cellular_distance_function = FastNoiseLite.DISTANCE_EUCLIDEAN
	craters.cellular_return_type = FastNoiseLite.RETURN_DISTANCE
	craters.fractal_type = FastNoiseLite.FRACTAL_NONE
	var noise := FastNoiseLite.new()
	noise.frequency = 0.047
	noise.fractal_octaves = 6
	noise.seed = 463
	var im := noise.get_seamless_image(512,512)
	im.generate_mipmaps()
	grain = ImageTexture.create_from_image(im)
	var half := PackedFloat32Array()
	for i in range(0,160,2): half.append(i)
	for i in range(160,800,8): half.append(i)
	for i in range(800,3008,24): half.append(i)
	for i in range(3008,9152,64): half.append(i)
	for i in range(9152,30000,256): half.append(i)
	for i in range(half.size()-1,0,-1): axis.append(-half[i])
	axis.append_array(half)
	n = axis.size()
	vertices.resize(n*n)
	var normals := PackedVector3Array()
	normals.resize(n*n)
	var indices := PackedInt32Array()
	indices.resize(6*(n-1)*(n-1))
	for j in n:
		var z := axis[j]
		for i in n:
			var x := axis[i]
			var edge := maxf(absf(x)-194.,absf(z)-168.)
			var h := BASE-.12
			if edge > 0.:
				var d := sqrt(x*x+z*z)
				var rough := detail.get_noise_2d(x,z)
				var hills := highland.get_noise_2d(x,z)
				var m := smoothstep(280.,1350.,d+rough*215.)
				var ridges := pow(maxf(0., hills*.79+.32),1.85)
				var hr := (24.+185.*m+smoothstep(2700.,10800.,d)*740.)*ridges + rough*(9.+28.*m)
				if not air:
					var f := craters.get_noise_2d(x,z)+1.
					hr = hr*.62 - 54.*(1.-smoothstep(.0,.28,f)) + 27.*exp(-pow((f-.28)/.052,2.))
				h += (hr-2.)*smoothstep(0.,120.,edge)
			vertices[j*n+i] = Vector3(x,h,z)
	for j in n:
		var prev := maxi(0,j-1)*n
		var next := mini(n-1,j+1)*n
		for i in n:
			var k := j*n+i
			var dx := vertices[j*n+mini(n-1,i+1)]-vertices[j*n+maxi(0,i-1)]
			var dz := vertices[next+i]-vertices[prev+i]
			normals[k] = dz.cross(dx).normalized()
			if j<n-1 and i<n-1:
				var q := (j*(n-1)+i)*6
				indices[q] = k
				indices[q+1] = k+1
				indices[q+2] = k+n
				indices[q+3] = k+n
				indices[q+4] = k+1
				indices[q+5] = k+n+1
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mat := ShaderMaterial.new()
	mat.shader = SURFACE
	mat.set_shader_parameter("grain",grain)
	mat.set_shader_parameter("air",air)
	var mi := MeshInstance3D.new()
	mi.name = "Topography"
	mi.mesh = mesh
	mi.material_override = mat
	parent.add_child(mi)

func height(x: float,z: float) -> float:
	var i := clampi(axis.bsearch(x)-1,0,n-2)
	var j := clampi(axis.bsearch(z)-1,0,n-2)
	var u := clampf((x-axis[i])/(axis[i+1]-axis[i]),0.,1.)
	var v := clampf((z-axis[j])/(axis[j+1]-axis[j]),0.,1.)
	var k := i+j*n
	var h10 := vertices[k+1].y
	var h01 := vertices[k+n].y
	if u+v <= 1.0: return vertices[k].y*(1.-u-v)+h10*u+h01*v
	return vertices[k+n+1].y*(u+v-1.)+h10*(1.-v)+h01*(1.-u)
