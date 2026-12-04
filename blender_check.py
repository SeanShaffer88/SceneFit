"""Independent geometry check. Run with Blender --background --factory-startup --disable-autoexec."""
import bpy
import json
from mathutils import Vector
from pathlib import Path

root = Path(__file__).resolve().parent
results = []
for path, expected in [
    (root/'fixtures/unit-cube.glb', [1,1,1]),
    (root/'fixtures/huge-cube.glb', [100,100,100]),
    (root.parent/'GodotAssets/3D/Architecture and props/kenney-factory-kit/Models/GLB format/box-small.glb', [.5,.55,.595]),
]:
    bpy.ops.object.select_all(action='SELECT')
    bpy.ops.object.delete(use_global=False)
    bpy.ops.import_scene.gltf(filepath=str(path))
    points = [obj.matrix_world @ Vector(corner) for obj in bpy.context.scene.objects if obj.type == 'MESH' for corner in obj.bound_box]
    sizes = sorted(round(max(p[i] for p in points)-min(p[i] for p in points),6) for i in range(3))
    assert all(abs(a-b)<.00001 for a,b in zip(sizes,sorted(expected))), (path,sizes)
    results.append({'path': str(path), 'sorted_dimensions': sizes, 'matches_godot': True})
destination = root/'verification/blender.json'
destination.parent.mkdir(exist_ok=True)
destination.write_text(json.dumps({'ok':True,'blender':bpy.app.version_string,'checks':results,
    'note':'Sorted dimensions account for Blender Z-up versus Godot Y-up. No source files saved.'},indent=2)+'\n',encoding='utf-8')
print('SCENEFIT_BLENDER_OK')
