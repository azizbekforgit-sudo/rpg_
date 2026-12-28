shader_type spatial;
// Мягкое тёмное пятно на земле под машиной или человеком (scripts/world/spots.gd).
// INSTANCE_CUSTOM: x = доля ровной середины (0 круг, больше: прямоугольник), y = сила
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled, fog_disabled, cull_disabled;
const float PULL = 0.12; // м к камере: бордюр и неровности земли пятно не прячут
varying flat vec2 look;
void vertex() {
	look = INSTANCE_CUSTOM.xy;
	vec4 at = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	at.xyz *= 1.0 - min(0.5, PULL / max(length(at.xyz), 0.01));
	POSITION = PROJECTION_MATRIX * at;
}
void fragment() {
	vec2 p = max(abs(UV * 2.0 - 1.0) - look.x, vec2(0.0)) / (1.0 - look.x);
	float d = clamp(1.0 - length(p), 0.0, 1.0);
	ALBEDO = vec3(0.01, 0.012, 0.025);
	ALPHA = d * d * (3.0 - 2.0 * d) * look.y;
}
