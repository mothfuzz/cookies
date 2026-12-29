#+build js
package engine

import "core:log"
import "core:fmt"
import "core:sys/wasm/js"

import "cookies:window"
import "cookies:graphics"
import "cookies:input"
import "cookies:audio"
import "cookies:resources"
import "cookies:transform"
import "cookies:clock"

user_init: proc() = nil
user_tick: proc() = nil
user_draw: proc(f64, f64) = nil
user_quit: proc() = nil


initialized: bool = false

logger: log.Logger

current_dpr: f64 = js.device_pixel_ratio()
update_canvas_css_size :: proc(dpr: f64) {
    width, height := window.get_size()
    ws := fmt.tprintf("%vpx", f64(width) / dpr)
    hs := fmt.tprintf("%vpx", f64(height) / dpr)
    js.set_element_style("canvas", "width", ws)
    js.set_element_style("canvas", "height", hs)
}

@(export)
step :: proc(delta: f64) -> bool {
    context.logger = logger

    if !graphics.ren.ready {
        return true
    }

    update_canvas_css_size(current_dpr)

    if !initialized {
        resources.register_loaders()
        if user_init != nil {
            user_init()
        }
        initialized = true
        return true
    }

    if window.closed {
        if user_quit != nil {
            user_quit()
        }
        graphics.wait_idle()
        graphics.quit()
        transform.delete_tree(transform.default_tree)
        free(transform.default_tree)
        audio.quit()
        resources.unregister_loaders()
        resources.unload_files()
        log.destroy_console_logger(logger)
        return false
    }

    dpr := js.device_pixel_ratio()
    if dpr != current_dpr {
        current_dpr = dpr
        update_canvas_css_size(current_dpr)
    }

    
    clock.wind(clock.default, delta)
    for clock.tick(clock.default) {
        if user_tick != nil {
            user_tick()
        }
        input.update()
    }

    if user_draw != nil {
        user_draw(clock.default.alpha, delta)
    }
    
    graphics.render_frame()
    free_all(context.temp_allocator)
    return true
}

fullscreen_event :: proc(e: js.Event) {
    context.logger = logger
    if window.get_fullscreen() {
        rect := js.get_bounding_client_rect("canvas")
        window.set_size(uint(rect.width), uint(rect.height))
    } else {
        window.set_size(window.previous_resolution.x, window.previous_resolution.y)
    }
}

boot :: proc(init: proc(), tick: proc(), draw: proc(f64, f64), quit: proc()) {

    logger = log.create_console_logger()
    context.logger = logger

    user_init = init
    user_tick = tick
    user_draw = draw
    user_quit = quit

    js.add_document_event_listener(.Fullscreen_Change, nil, fullscreen_event)
    js.add_event_listener("canvas", .Key_Down, nil, proc(e: js.Event) {
        js.event_prevent_default()
        js.event_stop_propagation()
        input.keys_pressed[input.js2key(e)] = true
        input.keys_current[input.js2key(e)] = true
    })
    js.add_event_listener("canvas", .Key_Up, nil, proc(e: js.Event) {
        js.event_prevent_default()
        js.event_stop_propagation()
        input.keys_released[input.js2key(e)] = true
        input.keys_current[input.js2key(e)] = false
    })
    js.add_event_listener("canvas", .Mouse_Down, nil, proc(e: js.Event) {
        input.mouse_buttons_pressed[input.Mouse_Button(e.mouse.button)] = true
        input.mouse_buttons_current[input.Mouse_Button(e.mouse.button)] = true
    })
    js.add_event_listener("canvas", .Mouse_Up, nil, proc(e: js.Event) {
        input.mouse_buttons_released[input.Mouse_Button(e.mouse.button)] = true
        input.mouse_buttons_current[input.Mouse_Button(e.mouse.button)] = false
    })
    js.add_event_listener("canvas", .Mouse_Move, nil, proc(e: js.Event) {
        pos := cast([2]f32)(e.mouse.offset) * f32(current_dpr)
        input.current_mouse_position.x = pos.x
        input.current_mouse_position.y = pos.y
    })

    transform.default_tree = new(transform.Tree)
    transform.default_tree^ = transform.make_tree()

    graphics.init(window.get_wgpu_surface, {window.get_size()})
    window.resize_hook = graphics.window_resized
}
