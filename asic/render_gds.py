# Renders a GDS to PNG with KLayout's layout view, using the SKY130 layer colours.
# Usage: klayout -zz -rd gds=<in.gds> -rd png=<out.png> -rd lyp=<sky130A.lyp> -r asic/render_gds.py
import pya

lv = pya.LayoutView()
lv.set_config("background-color", "#ffffff")
lv.set_config("grid-visible", "false")
lv.set_config("text-visible", "false")
lv.load_layout(gds, 0)
lv.load_layer_props(lyp)
lv.max_hier()
lv.zoom_fit()
lv.save_image(png, 1400, 1400)
print("wrote", png)
