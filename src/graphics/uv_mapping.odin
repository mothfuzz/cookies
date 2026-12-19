package graphics

Texture_Clip :: distinct [4]f32 //xywh in texels

Texture_Transform :: struct {
    offset: [2]f32,
    scale: [2]f32,
}

UV_Mapping :: union {
    Texture_Clip,
    Texture_Transform,
    //Sprite_Index,
    //Nine_Slice,
}

//convert clip rect to real uvs
normalize_uv_mapping :: proc(uv: UV_Mapping, tex_size: [2]f32) -> (uv_mapping: [4]f32) {
    switch uv in uv {
    case nil:
        uv_mapping.xy = 1
        uv_mapping.zw = 0
    case Texture_Clip:
        uv_mapping.xy = uv.zw / tex_size
        uv_mapping.zw = uv.xy / tex_size
    case Texture_Transform:
        uv_mapping.xy = uv.scale
        uv_mapping.zw = uv.offset
    }
    return
}
