package spatial2

Box :: struct {
    half_extents: [3]f32,
}

box_support :: proc(b: Box, dir: [3]f32) -> [3]f32 {
    return {
        dir.x >= 0 ? b.half_extents.x : -b.half_extents.x,
        dir.y >= 0 ? b.half_extents.y : -b.half_extents.y,
        dir.z >= 0 ? b.half_extents.z : -b.half_extents.z,
    }
}
