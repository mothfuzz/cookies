#+build js

package window

import "core:log"
import "core:fmt"

foreign import window_imports "window_imports"
@(default_calling_convention="contextless")
foreign window_imports {
    canvas_request_fullscreen :: proc() ---
    document_exit_fullscreen :: proc() ---
    canvas_is_fullscreen :: proc() -> bool ---
    canvas_request_pointer_lock :: proc() ---
    document_exit_pointer_lock :: proc() ---
    canvas_is_pointer_lock :: proc() -> bool ---
}

Window_Request_State :: enum {
    None,
    Requested,
    Awaiting,
}

previous_resolution: [2]uint
fullscreen_requested: Window_Request_State
set_fullscreen :: proc(fullscreen: bool) {
    if fullscreen {
        fullscreen_requested = .Requested
        if !canvas_is_fullscreen() {
            previous_resolution = {get_size()}
        }
    } else {
        fullscreen_requested = .None
        document_exit_fullscreen()
    }
}
get_fullscreen :: canvas_is_fullscreen

pointer_lock_requested: Window_Request_State
set_pointer_lock :: proc(locked: bool) {
    if locked {
        pointer_lock_requested = .Requested
    } else {
        pointer_lock_requested = .None
        document_exit_pointer_lock()
    }
}
get_pointer_lock :: canvas_is_pointer_lock

import "core:sys/wasm/js"

scale :: proc() -> f32 {
    return f32(js.device_pixel_ratio())
}

set_size :: proc(width: uint, height: uint) {
    js.set_element_key_f64("canvas", "width", f64(width))
    js.set_element_key_f64("canvas", "height", f64(height))
    dpr := js.device_pixel_ratio()
    ws := fmt.tprintf("%vpx", f64(width) / dpr)
    hs := fmt.tprintf("%vpx", f64(height) / dpr)
    js.set_element_style("canvas", "width", ws)
    js.set_element_style("canvas", "height", hs)
    resize_hook({width, height})
}
get_size :: proc() -> (w, h: uint) {
    w = uint(js.get_element_key_f64("canvas", "width"))
    h = uint(js.get_element_key_f64("canvas", "height"))
    return
}
set_title :: proc(title: string) {
    js.set_element_key_string("title", "innerText", title)
}

cursor_visible: bool = true
set_cursor_visible :: proc(visible: bool) {
    cursor_visible = visible
    if visible {
        js.set_element_style("canvas", "cursor", "default")
    } else {
        js.set_element_style("canvas", "cursor", "none")
    }
}

get_cursor_visible :: proc() -> bool {
    return cursor_visible
}

closed: bool = false
close :: proc() {
    closed = true
}

