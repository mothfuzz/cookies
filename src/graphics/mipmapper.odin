package graphics

import "vendor:wgpu"
import "core:math"

Mip_Draw :: struct {
    blit: Blit_Draw, //N
    view: wgpu.TextureView, //N + 1
}

mip_count_tex :: proc "contextless" (tex: wgpu.Texture) -> int {
    width := uint(wgpu.TextureGetWidth(tex))
    height := uint(wgpu.TextureGetHeight(tex))
    return mip_count_res({width, height})
}

mip_count_res :: proc "contextless" (res: [2]uint) -> int {
    return int(math.floor(math.log2(f32(max(res.x, res.y))))) + 1
}

mip_count :: proc{mip_count_tex, mip_count_res}

make_mipmapper :: proc(tex: wgpu.Texture, filtering: Filtering, layer: u32 = 0) -> (mipmapper: []Mip_Draw) {
    mipmapper = make([]Mip_Draw, mip_count(tex)-1)

    mip_view :: proc(tex: wgpu.Texture, layer: u32, i: u32) -> wgpu.TextureView {
        return wgpu.TextureCreateView(tex, &{
            dimension = ._2D,
            arrayLayerCount = 1,
            baseArrayLayer = layer,
            mipLevelCount = 1,
            baseMipLevel = i,
        })
    }

    base := mip_view(tex, layer, 0)
    defer wgpu.TextureViewRelease(base) //mip 0 is never an output target
    view := base
    for &mip, i in mipmapper {
        mip.blit = make_blit(view, filtering)
        mip.view = mip_view(tex, layer, u32(i+1))
        view = mip.view
    }
    return
}

delete_mipmapper :: proc(mipmapper: []Mip_Draw) {
    for mip in mipmapper {
        delete_blit(mip.blit)
        wgpu.TextureViewRelease(mip.view)
    }
    delete(mipmapper)
}

render_mips :: proc(command_encoder: wgpu.CommandEncoder, mipmapper: []Mip_Draw) {
    for mip, i in mipmapper {
        blit(command_encoder, mip.blit, mip.view, label="mipmap gen")
    }
}
