package graphics

import "core:log"
import "base:runtime"
import "vendor:cgltf"
import "core:strings"
import "core:encoding/base64"
import "core:slice"
import "core:mem"
import "core:math/linalg"

import "cookies:resources/file_map" //needed since gltf references sub-data
import "cookies:transform"
import "cookies:spatial"

//loader procs so cgltf can read from engine resources
read :: proc "c" (memory_options: ^cgltf.memory_options, file_options: ^cgltf.file_options, path: cstring, size: ^uint, data: ^rawptr) -> (res: cgltf.result) {
    context = (^runtime.Context)(file_options.user_data)^
    file := file_map.read(path)
    data^ = raw_data(file)
    size^ = len(file)
    return
}
release :: proc "c" (memory_options: ^cgltf.memory_options, file_options: ^cgltf.file_options, data: rawptr) {
    context = (^runtime.Context)(file_options.user_data)^
    file_map.release(data)
}

Node_Type :: enum {
    Node, //i.e. non-renderable
    Model,
    Camera,
    Light,
}

Node :: struct {
    name: string,
    using node: transform.Node,
    original_trans: transform.Node_Local, //to be used when not-animated
    //for easier copying/traversal
    has_parent: bool,
    parent_node: uint,
    children: []uint,
    //for rendering
    type: Node_Type,
    data: uint, //index into Models/Cameras/Lights
    animated: bool,
    skin: uint,
}

Combined_Material :: struct {
    using base: Material,
    adjust: Material_Adjust,
    flags: bit_set[Mesh_Draw_Flags]
}

Primitive :: struct {
    mesh: uint, //'primitive'
    material: uint,
    adjust: Material_Adjust, //per-instance override, copied by default
}

Model :: struct {
    primitives: []Primitive,
}

//a 'scene' is merely an arrangment of assets.
Layout :: struct {
    name: string,
    roots: []uint,
}


Scene_Key :: struct {
    path: cstring,
}

Scene :: struct {
    using key: Scene_Key,
    //assets (TODO: move to resource manager)
    meshes: []Mesh, //'primitives'
    colliders: []spatial.Tri_Mesh, // TODO: get this out of here.
    materials: []Combined_Material,
    skeletons: []Skeleton, //'skins'
    animations: []Animation,
    //instanced data
    copied: bool,
    models: []Model, //'meshes'
    cameras: []Camera,
    //point_lights: []Point_Light,
    //directional_lights: []Directional_Light,
    //spot_lights: []Spot_Light,
    //actual scene
    name: string,
    nodes: []Node,
    layouts: []Layout, //'scenes'
    active_layout: uint,

    root: transform.Node, //easy parent transform for the whole thing
}

@(private)
init_root :: proc(scene: ^Scene) {
    //inherently parent everything to one root for easier transforms
    scene.root = transform.insert_node()
    for layout in scene.layouts {
        for root in layout.roots {
            transform.link_node(scene.root, scene.nodes[root])
        }
    }
}

copy_scene :: proc(scene: ^Scene, new_name: string = "") -> (s: Scene) {
    //assets
    s.meshes = scene.meshes
    s.colliders = scene.colliders
    s.materials = scene.materials
    s.skeletons = scene.skeletons
    s.animations = scene.animations
    //instanced data
    s.copied = true
    s.models = make([]Model, len(scene.models))
    for &model, i in s.models {
        model.primitives = make([]Primitive, len(scene.models[i].primitives))
        copy(model.primitives, scene.models[i].primitives)
    }
    s.cameras = make([]Camera, len(scene.cameras))
    copy(s.cameras, scene.cameras)
    // TODO: lights...
    //actual scene
    if new_name != "" {
        s.name = new_name
    } else {
        s.name = scene.name
    }
    s.nodes = make([]Node, len(scene.nodes))
    copy(s.nodes, scene.nodes)
    //have to do this in 2 passes to preserve relationships
    for &node, i in s.nodes {
        node.node = transform.insert_node(tt=scene.nodes[i].tree)
        transform.copy_node(node.node, scene.nodes[i])
        orig_children := scene.nodes[i].children
        if orig_children != nil {
            node.children = make([]uint, len(orig_children))
            copy(node.children, orig_children)
        }
    }
    for &node in s.nodes {
        if node.has_parent {
            transform.link_node(s.nodes[node.parent_node], node)
        }
    }
    s.layouts = make([]Layout, len(scene.layouts))
    for &layout, i in s.layouts {
        layout.roots = make([]uint, len(scene.layouts[i].roots))
        copy(layout.roots, scene.layouts[i].roots)
    }
    s.active_layout = scene.active_layout
    
    init_root(&s)
    
    return
}

@(private)
load_image :: proc(gltf_path: cstring, opts: cgltf.options, image: ^cgltf.image, linear: bool = false) -> (tex: Texture) {
    //load textures
    if prefix, ok := strings.substring(string(image.uri), 0, 5); ok {
        if prefix == "data:" {
            //load base64
            header, comma, img_base64 := strings.partition(string(image.uri), ",")
            img_size, err := base64.decoded_len(img_base64)
            if err != nil {
                log.panic("failed to decode base64 image in", gltf_path, ":", header)
            }
            img_base64_cstring := strings.clone_to_cstring(img_base64)
            img_data, res := cgltf.load_buffer_base64(opts, uint(img_size), img_base64_cstring)
            delete(img_base64_cstring)
            return make_texture_from_image(slice.bytes_from_ptr(img_data, img_size), linear)
        }
    }
    //load texture from buffer
    if image.buffer_view != nil {
        size := image.buffer_view.size
        offset := image.buffer_view.offset
        buffer_data := slice.bytes_from_ptr(image.buffer_view.buffer.data, int(size))
        img_data := buffer_data[offset:offset+size]
        return make_texture_from_image(img_data, linear)
    }
    //lastly but not leastly... it's a file. use the file manager
    
    path := resolve_image_path(gltf_path, image.uri)
    tex = make_texture_from_image(file_map.read(path), linear)
    file_map.release(path)
    return
}

cgltf_filtering :: proc(f: cgltf.filter_type) -> Filtering {
    switch f {
    case .undefined: return .Linear
    case .nearest: return .Nearest
    case .linear: return .Linear
    case .nearest_mipmap_nearest: return .Nearest
    case .linear_mipmap_nearest: return .Linear
    case .nearest_mipmap_linear: return .Nearest
    case .linear_mipmap_linear: return .Linear
    }
    return .Linear
}

@(private)
load_material :: proc(gltf_path: cstring, opts: cgltf.options, material: cgltf.material) -> Combined_Material {
    filtering := Filtering.Linear
    tiling := [2]bool{false, false}
    material_adjust: Material_Adjust

    base_color_tex: Texture = white_tex
    if material.pbr_metallic_roughness.base_color_texture.texture != nil {
        base_color_tex = load_image(gltf_path, opts, material.pbr_metallic_roughness.base_color_texture.texture.image_)

        sampler := material.pbr_metallic_roughness.base_color_texture.texture.sampler
        filtering = cgltf_filtering(sampler.mag_filter)
        tiling[0] = sampler.wrap_s != .clamp_to_edge
        tiling[1] = sampler.wrap_t != .clamp_to_edge
    }
    material_adjust.base_color = adjust_color(material.pbr_metallic_roughness.base_color_factor.rgb)
    material_adjust.alpha = adjust(material.pbr_metallic_roughness.base_color_factor.a)

    normal_tex: Texture = normal_tex
    if material.normal_texture.texture != nil {
        normal_tex = load_image(gltf_path, opts, material.normal_texture.texture.image_, true)
    }

    pbr_tex: Texture = pbr_tex
    if material.pbr_metallic_roughness.metallic_roughness_texture.texture != nil {
        pbr_tex = load_image(gltf_path, opts, material.pbr_metallic_roughness.metallic_roughness_texture.texture.image_, true)
    }
    //no such occlusion_factor, so no ambient adjust
    material_adjust.roughness = adjust(material.pbr_metallic_roughness.roughness_factor)
    material_adjust.metallic = adjust(material.pbr_metallic_roughness.metallic_factor)

    emissive_tex: Texture = white_tex
    if material.emissive_texture.texture != nil {
        emissive_tex = load_image(gltf_path, opts, material.emissive_texture.texture.image_)
    }

    if material.has_emissive_strength {
        material_adjust.emissive = adjust(material.emissive_factor * material.emissive_strength.emissive_strength)
    } else {
        material_adjust.emissive = adjust(material.emissive_factor)
    }

    flags: bit_set[Mesh_Draw_Flags]
    if material.double_sided {
        flags += {.Double_Sided}
    }
    if material.unlit {
        flags += {.Unlit}
    }

    ret_material := make_material(base_color_tex, normal_tex, pbr_tex, emissive_tex, filtering, tiling)
    return {ret_material, material_adjust, flags}
}

@(private)
load_mesh :: proc(primitive: cgltf.primitive, make_tri_mesh: bool) -> (mesh: Mesh, collider: spatial.Tri_Mesh) {
    indices_len := cgltf.accessor_unpack_indices(primitive.indices, nil, 4, 0)
    indices := make([]u32, indices_len)
    defer delete(indices)
    if cgltf.accessor_unpack_indices(primitive.indices, raw_data(indices), 4, indices_len) < indices_len {
        log.error("failed to load all indices!")
    }
    vertices: #soa[]Vertex = nil
    defer delete(vertices)
    bones_f32: []f32 = nil
    defer delete(bones_f32)
    weights_f32: []f32 = nil
    defer delete(weights_f32)
    default_colors := true
    for attribute in primitive.attributes {
        size := cgltf.accessor_unpack_floats(attribute.data, nil, 0)
        num_components := cgltf.num_components(attribute.data.type)
        if vertices == nil {
            vertices = make(#soa[]Vertex, size/num_components)
        }
        if attribute.index != 0 do continue
        switch attribute.type {
        case .position:
            if cgltf.accessor_unpack_floats(attribute.data, cast([^]f32)(raw_data(vertices.position)), size) < size {
                log.error("failed to load all positions!")
            }
        case .normal:
            if cgltf.accessor_unpack_floats(attribute.data, cast([^]f32)(raw_data(vertices.normal)), size) < size {
                log.error("failed to load all normals!")
            }
        case .tangent:
            if cgltf.accessor_unpack_floats(attribute.data, cast([^]f32)(raw_data(vertices.tangent)), size) < size {
                log.error("failed to load all tangents!")
            }
        case .texcoord:
            if cgltf.accessor_unpack_floats(attribute.data, cast([^]f32)(raw_data(vertices.texcoord)), size) < size {
                log.error("failed to load all texcoords!")
            }
        case .color:
            default_colors = false
            if cgltf.accessor_unpack_floats(attribute.data, cast([^]f32)(raw_data(vertices.color)), size) < size {
                log.error("failed to load all colors!")
            }
        case .joints:
            bones_f32 = make([]f32, size)
            if cgltf.accessor_unpack_floats(attribute.data, raw_data(bones_f32), size) < size {
                log.error("failed to load all bones!")
            }
        case .weights:
            weights_f32 = make([]f32, size)
            if cgltf.accessor_unpack_floats(attribute.data, raw_data(weights_f32), size) < size {
                log.error("failed to load all weights!")
            }
        case .invalid, .custom:
            //do nothing...?
        }
    }
    if default_colors {
        for &vertex in vertices {
            vertex.color = 1
        }
    }
    for i := 0; i < len(bones_f32); i += 4 {
        for j in 0..<4 {
            vertices[i/4].bones[j] = u16(bones_f32[i + j])
        }
    }
    for i := 0; i < len(weights_f32); i += 4 {
        for j in 0..<4 {
            vertices[i/4].weights[j] = u16(weights_f32[i + j]*f32(max(u16))+0.5)
        }
    }
    mesh = make_mesh_from_soa(vertices, indices)
    if make_tri_mesh {
        collider = spatial.make_tri_mesh(vertices.position[0:len(vertices)], indices)
    }
    return
}

@(private)
load_animation :: proc(data: ^cgltf.data, scene: ^Scene, animation: cgltf.animation) -> (a: Animation) {
    a.name = string(animation.name)
    a.channels = make([]Animation_Channel, len(animation.channels))
    for channel, i in animation.channels {
        out_channel := &a.channels[i]
        input_len := cgltf.accessor_unpack_floats(channel.sampler.input, nil, 0)
        out_channel.input = make([]f32, input_len)
        output_tmp: [^]f32
        if cgltf.accessor_unpack_floats(channel.sampler.input, raw_data(out_channel.input), input_len) < input_len {
            log.error("failed to load all input keyframes!")
        }
        output_len := cgltf.accessor_unpack_floats(channel.sampler.output, nil, 0)
        //copy data into the animation itself, easier on the brain.
        switch channel.target_path {
        case .translation:
            out_channel.output = make(Keyframes_Translation, output_len/3)
            output_tmp = &out_channel.output.(Keyframes_Translation)[0].x
        case .rotation:
            out_channel.output = make(Keyframes_Rotation, output_len/4)
            output_tmp = &out_channel.output.(Keyframes_Rotation)[0].x
        case .scale:
            out_channel.output = make(Keyframes_Scale, output_len/3)
            output_tmp = &out_channel.output.(Keyframes_Scale)[0].x
        case .weights:
            //out_channel.output = make(Keyframes_Weights, ...)
            //not supported
        case .invalid:
            log.error("invalid animation path type!")
        }
        if cgltf.accessor_unpack_floats(channel.sampler.output, output_tmp, output_len) < output_len {
            log.error("failed to load all output keyframes!")
        }
        switch channel.sampler.interpolation {
        case .linear:
            out_channel.interp = .Linear
        case .step:
            out_channel.interp = .Step
        case .cubic_spline:
            //out_channel.interp = .Cubic_Spline
            //not supported
        }
        out_channel.target_node = cgltf.node_index(data, channel.target_node)
    }
    return
}

@(private)
load_skeleton :: proc(data: ^cgltf.data, scene: ^Scene, skin: cgltf.skin) -> (sk: Skeleton) {
    sk.bones = make([]Bone, len(skin.joints))
    inv_binds: []f32 = make([]f32, len(skin.joints)*16)
    defer delete(inv_binds)
    if cgltf.accessor_unpack_floats(skin.inverse_bind_matrices, raw_data(inv_binds), len(inv_binds)) < len(inv_binds) {
        log.error("failed to load all inverse bind matrices!")
    }
    for joint, i in skin.joints {
        bone := &sk.bones[i]
        mem.copy(&bone.inv_bind, &inv_binds[i*16], size_of(matrix[4,4]f32))
        node := cgltf.node_index(data, joint)
        bone.node = node
        if joint == skin.skeleton {
            sk.root = uint(i)
        }
    }
    return
}

make_scene_from_file :: proc(filename: cstring, filedata: []u8, make_tri_mesh: bool = false, tree: ^transform.Tree = transform.default_tree) -> (scene: Scene) {

    ctx := context
    opts := cgltf.options{
        file = {read, release, &ctx},
    }

    data, res := cgltf.parse(opts, raw_data(filedata), len(filedata))
    if res != .success {
        log.error("could not parse scene:", filename)
        log.error(res)
        return
    }

    //load assets (starting with singular data, then compound data)
    res = cgltf.load_buffers(opts, data, filename)
    if res != .success {
        log.error("could not load buffers for scene", filename)
        log.error(res)
        return
    }

    // TODO: load lights...
    // TODO: load cameras...

    scene.materials = make([]Combined_Material, len(data.materials))
    for material, i in data.materials {
        scene.materials[i] = load_material(filename, opts, material)
    }

    scene.models = make([]Model, len(data.meshes))
    total_meshes := 0
    for mesh in data.meshes {
        total_meshes += len(mesh.primitives)
    }
    scene.meshes = make([]Mesh, total_meshes)
    if make_tri_mesh {
        scene.colliders = make([]spatial.Tri_Mesh, total_meshes)
    }
    current_mesh := 0
    for mesh, i in data.meshes {
        model := &scene.models[i]
        model.primitives = make([]Primitive, len(mesh.primitives))
        for primitive, j in mesh.primitives {
            p := &model.primitives[j]

            material_index := cgltf.material_index(data, primitive.material)
            p.material = material_index
            p.adjust = scene.materials[material_index].adjust

            mesh, collider := load_mesh(primitive, make_tri_mesh)
            scene.meshes[current_mesh] = mesh
            if make_tri_mesh {
                scene.colliders[current_mesh] = collider
            }
            p.mesh = uint(current_mesh)
            current_mesh += 1
        }
    }

    //load scene
    scene.nodes = make([]Node, len(data.nodes))
    for &node, i in scene.nodes {
        src := data.nodes[i]

        if src.children != nil && len(src.children) > 0 {
            node.children = make([]uint, len(src.children))
            for child, c in src.children {
                node.children[c] = cgltf.node_index(data, child)
            }
        }

        if src.has_matrix {
            //copy matrix in as-is
            mat := transmute(matrix[4,4]f32)(src.matrix_)
            node.node = transform.insert_node_matrix(mat, tt=tree)
            node.original_trans = mat
        } else {
            //load TRS directly
            trs := transform.ORIGIN_TRS
            if src.has_translation {
                trs.translation = src.translation
            }
            if src.has_rotation {
                rot := transmute(quaternion128)(src.rotation) //both are xyzw
                trs.rotation = rot
            }
            if src.has_scale {
                trs.scale = src.scale
            }
            node.node = transform.insert_node(trs, tt=tree)
            node.original_trans = transform.TRS_Smoothed{trs, trs, tree.clk.current_tick}
        }
        node.type = .Node //by default
        if src.mesh != nil {
            index := cgltf.mesh_index(data, src.mesh)
            node.type = .Model
            node.data = index
            if src.skin != nil {
                node.animated = true
                node.skin = cgltf.skin_index(data, src.skin)
            }
        }
        if src.camera != nil {
            index := cgltf.camera_index(data, src.camera)
            node.type = .Camera
            node.data = index
        }
        if src.light != nil {
            index := cgltf.light_index(data, src.light)
            node.type = .Light
            node.data = index
        }
    }
    //link parents in second pass since they require the nodes to exist already
    for node, i in data.nodes {
        if node.parent != nil {
            p := cgltf.node_index(data, node.parent)
            scene.nodes[i].has_parent = true
            scene.nodes[i].parent_node = p //otherwise 0
            transform.link_node(scene.nodes[p], scene.nodes[i])
        }
    }
    scene.layouts = make([]Layout, len(data.scenes))
    for layout, i in data.scenes {
        scene.layouts[i].roots = make([]uint, len(layout.nodes))
        for node, j in layout.nodes {
            scene.layouts[i].roots[j] = cgltf.node_index(data, node)
        }
    }
    scene.active_layout = cgltf.scene_index(data, data.scene)

    init_root(&scene)

    //now that we have nodes loaded, load animation data
    scene.animations = make([]Animation, len(data.animations))
    for animation, i in data.animations {
        scene.animations[i] = load_animation(data, &scene, animation)
    }
    scene.skeletons = make([]Skeleton, len(data.skins))
    for skin, i in data.skins {
        scene.skeletons[i] = load_skeleton(data, &scene, skin)
    }
    
    cgltf.free(data)
    return
}

@(private)
calculate_skeleton :: proc(scene: Scene, node: Node) -> []matrix[4,4]f32 {
    if !node.animated do return nil
    //look up the actual skeleton, and multiply with inv_bind
    //animation *should* be fully calculated at this point
    skeleton := &scene.skeletons[node.skin]
    bones := make([dynamic]matrix[4,4]f32, context.temp_allocator)
    for &bone in skeleton.bones {
        inv_trans := linalg.inverse(transform.world(node))
        bone_trans := transform.world(scene.nodes[bone.node])
        append(&bones, inv_trans * bone_trans * bone.inv_bind)
    }
    return bones[:]
}

@(private)
draw_model :: proc(scene: Scene, model: Model, trans: transform.Transform, bones: []matrix[4,4]f32 = nil, layers: Layer_Mask = All_Layers) {
    for primitive in model.primitives {
        mesh := scene.meshes[primitive.mesh]
        material := scene.materials[primitive.material]
        adjust := primitive.adjust
        flags := material.flags
        draw_mesh(mesh, material, trans, adjust, nil, flags, bones, layers)
    }
}


@(private)
draw_node :: proc(scene: Scene, node: Node, layers: Layer_Mask) {
    //draw self
    switch node.type {
    case .Node:
    case .Model:
        bones := calculate_skeleton(scene, node)
        draw_model(scene, scene.models[node.data], node, bones, layers)
    case .Camera:
        //...
    case .Light:
        //...
    }
    //draw children (will trigger subsequent draws)
    for child in node.children {
        draw_node(scene, scene.nodes[child], layers)
    }
}
draw_scene :: proc(scene: Scene, layers: Layer_Mask = All_Layers) {
    for i in scene.layouts[scene.active_layout].roots {
        draw_node(scene, scene.nodes[i], layers)
    }
}

link_scene_to_node :: proc(scene: ^Scene, parent: transform.Node) {
    transform.link_node(parent, scene.root)
}

link_scene_to_transform :: proc(scene: ^Scene, parent: ^transform.Transform) {
    parent_node := transform.promote(parent, scene.root.tree)
    transform.link_node(parent_node, scene.root)
}

link_scene_transform :: proc{link_scene_to_node, link_scene_to_transform}

delete_scene :: proc(scene: Scene) {
    if !scene.copied {
        for mesh in scene.meshes {
            delete_mesh(mesh)
        }
        delete(scene.meshes)
        for material in scene.materials {
            //delete textures if not the defaults
            if material.base.base_color_tex.image != white_tex.image do delete_texture(material.base.base_color_tex)
            if material.base.normal_tex.image != normal_tex.image do delete_texture(material.base.normal_tex)
            if material.base.pbr_tex.image != pbr_tex.image do delete_texture(material.base.pbr_tex)
            if material.base.emissive_tex.image != white_tex.image do delete_texture(material.base.emissive_tex)
            delete_material(material.base)
        }
        delete(scene.materials)
        for tri_mesh in scene.colliders {
            spatial.delete_tri_mesh(tri_mesh)
        }
        delete(scene.colliders)
        for skeleton in scene.skeletons {
            delete_skeleton(skeleton)
        }
        delete(scene.skeletons)
        for animation in scene.animations {
            delete_animation(animation)
        }
        delete(scene.animations)
    }

    for model in scene.models {
        delete(model.primitives)
    }
    delete(scene.models)
    /*for camera in scene.cameras {
        delete_camera(camera)
    }
    delete(scene.cameras)*/
    // TODO: lights

    for layout in scene.layouts {
        delete(layout.roots)
    }
    delete(scene.layouts)

    for node in scene.nodes {
        transform.remove_node(node)
        if node.children != nil {
            delete(node.children)
        }
    }
    delete(scene.nodes)
}
