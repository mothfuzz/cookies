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
