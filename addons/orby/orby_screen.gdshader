shader_type spatial;
// ORBY's live picture on a flat piece with round corners.
render_mode unshaded, cull_back, shadows_disabled, fog_disabled;
uniform sampler2D view : source_color, filter_linear, repeat_disable;
uniform vec2 size = vec2(1.0);
uniform float corner = 0.0;
uniform float awake = 0.0; // 0: nothing to show yet

void fragment() {
	vec2 p = abs((UV - 0.5) * size) - size * 0.5 + corner;
	float d = length(max(p, 0.0)) + min(max(p.x, p.y), 0.0) - corner;
	ALBEDO = texture(view, UV).rgb * awake;
	ALPHA = clamp(0.5 - d / max(fwidth(d), 0.00001), 0.0, 1.0);
}
