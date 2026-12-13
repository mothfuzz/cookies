package graphics
import "cookies:transform" //for 3d text

import "core:log"
import "core:slice"
import fons "vendor:fontstash"

Font_Key :: struct {
    path: cstring,
}

Font :: struct {
    using key: Font_Key,
    id: int,
}

Font_Context :: struct {
    using ctx: fons.FontContext,
    atlas: Mask,
}

font_ctx: Font_Context

FONT_ATLAS_INITIAL_SIZE :: #config(FONT_ATLAS_INITIAL_SIZE, 512)
init_fonts :: proc() {
    fons.Init(&font_ctx, FONT_ATLAS_INITIAL_SIZE, FONT_ATLAS_INITIAL_SIZE, .TOPLEFT)
}

delete_fonts :: proc() {
    fons.Destroy(&font_ctx)
    if font_ctx.atlas.image != nil {
        delete_mask(font_ctx.atlas)
    }
}

update_fonts :: proc() {
    dirty: [4]f32
    changed := fons.ValidateTexture(&font_ctx, &dirty)
    if font_ctx.width != int(font_ctx.atlas.width) || font_ctx.height != int(font_ctx.atlas.height) {
        if font_ctx.atlas.image != nil {
            delete_mask(font_ctx.atlas)
        }
        font_ctx.atlas = make_mask(font_ctx.textureData, {uint(font_ctx.width), uint(font_ctx.height)})
    } else if changed {
        update_mask(font_ctx.atlas, font_ctx.textureData, ([4]uint)(dirty))
    }
}

add_font :: proc(filedata: []byte, name: string = "", fallbacks: []Font = nil) -> (font: Font) {
    filedata := slice.clone(filedata)
    font.id = fons.AddFontMem(&font_ctx, name, filedata, true)
    for fallback in fallbacks {
        add_fallback_font(font, fallback)
    }
    return
}

add_fallback_font :: proc(font: Font, fallback: Font) {
    ok := fons.AddFallbackFont(&font_ctx, font.id, fallback.id)
    if !ok {
        log.error("Unable to add fallback font.")
    }
}

Vertical_Align :: enum {
    Top,
    Middle,
    Bottom,
    Baseline,
}

fons_vertical_align := [Vertical_Align]fons.AlignVertical{
        .Top = .TOP,
        .Middle = .MIDDLE,
        .Bottom = .BOTTOM,
        .Baseline = .BASELINE,
}

Text_Params :: struct {
    font: Font,
    size: f32, //0 = don't set the state
    position: [2]f32, //0 = 0
    spacing: f32, //0 = default spacing/kerning
    vertical_align: Vertical_Align, //defaults to top
    blur: f32, //0 = no blur
}

Text_Iterator :: struct {
    it: fons.TextIter,
}

Char :: struct {
    fill_rect: [4]f32,
    clip_rect: [4]f32,
}

make_text_iterator :: proc(text: string, params: Text_Params) -> Text_Iterator {
    fons.PushState(&font_ctx)
    fons.SetFont(&font_ctx, params.font.id)
    if params.size != 0 {
        fons.SetSize(&font_ctx, params.size)
    }
    fons.SetAlignVertical(&font_ctx, fons_vertical_align[params.vertical_align])
    fons.SetSpacing(&font_ctx, params.spacing)
    fons.SetBlur(&font_ctx, params.blur)
    it := fons.TextIterInit(&font_ctx, **params.position, text)
    fons.PopState(&font_ctx)
    return Text_Iterator{it}
}
iterate_text :: proc(it: ^Text_Iterator) -> (char: Char, ok: bool) {
    quad: fons.Quad
    ok = fons.TextIterNext(&font_ctx, &it.it, &quad)
    char.fill_rect[0] = quad.x0
    char.fill_rect[1] = quad.y0
    char.fill_rect[2] = quad.x1 - quad.x0
    char.fill_rect[3] = quad.y1 - quad.y0
    char.clip_rect[0] = quad.s0 * f32(font_ctx.width)
    char.clip_rect[1] = quad.t0 * f32(font_ctx.height)
    char.clip_rect[2] = (quad.s1 - quad.s0) * f32(font_ctx.width)
    char.clip_rect[3] = (quad.t1 - quad.t0) * f32(font_ctx.height)
    return
}
text_metrics :: proc(params: Text_Params) -> (ascender, descender, line_height: f32) {
    fons.PushState(&font_ctx)
    fons.SetFont(&font_ctx, params.font.id)
    if params.size != 0 {
        fons.SetSize(&font_ctx, params.size)
    }
    fons.SetAlignVertical(&font_ctx, fons_vertical_align[params.vertical_align])
    fons.SetSpacing(&font_ctx, params.spacing)
    fons.SetBlur(&font_ctx, params.blur)
    ascender, descender, line_height = fons.VerticalMetrics(&font_ctx)
    fons.PopState(&font_ctx)
    return
}
text_bounds :: proc(text: string, params: Text_Params) -> (advance: f32, bounds: [4]f32) {
    fons.PushState(&font_ctx)
    fons.SetFont(&font_ctx, params.font.id)
    if params.size != 0 {
        fons.SetSize(&font_ctx, params.size)
    }
    fons.SetAlignVertical(&font_ctx, fons_vertical_align[params.vertical_align])
    fons.SetSpacing(&font_ctx, params.spacing)
    fons.SetBlur(&font_ctx, params.blur)
    rect: [4]f32
    advance = fons.TextBounds(&font_ctx, text, **params.position, &rect)
    bounds[0] = rect[0]
    bounds[1] = rect[1]
    bounds[2] = rect[2] - rect[0]
    bounds[3] = rect[3] - rect[1]
    fons.PopState(&font_ctx)
    return
}

//returns char for use in clip_rect
/*get_char :: proc(font: Font, c: rune) -> (clip_rect: [4]f32) {
    quad: stbtt.aligned_quad
    x, y: f32
    stbtt.GetBakedQuad(raw_data(font.baked_chars), FONT_RES, FONT_RES, i32(c), &x, &y, &quad, true)
    clip_rect = {quad.s0, quad.t0, quad.s1 - quad.s0, quad.t1 - quad.t0}
    clip_rect *= FONT_RES
    return
}

import "core:strings"
import "core:fmt"

//no accurate way to get width and height, really
//origin is center of the window, positive y is up, that's all I can say...
ui_draw_text :: proc(text: string, font: Font, pos: [2]f32 = 0, color: [4]f32 = 1) {

    lines := strings.split_lines(text, context.temp_allocator)
    y_off: f32
    for line in lines {
        //render a quad for every rune in txt...
        x: f32
        y: f32
        for c, i in line {
            quad: stbtt.aligned_quad
            stbtt.GetBakedQuad(raw_data(font.baked_chars), FONT_RES, FONT_RES, i32(c), &x, &y, &quad, true)
            w := quad.x1 - quad.x0
            h := quad.y1 - quad.y0
            sx := f32(screen_resolution.x)/2
            sy := f32(screen_resolution.y)/2
            fill_rect := [4]f32{
                (pos.x+quad.x0+w/2)/sx,
                (pos.y-font.height-quad.y0-h/2 - y_off*font.height)/sy,
                w/sx,
                h/sy,
            }
            clip_rect := [4]f32{
                quad.s0,
                quad.t0,
                quad.s1 - quad.s0,
                quad.t1 - quad.t0,
            }
            draw_ui(fill_rect, color, font.texture, clip_rect)
        }
        y_off += 1
    }
}

/*lord*/ char_quad: Mesh
draw_text :: proc(text: string, font: Font, trans: transform.Transform = nil, color: [4]f32 = 1, pixel_scale: bool=true, billboard: bool=false, double_sided: bool=false, unlit: bool=false, layers: Layer_Mask = All_Layers) {

    trans := transform.world(trans)

    if char_quad.size == 0 {
        char_quad = make_mesh([]Vertex{
            {position={-0.5, +0.5, 0}, texcoord={0, 0}, color={1, 1, 1, 1}},
            {position={+0.5, +0.5, 0}, texcoord={1, 0}, color={1, 1, 1, 1}},
            {position={+0.5, -0.5, 0}, texcoord={1, 1}, color={1, 1, 1, 1}},
            {position={-0.5, -0.5, 0}, texcoord={0, 1}, color={1, 1, 1, 1}},
        }, []u32{2, 1, 0, 3, 2, 0})
    }

    lines := strings.split_lines(text, context.temp_allocator)
    y_off: f32
    for line in lines {
        x: f32
        y: f32
        for c, i in line {
            quad: stbtt.aligned_quad
            stbtt.GetBakedQuad(raw_data(font.baked_chars), FONT_RES, FONT_RES, i32(c), &x, &y, &quad, true)
            w := quad.x1 - quad.x0
            h := quad.y1 - quad.y0
            offset: matrix[4,4]f32 = {
                1, 0, 0, quad.x0 + w/2,
                0, 1, 0, -(quad.y0 + h/2 + y_off*font.height),
                0, 0, 1, 0,
                0, 0, 0, 1,
            }
            clip_rect := [4]f32{
                quad.s0*FONT_RES,
                quad.t0*FONT_RES,
                (quad.s1 - quad.s0)*FONT_RES,
                (quad.t1 - quad.t0)*FONT_RES,
            }
            params := Default_Material_Params
            params.base_color_mul = color
            params.clip_rect = clip_rect
            draw_mesh_internal(char_quad, font.material, trans * offset, params, pixel_scale, billboard, double_sided, unlit, nil, layers)
        }
        y_off += 1
    }

}
*/
