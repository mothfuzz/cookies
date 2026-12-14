package graphics


white_tex: Texture
black_tex: Texture
trans_tex: Texture
normal_tex: Texture
pbr_tex: Texture
white_cubemap: Texture
black_cubemap: Texture
trans_cubemap: Texture

white_material: Material

//dimensions...
point_mesh: Mesh
line_mesh: Mesh
quad_mesh: Mesh
cube_mesh: Mesh

init_defaults :: proc() {
    white_tex = make_texture({0xffffffff}, 1)
    black_tex = make_texture({0xff000000}, 1)
    trans_tex = make_texture({0x00000000}, 1)
    normal_tex = make_texture({0xffff8080}, 1, true)
    pbr_tex = make_texture({0xff00ffff}, 1, true)
    white_cubemap = make_cubemap({0xffffffff}, {0xffffffff}, {0xffffffff}, {0xffffffff}, {0xffffffff}, {0xffffffff}, 1)
    black_cubemap = make_cubemap({0xff000000}, {0xff000000}, {0xff000000}, {0xff000000}, {0xff000000}, {0xff000000}, 1)
    trans_cubemap = make_cubemap({0x00000000}, {0x00000000}, {0x00000000}, {0x00000000}, {0x00000000}, {0x00000000}, 1)

    white_material = make_material(white_tex)

    point_mesh = make_mesh([]Vertex{{position={0, 0, 0}, texcoord={0, 0}, color={1, 1, 1, 1}}}, {0}, .Points)

    line_mesh = make_mesh([]Vertex{
        {position={0, 0, 0}, texcoord={0, 0}, color={1, 1, 1, 1}},
        {position={0, 0, 1}, texcoord={1, 0}, color={1, 1, 1, 1}},
    }, {0, 1}, .Lines)
    
    quad_mesh = make_mesh([]Vertex{
        {position={-0.5, +0.5, 0.0}, texcoord={0, 0}, color={1, 1, 1, 1}},
        {position={+0.5, +0.5, 0.0}, texcoord={1, 0}, color={1, 1, 1, 1}},
        {position={+0.5, -0.5, 0.0}, texcoord={1, 1}, color={1, 1, 1, 1}},
        {position={-0.5, -0.5, 0.0}, texcoord={0, 1}, color={1, 1, 1, 1}},
    }, {2, 1, 0, 3, 2, 0})

    //need all 24 vertices because we want individual UVs per face... ugh
    cube_mesh = make_mesh([]Vertex{
        //+z
        {position={-0.5, +0.5, +0.5}, texcoord={0, 0}, color={1, 1, 1, 1}},
        {position={+0.5, +0.5, +0.5}, texcoord={1, 0}, color={1, 1, 1, 1}},
        {position={+0.5, -0.5, +0.5}, texcoord={1, 1}, color={1, 1, 1, 1}},
        {position={-0.5, -0.5, +0.5}, texcoord={0, 1}, color={1, 1, 1, 1}},
        //-z
        {position={+0.5, +0.5, -0.5}, texcoord={0, 0}, color={1, 1, 1, 1}},
        {position={-0.5, +0.5, -0.5}, texcoord={1, 0}, color={1, 1, 1, 1}},
        {position={-0.5, -0.5, -0.5}, texcoord={1, 1}, color={1, 1, 1, 1}},
        {position={+0.5, -0.5, -0.5}, texcoord={0, 1}, color={1, 1, 1, 1}},
        //+x
        {position={+0.5, +0.5, +0.5}, texcoord={0, 0}, color={1, 1, 1, 1}},
        {position={+0.5, +0.5, -0.5}, texcoord={1, 0}, color={1, 1, 1, 1}},
        {position={+0.5, -0.5, -0.5}, texcoord={1, 1}, color={1, 1, 1, 1}},
        {position={+0.5, -0.5, +0.5}, texcoord={0, 1}, color={1, 1, 1, 1}},
        //-x
        {position={-0.5, +0.5, -0.5}, texcoord={0, 0}, color={1, 1, 1, 1}},
        {position={-0.5, +0.5, +0.5}, texcoord={1, 0}, color={1, 1, 1, 1}},
        {position={-0.5, -0.5, +0.5}, texcoord={1, 1}, color={1, 1, 1, 1}},
        {position={-0.5, -0.5, -0.5}, texcoord={0, 1}, color={1, 1, 1, 1}},
        //+y
        {position={-0.5, +0.5, -0.5}, texcoord={0, 0}, color={1, 1, 1, 1}},
        {position={+0.5, +0.5, -0.5}, texcoord={1, 0}, color={1, 1, 1, 1}},
        {position={+0.5, +0.5, +0.5}, texcoord={1, 1}, color={1, 1, 1, 1}},
        {position={-0.5, +0.5, +0.5}, texcoord={0, 1}, color={1, 1, 1, 1}},
        //-y
        {position={-0.5, -0.5, +0.5}, texcoord={0, 0}, color={1, 1, 1, 1}},
        {position={+0.5, -0.5, +0.5}, texcoord={1, 0}, color={1, 1, 1, 1}},
        {position={+0.5, -0.5, -0.5}, texcoord={1, 1}, color={1, 1, 1, 1}},
        {position={-0.5, -0.5, -0.5}, texcoord={0, 1}, color={1, 1, 1, 1}},
    }, {
        2, 1, 0,  3, 2, 0,
        6, 5, 4,  7, 6, 4,
        10, 9, 8,  11, 10, 8,
        14, 13, 12,  15, 14, 12,
        18, 17, 16,  19, 18, 16,
        22, 21, 20,  23, 22, 20,
    })
}

delete_defaults :: proc() {
    delete_material(white_material)
    delete_texture(white_tex)
    delete_texture(black_tex)
    delete_texture(trans_tex)
    delete_texture(normal_tex)
    delete_texture(pbr_tex)
    delete_texture(white_cubemap)
    delete_texture(black_cubemap)
    delete_texture(trans_cubemap)
    delete_mesh(point_mesh)
    delete_mesh(line_mesh)
    delete_mesh(quad_mesh)
    delete_mesh(cube_mesh)
}

import "core:math/linalg"

//debug mesh generators
// NOTE: these have no UVs and normals are generated smooth style by the default mesh loader
// they're not intended to be lit or textured, anyway.

capsule :: proc(radius: f32, height: f32, rings: uint = 8, segments: uint = 16, cap_scale: f32 = 1.0) -> (vertices: []Vertex, indices: []u32) {
    v := make([dynamic]Vertex, context.temp_allocator)
    i := make([dynamic]u32, context.temp_allocator) 

    half_height := (height - radius*cap_scale)/2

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
    return capsule(radius, radius, rings, segments)
}

cylinder :: proc(radius: f32, height: f32, rings: uint = 8, segments: uint = 16) -> (vertices: []Vertex, indices: []u32) {
    return capsule(radius, height, rings, segments, cap_scale=0)
}

cube :: proc(size: [3]f32) -> (vertices: []Vertex, indices: []u32) {
    v := make([dynamic]Vertex, context.temp_allocator)
    i := make([dynamic]u32, context.temp_allocator)

    w := size.x/2
    h := size.y/2
    d := size.z/2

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
