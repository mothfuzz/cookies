package spatial2

Capsule :: struct {
    half_height: f32,
    radius: f32,
}

capsule_support :: proc(c: Capsule, dir: [3]f32) -> [3]f32 {
    y := c.half_height if dir.y >= 0 else -c.half_height
    return sphere_support(Sphere{c.radius}, dir) + {0, y, 0}
}
