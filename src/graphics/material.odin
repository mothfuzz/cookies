package graphics

import "vendor:wgpu"
import "core:hash"
import "core:slice"

Material_Hash :: distinct uintptr

Material_Key :: struct {
    base_color: cstring,
    normal: cstring,
    pbr: cstring,
    emissive: cstring,
}

Material :: struct {
    using key: Material_Key,
    bind_group: wgpu.BindGroup,
    sampler: wgpu.Sampler,
    base_color_tex: Texture,
    normal_tex: Texture,
    pbr_tex: Texture,
    emissive_tex: Texture,
    pixel_aa: bool,
    //
    hash: Material_Hash,
}

// TODO: un-channel-pack this.
// base_color: [3]f32, alpha: f32, metallic: f32, roughness: f32, ambient_occlusion: f32, etc.
// maybe generic type? Tint(T) :: struct { mul, add: T } or Remap(T), whichever reads better
// then compose material params... juicy! compose(params_a, params_b) -> params_c (affine closed under composition, make it variadic left-to-right)
// then on top of that you could have composable 'artist effects' as pure constructors
// flash(color, t) -> params
// fade(t) -> params
// wet(amount) -> params
// glow(color, strength) -> params

//hmmm... but is an unpacked struct literal sufficient? mul=0 is still a surprising default, and the constructor is wordy.
//maybe delta-scale/offset? maybe lerp? color matrix? Maybe different encodings per texture? What would artists actually *want*?
//whatever encoding I choose, 0 needs to be identity for the literal

//(target: T, amount: f32), (target: T, amount: T) -> final_color = mix(base_color, target, amount)
//(delta_scale: T, offset: f32), (delta_scale: T, offset: T) -> mul = 1 + delta_scale
//matrix[3,3]f32, matrix[3,4]f32, etc if I want channel interplay (hue shift, saturation, grayscale, etc)
//probably don't want alpha to affect base color rgb, so not a 4x5 matrix
//or maybe...? alpha-from-luma *is* a thing, but it would break batching unless I evaluate from alpha class lo/hi

//matrix form *is* useful but conflicts with '0 is identity'. What to do...

//and even after all this, does it still compile down to mul/add in the shader, or does the encoding need to change there as well?
//obviously a matrix is a different sort of thing, but the other targets...
//final = base * scale + offset
//final = mix(base, target, amount)
//the math is not necessarily equivalent.

/*
clip_rect might also need some rethinking - 
Texture_Mapping :: union {
    Texture_Clip {x, y, w, h}
    Texture_Transform {offset, scale}
}
then compile down to whatever the shader expects.
*/
rebuild_material :: proc(mat: ^Material) {
    if mat.bind_group != nil {
        delete_material_bind_group(mat.bind_group)
    }
    mat.bind_group = make_material_bind_group(
        mat.base_color_tex.view,
        mat.normal_tex.view,
        mat.pbr_tex.view,
        mat.emissive_tex.view,
        mat.sampler,
    )
    mat.hash = 0 //do not hash hashes
    mat.hash = Material_Hash(hash.fnv32a(slice.bytes_from_ptr(mat, size_of(Material))))
}

make_material :: proc(base_color: Texture=white_tex, normal: Texture=normal_tex, pbr: Texture=pbr_tex, emissive: Texture=black_tex, filtering: Filtering = .Linear, tiling: [2]bool = false) -> (mat: Material) {
    mat.sampler = wgpu.DeviceCreateSampler(ren.device, &{
        minFilter = .Nearest if filtering == .Nearest else .Linear,
        magFilter = .Nearest if filtering == .Nearest else .Linear,
        mipmapFilter = .Nearest if filtering == .Nearest else .Linear,
        maxAnisotropy = 1 if filtering == .Nearest else 16,
        addressModeU = .Repeat if tiling.x else .ClampToEdge,
        addressModeV = .Repeat if tiling.y else .ClampToEdge,
        lodMinClamp = 0,
        lodMaxClamp = 32,
    })
    mat.pixel_aa = filtering == .Pixel
    mat.base_color_tex = base_color
    mat.normal_tex = normal
    mat.pbr_tex = pbr
    mat.emissive_tex = emissive
    rebuild_material(&mat)
    return
}

delete_material :: proc(mat: Material) {
    wgpu.SamplerRelease(mat.sampler)
    delete_material_bind_group(mat.bind_group)
}
