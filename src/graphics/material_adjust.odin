package graphics

import "core:math/linalg"

//you can do so much with a material...

Adjust_Color :: distinct #row_major matrix[3,4]f32

Adjust_Scalar :: struct {
    gain: f32, bias: f32,
}

Adjust_Vector :: struct {
    gain: [3]f32, bias: [3]f32,
}

Material_Adjust :: struct {
    base_color: Adjust_Color,
    alpha: Adjust_Scalar,
    normal_gain: f32, //0 = normal -1 = flat
    height: Adjust_Scalar,
    ambient: Adjust_Scalar,
    roughness: Adjust_Scalar,
    metallic: Adjust_Scalar,
    emissive: Adjust_Vector,
}

Material_Adjust_Uniforms :: struct #align(16) {
    base_color: #row_major matrix[3,4]f32,
    pbr_mul: [3]f32,      alpha_mul: f32,
    pbr_add: [3]f32,      alpha_add: f32,
    emissive_mul: [3]f32, height_mul: f32,
    emissive_add: [3]f32, height_add: f32,
    normal_mul: f32,
    //padding
}

apply_material_adjustment :: proc(adjust: Material_Adjust) -> (uniforms: Material_Adjust_Uniforms) {
    uniforms.base_color = adjust.base_color
    uniforms.base_color[0,0] += 1
    uniforms.base_color[1,1] += 1
    uniforms.base_color[2,2] += 1
    uniforms.alpha_mul, uniforms.alpha_add = apply_adjustment(adjust.alpha)
    uniforms.pbr_mul.r, uniforms.pbr_add.r = apply_adjustment(adjust.ambient)
    uniforms.pbr_mul.g, uniforms.pbr_add.g = apply_adjustment(adjust.roughness)
    uniforms.pbr_mul.b, uniforms.pbr_add.b = apply_adjustment(adjust.metallic)
    uniforms.emissive_mul, uniforms.emissive_add = apply_adjustment(adjust.emissive)
    uniforms.normal_mul = adjust.normal_gain + 1
    uniforms.height_mul, uniforms.height_add = apply_adjustment(adjust.height)
    return
}


adjust_color_m :: proc(mul: [3]f32) -> (adj: Adjust_Color) {
    adj[0, 0] = mul.r - 1
    adj[1, 1] = mul.g - 1
    adj[2, 2] = mul.b - 1
    return
}

adjust_color_ma :: proc(mul, add: [3]f32) -> (adj: Adjust_Color) {
    adj[0, 0] = mul.r - 1
    adj[1, 1] = mul.g - 1
    adj[2, 2] = mul.b - 1
    adj[0, 3] = add.r
    adj[1, 3] = add.g
    adj[2, 3] = add.b
    return
}

adjust_color_lerp :: proc(target: [3]f32, amount: f32) -> (adj: Adjust_Color) {
    adj[0, 0] = -amount
    adj[1, 1] = -amount
    adj[2, 2] = -amount
    adj[0, 3] = amount * target.r
    adj[1, 3] = amount * target.g
    adj[2, 3] = amount * target.b
    return
}

adjust_color_hue :: proc(turns: f32) -> (adj: Adjust_Color) {
    s := linalg.sin(turns*linalg.TAU)
    c := linalg.cos(turns*linalg.TAU)
    r3 := linalg.sqrt(f32(3))
    a := c + (1 - c)/3
    b := (1 - c)/3 - s/r3
    d := (1 - c)/3 + s/r3
    adj[0] = {a - 1, b, d, 0}
    adj[1] = {d, a - 1, b, 0}
    adj[2] = {b, d, a - 1, 0}
    return
}

adjust_color :: proc{adjust_color_m, adjust_color_ma, adjust_color_lerp}

adjust_scalar_m :: proc(mul: f32) -> Adjust_Scalar {
    return {gain = mul - 1}
}

adjust_scalar_ma :: proc(mul, add: f32) -> Adjust_Scalar {
    return {gain = mul - 1, bias = add}
}

adjust_scalar :: proc{adjust_scalar_m, adjust_scalar_ma}

adjust_vector_m :: proc(mul: [3]f32) -> Adjust_Vector {
    return {gain = mul - 1}
}

adjust_vector_ma :: proc(mul, add: [3]f32) -> Adjust_Vector {
    return {gain = mul - 1, bias = add}
}

adjust_vector :: proc{adjust_vector_m, adjust_vector_ma}

adjust :: proc{adjust_scalar_m, adjust_scalar_ma, adjust_vector_m, adjust_vector_ma}

adjust_normal :: proc(strength: f32) -> f32 {
    return strength - 1
}

apply_adjustment_scalar :: proc(a: Adjust_Scalar) -> (mul, add: f32) {
    mul = a.gain + 1
    add = a.bias
    return
}

apply_adjustment_vector :: proc(a: Adjust_Vector) -> (mul, add: [3]f32) {
    mul = a.gain + 1
    add = a.bias
    return
}

apply_adjustment :: proc{apply_adjustment_scalar, apply_adjustment_vector}

compose_adjust_scalar :: proc(a, b: Adjust_Scalar) -> (c: Adjust_Scalar) {
    c.gain = a.gain + b.gain + b.gain * a.gain
    c.bias = a.bias + b.bias + b.gain * a.bias
    return
}

compose_adjust_vector :: proc(a, b: Adjust_Vector) -> (c: Adjust_Vector) {
    c.gain = a.gain + b.gain + b.gain * a.gain
    c.bias = a.bias + b.bias + b.gain * a.bias
    return
}

compose_adjust_color :: proc(a, b: Adjust_Color) -> (c: Adjust_Color) {
    //odin doesn't do matrix ops nicely for non-square, so do the rows manual styles
    ra := transmute([3][4]f32)(a)
    rb := transmute([3][4]f32)(b)
    rc: [3][4]f32
    for i in 0..<3 {
        rc[i] = ra[i] + rb[i] + rb[i].x*ra[0] + rb[i].y*ra[1] + rb[i].z*ra[2]
    }
    return transmute(Adjust_Color)(rc)
}

compose_adjust :: proc{compose_adjust_scalar, compose_adjust_vector, compose_adjust_color}

//left to right
compose_material_adjust :: proc(adjustments: ..Material_Adjust) -> (c: Material_Adjust) {
    for a in adjustments {
        c.base_color = compose_adjust(c.base_color, a.base_color)
        c.alpha = compose_adjust(c.alpha, a.alpha)
        c.ambient = compose_adjust(c.ambient, a.ambient)
        c.roughness = compose_adjust(c.roughness, a.roughness)
        c.metallic = compose_adjust(c.metallic, a.metallic)
        c.emissive = compose_adjust(c.emissive, a.emissive)
        c.normal_gain = c.normal_gain + a.normal_gain + c.normal_gain * a.normal_gain
        c.height = compose_adjust(c.height, a.height)
    }
    return
}

compose :: proc{compose_adjust_scalar, compose_adjust_vector, compose_adjust_color, compose_material_adjust}

//effects

tint_rgb :: proc(color: [3]f32) -> (adj: Material_Adjust) {
    adj.base_color = adjust_color(linalg.vector3_srgb_to_linear(color))
    return
}

tint_rgba :: proc(color: [4]f32) -> (adj: Material_Adjust) {
    adj.base_color = adjust_color(linalg.vector3_srgb_to_linear(color.rgb))
    adj.alpha = adjust(color.a)
    return
}

tint_rgb_a :: proc(color: [3]f32, alpha: f32) -> (adj: Material_Adjust) {
    adj.base_color = adjust_color(linalg.vector3_srgb_to_linear(color))
    adj.alpha = adjust(alpha)
    return
}

tint :: proc{tint_rgb, tint_rgba, tint_rgb_a}

flash :: proc(color: [3]f32, amount: f32) -> (adj: Material_Adjust) {
    adj.base_color = adjust_color(linalg.vector3_srgb_to_linear(color), amount)
    return
}

fade :: proc(amount: f32) -> (adj: Material_Adjust) {
    adj.alpha.gain = -amount
    return
}

hue :: proc(turns: f32) -> (adj: Material_Adjust) {
    adj.base_color = adjust_color_hue(turns)
    return
}
