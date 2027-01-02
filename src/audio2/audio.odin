package audio2

import "core:log"
import hm "core:container/handle_map"

Handle :: hm.Handle32

Sound_Key :: struct {
    path: string
}

Sound :: struct {
    using key: Sound_Key,
    handle: Handle, //data
}

Playing_Sound :: distinct Handle

Play_Params :: struct {
    looping: bool,
    gain: f32,
    pitch: f32,
    spatial: bool,
    position: [3]f32,
    min_distance: f32,
    max_distance: f32,
}

Sound_State :: struct {
    handle: Playing_Sound,
    sound: Sound,
    offset: f32,
    params: Play_Params,
    voice: Voice,
}

sounds: hm.Dynamic_Handle_Map(Sound_Data, Handle)
playing_sounds: hm.Dynamic_Handle_Map(Sound_State, Playing_Sound)

init :: proc() {
    engine_init()
    hm.dynamic_init(&sounds, context.allocator)
    hm.dynamic_init(&playing_sounds, context.allocator)
}

quit :: proc() {
    playing_sounds_it := hm.iterator_make(&playing_sounds)
    for playing_sound, handle in hm.iterate(&playing_sounds_it) {
        if playing_sound.voice != {} do engine_voice_free(playing_sound.voice)
    }
    hm.dynamic_destroy(&playing_sounds)
    for playing_sound in releases {
        engine_voice_free(playing_sound.voice)
    }
    delete(releases)
    sounds_it := hm.iterator_make(&sounds)
    for sound, handle in hm.iterate(&sounds_it) {
        engine_free(sound)
    }
    hm.dynamic_destroy(&sounds)
    engine_quit()
}

make_sound_from_file :: proc(filedata: []byte) -> (sound: Sound) {
    data := engine_decode(filedata)
    sound.handle = hm.add(&sounds, data)
    return
}

delete_sound :: proc(sound: Sound) {
    if sound, ok := hm.get(&sounds, sound.handle); ok {
        it := hm.iterator_make(&playing_sounds)
        for playing_sound, handle in hm.iterate(&it) {
            if playing_sound.sound.handle == sound.handle {
                if playing_sound.voice != {} do engine_voice_free(playing_sound.voice)
                hm.remove(&playing_sounds, handle)
            }
        }
        #reverse for playing_sound, i in releases {
            if playing_sound.sound.handle == sound.handle {
                engine_voice_free(playing_sound.voice)
                unordered_remove(&releases, i)
            }
        }
        hm.remove(&sounds, sound.handle)
        engine_free(sound)
    }
}

global_min_distance: f32 = 1.0
global_max_distance: f32 = 20.0

play :: proc(sound: Sound, fade_in: uint = 0, looping: bool = false, gain: f32 = 1, pitch: f32 = 1, spatial: bool = false, position: [3]f32 = 0, min_distance: f32 = 0, max_distance: f32 = 0) -> (playing_sound: Playing_Sound) {
    data, ok := hm.get(&sounds, sound.handle)
    if !ok {
        log.panic("attempting to play invalid sound")
    }

    params := Play_Params{looping, gain, pitch, spatial, position, min_distance, max_distance}
    state := Sound_State{
        sound = sound,
        params = params,
        voice = engine_voice_start(data, fade_in, 0, params)
    }
    playing_sound = hm.add(&playing_sounds, state)
    ok = true
    return
}

stop :: proc(playing_sound: Playing_Sound, fade_out: uint = 5) {
    if playing_sound, ok := hm.get(&playing_sounds, playing_sound); ok {
        if playing_sound.voice != {} {
            engine_voice_stop(playing_sound.voice, fade_out)
            append(&releases, {playing_sound.voice, playing_sound.sound})
        }
        hm.remove(&playing_sounds, playing_sound.handle)
    }
}

playing :: proc(playing_sound: Playing_Sound) -> bool {
    if playing_sound, ok := hm.get(&playing_sounds, playing_sound); ok {
        return playing_sound.voice != {} && engine_voice_is_playing(playing_sound.voice)
    }
    return false
}

pause :: proc(playing_sound: Playing_Sound, fade_out: uint = 5) {
    if playing_sound, ok := hm.get(&playing_sounds, playing_sound); ok {
        if playing_sound.voice == {} || engine_voice_is_playing(playing_sound.voice) == false do return
        playing_sound.offset = engine_voice_offset(playing_sound.voice)
        engine_voice_stop(playing_sound.voice, fade_out)
        append(&releases, {playing_sound.voice, playing_sound.sound})
        playing_sound.voice = {}
    }
}

resume :: proc(playing_sound: Playing_Sound, fade_in: uint = 0) {
    if playing_sound, ok := hm.get(&playing_sounds, playing_sound); ok {
        if playing_sound.voice != {} do return
        data := hm.get(&sounds, playing_sound.sound.handle)
        playing_sound.voice = engine_voice_start(data, fade_in, playing_sound.offset, playing_sound.params)
    }
}

Release :: struct {
    voice: Voice,
    sound: Sound,
}

releases: [dynamic]Release
update :: proc() {
    it := hm.iterator_make(&playing_sounds)
    for playing_sound, handle in hm.iterate(&it) {
        if playing_sound.voice == {} || engine_voice_is_playing(playing_sound.voice) do continue
        hm.remove(&playing_sounds, handle)
        append(&releases, {playing_sound.voice, playing_sound.sound})
    }
    #reverse for playing_sound, i in releases {
        if !engine_voice_is_playing(playing_sound.voice) {
            log.debug("deleting sound...")
            engine_voice_free(playing_sound.voice)
            unordered_remove(&releases, i)
        }
    }
}

//getters and setters...

@(private)
update_state :: proc(state: ^Sound_State) {
    if state.voice != {} {
        engine_voice_params(state.voice, state.params)
    }
}

loop :: proc(playing_sound: Playing_Sound, loop: bool) {
    if playing_sound, ok := hm.get(&playing_sounds, playing_sound); ok {
        playing_sound.params.looping = loop
        update_state(playing_sound)
    }
}

set_gain :: proc(playing_sound: Playing_Sound, gain: f32 = 1) {
    if playing_sound, ok := hm.get(&playing_sounds, playing_sound); ok {
        playing_sound.params.gain = gain
        update_state(playing_sound)
    }
}

set_pitch :: proc(playing_sound: Playing_Sound, pitch: f32 = 1) {
    if playing_sound, ok := hm.get(&playing_sounds, playing_sound); ok {
        playing_sound.params.pitch = pitch
        update_state(playing_sound)
    }
}

spatialize :: proc(playing_sound: Playing_Sound, spatial: bool) {
    if playing_sound, ok := hm.get(&playing_sounds, playing_sound); ok {
        playing_sound.params.spatial = spatial
        update_state(playing_sound)
    }
}

set_position :: proc(playing_sound: Playing_Sound, position: [3]f32) {
    if playing_sound, ok := hm.get(&playing_sounds, playing_sound); ok {
        playing_sound.params.spatial = true
        playing_sound.params.position = position
        update_state(playing_sound)
    }
}

set_min_distance :: proc(playing_sound: Playing_Sound, min_distance: f32 = 0) {
    if playing_sound, ok := hm.get(&playing_sounds, playing_sound); ok {
        playing_sound.params.min_distance = min_distance
        update_state(playing_sound)
    }
}
set_max_distance :: proc(playing_sound: Playing_Sound, max_distance: f32 = 0) {
    if playing_sound, ok := hm.get(&playing_sounds, playing_sound); ok {
        playing_sound.params.max_distance = max_distance
        update_state(playing_sound)
    }
}

set_global_min_distance :: proc(min_distance: f32 = 1.0) {
    global_min_distance = min_distance
    it := hm.iterator_make(&playing_sounds)
    for playing_sound, handle in hm.iterate(&it) {
        if playing_sound.params.min_distance == 0 {
            update_state(playing_sound)
        }
    }
}

set_global_max_distance :: proc(max_distance: f32 = 1.0) {
    global_max_distance = max_distance
    it := hm.iterator_make(&playing_sounds)
    for playing_sound, handle in hm.iterate(&it) {
        if playing_sound.params.max_distance == 0 {
            update_state(playing_sound)
        }
    }
}

@(private)
Listener :: struct {
    position: [3]f32,
    direction: [3]f32,
    up: [3]f32,
}

listener: Listener

set_listener_position :: proc(position: [3]f32) {
    listener.position = position
    engine_update_listener(listener)
}

set_listener_orientation :: proc(direction: [3]f32, up: [3]f32 = {0, 1, 0}) {
    listener.direction = direction
    listener.up = up
    engine_update_listener(listener)
}
