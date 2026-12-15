package spatial2

import "core:math/linalg"

Shape :: union #no_nil {
    Box,
    Sphere,
    Capsule,
    Cylinder,
    Convex_Hull,
}

//until we can get the named tag directly in Odin
Shape_Kind :: enum {
    Box,
    Sphere,
    Capsule,
    Cylinder,
    Convex_Hull,
}

shape_kind :: proc(s: Shape) -> Shape_Kind {
    switch s in s {
    case Box: return .Box
    case Sphere: return .Sphere
    case Capsule: return .Capsule
    case Cylinder: return .Cylinder
    case Convex_Hull: return .Convex_Hull
    }
    return nil
}

shape_support :: proc(s: Shape, dir: [3]f32) -> [3]f32 {
    //dispatch logic here
    switch s in s {
    case Box:
        return box_support(s, dir)
    case Sphere:
        return sphere_support(s, dir)
    case Capsule:
        return capsule_support(s, dir)
    case Cylinder:
        return cylinder_support(s, dir)
    case Convex_Hull:
        return hull_support(s, dir)
    }
    return 0
}

//transform dir to local space, get support, then transform back to world space
shape_support_world :: proc(s: Shape, t: matrix[4,4]f32, dir: [3]f32) -> [3]f32 {
    local_dir := [3]f32{
        linalg.dot(t[0].xyz, dir),
        linalg.dot(t[1].xyz, dir),
        linalg.dot(t[2].xyz, dir),
    }
    return (t * [4]f32{**shape_support(s, local_dir), 1}).xyz
}

shape_extents :: proc(s: Shape, t: matrix[4,4]f32) -> (e: [2][3]f32) {
    for i in 0..<3 {
        d: [3]f32; d[i] = 1
        e[1][i] = shape_support_world(s, t, +d)[i]
        e[0][i] = shape_support_world(s, t, -d)[i]
    }
    return
}

//reframes A to local via rigid inverse, preserves scaling
inverse_box :: proc(a: Box, atrans: matrix[4,4]f32) -> (ha: [3]f32, inv_a: matrix[4,4]f32) {
    scale := [3]f32{linalg.length(atrans[0].xyz), linalg.length(atrans[1].xyz), linalg.length(atrans[2].xyz)}
    ha = a.half_extents * scale
    inv_a = 1
    for i in 0..<3 {
        axis := atrans[i].xyz / scale[i]
        inv_a[i, 0] = axis.x
        inv_a[i, 1] = axis.y
        inv_a[i, 2] = axis.z
        inv_a[i, 3] = -linalg.dot(axis, atrans[3].xyz)
    }
    return
}

//produces the rotated B
rotated_box :: proc(b: Box, btrans: matrix[4,4]f32) -> (hb: [3]f32, pos: [3]f32, rot: matrix[3,3]f32) {
    pos = btrans[3].xyz
    scale := [3]f32{linalg.length(btrans[0].xyz), linalg.length(btrans[1].xyz), linalg.length(btrans[2].xyz)}
    for i in 0..<3 {
        axis := btrans[i].xyz / scale[i]
        rot[0, i] = axis.x
        rot[1, i] = axis.y
        rot[2, i] = axis.z
    }
    hb = b.half_extents * scale
    return
}

//assumes similarity
sphere :: proc(s: Sphere, t: matrix[4,4]f32) -> (c: [3]f32, r: f32) {
    c = t[3].xyz
    r = linalg.length(t[0].xyz)*s.radius
    return
}

//assumes similarity
capsule :: proc(c: Capsule, t: matrix[4,4]f32) -> (a, b: [3]f32, r: f32) {
    a = (t * [4]f32{0, +c.half_height, 0, 1}).xyz
    b = (t * [4]f32{0, -c.half_height, 0, 1}).xyz
    r = linalg.length(t[0].xyz)*c.radius
    return
}

shape_overlapping :: proc(a: Shape, atrans: matrix[4,4]f32, b: Shape, btrans: matrix[4,4]f32) -> bool {
    a, b := a, b
    atrans, btrans := atrans, btrans
    if shape_kind(a) > shape_kind(b) {
        a, b = b, a
        atrans, btrans = btrans, atrans
    }

    //fast paths
    switch ([2]Shape_Kind{shape_kind(a), shape_kind(b)}) {
    case {.Box, .Box}:
        if orthogonal(atrans) && orthogonal(btrans) {
            ha, a_inv := inverse_box(a.(Box), atrans)
            btrans = a_inv*btrans
            hb, pos, rot := rotated_box(b.(Box), btrans)
            if axis_aligned(btrans) {
                abs_rot := rot
                abs_rot[0] = linalg.abs(abs_rot[0])
                abs_rot[1] = linalg.abs(abs_rot[1])
                abs_rot[2] = linalg.abs(abs_rot[2])
                hb = abs_rot * hb
                return aabb_overlapping(0, ha, pos, hb)
            } else {
                return obb_overlapping(ha, hb, pos, rot)
            }
        }
    case {.Box, .Sphere}:
        if orthogonal(atrans) && similarity(btrans) {
            ha, a_inv := inverse_box(a.(Box), atrans)
            ca, r := sphere(b.(Sphere), a_inv*btrans)
            cb := closest_point_on_aabb(ca, 0, ha)
            return within_distance(ca, cb, r)
        }
    case {.Sphere, .Sphere}:
        if similarity(atrans) && similarity(btrans) {
            ca, ra := sphere(a.(Sphere), atrans)
            cb, rb := sphere(b.(Sphere), btrans)
            return within_distance(ca, cb, ra+rb)
        }
    case {.Sphere, .Capsule}:
        if similarity(atrans) && similarity(btrans) {
            ca, ra := sphere(a.(Sphere), atrans)
            pab, pbb, rb := capsule(b.(Capsule), btrans) //(end)points
            cb := closest_point_on_segment(ca, pab, pbb)
            return within_distance(ca, cb, ra+rb)
        }
    case {.Capsule, .Capsule}:
        if similarity(atrans) && similarity(btrans) {
            paa, pba, ra := capsule(a.(Capsule), atrans)
            pab, pbb, rb := capsule(b.(Capsule), btrans)
            ca, cb := closest_points_segments(paa, pba, pab, pbb)
            return within_distance(ca, cb, ra+rb)
        }
    }
    //everything else gets GJK
    return boolean_gjk(a, atrans, b, btrans)
}

