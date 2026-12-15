package spatial2

import "core:math/linalg"

Cylinder :: struct {
    half_height: f32,
    radius: f32,
}

cylinder_support :: proc(c: Cylinder, dir: [3]f32) -> [3]f32 {
    l := linalg.length2(dir.xz)
    y := c.half_height if dir.y >= 0 else -c.half_height
    if l < 1e-12 do return {0, y, 0} //dir is parallel to axis: return the cap center
    d := dir.xz * c.radius / linalg.sqrt(l)
    return {d[0], y, d[1]}
}
