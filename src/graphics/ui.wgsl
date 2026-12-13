@group(0) @binding(0) var smp: sampler;
@group(0) @binding(1) var tex: texture_2d<f32>;
@group(0) @binding(2) var<uniform> screen_resolution: vec2<f32>;

struct UiInstance {
    @location(0) fill_rect: vec4<f32>,
    @location(1) clip_rect: vec4<f32>,
    @location(2) color: vec4<f32>,
    @location(3) sampling_mode: u32,
    @location(4) snapping_mode: u32,
}

const SAMPLE_MODE_COLOR = 0;
const SAMPLE_MODE_COVERAGE = 1;

const SNAPPING_MODE_FRACTIONAL = 0;
const SNAPPING_MODE_INTEGER = 1;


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
    let position = instance.fill_rect.xy + vert * instance.fill_rect.zw;
    let position_px = select(position, floor(position + 0.5), instance.snapping_mode == SNAPPING_MODE_INTEGER);
    let ndc = position_px / screen_resolution * vec2<f32>(2, -2) + vec2<f32>(-1, 1);
    v.position = vec4<f32>(ndc, 0, 1);
    let texture_resolution = vec2<f32>(textureDimensions(tex));
    let texcoord = instance.clip_rect.xy + vert * instance.clip_rect.zw;
    v.texcoord = texcoord / texture_resolution;
    v.color = instance.color;
    v.sampling_mode = instance.sampling_mode;
    return v;
}

@fragment
fn fs_main(v: VSOut) -> @location(0) vec4<f32> {
    let sample = textureSample(tex, smp, v.texcoord);
    let tex_color = select(sample, vec4<f32>(1, 1, 1, sample.r), v.sampling_mode == SAMPLE_MODE_COVERAGE);
    if !(tex_color.a > 0) {
        discard;
    }
    return tex_color * v.color;
}
