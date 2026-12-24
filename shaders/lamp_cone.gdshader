shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// Конус света в воздухе под фонарём (lamp_pools.gd). Форма высотой 1, верх у плафона.
uniform float strength = 0.0;
varying float high; // 0 у земли, 1 у плафона
void vertex() {
	high = VERTEX.y + 0.5;
}
void fragment() {
	float edge = pow(abs(dot(normalize(NORMAL), VIEW)), 1.8); // к краю конуса тает
	float close = smoothstep(1.0, 6.0, -VERTEX.z); // не слепит, когда камера внутри
	ALBEDO = vec3(1.0, 0.76, 0.42) * edge * (0.08 + 0.92 * high * high) * close * strength;
}
