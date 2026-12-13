@group(0) @binding(0) var smp: sampler;
@group(0) @binding(1) var tex: texture_2d<f32>;
@group(0) @binding(2) var<uniform> screen_resolution: vec2<f32>;

struct UiInstance {
    @location(0) fill_rect: vec4<f32>,
    @location(1) clip_rect: vec4<f32>,
    @location(2) color: vec4<f32>,
    @location(3) sampling_mode: u32,
}

struct VSOut {
    @builtin(position) position: vec4<f32>,
    @location(0) @interpolate(perspective) texcoord: vec2<f32>,
    @location(1) @interpolate(flat) color: vec4<f32>,
    @location(2) @interpolate(flat) sampling_mode: u32,
}

//both positions & texcoords
const vertices = array<vec2<f32>, 4>(
    vec2<f32>(0, 0),
    vec2<f32>(0, 1),
    vec2<f32>(1, 1),
    vec2<f32>(1, 0),
);
const indices = array<u32, 6>(0, 1, 2, 0, 2, 3);

@vertex
fn vs_main(instance: UiInstance, @builtin(vertex_index) vertex_index: u32, @builtin(instance_index) instance_index: u32) -> VSOut {
    var v: VSOut;
    let vert: vec2<f32> = vertices[indices[vertex_index]];
    var base: vec2<f32> = instance.fill_rect.xy / screen_resolution * vec2<f32>(2, -2) + vec2<f32>(-1, 1);
    var size: vec2<f32> = instance.fill_rect.zw / screen_resolution * vec2<f32>(2, -2);
    v.position = vec4<f32>(vert * size + base, 0, 1);
    let texture_resolution = vec2<f32>(textureDimensions(tex));
    let tex_offset = instance.clip_rect.xy / texture_resolution;
    let tex_factor = instance.clip_rect.zw / texture_resolution;
    v.texcoord = vert * tex_factor + tex_offset;
    v.color = instance.color;
    v.sampling_mode = instance.sampling_mode;
    return v;
}

const SAMPLE_MODE_COLOR = 0;
const SAMPLE_MODE_COVERAGE = 1;

@fragment
fn fs_main(v: VSOut) -> @location(0) vec4<f32> {
    let sample = textureSample(tex, smp, v.texcoord);
    let tex_color = select(sample, vec4<f32>(1, 1, 1, sample.r), v.sampling_mode == SAMPLE_MODE_COVERAGE);
    if !(tex_color.a > 0) {
        discard;
    }
    return tex_color * v.color;
}
