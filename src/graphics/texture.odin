package graphics

import "vendor:wgpu"
import stbi "vendor:stb/image"
import "core:math"
import "core:log"
import "core:slice"

Texture_Key :: struct {
    path: cstring,
    linear: bool,
}

Texture :: struct {
    using key: Texture_Key,
    image: wgpu.Texture,
    view: wgpu.TextureView,
    //resolve: wgpu.Texture,
    //resolve_view: wgpu.TextureView,
    alpha: Alpha_Set,
    width, height: f32,
}

//descending in 'quality'
Mipmapping :: enum {
    Linear,
    Nearest,
    None,
}

Filtering :: enum {
    Linear,
    Nearest,
    Pixel,
}


make_scaled_image_nearest :: proc(input: []u32, in_size, out_size: [2]uint) -> (output: []u32) {
    output = make([]u32, out_size.x * out_size.y)
    scale: [2]f32
    scale.x = f32(out_size.x) / f32(in_size.x)
    scale.y = f32(out_size.y) / f32(in_size.y)
    for i in 0..<out_size.y {
        for j in 0..<out_size.x {
            //nearest neighbor
            x := uint(math.floor((f32(j)+0.5)/f32(scale.x)))
            y := uint(math.floor((f32(i)+0.5)/f32(scale.y)))
            output[i*out_size.x+j] = input[y*in_size.x+x]
        }
    }
    return
}

u32_to_rgba8 :: #force_inline proc(i: u32) -> (o: [4]f32) {
    o.a = f32(i & 0xff000000 >> (3*8))/255.0
    o.b = f32(i & 0x00ff0000 >> (2*8))/255.0
    o.g = f32(i & 0x0000ff00 >> (1*8))/255.0
    o.r = f32(i & 0x000000ff >> (0*8))/255.0
    return
}
rgba8_to_u32 :: #force_inline proc(i: [4]f32) -> (o: u32) {
    o |= u32(i.a*255.0) << (3*8)
    o |= u32(i.b*255.0) << (2*8)
    o |= u32(i.g*255.0) << (1*8)
    o |= u32(i.r*255.0) << (0*8)
    return
}

make_scaled_image_bilinear :: proc(input: []u32, in_size, out_size: [2]uint) -> (output: []u32) {
    output = make([]u32, out_size.x * out_size.y)
    scale: [2]f32
    scale.x = f32(out_size.x) / f32(in_size.x)
    scale.y = f32(out_size.y) / f32(in_size.y)
    //scale.x = max(1, f32(out_size.x-1)) / max(1, f32(in_size.x-1))
    //scale.y = max(1, f32(out_size.y-1)) / max(1, f32(in_size.y-1))
    for i in 0..<out_size.y {
        for j in 0..<out_size.x {
            //bilinear
            x := clamp((f32(j)+0.5)/scale.x-0.5, 0, f32(in_size.x-1))
            y := clamp((f32(i)+0.5)/scale.y-0.5, 0, f32(in_size.y-1))
            xi := uint(x)
            yi := uint(y)
            dx := x - f32(xi)
            dy := y - f32(yi)
            l := clamp(xi+0, 0, in_size.x-1)
            r := clamp(xi+1, 0, in_size.x-1)
            u := clamp(yi+0, 0, in_size.y-1)
            d := clamp(yi+1, 0, in_size.y-1)
            ul := u32_to_rgba8(input[u*in_size.x + l])
            ur := u32_to_rgba8(input[u*in_size.x + r])
            dl := u32_to_rgba8(input[d*in_size.x + l])
            dr := u32_to_rgba8(input[d*in_size.x + r])
            top := ul * (1 - dx) + ur * dx
            bot := dl * (1 - dx) + dr * dx
            mix := top * (1 - dy) + bot * dy

            output[i*out_size.x+j] = rgba8_to_u32(mix)
        }
    }
    return
}

make_mips :: proc(input: []u32, size: [2]uint, include_original: bool = false, filtering: bool = true) -> (mips: [dynamic][]u32) {
    mip_size := size
    if include_original {
        append(&mips, input)
    }
    for {
        mip_size /= 2
        if mip_size == {0, 0} {
            break;
        }
        log.debug("generating:", mip_size)
        if filtering {
            append(&mips, make_scaled_image_bilinear(mips[len(mips)-1], mip_size*2, mip_size))
        } else {
            append(&mips, make_scaled_image_nearest(mips[len(mips)-1], mip_size*2, mip_size))
        }
        log.debug("generated:", mip_size)
    }
    return
}

make_texture :: proc(input: []u32, size: [2]uint, linear: bool = false, mipmapping: Mipmapping = .Linear) -> (tex: Texture) {
    tex.alpha.lo = 1
    tex.alpha.hi = 0
    for pixel in input {
        a := pixel >> 24
        if a > 0 && a < 0xff {
            alpha := f32(a) / 255
            tex.alpha.lo = min(alpha, tex.alpha.lo)
            tex.alpha.hi = max(alpha, tex.alpha.hi)
        }
        if a == 0xff {
            tex.alpha.one = true
        }
        if a == 0 {
            tex.alpha.zero = true
        }
    }
    mips: [dynamic][]u32
    defer delete(mips)
    if mipmapping == .None {
        append(&mips, input)
    } else {
        mips = make_mips(input, size, true, mipmapping == .Linear)
    }
    //create texture & write all mips, including original
    tex.image = wgpu.DeviceCreateTexture(ren.device, &{
        usage = {.TextureBinding, .CopyDst},
        dimension = ._2D,
        size = {
            width = u32(size.x),
            height = u32(size.y),
            depthOrArrayLayers = 1,
        },
        format = linear?.RGBA8Unorm:.RGBA8UnormSrgb,
        mipLevelCount = u32(len(mips)),
        sampleCount = 1,
    })
    mip_size := size
    for mip, i in mips {
        if mip_size.x == 0 || mip_size.y == 0 {
            break
        }
        wgpu.QueueWriteTexture(ren.queue, &{texture = tex.image, mipLevel = u32(i)},
                               raw_data(mip),
                               len(mip)*size_of(u32),
                               &{
                                   bytesPerRow = u32(mip_size.x*size_of(u32)),
                                   rowsPerImage = u32(mip_size.y),
                               },
                               &{
                                   width = u32(mip_size.x),
                                   height = u32(mip_size.y),
                                   depthOrArrayLayers=1,
                               },
                              )
        if i != 0 {
            delete(mips[i])
        }
        mip_size /= 2
    }
    tex.view = wgpu.TextureCreateView(tex.image)
    tex.width = f32(size.x)
    tex.height = f32(size.y)
    return
}

make_texture_array :: proc(input: [][]u32, size: [2]uint, cubemap: bool = false, mipmapping: Mipmapping = .Linear) -> (tex: Texture) {
    assert(cubemap == false || len(input) % 6 == 0, "cubemap arrays must have length a multiple of 6")
    mip_count := 1 if mipmapping == .None else mip_count(size)
    tex.image = wgpu.DeviceCreateTexture(ren.device, &{
        usage = {.TextureBinding, .CopyDst},
        dimension = ._2D,
        size = {
            width = u32(size.x),
            height = u32(size.y),
            depthOrArrayLayers = u32(len(input)),
        },
        format = .RGBA8UnormSrgb,
        mipLevelCount = u32(mip_count),
        sampleCount = 1,
    })
    for layer, i in input {
        mips: [dynamic][]u32
        defer delete(mips)
        if mipmapping == .None {
            append(&mips, layer)
        } else {
            mips = make_mips(layer, size, true, mipmapping == .Linear)
        }
        mip_size := size
        for mip, m in mips {
            if mip_size.x == 0 || mip_size.y == 0 {
                break
            }
            wgpu.QueueWriteTexture(ren.queue, &{texture = tex.image, mipLevel = u32(m), origin = {z = u32(i)}},
                                    raw_data(mip),
                                    len(mip)*size_of(u32),
                                    &{//layout
                                        bytesPerRow = u32(mip_size.x*size_of(u32)),
                                        rowsPerImage = u32(mip_size.y),
                                    },
                                    &{//writeSize
                                        width = u32(mip_size.x),
                                        height = u32(mip_size.y),
                                        depthOrArrayLayers=1,
                                    },
                                )
            mip_size /= 2
        }
        
    }
    dimension := wgpu.TextureViewDimension._2DArray
    if cubemap == true {
        if len(input) == 6 {
            dimension = .Cube
        } else {
            dimension = .CubeArray
        }
    }
    tex.view = wgpu.TextureCreateView(tex.image, &{
        dimension = dimension,
        arrayLayerCount = u32(len(input)),
        mipLevelCount = u32(mip_count)
    })
    tex.width = f32(size.x)
    tex.height = f32(size.y)
    return
}

delete_texture :: proc(tex: Texture) {
    wgpu.TextureRelease(tex.image)
    wgpu.TextureViewRelease(tex.view)
}

pixels_byte_to_word :: proc(in_pixels: []byte, x, y: uint) -> (out_pixels: []u32) {
    out_pixels = make([]u32, x*y)
    for i in 0..<int(x*y) {
        for b in 0..<4 {
            out_pixels[i] |= u32(in_pixels[i*4+b]) << uint(b*8)
        }
    }
    return
}

@(private)
decode_image :: proc(img: []byte) -> (img_u32: []u32, x, y: uint) {
    imgx, imgy, imgc: i32
    img := stbi.load_from_memory(raw_data(img), i32(len(img)), &imgx, &imgy, &imgc, 4)
    defer stbi.image_free(img)
    if img == nil {
        log.error("Failed to parse image!")
    }

    img_u32 = slice.clone(slice.reinterpret([]u32, img[:imgx*imgy*4])) //clone because we don't want to mix allocators
    x = uint(imgx)
    y = uint(imgy)
    
    return
}

make_texture_from_image :: proc(img: []byte, linear: bool = false, mipmapping: Mipmapping = .Linear) -> (tex: Texture) {
    img_u32, x, y := decode_image(img)
    tex = make_texture(img_u32, {x, y}, linear, mipmapping)
    delete(img_u32)
    return
}

make_texture_array_from_images :: proc(imgs: [][]byte, cubemap: bool = false, mipmapping: Mipmapping = .Linear) -> (tex: Texture) {
    images := make([][]u32, len(imgs))
    defer {
        for image in images {
            delete(image)
        }
        delete(images)
    }
    res: [2]uint
    for img, i in imgs {
        img_u32, x, y := decode_image(img)
        if res == 0 {
            res.x = x
            res.y = y
        } else {
            if res != {x, y} {
                log.panicf("subsequent images not same resolution:", res, "vs", [2]uint{x, y})
            }
        }
        images[i] = img_u32
    }
    tex = make_texture_array(images, res, cubemap, mipmapping)
    return
}

//sampling directions for cubemap faces
cubemap_directions :: proc() -> (directions: [6][2][3]f32) {
    // +X, -X, +Y, -Y, +Z, -Z - forward, up
    return {
        {{+1, 0, 0}, {0, +1, 0}},
        {{-1, 0, 0}, {0, +1, 0}},
        {{0, +1, 0}, {0, 0, -1}},
        {{0, -1, 0}, {0, 0, +1}},
        {{0, 0, +1}, {0, +1, 0}},
        {{0, 0, -1}, {0, +1, 0}},
    }
}

make_cubemap :: proc(px, nx, py, ny, pz, nz: []u32, size: [2]uint, mipmapping: Mipmapping = .Linear) -> (tex: Texture) {
    imgs := [6][]u32{px, nx, py, ny, pz, nz}
    return make_texture_array(imgs[:], size, true, mipmapping)
}

make_cubemap_from_images :: proc(px, nx, py, ny, pz, nz: []byte, mipmapping: Mipmapping = .Linear) -> (tex: Texture) {
    imgs := [6][]byte{px, nx, py, ny, pz, nz}
    return make_texture_array_from_images(imgs[:], true, mipmapping)
}

make_pbr_texture_from_images :: proc(ambient: []byte = nil, roughness: []byte = nil, metallic: []byte = nil, mipmapping: Mipmapping = .Linear) -> (tex: Texture) {

    ax, ay: uint
    ambient_u32: []u32
    defer delete(ambient_u32)
    if ambient != nil {
        ambient_u32, ax, ay = decode_image(ambient)
    } else {
        ambient_u32 = make([]u32, 1)
        ambient_u32[0] = 0xffffffff
        ax, ay = 1, 1
    }

    rx, ry: uint
    roughness_u32: []u32
    defer delete(roughness_u32)
    if roughness != nil {
        roughness_u32, rx, ry = decode_image(roughness)
    } else {
        roughness_u32 = make([]u32, 1)
        roughness_u32[0] = 0xff808080
        rx, ry = 1, 1
    }

    mx, my: uint
    metallic_u32: []u32
    defer delete(metallic_u32)
    if metallic != nil {
        metallic_u32, mx, my = decode_image(metallic)
    } else {
        metallic_u32 = make([]u32, 1)
        metallic_u32[0] = 0xff000000
        mx, my = 1,1
    }

    x := max(ax, rx, mx)
    y := max(ay, ry, my)

    //infer scaling mode from mipmap generation

    ambient_final: []u32
    defer delete(ambient_final)
    if mipmapping == .Linear {
        ambient_final = make_scaled_image_bilinear(ambient_u32, {uint(ax), uint(ay)}, {uint(x), uint(y)})
    } else {
        ambient_final = make_scaled_image_nearest(ambient_u32, {uint(ax), uint(ay)}, {uint(x), uint(y)})
    }

    roughness_final: []u32
    defer delete(roughness_final)
    if mipmapping == .Linear {
        roughness_final = make_scaled_image_bilinear(roughness_u32, {uint(rx), uint(ry)}, {uint(x), uint(y)})
    } else {
        roughness_final = make_scaled_image_nearest(roughness_u32, {uint(rx), uint(ry)}, {uint(x), uint(y)})
    }

    metallic_final: []u32
    defer delete(metallic_final)
    if mipmapping == .Linear {
        metallic_final = make_scaled_image_bilinear(metallic_u32, {uint(mx), uint(my)}, {uint(x), uint(y)})
    } else {
        metallic_final = make_scaled_image_nearest(metallic_u32, {uint(mx), uint(my)}, {uint(x), uint(y)})
    }
                                                 
    final_texture := make([]u32, x*y)
    defer delete(final_texture)

    //combine them...
    for i in 0..<x*y {
        //format: 0xAABBGGRR
        //ambient (R), roughness (G), metallic (B), alpha is 1
        //1 hex digit (nibble) = half a byte = 4 bits.
        //2 hex digits = 1 byte = 8 bits
        final_texture[i] |= 0xff000000
        final_texture[i] |= (metallic_final[i] & 0xff) << (2*8)
        final_texture[i] |= (roughness_final[i] & 0xff) << (1*8)
        final_texture[i] |= (ambient_final[i] & 0xff) << (0*8)
    }

    tex = make_texture(final_texture, {uint(x), uint(y)}, true, mipmapping)

    return
}

@(private)
make_render_texture :: proc(size: [2]uint, format: wgpu.TextureFormat, multisampled: bool = false, copy_dst: bool = false, copy_src: bool = false, mip_count: int = 1) -> (tex: Texture) {
    log.debug("creating render target:", size.x, "x", size.y)
    usage := bit_set[wgpu.TextureUsage; u64]{.RenderAttachment, .TextureBinding}
    if copy_dst {
        usage += {.CopyDst}
    }
    if copy_src {
        usage += {.CopySrc}
    }
    tex.image = wgpu.DeviceCreateTexture(ren.device, &{
        usage = usage,
        dimension = ._2D,
        size = {
            width = u32(size.x),
            height = u32(size.y),
            depthOrArrayLayers = 1,
        },
        format = format,
        mipLevelCount = u32(mip_count),
        sampleCount = 4 if multisampled else 1
    })
    tex.view = wgpu.TextureCreateView(tex.image, &{arrayLayerCount=1, mipLevelCount=u32(mip_count)})
    tex.alpha = {one = true, lo = 1, hi = 0} //I guess
    tex.width = f32(size.x)
    tex.height = f32(size.y)
    return
}

Mask :: struct {
    image: wgpu.Texture,
    view: wgpu.TextureView,
    width, height: f32,
}

make_mask :: proc(pixels: []byte, size: [2]uint) -> (mask: Mask) {
    mask.image = wgpu.DeviceCreateTexture(ren.device, &{
        usage = {.TextureBinding, .CopyDst},
        dimension = ._2D,
        size = {
            width = u32(size.x),
            height = u32(size.y),
            depthOrArrayLayers = 1,
        },
        format = .R8Unorm,
        mipLevelCount = 1,
        sampleCount = 1,
    })
    wgpu.QueueWriteTexture(ren.queue, &{texture = mask.image},
                           raw_data(pixels),
                           len(pixels),
                           &{
                               bytesPerRow = u32(size.x),
                               rowsPerImage = u32(size.y),
                           },
                           &{
                               width = u32(size.x),
                               height = u32(size.y),
                               depthOrArrayLayers=1,
                           },
                          )
    mask.view = wgpu.TextureCreateView(mask.image, &{arrayLayerCount=1, mipLevelCount=1})
    mask.width = f32(size.x)
    mask.height = f32(size.y)
    return
}

delete_mask :: proc(mask: Mask) {
    wgpu.TextureRelease(mask.image)
    wgpu.TextureViewRelease(mask.view)
}

//pixels: full texture, not subrect
//rect: x0, y0, x1, y1 (exclusive)
update_mask :: proc(mask: Mask, pixels: []byte, rect: [4]uint) {
    x := u32(rect[0])
    y := u32(rect[1])
    w := u32(rect[2] - rect[0])
    h := u32(rect[3] - rect[1])
    mask_w := u32(mask.width)
    mask_h := u32(mask.height)
    if x+w > mask_w || y+h > mask_h {
        log.error("Cannot update mask, rect out of bounds.")
        return
    }
    if len(pixels) != int(mask_w * mask_h) {
        log.error("Cannot update mask, pixel data wrong size.")
        return
    }
    data := &pixels[x + y * mask_w]
    size := uint((h-1) * mask_w + w)
    wgpu.QueueWriteTexture(ren.queue, &{texture=mask.image, origin={x, y, 0}}, data, size, &{0, mask_w, h}, &{w, h, 1})
}
