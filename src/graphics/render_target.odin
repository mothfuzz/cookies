package graphics

import "vendor:wgpu"
import "base:runtime"
import "core:math"

//user render targets

Render_Target_Hash :: distinct uintptr

Render_Target :: struct {
    output: Texture,
    msaa_resolve: Texture, //copies into output
    using main: Main_Textures,
    mips_sampler: wgpu.Sampler,
    mipmapper: []Mip_Draw,
    //
    hash: Render_Target_Hash,
}

make_render_target :: proc(size: [2]uint, mipmapping: Mipmapping = .Linear) -> (target: Render_Target) {

    mip_count := mip_count(size) if mipmapping != .None else 1

    target.output = make_render_texture(size, with_srgb(ren.config.format), false, copy_dst = true, mip_count=mip_count) //don't juggle formats, use same format as screen
    target.msaa_resolve = make_render_texture(size, with_srgb(ren.config.format), false, copy_src = true)

    //hash only on output/resolve
    target.hash = Render_Target_Hash(runtime.default_hasher(&target, 0, size_of(Render_Target)))

    target.mips_sampler = wgpu.DeviceCreateSampler(ren.device, &{
        minFilter = .Linear if mipmapping == .Linear else .Nearest,
        magFilter = .Linear if mipmapping == .Linear else .Nearest,
        mipmapFilter = .Linear,
        maxAnisotropy = 16 if mipmapping == .Linear else 1,
        addressModeU = .ClampToEdge,
        addressModeV = .ClampToEdge,
        lodMinClamp = 0,
        lodMaxClamp = 32,
    })

    target.main = make_main_textures(size)

    if mipmapping != .None do target.mipmapper = make_mipmapper(target.output.image, target.mips_sampler)
    return
}

delete_render_target :: proc(target: Render_Target) {
    delete_texture(target.output)
    delete_texture(target.msaa_resolve)
    delete_main_textures(target.main)
    wgpu.SamplerRelease(target.mips_sampler)
    if target.mipmapper != nil {
        delete_mipmapper(target.mipmapper)
    }
}
