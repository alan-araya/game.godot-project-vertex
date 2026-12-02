"""Inspeciona um modelo de árvore (glTF/GLB) sem alterar nada: objetos, materiais,
texturas, triângulos, caixa envolvente e peças soltas (ilhas de malha) por material.

    blender --background --factory-startup --python tools/blender/inspect_tree.py -- <modelo.gltf>
"""
import sys

import bmesh
import bpy


def islands(obj, material_index):
    """Ilhas de faces conectadas de um material: (número de faces, centro, tamanho)."""
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bm.faces.ensure_lookup_table()
    seen = set()
    out = []
    for face in bm.faces:
        if face.material_index != material_index or face.index in seen:
            continue
        stack = [face]
        seen.add(face.index)
        verts = set()
        count = 0
        while stack:
            f = stack.pop()
            count += 1
            for v in f.verts:
                verts.add(v.index)
            for e in f.edges:
                for g in e.link_faces:
                    if g.index not in seen and g.material_index == material_index:
                        seen.add(g.index)
                        stack.append(g)
        xs = [bm.verts[i].co for i in verts] if False else None
        out.append((count, len(verts)))
    bm.free()
    return out


def main():
    path = sys.argv[sys.argv.index("--") + 1]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=path)

    print("== OBJETOS ==")
    for obj in bpy.data.objects:
        print("  %-40s tipo=%s pai=%s escala=%s" % (
            obj.name, obj.type, obj.parent.name if obj.parent else "-",
            tuple(round(s, 3) for s in obj.scale)))

    print("== ARMADURAS / ANIMAÇÕES ==")
    print("  armaduras:", [a.name for a in bpy.data.armatures], "ações:", [a.name for a in bpy.data.actions])

    total = 0
    for obj in bpy.data.objects:
        if obj.type != "MESH":
            continue
        mesh = obj.data
        mesh.calc_loop_triangles()
        tris = len(mesh.loop_triangles)
        total += tris
        world = [obj.matrix_world @ v.co for v in mesh.vertices]
        lo = [min(p[i] for p in world) for i in range(3)]
        hi = [max(p[i] for p in world) for i in range(3)]
        print("== MALHA %s: %d vértices, %d triângulos ==" % (obj.name, len(mesh.vertices), tris))
        print("  caixa (mundo do Blender, Z para cima): min %s max %s" % (
            tuple(round(v, 2) for v in lo), tuple(round(v, 2) for v in hi)))
        print("  uv:", [u.name for u in mesh.uv_layers], "cores:", [c.name for c in mesh.color_attributes])
        for index, slot in enumerate(obj.material_slots):
            mat = slot.material
            faces = sum(1 for p in mesh.polygons if p.material_index == index)
            parts = islands(obj, index)
            sizes = sorted((p[0] for p in parts), reverse=True)
            print("  material %d %-28s faces=%d ilhas=%d maiores=%s" % (
                index, mat.name if mat else "-", faces, len(parts), sizes[:8]))
            if mat and mat.use_nodes:
                print("    blend=%s" % mat.blend_method)
                for node in mat.node_tree.nodes:
                    if node.type == "TEX_IMAGE" and node.image:
                        img = node.image
                        print("    textura %-36s %dx%d %s" % (img.name, img.size[0], img.size[1], img.filepath))
    print("== TOTAL: %d triângulos ==" % total)


main()
