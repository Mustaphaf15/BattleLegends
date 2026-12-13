// Rayons de lumière (couche 4) et chutes de lumière dans le vide, issue #11.
// Additif, sans texture ; flow_speed > 0 fait couler des stries vers le bas (UV.y).
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, blend_add;

uniform vec4 color : source_color;
uniform float fade_top = 0.12;
uniform float fade_bottom = 0.55;
uniform float stripes = 0.0;
uniform float flow_speed = 0.0;

void fragment() {
    float across = 1.0 - abs(UV.x - 0.5) * 2.0;
    across *= across;
    float along = smoothstep(0.0, fade_top, UV.y) * (1.0 - smoothstep(fade_bottom, 1.0, UV.y));
    float streak = 1.0;
    if (stripes > 0.0) {
        streak = 0.55 + 0.45 * sin((UV.y * stripes - TIME * flow_speed + UV.x * 1.7) * 6.2832);
    }
    ALBEDO = color.rgb;
    ALPHA = clamp(color.a * across * along * streak, 0.0, 1.0);
}
