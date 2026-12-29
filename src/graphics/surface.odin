package graphics

import "vendor:wgpu"
import "core:log"
import "core:math/linalg"

with_srgb :: proc(format: wgpu.TextureFormat) -> wgpu.TextureFormat {
    //don't care about BC1, BC2, BC3, BC7, ETC2, or ASTC
    #partial switch format {
    case .RGBA8Unorm:
        return .RGBA8UnormSrgb
    case .BGRA8Unorm:
        return .BGRA8UnormSrgb
    case:
        return format
    }
}
without_srgb :: proc(format: wgpu.TextureFormat) -> wgpu.TextureFormat {
    //don't care about BC1, BC2, BC3, BC7, ETC2, or ASTC
    #partial switch format {
    case .RGBA8UnormSrgb:
        return .RGBA8Unorm
    case .BGRA8UnormSrgb:
        return .BGRA8Unorm
    case:
        return format
    }
}

Present :: struct {
    surface: wgpu.Surface,
    physical_resolution: [2]uint,
    logical_resolution: [2]uint,
    format: wgpu.TextureFormat,
    upscaling_mode: Filtering,
    blit: Blit_Draw,
    using main_textures: Main_Textures,
}


resolution :: proc() -> [2]uint {
    if ren.present.logical_resolution == 0 {
        return ren.present.physical_resolution
    }
    return ren.present.logical_resolution
}

present_viewport :: proc() -> [4]f32 {
    physical := ren.present.physical_resolution
    logical := resolution()
    phys := [2]f32{f32(physical.x), f32(physical.y)}
    logi := [2]f32{f32(logical.x), f32(logical.y)}
    scale := linalg.min(phys.x/logi.x, phys.y/logi.y)
    size := linalg.round(scale*logi)
    offset := linalg.floor((phys - size)/2)
    return {**offset, **size}
}

window_resized :: proc(size: [2]uint) {
    if size == ren.present.physical_resolution {
        return
    }
    configure_surface(size)
    configure_screen_textures()
}

preferred_present_mode: wgpu.PresentMode = .Fifo
preferred_frame_latency := wgpu.SurfaceConfigurationExtras{sType=.SurfaceConfigurationExtras, desiredMaximumFrameLatency=2}

set_preferred_frame_latency :: proc(frames: u32) {
    // NOTE
    //this does different things depending on backend, but can maybe possibly decrease latency in Fifo & Immediate.
    //for Mailbox it has a tendency to cap FPS (Mailbox needs at least one frame in the back buffer).
    //hence why it defaults to 2
    preferred_frame_latency.desiredMaximumFrameLatency = frames
    configure_surface()
}

prefer_standard_vsync :: proc() {
    preferred_present_mode = .Fifo
    configure_surface()
}
prefer_fast_vsync :: proc() {
    preferred_present_mode = .Mailbox
    configure_surface()
}
prefer_relaxed_vsync :: proc() {
    preferred_present_mode = .FifoRelaxed
    configure_surface()
}
prefer_no_vsync :: proc() {
    preferred_present_mode = .Immediate
    configure_surface()
}

set_resolution :: proc(width, height: uint) {
    ren.present.logical_resolution = {width, height}
    configure_screen_textures()
}

set_upscaling_mode :: proc(filtering: Filtering) {
    ren.present.upscaling_mode = filtering
    configure_screen_blit()
}

@(private)
configure_surface :: proc(size: [2]uint = 0) {
    //size == 0 : resolution unchanged
    log.debug("reconfiguring draw surface...")
    caps, status := wgpu.SurfaceGetCapabilities(ren.present.surface, ren.adapter)
    if status == .Error {
        log.panic("Unable to get surface capabilities!")
    }
    defer wgpu.SurfaceCapabilitiesFreeMembers(caps)
    if caps.formatCount == 0 {
        log.panic("No available surface formats!")
    }
    //prefer mailbox to unlink FPS from refresh rate
    present_mode := wgpu.PresentMode.Fifo
    for i in 0..<caps.presentModeCount {
        if caps.presentModes[i] == preferred_present_mode {
            present_mode = preferred_present_mode
            switch present_mode {
            case .Undefined:
            case .Fifo:
                log.debug("Using standard vsync.")
            case .Immediate:
                log.debug("Disabling vsync.")
            case .FifoRelaxed:
                log.debug("Using relaxed vsync.")
            case .Mailbox:
                log.debug("Using fast vsync.")
            }
            break
        }
    }
    ren.present.format = without_srgb(caps.formats[0])
    view_format := with_srgb(caps.formats[0])
    if size.x != 0 {
        ren.present.physical_resolution.x = size.x
    }
    if size.y != 0 {
        ren.present.physical_resolution.y = size.y
    }
    config := wgpu.SurfaceConfiguration {
        device = ren.device,
        usage = {.RenderAttachment},
        format = ren.present.format,
        viewFormatCount = 1,
        viewFormats = &view_format,
        width = u32(ren.present.physical_resolution.x),
        height = u32(ren.present.physical_resolution.y),
        presentMode = present_mode,
        alphaMode = .Opaque,
    }
    when ODIN_OS != .JS {
        config.nextInChain = &preferred_frame_latency
    }
    wgpu.SurfaceConfigure(ren.present.surface, &config)
}

@(private)
configure_screen_blit :: proc() {
    delete_blit(ren.present.blit)
    ren.present.blit = make_blit(ren.present.resolve.view, ren.present.upscaling_mode)
}

@(private)
configure_screen_textures :: proc() {
    res := resolution()
    log.debug("creating screen textures:", res.x, "x", res.y)
    if ren.present.main_textures.oit_composite_bind_group != nil {
        delete_main_textures(ren.present.main_textures)
    }
    ren.present.main_textures = make_main_textures(res)
    configure_screen_blit()
}
