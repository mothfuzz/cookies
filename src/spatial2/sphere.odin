package spatial2

import "core:math/linalg"

Sphere :: struct {
    radius: f32,
}

sphere_support :: proc(s: Sphere, dir: [3]f32) -> [3]f32 {
    l := linalg.length2(dir)
    if l < 1e-12 do return 0 //avoid NaN
    return dir * (s.radius / linalg.sqrt(l))
}
