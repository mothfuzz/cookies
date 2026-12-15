package spatial2

import "core:math/linalg"

EPS :: 1e-5
uniform_scale :: proc(t: matrix[4,4]f32) -> bool {
    basis := cast(matrix[3,3]f32)(t)
    scale := [3]f32{linalg.length2(basis[0]), linalg.length2(basis[1]), linalg.length2(basis[2])}
    maxi := max(scale.x, scale.y, scale.z)
    mini := min(scale.x, scale.y, scale.z)
    return maxi - mini <= EPS * maxi
}

orthogonal :: proc(t: matrix[4,4]f32) -> bool {
    basis := cast(matrix[3,3]f32)(t)
    scale := [3]f32{linalg.length2(basis[0]), linalg.length2(basis[1]), linalg.length2(basis[2])}
    if min(scale.x, scale.y, scale.z) == 0 do return false
    a := linalg.dot(basis[0], basis[1])
    b := linalg.dot(basis[0], basis[2])
    c := linalg.dot(basis[1], basis[2])
    EPS2 :: EPS * EPS
    return a*a <= EPS2*scale.x*scale.y &&
        b*b <= EPS2*scale.x*scale.z &&
        c*c <= EPS2*scale.y*scale.z
}

similarity :: proc(t: matrix[4,4]f32) -> bool {
    return orthogonal(t) && uniform_scale(t)
}

axis_aligned :: proc(t: matrix[4,4]f32) -> bool {
    basis := cast(matrix[3,3]f32)(t)
    for i in 0..<3 {
        col := basis[i]
        threshold := EPS * EPS * linalg.length2(col)
        if int(col.x*col.x > threshold) +
            int(col.y*col.y > threshold) +
            int(col.z*col.z > threshold) != 1 {
                return false
            }
    }
    return true
}
