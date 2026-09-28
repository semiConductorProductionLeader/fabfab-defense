shader_type canvas_item;
// 적 스프라이트 바깥 1텍셀 테두리 (구현사항 228 §4). 투명 칸 중 위아래좌우 이웃이 불투명하면 테두리 색.
// 이웃이 지금 프레임 칸 밖이면 (시트의 옆 프레임) 읽지 않는다.
// 맞은 번쩍임 (구현사항 234 §4): modulate 빨강이 1을 넘는 만큼(0~1)을 흰색 섞기로 읽어 흰 실루엣이 된다.

uniform vec4 rim_color : source_color = vec4(1.0, 0.96, 0.86, 0.9);
// 시트 한 프레임 크기 (텍셀)
uniform float frame_px = 48.0;

varying vec4 tint;

void vertex() {
	tint = COLOR;
}

// 이웃 텍셀이 지금 프레임 칸 안이면 1
float inside(vec2 t, vec2 cell) {
	return step(cell.x, t.x) * step(cell.y, t.y) * step(t.x, cell.x + frame_px - 1.0) * step(t.y, cell.y + frame_px - 1.0);
}

void fragment() {
	vec2 px = TEXTURE_PIXEL_SIZE;
	vec2 texel = floor(UV / px);
	vec2 cell = floor(texel / frame_px) * frame_px;
	vec4 tex = texture(TEXTURE, UV);
	float flash = clamp(tint.r - 1.0, 0.0, 1.0);
	if (tex.a >= 0.5 && flash > 0.0) {
		COLOR = vec4(mix(tex.rgb * min(tint.rgb, vec3(1.0)), vec3(1.0), flash), tex.a * min(tint.a, 1.0));
	}
	if (tex.a < 0.5) {
		vec2 r = texel + vec2(1.0, 0.0);
		vec2 l = texel - vec2(1.0, 0.0);
		vec2 d = texel + vec2(0.0, 1.0);
		vec2 u = texel - vec2(0.0, 1.0);
		float a = texture(TEXTURE, (r + 0.5) * px).a * inside(r, cell);
		a = max(a, texture(TEXTURE, (l + 0.5) * px).a * inside(l, cell));
		a = max(a, texture(TEXTURE, (d + 0.5) * px).a * inside(d, cell));
		a = max(a, texture(TEXTURE, (u + 0.5) * px).a * inside(u, cell));
		if (a > 0.5) {
			COLOR = vec4(rim_color.rgb, rim_color.a * tint.a);
		}
	}
}
