#+build !js

package audio2

import ma "vendor:miniaudio"
import "vendor:sdl3"
import "core:log"

//can't actually use temp_allocator because it's thread-local and audio runs in a separate thread.
STREAM_TEMP_SIZE :: 64 * 1024
stream_temp: []u8

sdl_audio_callback :: proc "c" (userdata: rawptr, stream: ^sdl3.AudioStream, additional_amount: i32, total_amount: i32) {
    if additional_amount <= 0 do return
    if int(additional_amount) > len(stream_temp) do return //dropouts!
    buffer_size_frames := u64(additional_amount) / u64(ma.get_bytes_per_frame(.f32, ma.engine_get_channels(&engine)))
    ma.engine_read_pcm_frames(&engine, raw_data(stream_temp), buffer_size_frames, nil)
    sdl3.PutAudioStreamData(stream, raw_data(stream_temp), additional_amount)
}

engine: ma.engine
sdl_stream: ^sdl3.AudioStream

engine_init :: proc() {
    engine_config := ma.engine_config_init()
    engine_config.channels = 2
    engine_config.sampleRate = 48000
    engine_config.listenerCount = 1
    engine_config.noDevice = true

    audio_panic_str :: "failed to init audio engine: %v"

    engine_init_result := ma.engine_init(&engine_config, &engine)
    if engine_init_result != .SUCCESS {
        log.panicf(audio_panic_str, engine_init_result)
    }

    stream_temp = make([]u8, STREAM_TEMP_SIZE)

    if ok := sdl3.InitSubSystem({.AUDIO}); !ok {
        log.panicf(audio_panic_str, sdl3.GetError())
    }
    spec := sdl3.AudioSpec{.F32, i32(ma.engine_get_channels(&engine)), i32(ma.engine_get_sample_rate(&engine))}
    sdl_stream = sdl3.OpenAudioDeviceStream(sdl3.AUDIO_DEVICE_DEFAULT_PLAYBACK, &spec, sdl_audio_callback, nil)
    if sdl_stream == nil {
        log.panicf(audio_panic_str, sdl3.GetError())
    }
    sdl3.ResumeAudioDevice(sdl3.GetAudioStreamDevice(sdl_stream))
}

engine_quit :: proc() {
    sdl3.PauseAudioStreamDevice(sdl_stream)
    sdl3.LockAudioStream(sdl_stream)

    delete(stream_temp)
    ma.engine_uninit(&engine)

    sdl3.UnlockAudioStream(sdl_stream)
    sdl3.DestroyAudioStream(sdl_stream)
    sdl3.QuitSubSystem({.AUDIO})
}

Sound_Data :: struct {
    handle: Handle,
    frames_len: u64,
    frames_ptr: rawptr, //should be freed
    format: ma.format,
    channels: u32,
    sample_rate: u32,
}

Voice :: ^struct{
    sound: ma.sound,
    buffer: ma.audio_buffer_ref,
}

engine_decode :: proc(filedata: []byte) -> (data: Sound_Data) {
    frames_len: u64
    frames_ptr: rawptr
    decoder_config: ma.decoder_config
    decoder_config.sampleRate = engine.sampleRate //resample to engine rate
    result := ma.decode_memory(raw_data(filedata), len(filedata), &decoder_config, &data.frames_len, &data.frames_ptr)
    if(result != .SUCCESS) {
        log.panicf("failed to load sound: %v", result)
    }
    data.format = decoder_config.format
    data.channels = decoder_config.channels
    data.sample_rate = decoder_config.sampleRate
    return
}

engine_free :: proc(data: ^Sound_Data) {
    ma.free(data.frames_ptr, nil)
}

engine_voice_start :: proc(data: ^Sound_Data, fade_in: uint, offset: f32, params: Play_Params) -> (v: Voice) {

    log.debug("starting voice at offset", offset, "seconds")

    v = new(type_of(v^))

    ma.audio_buffer_ref_init(data.format, data.channels, data.frames_ptr, data.frames_len, &v.buffer)
    v.buffer.sampleRate = data.sample_rate

    sound_config := ma.sound_config_init_2(&engine)
    sound_config.flags = {.STREAM}
    sound_config.pDataSource = v.buffer.ds.pCurrent
    sound_result := ma.sound_init_ex(&engine, &sound_config, &v.sound)
    if sound_result != .SUCCESS {
        log.panicf("failed to init sound: %v", sound_result)
    }

    ma.sound_set_fade_in_milliseconds(&v.sound, 0.0, 1.0, u64(fade_in))
    ma.sound_seek_to_second(&v.sound, offset)
    engine_voice_params(v, params)
    ma.sound_start(&v.sound)
    return
}

engine_voice_params :: proc(v: Voice, params: Play_Params) {
    ma.sound_set_looping(&v.sound, b32(params.looping))
    ma.sound_set_volume(&v.sound, params.gain)
    ma.sound_set_pitch(&v.sound, params.pitch)
    ma.sound_set_spatialization_enabled(&v.sound, b32(params.spatial))
    if params.spatial {
        ma.sound_set_position(&v.sound, **params.position)
        min_distance := global_min_distance if params.min_distance == 0 else params.min_distance
        max_distance := global_max_distance if params.max_distance == 0 else params.max_distance
        ma.sound_set_min_distance(&v.sound, min_distance)
        ma.sound_set_max_distance(&v.sound, max_distance)
    }
}

engine_voice_is_playing :: proc(v: Voice) -> bool {
    return bool(ma.sound_is_playing(&v.sound))
}

engine_voice_offset :: proc(v: Voice) -> (seconds: f32) {
    ma.sound_get_cursor_in_seconds(&v.sound, &seconds)
    return
}

engine_voice_stop :: proc(v: Voice, fade_out: uint) {
    ma.sound_stop_with_fade_in_milliseconds(&v.sound, u64(fade_out))
}

engine_voice_free :: proc(v: Voice) {
    ma.sound_uninit(&v.sound)
    ma.audio_buffer_ref_uninit(&v.buffer)
    free(v)
}

engine_update_listener :: proc(listener: Listener) {
    ma.engine_listener_set_position(&engine, 0, **listener.position)
    ma.engine_listener_set_direction(&engine, 0, **listener.direction)
    ma.engine_listener_set_world_up(&engine, 0, **listener.up)
}
