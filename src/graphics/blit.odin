package graphics

import "vendor:wgpu"

//draw a fullscreen triangle dawg

blit_layout_entries := []wgpu.BindGroupLayoutEntry{
    wgpu.BindGroupLayoutEntry{
        binding = 0,
        visibility = {.Fragment},
        sampler = {type = .Filtering},
    },
    wgpu.BindGroupLayoutEntry{
        binding = 1,
        visibility = {.Fragment},
        texture = {sampleType = .Float, viewDimension = ._2D},
    },
}
blit_bind_group_layout: wgpu.BindGroupLayout
blit_layout: wgpu.PipelineLayout
blit_pipeline: wgpu.RenderPipeline
blit_pipeline_pixel_aa: wgpu.RenderPipeline
blit_shader: wgpu.ShaderModule
blit_sampler_nearest: wgpu.Sampler
blit_sampler_linear: wgpu.Sampler
make_blitter :: proc() {
    blit_bind_group_layout = wgpu.DeviceCreateBindGroupLayout(ren.device, &{
        entryCount = len(blit_layout_entries),
        entries = raw_data(blit_layout_entries)
    })
    blit_layout = wgpu.DeviceCreatePipelineLayout(ren.device, &{
        bindGroupLayoutCount = 1,
        bindGroupLayouts = &blit_bind_group_layout,
    })

    blit_shader = wgpu.DeviceCreateShaderModule(ren.device, &{
        nextInChain = &wgpu.ShaderSourceWGSL{
            sType = .ShaderSourceWGSL,
            code = #load("blit.wgsl"),
        },
    })
    blit_pipeline = wgpu.DeviceCreateRenderPipeline(ren.device, &{
        label = "blit",
        layout = blit_layout,
        vertex = {
            module = blit_shader,
            entryPoint = "vs_main",
            bufferCount = 0,
        },
        fragment = &{
            module = blit_shader,
            entryPoint = "fs_main",
            targetCount = 1,
            targets = &wgpu.ColorTargetState{
                format = with_srgb(ren.present.format),
                writeMask = wgpu.ColorWriteMaskFlags_All,
            },
        },
        primitive = {
            topology = .TriangleList,
            cullMode = .Back,
            frontFace = .CW,
        },
        depthStencil = nil,
        multisample = {
            count = 1,
            mask = 0xffffffff,
        },
    })
    blit_pipeline_pixel_aa = wgpu.DeviceCreateRenderPipeline(ren.device, &{
        label = "blit (pixel aa)",
        layout = blit_layout,
        vertex = {
            module = blit_shader,
            entryPoint = "vs_main",
            bufferCount = 0,
        },
        fragment = &{
            module = blit_shader,
            entryPoint = "fs_main_pixel_aa",
            targetCount = 1,
            targets = &wgpu.ColorTargetState{
                format = with_srgb(ren.present.format),
                writeMask = wgpu.ColorWriteMaskFlags_All,
            },
        },
        primitive = {
            topology = .TriangleList,
            cullMode = .Back,
            frontFace = .CW,
        },
        depthStencil = nil,
        multisample = {
            count = 1,
            mask = 0xffffffff,
        },
    })

    blit_sampler_nearest = wgpu.DeviceCreateSampler(ren.device, &{
        minFilter=.Nearest,
        magFilter=.Nearest,
        maxAnisotropy=1,
    })
    blit_sampler_linear = wgpu.DeviceCreateSampler(ren.device, &{
        minFilter=.Linear,
        magFilter=.Linear,
        maxAnisotropy=1,
    })
}
delete_blitter :: proc() {
    wgpu.SamplerRelease(blit_sampler_nearest)
    wgpu.SamplerRelease(blit_sampler_linear)
    wgpu.BindGroupLayoutRelease(blit_bind_group_layout)
    wgpu.PipelineLayoutRelease(blit_layout)
    wgpu.RenderPipelineRelease(blit_pipeline)
    wgpu.RenderPipelineRelease(blit_pipeline_pixel_aa)
    wgpu.ShaderModuleRelease(blit_shader)
}

Blit_Draw :: struct {
    bind_group: wgpu.BindGroup,
    pipeline: wgpu.RenderPipeline,
}

make_blit :: proc(view: wgpu.TextureView, filtering: Filtering) -> (b: Blit_Draw) {

    sampler: wgpu.Sampler
    switch filtering {
    case .Nearest:
        b.pipeline = blit_pipeline
        sampler = blit_sampler_nearest
    case .Linear:
        b.pipeline = blit_pipeline
        sampler = blit_sampler_linear
    case .Pixel:
        b.pipeline = blit_pipeline_pixel_aa
        sampler = blit_sampler_linear
    }

    bindings := []wgpu.BindGroupEntry{
        {binding = 0, sampler=sampler},
        {binding = 1, textureView=view}
    }
    b.bind_group = wgpu.DeviceCreateBindGroup(ren.device, &{
        layout = blit_bind_group_layout,
        entryCount = len(bindings),
        entries = raw_data(bindings),
    })

    return
}
delete_blit :: proc(b: Blit_Draw) {
    if b.bind_group != nil {
        wgpu.BindGroupRelease(b.bind_group)
    }
}

blit :: proc(command_encoder: wgpu.CommandEncoder, draw: Blit_Draw, surface: wgpu.TextureView, viewport: [4]f32 = 0, label: string = "") {
    render_pass := wgpu.CommandEncoderBeginRenderPass(command_encoder, &{
        label = label,
        colorAttachmentCount = 1,
        colorAttachments = &wgpu.RenderPassColorAttachment{
            view = surface,
            loadOp = .Clear,
            storeOp = .Store,
            depthSlice = wgpu.DEPTH_SLICE_UNDEFINED,
        },
    })

    wgpu.RenderPassEncoderSetPipeline(render_pass, draw.pipeline)
    wgpu.RenderPassEncoderSetBindGroup(render_pass, 0, draw.bind_group)
    if viewport != 0 {
        wgpu.RenderPassEncoderSetViewport(render_pass, **viewport, 0, 1)
    }
    wgpu.RenderPassEncoderDraw(render_pass, 3, 1, 0, 0)

    wgpu.RenderPassEncoderEnd(render_pass)
    wgpu.RenderPassEncoderRelease(render_pass)
}
