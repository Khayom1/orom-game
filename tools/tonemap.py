"""Convert actual 8K HDR source if the preview is lower resolution."""
import sys
import bpy
source, output = sys.argv[sys.argv.index('--') + 1:]
scene = bpy.context.scene
scene.render.image_settings.file_format = 'JPEG'
scene.render.image_settings.quality = 94
scene.view_settings.view_transform = 'AgX'
image = bpy.data.images.load(source, check_existing=False)
image.save_render(output, scene=scene)
