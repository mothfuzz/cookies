package graphics

import "vendor:wgpu"
import "core:math/linalg"

ui_shader: wgpu.ShaderModule
ui_pipeline: wgpu.RenderPipeline
ui_pipeline_layout: wgpu.PipelineLayout
ui_bind_group_layout: wgpu.BindGroupLayout
ui_sampler: wgpu.Sampler


ui_layout_entries := []wgpu.BindGroupLayoutEntry{
    wgpu.BindGroupLayoutEntry{
        binding = 0,
        visibility = {.Fragment},
        sampler = {type = .Filtering},
    },
    wgpu.BindGroupLayoutEntry{
        binding = 1,
        visibility = {.Vertex, .Fragment},
        texture = {sampleType = .Float, viewDimension = ._2D},
    },
    wgpu.BindGroupLayoutEntry{
        binding = 2,
        visibility = {.Vertex},
        buffer = {type = .Uniform},
    }
}
ui_attributes := []wgpu.VertexAttribute{
    {format = .Float32x4, offset = 0 * size_of([4]f32), shaderLocation = 0}, //fill_rect
    {format = .Float32x4, offset = 1 * size_of([4]f32), shaderLocation = 1}, //clip_rect
    {format = .Float32x4, offset = 2 * size_of([4]f32), shaderLocation = 2}, //color
    {format = .Uint32, offset = 3 * size_of([4]f32) + 0 * size_of(u32), shaderLocation = 3}, //sampling_mode
    {format = .Uint32, offset = 3 * size_of([4]f32) + 1 * size_of(u32), shaderLocation = 4}, //snapping_mode
}

UI_Builtin_Texture :: enum u8 {
    White,
    Font_Atlas,
}
UI_Texture :: union #no_nil {
    UI_Builtin_Texture,
    Texture,
    Mask,
}

UI_Sampling_Mode :: enum u32 {
    Color = 0,
    Coverage = 1,
}

UI_Snapping_Mode :: enum u32 {
    Fractional = 0,
    Integer = 1,
}

ui_sampling_mode :: proc(texture: UI_Texture) -> UI_Sampling_Mode {
    switch _ in texture {
    case Texture: return .Color
    case Mask, UI_Builtin_Texture: return .Coverage
    }
    unreachable()
}

UI_Instance :: struct {
    fill_rect: [4]f32,
    clip_rect: [4]f32,
    color: [4]f32,
    sampling_mode: UI_Sampling_Mode,
    snapping_mode: UI_Snapping_Mode,
}

UI_Draw :: struct {
    texture: UI_Texture,
    first_instance, instance_count: int,
}

UI_Clip :: distinct [4]f32

UI_Command :: union {
    UI_Draw,
    UI_Clip,
}

ui_commands: [dynamic]UI_Command
ui_instances: [dynamic]UI_Instance
ui_instance_buffer := Growable_Buffer{usage={.Vertex, .CopyDst}}
ui_screen_resolution_buffer: wgpu.Buffer

ui_clip :: proc(rect: [4]f32) {
    append(&ui_commands, UI_Clip(rect))
}

ui_draw_quad :: proc(texture: UI_Texture, fill_rect: [4]f32, clip_rect: [4]f32, color: [4]f32, snapping_mode: UI_Snapping_Mode = .Fractional) {
    if len(ui_commands) == 0 {
        append(&ui_commands, UI_Draw{texture, 0, 1})
    } else {
        switch &cmd in ui_commands[len(ui_commands)-1] {
        case UI_Clip:
            append(&ui_commands, UI_Draw{texture, len(ui_instances), 1})
        case UI_Draw:
            if cmd.texture == texture do cmd.instance_count += 1
            else do append(&ui_commands, UI_Draw{texture, len(ui_instances), 1})
        }
    }
    append(&ui_instances, UI_Instance{fill_rect, clip_rect, linalg.vector4_srgb_to_linear(color), ui_sampling_mode(texture), snapping_mode})
}

init_ui :: proc() {

    //load shader & create pipeline...

    ui_bind_group_layout = wgpu.DeviceCreateBindGroupLayout(ren.device, &{
        entryCount = len(ui_layout_entries),
        entries = raw_data(ui_layout_entries),
    })

    ui_pipeline_layout = wgpu.DeviceCreatePipelineLayout(ren.device, &{
        bindGroupLayoutCount = 1,
        bindGroupLayouts = &ui_bind_group_layout,
    })

    ui_shader = wgpu.DeviceCreateShaderModule(ren.device, &{
        nextInChain = &wgpu.ShaderSourceWGSL{
            sType = .ShaderSourceWGSL,
            code = #load("ui.wgsl"),
        },
    })
    ui_pipeline = wgpu.DeviceCreateRenderPipeline(ren.device, &{
        layout = ui_pipeline_layout,
        label = "ui_pipeline",
        vertex = {
            module = ui_shader,
            entryPoint = "vs_main",
            bufferCount = 1,
            buffers = &wgpu.VertexBufferLayout{
                stepMode = .Instance,
                arrayStride = size_of(UI_Instance),
                attributeCount = len(ui_attributes),
                attributes = raw_data(ui_attributes),
            },
        },
        fragment = &{
            module = ui_shader,
            entryPoint = "fs_main",
            targetCount = 1,
            targets = &wgpu.ColorTargetState{
                format = with_srgb(ren.config.format),
                writeMask = wgpu.ColorWriteMaskFlags_All,
                blend = &{
                    color = wgpu.BlendComponent{.Add, .SrcAlpha, .OneMinusSrcAlpha},
                    alpha = wgpu.BlendComponent{.Add, .One, .OneMinusSrcAlpha},
                },
            },
        },
        primitive = {
            topology = .TriangleList,
            cullMode = .Back,
            frontFace = .CCW,
        },
        depthStencil = &{
            format = .Depth24PlusStencil8,
            depthWriteEnabled = .False,
            depthCompare = .Always,
        },
        multisample = {
            count = 4,
            mask = 0xffffffff,
        },
    })

    ui_sampler = wgpu.DeviceCreateSampler(ren.device, &{
        minFilter = .Nearest,
        magFilter = .Nearest,
        mipmapFilter = .Nearest,
        maxAnisotropy = 1,
    })
}

delete_ui :: proc() {
    if ui_pipeline != nil {
        wgpu.RenderPipelineRelease(ui_pipeline)
    }
    if ui_pipeline_layout != nil {
        wgpu.PipelineLayoutRelease(ui_pipeline_layout)
    }
    if ui_bind_group_layout != nil {
        wgpu.BindGroupLayoutRelease(ui_bind_group_layout)
    }
    if ui_shader != nil {
        wgpu.ShaderModuleRelease(ui_shader)
    }
    if ui_sampler != nil {
        wgpu.SamplerRelease(ui_sampler)
    }
    delete_buffer(ui_instance_buffer)
    delete(ui_commands)
    delete(ui_instances)
}

ui_draw_rect :: proc(rect: [4]f32, color: [4]f32 = 1) {
    ui_draw_quad(.White, rect, 0, color, .Integer)
}

ui_draw_icon :: proc(texture: UI_Texture, fill_rect: [4]f32, clip_rect: [4]f32 = 0, color: [4]f32 = 1) {
    //icon should be self-sized and centered in fill_rect, don't stretch it
    x := fill_rect[0] + (fill_rect[2] - clip_rect[2])/2
    y := fill_rect[1] + (fill_rect[3] - clip_rect[3])/2
    w := clip_rect[2]
    h := clip_rect[3]
    ui_draw_quad(texture, {x, y, w, h}, clip_rect, color, .Integer)
}

ui_draw_text :: proc(text: string, font: Font, size: f32, position: [2]f32, color: [4]f32 = 1, spacing: f32 = 0, vertical_align: Vertical_Align = .Top, blur: f32 = 0) {
    // TODO: split by newlines here
    it := make_text_iterator(text, Text_Params{font, size, position, spacing, vertical_align, blur})
    for char in iterate_text(&it) {
        ui_draw_quad(.Font_Atlas, char.fill_rect, char.clip_rect, color)
    }
}

render_ui :: proc(screen: wgpu.TextureView, command_encoder: wgpu.CommandEncoder) {
    render_pass := wgpu.CommandEncoderBeginRenderPass(command_encoder, &{
        label = "ui",
        colorAttachmentCount = 1,
        colorAttachments = &wgpu.RenderPassColorAttachment{
            view = ren.main_textures.msaa.view,
            resolveTarget = screen,
            loadOp = .Load,
            storeOp = .Store,
            depthSlice = wgpu.DEPTH_SLICE_UNDEFINED,
        },
        depthStencilAttachment = &wgpu.RenderPassDepthStencilAttachment{
            view = ren.main_textures.depth.view,
            depthLoadOp = .Load,
            depthStoreOp = .Discard,
            stencilLoadOp = .Load,
            stencilStoreOp = .Store,
        },
    })

    wgpu.RenderPassEncoderSetPipeline(render_pass, ui_pipeline)
    wgpu.RenderPassEncoderSetViewport(render_pass, 0, 0, f32(screen_resolution.x), f32(screen_resolution.y), 0, 1)
    wgpu.RenderPassEncoderSetScissorRect(render_pass, 0, 0, u32(screen_resolution.x), u32(screen_resolution.y))

    screen_resolution := cast([2]f32)(screen_resolution)
    if ui_screen_resolution_buffer == nil {
        ui_screen_resolution_buffer = wgpu.DeviceCreateBufferWithDataSlice(ren.device, &{usage={.Uniform, .CopyDst}}, screen_resolution[:])
    } else {
        wgpu.QueueWriteBuffer(ren.queue, ui_screen_resolution_buffer, 0, raw_data(screen_resolution[:]), size_of([2]f32))
    }
    
    write_buffer(&ui_instance_buffer, ui_instances[:])
    wgpu.RenderPassEncoderSetVertexBuffer(render_pass, 0, ui_instance_buffer.buffer, 0, ui_instance_buffer.capacity)

    for cmd in ui_commands {
        switch cmd in cmd {
        case UI_Clip:
            x0 := clamp(cmd[0], 0, screen_resolution.x)
            y0 := clamp(cmd[1], 0, screen_resolution.y)
            x1 := clamp(cmd[0]+cmd[2], 0, screen_resolution.x)
            y1 := clamp(cmd[1]+cmd[3], 0, screen_resolution.y)
            rect := [4]f32{x0, y0, x0 + x1, y0 + y1}
            wgpu.RenderPassEncoderSetScissorRect(render_pass, **cast([4]u32)(rect))
        case UI_Draw:
            texture_view: wgpu.TextureView
            switch texture in cmd.texture {
            case Texture: texture_view = texture.view
            case Mask: texture_view = texture.view
            case UI_Builtin_Texture:
                switch texture {
                case .White: texture_view = white_tex.view
                case .Font_Atlas: texture_view = font_ctx.atlas.view
                }
            }
            bindings := []wgpu.BindGroupEntry{
                {binding = 0, sampler = ui_sampler},
                {binding = 1, textureView = texture_view},
                {binding = 2, buffer = ui_screen_resolution_buffer, size = size_of([2]f32)},
            }
            bind_group := wgpu.DeviceCreateBindGroup(ren.device, &{
                layout = ui_bind_group_layout,
                entryCount = len(bindings),
                entries = raw_data(bindings),
            })
            wgpu.RenderPassEncoderSetBindGroup(render_pass, 0, bind_group)
            wgpu.RenderPassEncoderDraw(render_pass, 6, u32(cmd.instance_count), 0, u32(cmd.first_instance))
            wgpu.BindGroupRelease(bind_group)
        }
    }

    wgpu.RenderPassEncoderEnd(render_pass)
    wgpu.RenderPassEncoderRelease(render_pass)
}

clear_ui :: proc() {
    clear(&ui_commands)
    clear(&ui_instances)
}


//utils...
import "base:intrinsics"

from_rgba :: proc(c: $T) -> (color: [4]f32) where
    intrinsics.type_has_field(T, "r") &&
    intrinsics.type_has_field(T, "g") &&
    intrinsics.type_has_field(T, "b") &&
    intrinsics.type_has_field(T, "a") {
        color.r = f32(c.r)/f32(max(type_of(c.r)))
        color.g = f32(c.g)/f32(max(type_of(c.g)))
        color.b = f32(c.b)/f32(max(type_of(c.b)))
        color.a = f32(c.a)/f32(max(type_of(c.a)))
        return
    }

to_rgba :: proc($T: typeid, c: [$N]f32) -> (color: T) where
    intrinsics.type_has_field(T, "r") &&
    intrinsics.type_has_field(T, "g") &&
    intrinsics.type_has_field(T, "b") &&
    intrinsics.type_has_field(T, "a") {
        color.r = cast(type_of(color.r))(c.r*f32(max(type_of(color.r))))
        color.g = cast(type_of(color.g))(c.g*f32(max(type_of(color.g))))
        color.b = cast(type_of(color.b))(c.b*f32(max(type_of(color.b))))
        when N == 4 {
            color.a = cast(type_of(color.a))(c.a*f32(max(type_of(color.a))))
        } else {
            color.a = max(type_of(color.a))
        }
        return
    }

rgba :: proc{from_rgba, to_rgba}

from_xywh :: proc(r: $T) -> (rect: [4]f32) where
    intrinsics.type_has_field(T, "x") &&
    intrinsics.type_has_field(T, "y") &&
    intrinsics.type_has_field(T, "w") &&
    intrinsics.type_has_field(T, "h") {
        rect[0] = f32(r.x)
        rect[1] = f32(r.y)
        rect[2] = f32(r.w)
        rect[3] = f32(r.h)
        return
    }

to_xywh :: proc($T: typeid, r: [4]f32) -> (rect: T) where
    intrinsics.type_has_field(T, "x") &&
    intrinsics.type_has_field(T, "y") &&
    intrinsics.type_has_field(T, "w") &&
    intrinsics.type_has_field(T, "h") {
        rect.x = cast(type_of(rect.x))(r[0])
        rect.y = cast(type_of(rect.y))(r[1])
        rect.w = cast(type_of(rect.w))(r[2])
        rect.h = cast(type_of(rect.h))(r[3])
        return
    }

xywh :: proc{from_xywh, to_xywh}
