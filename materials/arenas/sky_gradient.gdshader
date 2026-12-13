// Ciel peint en dégradé (couche 1), issue #11. Quad aligné sur la caméra : la
// coordonnée verticale vient du sommet local (unités de vue), indépendante du format.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec4 top_color : source_color;
uniform vec4 mid_color : source_color;
uniform vec4 horizon_color : source_color;
uniform vec4 void_color : source_color;
uniform vec4 sun_color : source_color;
uniform vec2 sun_position = vec2(9.0, 3.2);
uniform float sun_radius = 7.5;
// Hauteur visible (Camera3D.size) et ligne d'horizon (fraction d'écran, 0 = haut).
uniform float view_height = 14.5;
uniform float horizon = 0.6;

varying vec2 view_pos;

void vertex() {
    view_pos = VERTEX.xy;
}

void fragment() {
    float fy = clamp(0.5 - view_pos.y / view_height, 0.0, 1.0);
    vec3 color;
    if (fy < horizon) {
        float t = fy / horizon;
        color = mix(top_color.rgb, mid_color.rgb, smoothstep(0.0, 0.75, t));
        color = mix(color, horizon_color.rgb, smoothstep(0.55, 1.0, t));
    } else {
        float t = (fy - horizon) / max(1.0 - horizon, 0.001);
        color = mix(horizon_color.rgb, void_color.rgb, smoothstep(0.0, 0.6, t));
    }
    // Bandes de nuages très douces, peintes (aucune texture).
    float band = sin(view_pos.y * 1.7 + sin(view_pos.x * 0.21) * 1.3);
    color += vec3(0.035) * band * (1.0 - abs(fy - horizon) * 1.6);
    // Lueur d'aube.
    float sun = 1.0 - smoothstep(0.0, sun_radius, distance(view_pos, sun_position));
    color += sun_color.rgb * sun * sun * 0.55;
    ALBEDO = color;
}
