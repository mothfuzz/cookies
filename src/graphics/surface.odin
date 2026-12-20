package graphics

import "vendor:wgpu"
import "core:log"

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

screen_resolution: [2]uint
logical_resolution: [2]uint
window_resized :: proc(size: [2]uint) {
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

tex_format: wgpu.TextureFormat
view_format: wgpu.TextureFormat
@(private)
configure_surface :: proc(size: [2]uint = 0, resolution: [2]uint = 0) {
    if size != 0 {
        screen_resolution = size
    }
    logical_resolution = resolution
    if screen_resolution.x == 0 || screen_resolution.y == 0 {
        return
    }
    log.debug("reconfiguring draw surface...")
    caps, status := wgpu.SurfaceGetCapabilities(ren.surface, ren.adapter)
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
    tex_format = without_srgb(caps.formats[0])
    view_format = with_srgb(caps.formats[0])
    ren.config = wgpu.SurfaceConfiguration {
        device = ren.device,
        usage = {.RenderAttachment},
        format = tex_format,
        viewFormatCount = 1,
        viewFormats = &view_format,
        width = u32(screen_resolution.x),
        height = u32(screen_resolution.y),
        presentMode = present_mode,
        alphaMode = .Opaque,
    }
    when ODIN_OS != .JS {
        ren.config.nextInChain = &preferred_frame_latency
    }
    wgpu.SurfaceConfigure(ren.surface, &ren.config)
}

@(private)
configure_screen_textures :: proc() {
    log.debug("creating screen textures:", ren.config.width, "x", ren.config.height)
    if ren.main_textures.oit_composite_bind_group != nil {
        delete_main_textures(ren.main_textures)
    }
    ren.main_textures = make_main_textures({uint(ren.config.width), uint(ren.config.height)})
}
