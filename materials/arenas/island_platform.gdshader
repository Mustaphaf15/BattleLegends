// Plateformes de l'île suspendue (issue #11) : dessus net et clair, flancs sombres
// avec une lisière de mousse claire, dessous très sombre. Une seule BoxMesh, aucune
// géométrie ajoutée : la collision et l'encombrement à l'écran restent identiques.
shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_disabled;

uniform vec4 top_color : source_color;
uniform vec4 lip_color : source_color;
uniform vec4 side_color : source_color;
uniform vec4 bottom_color : source_color;
// Part de la hauteur du flanc couverte par la lisière claire.
uniform float lip = 0.3;
uniform float top_glow = 0.05;

varying float side_t;
varying float face_up;

void vertex() {
    // Sur une boîte, les sommets sont en haut (1) ou en bas (0) : interpolé sur le flanc.
    side_t = step(0.0, VERTEX.y);
    face_up = NORMAL.y;
}

void fragment() {
    vec3 c;
    if (face_up > 0.5) {
        c = top_color.rgb;
        EMISSION = top_color.rgb * top_glow;
    } else if (face_up < -0.5) {
        c = bottom_color.rgb;
    } else {
        float edge = smoothstep(1.0 - lip, 1.0 - lip * 0.35, side_t);
        c = mix(side_color.rgb, lip_color.rgb, edge);
        EMISSION = lip_color.rgb * edge * 0.12;
    }
    ALBEDO = c;
    ROUGHNESS = 1.0;
}
