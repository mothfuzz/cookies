package graphics

import "vendor:wgpu"
import "base:runtime"

//user render targets

Render_Target_Hash :: distinct uintptr

Render_Target :: struct {
    output: Texture,
    using main: Main_Textures,
    mipmapper: []Mip_Draw,
    //
    hash: Render_Target_Hash,
}

make_render_target :: proc(size: [2]uint, mipmapping: Mipmapping = .Linear) -> (target: Render_Target) {

    mip_count := mip_count(size) if mipmapping != .None else 1

    target.output = make_render_texture(size, with_srgb(ren.present.format), false, copy_dst = true, mip_count=mip_count) //don't juggle formats, use same format as screen

    //hash only on output/resolve
    target.hash = Render_Target_Hash(runtime.default_hasher(&target, 0, size_of(Render_Target)))

    target.main = make_main_textures(size, true)

    if mipmapping != .None do target.mipmapper = make_mipmapper(target.output.image, .Linear if mipmapping == .Linear else .Nearest)
    return
}

delete_render_target :: proc(target: Render_Target) {
    delete_texture(target.output)
    delete_main_textures(target.main)
    if target.mipmapper != nil {
        delete_mipmapper(target.mipmapper)
    }
}
