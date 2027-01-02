package main

import "cookies:engine"
import "cookies:window"
import "cookies:input"
import audio "cookies:audio2"

import "core:fmt"

bonk: audio.Sound
bonk_playing: audio.Playing_Sound
music: [dynamic]audio.Sound = {}
now_playing: int = 0
now_playing_sound: audio.Playing_Sound
previously_playing_sound: audio.Playing_Sound

init :: proc() {
    bonk = audio.make_sound_from_file(#load("bonk.wav"))
    append(&music, audio.make_sound_from_file(#load("eh.mp3")))
    append(&music, audio.make_sound_from_file(#load("stop_time.ogg")))
    fmt.println(music)
    fmt.println("bonk", bonk)
    window.set_size(320, 200)
    window.set_title("hahehe")
    now_playing_sound = audio.play(music[now_playing], 1000, true);
    audio.set_pitch(now_playing_sound, 0.5)
}

tick :: proc() {
    if input.key_pressed(.Key_B) {
        bonk_playing = audio.play(bonk)
    }
    if input.key_pressed(.Key_P) {
        if audio.playing(now_playing_sound) {
            fmt.println("pausing");
            audio.pause(now_playing_sound, 500)
        } else {
            fmt.println("playing");
            audio.resume(now_playing_sound, 500)
        }
    }
    if input.key_pressed(.Key_S) {
        audio.stop(now_playing_sound)
    }
    if input.key_pressed(.Key_K) {
        //for making sure music calls are non-blocking
        fmt.println("K!!!")
    }
    if input.key_pressed(.Key_Q) {
        fmt.println("queuing...")
        if previously_playing_sound != {} {
            //make sure to stop prior sound if it was fading out
            audio.stop(previously_playing_sound)
        }
        previously_playing_sound = now_playing_sound
        audio.stop(previously_playing_sound, 1000)
        now_playing += 1
        now_playing %= len(music)
        now_playing_sound = audio.play(music[now_playing], 1000, true)
    }
}

quit :: proc() {
    audio.delete_sound(bonk)
    for music in music {
        audio.delete_sound(music)
    }
}

main :: proc() {
    engine.boot(init, tick, nil, quit)
}
