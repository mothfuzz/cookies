package main

import "cookies:engine"
import "cookies:window"
import "cookies:input"
import "cookies:graphics"
import "cookies:transform"
import "core:math/linalg"
import "core:fmt"

import mu "vendor:microui"

cam: graphics.Camera
cam_trans: transform.Transform = transform.ORIGIN
cam_angle: f32
cam_dist: f32 = 1
cam_height: f32 = 0.4

quad: graphics.Mesh
quad_tex: graphics.Texture
quad_mat: graphics.Material

wall: graphics.Mesh
stained_glass_tex: graphics.Texture
stained_glass_mat: graphics.Material

teapot: graphics.Mesh
teapot_normal: graphics.Texture
teapot_mat: graphics.Material
teapot_trans: transform.Transform

sphere: graphics.Mesh

light: graphics.Light
light_trans: transform.Transform

ref: graphics.Reflection_Probe
skybox: graphics.Texture

mu_ctx: mu.Context
mu_atlas: graphics.Mask
mu_window_name :: "background color"
txt: graphics.Text_Params

Reflect_Mode :: enum {
    Probe,
    Environment,
    Color,
}
reflect_mode: Reflect_Mode

/* TODO
switch background types when the user presses a key:
P = use the probe
E = use the environment
C = use the background color

in the color case, have a sky-blue 1x1 background image for the sky 
and set background.color to actual radiance (much lower).
 */

init :: proc() {
    window.set_size(800, 800)

    skybox = graphics.make_cubemap_from_images(
        #load("../resources/skybox/px.jpg"),
        #load("../resources/skybox/nx.jpg"),
        #load("../resources/skybox/py.jpg"),
        #load("../resources/skybox/ny.jpg"),
        #load("../resources/skybox/pz.jpg"),
        #load("../resources/skybox/nz.jpg"),
    )

    cam = graphics.make_camera()
    cam.background.environment = skybox
    cam.background.color = {0.4, 0.6, 0.8} //actual sky color
    //cam.background.color = {0.0, 0.1, 0.2} //actual sky radiance

    quad = graphics.make_mesh([]graphics.Vertex{
        {position={-0.5, 0.0, -0.5}, texcoord={0.0, 0.0}, color={1, 1, 1, 1}},
        {position={+0.5, 0.0, -0.5}, texcoord={1.0, 0.0}, color={1, 1, 1, 1}},
        {position={+0.5, 0.0, +0.5}, texcoord={1.0, 1.0}, color={1, 1, 1, 1}},
        {position={-0.5, 0.0, +0.5}, texcoord={0.0, 1.0}, color={1, 1, 1, 1}},
    }, {2, 1, 0, 3, 2, 0})
    img := []u32{
        0xffffffff, 0xff000000, 0xffffffff, 0xff000000,
        0xff000000, 0xffffffff, 0xff000000, 0xffffffff,
        0xffffffff, 0xff000000, 0xffffffff, 0xff000000,
        0xff000000, 0xffffffff, 0xff000000, 0xffffffff,
    }
    quad_tex = graphics.make_texture(img, {4, 4})
    quad_mat = graphics.make_material(quad_tex, filtering=.Pixel)

    wall = graphics.make_mesh([]graphics.Vertex{
        //front side
        {position={-0.5, +1.0, -0.5}, texcoord={0.0, 0.0}, color={1, 1, 1, 1}},
        {position={+0.5, +1.0, -0.5}, texcoord={1.0, 0.0}, color={1, 1, 1, 1}},
        {position={+0.5, -0.0, -0.5}, texcoord={1.0, 1.0}, color={1, 1, 1, 1}},
        {position={-0.5, -0.0, -0.5}, texcoord={0.0, 1.0}, color={1, 1, 1, 1}},
        //back side
        //{position={-0.5, -0.0, -0.5}, texcoord={0.0, 1.0}, color={1, 1, 1, 1}},
        //{position={+0.5, -0.0, -0.5}, texcoord={1.0, 1.0}, color={1, 1, 1, 1}},
        //{position={+0.5, +1.0, -0.5}, texcoord={1.0, 0.0}, color={1, 1, 1, 1}},
        //{position={-0.5, +1.0, -0.5}, texcoord={0.0, 0.0}, color={1, 1, 1, 1}},
    }, {2, 1, 0, 3, 2, 0})
        //6, 5, 4, 7, 6, 4})

    stained_glass_tex = graphics.make_texture_from_image(#load("../resources/darksanctuary.png"))
    stained_glass_mat = graphics.make_material(base_color=stained_glass_tex, filtering=.Pixel)

    teapot = graphics.make_mesh_from_file(#load("../resources/utah_teapot.obj"))
    teapot_normal = graphics.make_texture_from_image(#load("../resources/brickwall_normal.jpg"), true)
    teapot_mat = graphics.make_material(normal=teapot_normal)
    teapot_trans = transform.make({scale=0.1})

    sphere = graphics.make_mesh(graphics.sphere(0.2 * 1/0.01, 16, 32))

    light = graphics.make_directional_light({0, -0.6, 0.4}, {0.4, 0.5, 1.0, 4})
    //light = graphics.make_spot_light({0, 1, -1}, {0, -0.6, 0.4}, 0.4, 0.5, {0.4, 0.5, 1.0, 4})
    //light = graphics.make_point_light({0, 1, -1}, {0.4, 0.5, 1.0, 4}, render_shadows=true)
    light_trans = transform.make()

    //room-sized reflection at roughly the height of the teapot
    ref = graphics.make_reflection_probe({0, 0.5, 0}, 1, capture_offset = {0, -0.3, 0}, layers = graphics.Layer_Mask(~u64(1)))
    ref.camera.background.environment = skybox

    unifont_upper := graphics.add_font(#load("../resources/unifont_upper.otf"))
    unifont := graphics.add_font(#load("../resources/unifont.otf"), fallbacks={unifont_upper})
    txt.font = unifont
    txt.size = 16

    mu.init(&mu_ctx)
    //mu_ctx.text_width = mu.default_atlas_text_width
    //mu_ctx.text_height = mu.default_atlas_text_height
    mu_ctx.text_width = proc(font: mu.Font, str: string) -> i32 {
        adv, b := graphics.text_bounds(str, txt)
        return i32(adv)
    }
    mu_ctx.text_height = proc(font: mu.Font) -> i32 {
        asc, dsc, lh := graphics.text_metrics(txt)
        return i32(lh)
    }
    mu_atlas = graphics.make_mask(mu.default_atlas_alpha[:], {mu.DEFAULT_ATLAS_WIDTH, mu.DEFAULT_ATLAS_HEIGHT})

}

tick :: proc() {
    if input.key_pressed(.Key_Escape) {
        window.close()
    }

    if input.key_pressed(.Key_P) {
        reflect_mode = .Probe
        cam.background.environment = skybox
        mu.get_container(&mu_ctx, mu_window_name).open = false
    }
    if input.key_pressed(.Key_E) {
        reflect_mode = .Environment
        cam.background.environment = skybox
        mu.get_container(&mu_ctx, mu_window_name).open = false
    }
    if input.key_pressed(.Key_C) {
        reflect_mode = .Color
        cam.background.environment = graphics.trans_cubemap
        mu.get_container(&mu_ctx, mu_window_name).open = true
    }

    //cam_trans := transform.local(&cam_trans)
    if input.key_down(.Key_W) {
        cam_dist -= 0.01
    }
    if input.key_down(.Key_S) {
        cam_dist += 0.01
    }
    if input.key_down(.Key_A) {
        cam_angle -= 0.01
    }
    if input.key_down(.Key_D) {
        cam_angle += 0.01
    }
    if input.key_down(.Key_LeftShift) {
        cam_height += 0.01
    }
    if input.key_down(.Key_LeftCtrl) {
        cam_height -= 0.01
    }
    s, c := linalg.sin(cam_angle), linalg.cos(cam_angle)
    transform.set_translation(&cam_trans, {cam_dist * s, cam_height, cam_dist * c})
    transform.look_at(&cam_trans, {0, 0.2, 0})

    @static counter: f32 = 0.0
    counter += 0.01
    light_angle_range: f32 = 10
    sin := linalg.sin(counter)*linalg.to_radians(light_angle_range)
    trans := transform.local(&light_trans)
    trans.rotation = transform.rotation_from_angles({0, 0, sin})

    mouse_x := i32(input.mouse_position().x)
    mouse_y := i32(input.mouse_position().y)
    mu.input_mouse_move(&mu_ctx, mouse_x, mouse_y)
    if input.mouse_pressed(.Left) {
        mu.input_mouse_down(&mu_ctx, mouse_x, mouse_y, .LEFT)
    }
    if input.mouse_released(.Left) {
        mu.input_mouse_up(&mu_ctx, mouse_x, mouse_y, .LEFT)
    }
    if input.mouse_pressed(.Middle) {
        mu.input_mouse_down(&mu_ctx, mouse_x, mouse_y, .MIDDLE)
    }
    if input.mouse_released(.Middle) {
        mu.input_mouse_up(&mu_ctx, mouse_x, mouse_y, .MIDDLE)
    }
    if input.mouse_pressed(.Right) {
        mu.input_mouse_down(&mu_ctx, mouse_x, mouse_y, .RIGHT)
    }
    if input.mouse_released(.Right) {
        mu.input_mouse_up(&mu_ctx, mouse_x, mouse_y, .RIGHT)
    }
    mu.begin(&mu_ctx)
    if mu.begin_window(&mu_ctx, mu_window_name, {0, 0, 256, 128}, {.CLOSED}) {
        h := mu.get_layout(&mu_ctx).body.h
        label_offset := i32(txt.size) + i32(txt.size)/2
        mu.layout_row(&mu_ctx, {label_offset, -h, -1}, mu.get_layout(&mu_ctx).body.h)

        mu.layout_begin_column(&mu_ctx)
        mu.layout_row(&mu_ctx, {-1})
        mu.label(&mu_ctx, "R:")
        mu.label(&mu_ctx, "G:")
        mu.label(&mu_ctx, "B:")
        mu.layout_end_column(&mu_ctx)

        mu.layout_begin_column(&mu_ctx)
        mu.layout_row(&mu_ctx, {-1})
        mu.slider(&mu_ctx, &cam.background.color.r, 0, 1)
        mu.slider(&mu_ctx, &cam.background.color.g, 0, 1)
        mu.slider(&mu_ctx, &cam.background.color.b, 0, 1)
        mu.layout_end_column(&mu_ctx)

        mu.layout_begin_column(&mu_ctx)
        mu.layout_row(&mu_ctx, {-1}, -1)
        rect := mu.layout_next(&mu_ctx)
        mu.draw_rect(&mu_ctx, rect, graphics.rgba(mu.Color, cam.background.color))
        mu.layout_end_column(&mu_ctx)

        mu.end_window(&mu_ctx)
    }
    mu.end(&mu_ctx)

}

draw :: proc(alpha, delta: f64) {
    graphics.draw_camera(cam, cam_trans)
    graphics.draw_mesh(quad, quad_mat)
    graphics.draw_mesh(wall, stained_glass_mat, flags={.Double_Sided})
    graphics.draw_mesh(teapot, teapot_mat, teapot_trans, {metallic={gain=-1, bias=1}, roughness={gain=-1}, normal_gain=-0.9}, layers=1)
    //graphics.draw_mesh(sphere, quad_mat, teapot_trans, material_params=graphics.mat_params(base_color_mul={1, 0, 0}, alpha_mul=0.75, metallic_add=1, roughness_mul=0.7))
    graphics.draw_light(light, light_trans)
    if reflect_mode == .Probe {
        graphics.draw_reflection_probe(ref)
    }

    cmd: ^mu.Command
    for mu.next_command(&mu_ctx, &cmd) {
        switch var in cmd.variant {
        case ^mu.Command_Jump:
        case ^mu.Command_Clip: graphics.ui_clip(graphics.xywh(var.rect))
        case ^mu.Command_Rect: graphics.ui_draw_rect(graphics.xywh(var.rect), graphics.rgba(var.color))
        case ^mu.Command_Icon: graphics.ui_draw_icon(mu_atlas, graphics.xywh(var.rect), graphics.xywh(mu.default_atlas[var.id]), graphics.rgba(var.color))
        case ^mu.Command_Text: graphics.ui_draw_text(var.str, txt.font, txt.size, ([2]f32)(var.pos), graphics.rgba(var.color))
            /*x: f32
            for c in var.str {
                clip := graphics.xywh(mu.default_atlas[mu.DEFAULT_ATLAS_FONT + int(c)])
                fill := [4]f32{f32(var.pos.x)+x, f32(var.pos.y), clip[2], clip[3]}
                graphics.ui_draw_icon(mu_atlas, fill, clip, graphics.rgba(var.color))
                x += clip[2]
            }*/
        }
    }
}

quit :: proc() {
    graphics.delete_material(quad_mat)
    graphics.delete_texture(quad_tex)
    graphics.delete_mesh(quad)
    graphics.delete_material(stained_glass_mat)
    graphics.delete_texture(stained_glass_tex)
    graphics.delete_mesh(wall)
    graphics.delete_mesh(teapot)
    graphics.delete_texture(teapot_normal)
    graphics.delete_material(teapot_mat)
    graphics.delete_mesh(sphere)
    graphics.delete_reflection_probe(ref)
    graphics.delete_texture(skybox)
    graphics.delete_mask(mu_atlas)
}

main :: proc() {
    engine.boot(init, tick, draw, quit)
}
