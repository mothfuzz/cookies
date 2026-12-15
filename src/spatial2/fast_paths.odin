package spatial2

import "core:math/linalg"

within_distance :: proc(a: [3]f32, b: [3]f32, d: f32) -> bool {
    return linalg.length2(b - a) <= d * d
}

closest_point_on_aabb :: proc(ca: [3]f32, cb: [3]f32, hb: [3]f32) -> [3]f32 {
    return linalg.clamp(ca, cb - hb, cb + hb) 
}

aabb_overlapping :: proc(ca: [3]f32, ha: [3]f32, cb: [3]f32, hb: [3]f32) -> bool {
    a := [2][3]f32{ca - ha, ca + ha}
    b := [2][3]f32{cb - hb, cb + hb}
    return extents_overlapping(a, b)
}

//b in a's frame (ca is origin)
obb_overlapping :: proc(ha: [3]f32, hb: [3]f32, b_pos: [3]f32, b_rot: matrix[3,3]f32) -> bool {
    EPSILON :: 1e-6 //keep degeneration in near-parallel cross products
    abs_r: matrix[3,3]f32
    for i in 0..<3 {
        for j in 0..<3 {
            abs_r[i, j] = abs(b_rot[i, j]) + EPSILON
        }
    }

    //A's 3 face axes
    rb := abs_r * hb
    ta := b_pos
    for i in 0..<3 {
        if abs(ta[i]) > ha[i] + rb[i] {
            return false
        }
    }

    //check B's 3 face axes
    ra := linalg.transpose(abs_r) * ha
    tb := linalg.transpose(b_rot) * ta
    for i in 0..<3 {
        if abs(tb[i]) > ra[i] + hb[i] {
            return false
        }
    }

    //lastly the 9 cross-axes AxB
    for i in 0..<3 {
        //rotate i...
        i0, i1, i2 := (i+0)%3, (i+1)%3, (i+2)%3
        for j in 0..<3 {
            //rotate j...
            j0, j1, j2 := (j+0)%3, (j+1)%3, (j+2)%3
            ra := ha[i1]*abs_r[i2, j0] + ha[i2]*abs_r[i1, j0]
            rb := hb[j1]*abs_r[i0, j2] + hb[j2]*abs_r[i0, j1]
            if abs(ta[i2]*b_rot[i1, j0] - ta[i1]*b_rot[i2, j0]) > ra + rb {
                return false
            }
        }
    }
    
    return true
}

closest_point_on_segment :: proc(p, a, b: [3]f32) -> [3]f32 {
    EPSILON :: 1e-6
    ba := b - a
    pa := p - a
    l := linalg.dot(ba, ba)
    if l <= EPSILON {
        //segment is a point
        return a
    }
    t := linalg.dot(pa, ba) / l
    return linalg.lerp(a, b, linalg.clamp(t, 0, 1))
}

//per Real-Time Collision Detection (Ericson)
closest_points_segments :: proc(a1, a2, b1, b2: [3]f32) -> (c1, c2: [3]f32) {
    EPSILON :: 1e-6
    da := a2 - a1
    db := b2 - b1
    offset := a1 - b1
    a := linalg.dot(da, da) //length2 of a
    b := linalg.dot(db, db) //length2 of b
    proj_a := linalg.dot(da, offset)
    proj_b := linalg.dot(db, offset)

    s, t: f32
    if a <= EPSILON && b <= EPSILON {
        //both segments are points
        return a1, b1
    }
    if a <= EPSILON {
        //segment a is a point (s implicitly 0)
        t = clamp(proj_b / b, 0, 1)
    } else {
        if b <= EPSILON {
            //segment b is a point (t implicitly 0)
            s = clamp(-proj_a / a, 0, 1)
        } else {
            //full form
            d := linalg.dot(da, db)
            denom := a*b - d*d
            s = denom != 0 ? clamp((d*proj_b - proj_a*b) / denom, 0, 1) : 0
            t = (d*s + proj_b)/b
            //if t is outside [0, 1], clamp it and recompute s for that t
            if t < 0 {
                t = 0
                s = clamp(-proj_a / a, 0, 1)
            } else if t > 1 {
                t = 1
                s = clamp((d - proj_a) / a, 0, 1)
            }
        }
    }
    return a1 + da*s, b1 + db*t
}
