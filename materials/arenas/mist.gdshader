// Brume (couche 3) et voile de lisibilité, issue #11. Transparence simple, sans texture.
// mode 0 : bande horizontale ondulante (pic à peak_y) ; mode 1 : voile radial doux.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, blend_mix;

uniform vec4 color : source_color;
uniform int mode = 0;
uniform float peak_y = 0.5;
uniform float waves = 3.0;
uniform float speed = 0.015;

void fragment() {
    float a;
    if (mode == 0) {
        float d = UV.y < peak_y ? (peak_y - UV.y) / max(peak_y, 0.001) : (UV.y - peak_y) / max(1.0 - peak_y, 0.001);
        a = 1.0 - smoothstep(0.0, 1.0, d);
        a *= 0.78 + 0.22 * sin((UV.x * waves + TIME * speed) * 6.2832 + UV.y * 4.0);
        a *= smoothstep(0.0, 0.1, UV.x) * (1.0 - smoothstep(0.9, 1.0, UV.x));
    } else {
        a = 1.0 - smoothstep(0.15, 1.0, length((UV - vec2(0.5)) * 2.0));
    }
    ALBEDO = color.rgb;
    ALPHA = color.a * a;
}
