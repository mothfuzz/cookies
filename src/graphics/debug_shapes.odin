package graphics

import "core:math/linalg"

//debug mesh generators
// NOTE: these have no UVs and normals are generated smooth style by the default mesh loader
// they're not intended to be lit or textured, anyway.

capsule :: proc(radius: f32, half_height: f32, rings: uint = 8, segments: uint = 16, cap_scale: f32 = 1.0) -> (vertices: []Vertex, indices: []u32) {
    v := make([dynamic]Vertex, context.temp_allocator)
    i := make([dynamic]u32, context.temp_allocator) 

    //generate vertices...
    append(&v, {position={0, half_height + radius*cap_scale, 0}, color={1, 1, 1, 1}}) //north pole
    for ring in 1..<rings/2 {
        for segment in 0..<segments {
            segment_t := f32(segment) / f32(segments) * 2 * linalg.PI //full circumference
            ring_t := f32(ring)/ f32(rings) * linalg.PI //north to south
            x := linalg.cos(segment_t) * radius * linalg.sin(ring_t)
            z := linalg.sin(segment_t) * radius * linalg.sin(ring_t)
            y := radius * cap_scale * linalg.cos(ring_t) + half_height
            append(&v, {position={x, y, z}, color={1, 1, 1, 1}})
        }
    }
    for ring in rings/2..<rings {
        for segment in 0..<segments {
            segment_t := f32(segment) / f32(segments) * 2 * linalg.PI //full circumference
            ring_t := f32(ring)/ f32(rings) * linalg.PI //north to south
            x := linalg.cos(segment_t) * radius * linalg.sin(ring_t)
            z := linalg.sin(segment_t) * radius * linalg.sin(ring_t)
            y := radius * cap_scale * linalg.cos(ring_t) - half_height
            append(&v, {position={x, y, z}, color={1, 1, 1, 1}})
        }
    }
    append(&v, {position={0, -half_height - radius*cap_scale, 0}, color={1, 1, 1, 1}}) //south pole

    //generate indices...
    north := 0
    south := (rings-1)*segments+1
    vi :: #force_inline proc(r, s, segments: uint) -> uint {
        //'vertex index' - offset into the above append order
        return 1 + (r-1)*segments + s
    }
    
    //north cap (fan)
    for s in 0..<segments {
        r := uint(1)
        s0 := s
        s1 := (s + 1) % segments
        append(&i, u32(north))
        append(&i, u32(vi(r, s1, segments)))
        append(&i, u32(vi(r, s0, segments)))
    }

    //center bands (quad strips)
    for r in 1..<rings-1 {
        for s in 0..<segments {
            r0 := r
            r1 := r + 1
            s0 := s
            s1 := (s + 1) % segments
            a := u32(vi(r0, s0, segments))
            b := u32(vi(r0, s1, segments))
            c := u32(vi(r1, s0, segments))
            d := u32(vi(r1, s1, segments))
            append(&i, a)
            append(&i, b)
            append(&i, d)
            append(&i, a)
            append(&i, d)
            append(&i, c)
        }
    }

    //south cap (fan)
    for s in 0..<segments {
        r := rings - 1
        s0 := s
        s1 := (s + 1) % segments
        append(&i, u32(vi(r, s0, segments)))
        append(&i, u32(vi(r, s1, segments)))
        append(&i, u32(south))
    }

    return v[:], i[:]
}

sphere :: proc(radius: f32, rings: uint = 8, segments: uint = 16) -> (vertices: []Vertex, indices: []u32) {
    return capsule(radius, 0, rings, segments)
}

cylinder :: proc(radius: f32, half_height: f32, rings: uint = 8, segments: uint = 16) -> (vertices: []Vertex, indices: []u32) {
    return capsule(radius, half_height, rings, segments, cap_scale=0)
}

cube :: proc(half_extents: [3]f32) -> (vertices: []Vertex, indices: []u32) {
    v := make([dynamic]Vertex, context.temp_allocator)
    i := make([dynamic]u32, context.temp_allocator)

    w := half_extents.x
    h := half_extents.y
    d := half_extents.z

    for p in 0..<8 {
        //get a lil bitwise with it
        append(&v, {position={p&1==0?-w:+w, p&2==0?-h:+h, p&4==0?-d:+d}, color={1, 1, 1, 1}})
    }
    c :: #force_inline proc(side, axis, s, t, i, j: uint) -> uint {
        return side<<axis | i<<s | j<<t
    }
    for axis in uint(0)..<3 {
        for side in uint(0)..<2 {
            s := (axis+1)%3
            t := (axis+2)%3
            if side == 0 {
                append(&i, u32(c(side, axis, s, t, 0, 0)))
                append(&i, u32(c(side, axis, s, t, 0, 1)))
                append(&i, u32(c(side, axis, s, t, 1, 1)))
                append(&i, u32(c(side, axis, s, t, 0, 0)))
                append(&i, u32(c(side, axis, s, t, 1, 1)))
                append(&i, u32(c(side, axis, s, t, 1, 0)))
            } else {
                append(&i, u32(c(side, axis, s, t, 0, 0)))
                append(&i, u32(c(side, axis, s, t, 1, 0)))
                append(&i, u32(c(side, axis, s, t, 1, 1)))
                append(&i, u32(c(side, axis, s, t, 0, 0)))
                append(&i, u32(c(side, axis, s, t, 1, 1)))
                append(&i, u32(c(side, axis, s, t, 0, 1)))
            }
        }
    }
    return v[:], i[:]
}
