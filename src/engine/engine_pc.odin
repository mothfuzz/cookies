#+build !js
package engine

import "core:log"
import "vendor:sdl3"
import "core:os"

import "cookies:window"
import "cookies:graphics"
import "cookies:input"
import "cookies:audio"
import "cookies:resources"
import "cookies:transform"
import "cookies:clock"

@(private)
set_exe_working_dir :: proc() -> os.Error {
    exe_dir := os.get_executable_directory(context.temp_allocator) or_return
    os.set_working_directory(exe_dir) or_return
    return os.ERROR_NONE
}

@(export)
boot :: proc(init: proc(), tick: proc(), draw: proc(f64, f64), quit: proc()) {

    context.logger = log.create_console_logger()
    defer log.destroy_console_logger(context.logger)

    if err := set_exe_working_dir(); err != nil {
        log.error("Failed to set working directory, files may not load")
    }
    
    success := sdl3.Init({.VIDEO, .AUDIO})
    if !success {
        log.panic("Unable to initialize SDL3")
    }
    defer sdl3.Quit()
    window.window = sdl3.CreateWindow("hehe", 640, 400, sdl3.WINDOW_RESIZABLE | sdl3.WINDOW_HIGH_PIXEL_DENSITY)
    window.set_size(640, 400) //make it match DPI weirdness
    defer sdl3.DestroyWindow(window.window)

    img := #load("icon.bmp")
    icon := sdl3.LoadBMP_IO(sdl3.IOFromConstMem(raw_data(img), len(img)), true)
    sdl3.SetWindowIcon(window.window, icon)
    sdl3.DestroySurface(icon)

    transform.default_tree = new(transform.Tree)
    transform.default_tree^ = transform.make_tree()
    defer {
        transform.delete_tree(transform.default_tree)
        free(transform.default_tree)
    }

    audio.init()
    defer audio.quit()

    graphics.init(window.get_wgpu_surface, {window.get_size()})
    defer graphics.quit()

    window.resize_hook = graphics.window_resized

    resources.register_loaders()
    defer resources.unregister_loaders()
    defer resources.unload_files()

    if init != nil {
        init()
    }
    defer if quit != nil {
        quit()
    }

    then := sdl3.GetTicksNS()
    main_loop: for {
        e: sdl3.Event
        for sdl3.PollEvent(&e) {
            if e.type == .QUIT {
                break main_loop
            }
            if e.type == .WINDOW_PIXEL_SIZE_CHANGED {
                window.resize_hook({uint(e.window.data1), uint(e.window.data2)})
            }
            if e.type == .KEY_DOWN {
                input.keys_pressed[input.sdl2key(e)] = true
                input.keys_current[input.sdl2key(e)] = true
            }
            if e.type == .KEY_UP {
                input.keys_released[input.sdl2key(e)] = true
                input.keys_current[input.sdl2key(e)] = false
            }
            if e.type == .MOUSE_BUTTON_DOWN {
                if e.button.button == sdl3.BUTTON_LEFT {
                    input.mouse_buttons_pressed[.Left] = true
                    input.mouse_buttons_current[.Left] = true
                }
                if e.button.button == sdl3.BUTTON_MIDDLE {
                    input.mouse_buttons_pressed[.Middle] = true
                    input.mouse_buttons_current[.Middle] = true
                }
                if e.button.button == sdl3.BUTTON_RIGHT {
                    input.mouse_buttons_pressed[.Right] = true
                    input.mouse_buttons_current[.Right] = true
                }
            }
            if e.type == .MOUSE_BUTTON_UP {
                if e.button.button == sdl3.BUTTON_LEFT {
                    input.mouse_buttons_released[.Left] = true
                    input.mouse_buttons_current[.Left] = false
                }
                if e.button.button == sdl3.BUTTON_MIDDLE {
                    input.mouse_buttons_released[.Middle] = true
                    input.mouse_buttons_current[.Middle] = false
                }
                if e.button.button == sdl3.BUTTON_RIGHT {
                    input.mouse_buttons_released[.Right] = true
                    input.mouse_buttons_current[.Right] = false
                }
            }
            if e.type == .MOUSE_MOTION {
                window := sdl3.GetWindowFromID(e.motion.windowID)
                density := sdl3.GetWindowPixelDensity(window)
                input.current_mouse_position.x = e.motion.x * density
                input.current_mouse_position.y = e.motion.y * density
            }
        }
        now := sdl3.GetTicksNS()
        delta := f64(now - then)/1e9
        then = now //when will then be now? soon.

        clock.wind(clock.default, delta)
        for clock.tick(clock.default) {
            if tick != nil {
                tick()
            }
            input.update()
        }
        
        if draw != nil {
            draw(clock.default.alpha, delta)
        }

        graphics.render_frame()
        free_all(context.temp_allocator)
    }

    graphics.wait_idle() //wait until frame-in-flight is done before shutting down
}
