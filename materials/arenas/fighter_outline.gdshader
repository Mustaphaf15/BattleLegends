// Liseré sombre des combattants (issue #11), posé par l'arène en material_overlay :
// les faces arrière d'une copie légèrement gonflée dépassent du contour.
// Les maillages des personnages ne sont pas modifiés.
shader_type spatial;
render_mode unshaded, cull_front, shadows_disabled;

uniform vec4 color : source_color;
uniform float width = 0.035;

void vertex() {
    // Boîtes et prismes centrés : gonfler selon le signe garde les arêtes jointives.
    VERTEX += sign(VERTEX) * width;
}

void fragment() {
    ALBEDO = color.rgb;
}
