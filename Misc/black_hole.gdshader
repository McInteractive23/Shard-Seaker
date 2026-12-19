shader_type spatial;

render_mode unshaded;
render_mode depth_draw_never, cull_disabled, fog_disabled;

// ═══════════════════════════════════════════════════════════════
// BLACK HOLE SHADER - Lensing that also sees transparent objects
// ═══════════════════════════════════════════════════════════════
// scene_texture is fed by black_hole_viewport.gd (a SubViewport that renders
// the world WITHOUT the black hole, transparent objects included).
// depth_texture is still the main screen depth (opaque only) and is only
// used to detect opaque objects standing in front of the hole.
//
// PORTAL: the black circle can show something instead of plain black - a picture, a 360 image,
// or the view from another camera (portal_mode and the portal_* settings below).
//
// INNER CIRCLE: inner_circle_size only sizes the middle of the effect. It does NOT change the
// outer lens (that is lensing_strength / lens_softening / max_deflection):
//   - inside the inner circle you either see straight through or the lens view (inner_circle_look)
//   - the black circle is a fraction of it (black_core_ratio)
//   - the rim glow hugs the black circle
// Rays that the lens bends to point away from the screen have no image to show (the shader
// only knows what the camera sees), so hide_mirrored_view fades those to the normal scene.

// ─── Textures ──────────────────────────────────────────────────
uniform sampler2D scene_texture : repeat_disable, filter_linear;
// A ViewportTexture holds display-encoded (sRGB) colors. Decode them so they match the main view.
// If the lensed area looks too dark, turn this off.
uniform bool decode_srgb = true;
uniform sampler2D depth_texture : hint_depth_texture, repeat_disable, filter_nearest;

// ─── Inner Circle (master size) ────────────────────────────────
// Radius of the inner circle as a fraction of the sphere's radius. Only affects the middle:
// the outer lens stays exactly the same.
uniform float inner_circle_size : hint_range(0.0, 0.95) = 0.5;
// What you see inside the inner circle.
uniform int inner_circle_look : hint_enum("Clear (see through)", "Lensed (mirrored view)") = 0;
// How soft the edge of the clear inner circle is (fraction of the inner circle size).
uniform float inner_circle_feather : hint_range(0.0, 1.0) = 0.3;
// Radius of the black circle as a fraction of the inner circle (0 = no black circle).
uniform float black_core_ratio : hint_range(0.0, 1.0) = 0.2;
// How soft the edge of the black circle is, as a fraction of its radius.
// 0 = crisp edge (still smoothed to about one pixel so it doesn't look jagged).
uniform float black_edge_softness : hint_range(0.0, 1.0) = 0.15;
// Dark halo just outside the black circle. Strength 1 = fully black (opaque), 0 = none.
uniform float darkening_strength : hint_range(0.0, 1.0) = 0.8;
// How far the halo reaches, as a fraction of the black circle's radius.
uniform float darkening_width : hint_range(0.0, 2.0) = 0.5;
// Shape of the fade. Below 1 stays dark for longer and then drops off (more solid band),
// above 1 fades out quickly.
uniform float darkening_falloff : hint_range(0.1, 4.0) = 1.0;

// ─── Black Hole Look ───────────────────────────────────────────
uniform vec4 hole_color : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform vec4 rim_color : source_color = vec4(0.3, 0.1, 0.5, 1.0);
uniform float rim_energy : hint_range(0.0, 10.0) = 2.0;
// Thickness of the glow as a fraction of the black circle's radius.
uniform float rim_size : hint_range(0.0, 1.0) = 0.15;

// ─── Portal (what the black circle shows) ──────────────────────
// Black:                   just hole_color
// Image:                   portal_image fitted into the circle (any picture)
// 360 image:               portal_panorama, an equirectangular 360 picture, seen in the direction
//                          you look through the hole (like a skybox)
// Camera view (window):    portal_view, a SubViewport camera, as a window into another place.
//                          Needs the portal camera set up in black_hole_viewport.gd with a Portal Target.
// Camera view (fits):      portal_view fitted into the circle like a small screen
uniform int portal_mode : hint_enum("Black (none)", "Image (fits the circle)", "360 image", "Camera view (window)", "Camera view (fits the circle)") = 0;
uniform sampler2D portal_image : source_color, repeat_disable, filter_linear_mipmap;
uniform sampler2D portal_panorama : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D portal_view : repeat_disable, filter_linear;
// A SubViewport picture holds display-encoded (sRGB) colors; decode them. Turn off if it looks too dark.
uniform bool portal_view_decode_srgb = true;
// Fitted modes: bigger = zoomed in, smaller = you see more around the edges
uniform float portal_zoom : hint_range(0.2, 4.0) = 1.0;
// Fitted modes: slide the picture (in picture widths)
uniform vec2 portal_offset = vec2(0.0);
// Degrees. Fitted modes: spins the picture. 360 image: turns it left/right.
uniform float portal_rotation : hint_range(-180.0, 180.0) = 0.0;
uniform float portal_brightness : hint_range(0.0, 3.0) = 1.0;
// Darkens the portal toward its edge so it blends into the black hole (0 = none)
uniform float portal_edge_darken : hint_range(0.0, 1.0) = 0.5;

// ─── Outer Lens (independent of the inner circle) ──────────────
uniform float lensing_strength : hint_range(0.0, 2.0) = 0.5;
// Softens the extreme pinch near the centre.
uniform float lens_softening : hint_range(0.0, 0.5) = 0.12;
// Most a ray can be bent, in radians. Smoothly saturates instead of spinning many times.
uniform float max_deflection : hint_range(0.5, 6.28) = 3.0;
// Where the lens bends rays to point away from the screen there is nothing to show, and the
// mirrored copy of the screen (and its fine rings) appears. This fades that part to the
// normal scene instead.
uniform bool hide_mirrored_view = true;
// How far from "pointing away" the lens is fully shown (0.1 = hide only the worst part,
// 0.6 = hide more). Higher values hide a wider band around the mirrored area.
uniform float mirror_fade : hint_range(0.05, 0.9) = 0.4;
// A few extra samples where the lens squeezes a lot of the image into a few pixels.
uniform bool lens_antialias = true;

// ─── Screen Size Scaling ───────────────────────────────────────
// Without this the lens bends rays by the same angle at any distance, so when you zoom out the
// warping looks stronger relative to the black hole. With it, the bending scales with how big
// the black hole is on screen (same idea as scaling by object size / camera frustum width).
// 0 = off (strength follows the mesh scale, the old behaviour),
// 1 = strength depends only on the on-screen size (mesh scale and distance no longer matter).
uniform float screen_size_scaling : hint_range(0.0, 1.0) = 1.0;
// How big the black hole is on screen when the lens strength equals the sliders above, measured
// as the sphere's radius over half the screen height. 0.5 = the sphere is half the screen tall.
// Bigger on screen than this = stronger lens, smaller = weaker.
uniform float reference_screen_size : hint_range(0.05, 2.0) = 0.5;

// ─── Depth Handling ────────────────────────────────────────────
uniform float depth_fade : hint_range(0.0, 5.0) = 1.0;

// ─── Camera Inside The Sphere ──────────────────────────────────
// With the camera inside the sphere every ray starts next to the hole and gets
// captured, so the whole screen goes black. This fades the effect out instead.
uniform bool fade_when_camera_inside = true;
uniform float inside_fade_width : hint_range(0.01, 1.0) = 0.2; // fraction of the radius

// ─── Debugging ─────────────────────────────────────────────────
// 1 = show scene_texture straight onto the sphere (no lensing, no rim, no darkening).
//     If the sphere is then invisible (it looks like a clear window), the texture is
//     lined up with the screen. Anything else means the viewport is not matching the camera.
// 2 = the lens only, with the Inner Circle Look and Hide Mirrored View applied (so you can see
//     the Clear / Lensed setting working), but no rim, no darkening and no black circle.
// 3 = the normal look with the inner circle tinted red and the black circle tinted blue, so you
//     can see exactly which area the inner circle sliders control.
// 4 = the raw lens exactly as computed: nothing cleared, nothing hidden.
uniform int debug_view : hint_enum("Off", "Scene texture only", "Lensed scene only", "Inner circle mask", "Raw lens (nothing cleared)") = 0;

// ═══════════════════════════════════════════════════════════════
// FUNCTIONS
// ═══════════════════════════════════════════════════════════════

vec3 srgb_to_linear(vec3 c) {
	return mix(pow((c + vec3(0.055)) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045)));
}

vec3 sample_scene(vec2 uv) {
	vec3 c = textureLod(scene_texture, uv, 0.0).rgb;
	return decode_srgb ? srgb_to_linear(c) : c;
}

// 4 taps spread over the pixel's footprint in the source image
vec3 sample_scene_aa(vec2 uv, vec2 dx, vec2 dy) {
	dx = clamp(dx, vec2(-0.05), vec2(0.05));
	dy = clamp(dy, vec2(-0.05), vec2(0.05));
	vec3 c = sample_scene(uv + dx * -0.375 + dy * -0.125);
	c += sample_scene(uv + dx * 0.125 + dy * -0.375);
	c += sample_scene(uv + dx * 0.375 + dy * 0.125);
	c += sample_scene(uv + dx * -0.125 + dy * 0.375);
	return c * 0.25;
}

// Equirectangular (360 image) coordinates for a direction. Godot looks down -Z.
vec2 equirect_uv(vec3 d) {
	return vec2(atan(d.x, -d.z) / (2.0 * PI) + 0.5, acos(clamp(d.y, -1.0, 1.0)) / PI);
}

vec3 rotate_y(vec3 d, float angle) {
	float c = cos(angle);
	float s = sin(angle);
	return vec3(c * d.x - s * d.z, d.y, s * d.x + c * d.z);
}

vec2 intersect_sphere(vec3 ray_origin, vec3 ray_dir, vec3 sphere_centre, float radius) {
	vec3 offset = ray_origin - sphere_centre;
	float b = 2.0 * dot(offset, ray_dir);
	float c = dot(offset, offset) - radius * radius;
	float discriminant = b * b - 4.0 * c;

	if (discriminant > 0.0) {
		float s = sqrt(discriminant);
		float dst_near = max(0.0, (-b - s) * 0.5);
		float dst_far = (-b + s) * 0.5;
		if (dst_far >= 0.0) {
			return vec2(dst_near, dst_far - dst_near);
		}
	}
	return vec2(10000.0, 0.0);
}

varying vec3 world_position;
varying vec3 object_scale;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	object_scale = vec3(
		length(MODEL_MATRIX[0].xyz),
		length(MODEL_MATRIX[1].xyz),
		length(MODEL_MATRIX[2].xyz)
	);
}

void fragment() {
	// ═══════════════════════════════════════════════════════════
	// DEPTH TESTING - Check if something OPAQUE is in front
	// ═══════════════════════════════════════════════════════════
	float scene_depth_tex = textureLod(depth_texture, SCREEN_UV, 0.0).x;
	vec4 ndc = vec4(SCREEN_UV * 2.0 - 1.0, scene_depth_tex, 1.0);
	vec4 view_pos = INV_PROJECTION_MATRIX * ndc;
	vec3 scene_view = view_pos.xyz / view_pos.w;

	float scene_depth = -scene_view.z;
	float mesh_depth = -VERTEX.z;
	float depth_diff = scene_depth - mesh_depth;

	bool occluded = depth_diff < -0.01;
	float depth_fade_factor = smoothstep(-depth_fade, 0.0, depth_diff);

	// ═══════════════════════════════════════════════════════════
	// RAY SETUP
	// ═══════════════════════════════════════════════════════════
	vec3 ray_origin = CAMERA_POSITION_WORLD;
	vec3 ray_dir = normalize(world_position - ray_origin);

	vec3 bh_centre = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float sphere_radius = 0.5 * min(min(object_scale.x, object_scale.y), object_scale.z);

	vec2 sphere_hit = intersect_sphere(ray_origin, ray_dir, bh_centre, sphere_radius);
	bool has_sphere = sphere_hit.x < 1000.0;

	// Inner circle sizes (fractions of the sphere radius)
	float inner_r = inner_circle_size;
	float hz = inner_r * black_core_ratio; // black circle radius

	// ═══════════════════════════════════════════════════════════
	// GRAVITATIONAL LENSING
	// ═══════════════════════════════════════════════════════════
	vec3 current_ray_dir = ray_dir;
	float black_hole_mask = 0.0;
	float captured_amt = 0.0;
	float ray_bend = 0.0;
	float b_n = 1.0; // closest approach to the centre as a fraction of the sphere radius

	if (has_sphere && !occluded) {
		// Closest approach of the ray's whole line to the centre. t_closest is how far along
		// the ray that point is; it is negative when it lies BEHIND the camera, which can only
		// happen when the camera is inside the sphere.
		vec3 to_centre = bh_centre - ray_origin;
		float t_closest = dot(to_centre, ray_dir);
		vec3 offset_to_centre = bh_centre - (ray_origin + ray_dir * t_closest);
		float b_line = length(offset_to_centre);

		// Closest approach of the part of the ray in FRONT of the camera. If the closest point
		// is behind the camera, the nearest the ray ever gets is where it starts. Without this,
		// rays looking away from the hole counted as passing straight through its centre, which
		// blacked out the side of the screen opposite the hole when the camera was inside.
		float b_fwd = (t_closest >= 0.0) ? b_line : length(to_centre);
		b_n = b_fwd / sphere_radius; // 0 = straight through the centre, 1 = grazing the edge

		// Bend angle from the outer lens settings only (the inner circle plays no part here).
		// The pull is summed along the part of the path that is inside the sphere, measured from
		// the closest-approach point (u0 = where the ray starts to count, u1 = where it leaves).
		// For a camera outside the sphere this is the full chord and gives the same result as
		// before; for a camera inside it only counts the path in front of the camera.
		float u0 = sphere_hit.x - t_closest;
		float u1 = sphere_hit.x + sphere_hit.y - t_closest;
		float g0 = u0 / max(sqrt(b_line * b_line + u0 * u0), 0.0001);
		float g1 = u1 / max(sqrt(b_line * b_line + u1 * u1), 0.0001);
		float b_line_n = b_line / sphere_radius;
		float soft_b = sqrt(b_line_n * b_line_n + lens_softening * lens_softening);
		float alpha_raw = lensing_strength * (g1 - g0) / soft_b;

		// How big the black hole is on screen (sphere radius / half the screen height)
		float tan_half_fov = 1.0 / max(abs(PROJECTION_MATRIX[1][1]), 0.0001);
		float centre_dist = max(distance(CAMERA_POSITION_WORLD, bh_centre), 0.0001);
		float screen_size = sphere_radius / (centre_dist * tan_half_fov);
		float size_scale = clamp(screen_size / reference_screen_size, 0.0, 2.0);

		// Strength factor: with scaling off it follows the mesh scale (the old behaviour);
		// with scaling on it follows only the on-screen size, so mesh scale and distance
		// no longer change how strong the lens looks.
		alpha_raw *= mix(sphere_radius, size_scale, screen_size_scaling);
		float alpha = max_deflection * tanh(alpha_raw / max_deflection);

		vec3 pull = offset_to_centre / max(b_line, 0.0001);
		current_ray_dir = normalize(ray_dir * cos(alpha) + pull * sin(alpha));

		ray_bend = 1.0 - dot(ray_dir, current_ray_dir);
	}

	// ═══════════════════════════════════════════════════════════
	// BLACK CIRCLE AND DARK HALO (sized from the black circle's radius, hz)
	// ═══════════════════════════════════════════════════════════
	float lens_active = (has_sphere && !occluded) ? 1.0 : 0.0;
	// About one pixel's worth of b_n, so even a crisp edge is anti-aliased
	float b_px = clamp(fwidth(b_n), 0.0005, 0.02);
	float hz_soft = max(hz * black_edge_softness, b_px);
	captured_amt = (1.0 - smoothstep(hz - hz_soft, hz, b_n)) * lens_active;

	float halo = clamp(1.0 - (b_n - hz) / max(hz * darkening_width, 0.0001), 0.0, 1.0);
	black_hole_mask = pow(halo, darkening_falloff) * lens_active;

	// ═══════════════════════════════════════════════════════════
	// SCREEN-SPACE LENSING
	// ═══════════════════════════════════════════════════════════
	vec2 lensed_uv = SCREEN_UV;
	float facing = 1.0; // 1 = bent ray points into the screen, 0 = sideways, <0 = away from it
	if (has_sphere) {
		// Rays bent to point behind the camera have no image data: mirror them to the front
		// instead of snapping back to the unbent view.
		vec3 view_dir = (VIEW_MATRIX * vec4(current_ray_dir, 0.0)).xyz;
		facing = -view_dir.z;
		view_dir.z = -abs(view_dir.z);
		vec4 clip = PROJECTION_MATRIX * vec4(view_dir * 100.0, 1.0);
		lensed_uv = clip.xy / max(clip.w, 0.0001) * 0.5 + 0.5;
		lensed_uv = clamp(lensed_uv, vec2(-8.0), vec2(9.0));
	}

	float bend_blend = smoothstep(0.0, 0.15, ray_bend);
	lensed_uv = mix(SCREEN_UV, lensed_uv, bend_blend * float(has_sphere));

	// Off-screen lookups bounce back into the image instead of smearing the edge pixels
	lensed_uv = 1.0 - abs(1.0 - mod(lensed_uv, vec2(2.0)));

	vec2 uv_dx = dFdx(lensed_uv);
	vec2 uv_dy = dFdy(lensed_uv);
	vec3 lensed_sample = lens_antialias ? sample_scene_aa(lensed_uv, uv_dx, uv_dy) : sample_scene(lensed_uv);
	vec3 plain_sample = sample_scene(SCREEN_UV);

	// 1 inside the inner circle, 0 outside (soft edge)
	float inner_edge1 = max(inner_r, 0.001);
	float inner_edge0 = min(inner_r * (1.0 - inner_circle_feather), inner_edge1 - 0.0005);
	float inside_inner = 1.0 - smoothstep(inner_edge0, inner_edge1, b_n);

	// Outside the inner circle: hide the mirrored copy of the screen (only where the ray is
	// actually bent a lot)
	float outer_lens_amount = 1.0;
	if (hide_mirrored_view) {
		float renderable = smoothstep(0.0, mirror_fade, facing);
		outer_lens_amount = mix(1.0, renderable, bend_blend);
	}

	// How much of the lens to show: 1 = all of it, 0 = just the normal scene
	float lens_amount;
	if (inner_circle_look == 0) {
		// Clear: inside the inner circle you look straight through to the normal scene
		lens_amount = outer_lens_amount * (1.0 - inside_inner);
	} else {
		// Lensed: inside the inner circle you get the lens exactly as computed, nothing hidden
		lens_amount = mix(outer_lens_amount, 1.0, inside_inner);
	}

	vec3 raw_lens_sample = lensed_sample; // the lens exactly as computed (for debug view 2)
	lensed_sample = mix(plain_sample, lensed_sample, lens_amount);

	// ═══════════════════════════════════════════════════════════
	// PORTAL (what the black circle shows)
	// ═══════════════════════════════════════════════════════════
	vec3 portal_color = hole_color.rgb;
	if (portal_mode != 0) {
		// The picture sits on a flat disc through the hole's centre that faces the camera, so it
		// stays flat and undistorted however close you are. circle_pos = where this pixel is on
		// that disc, as -1..1 across it (x right, y up), with the black circle's edge at 1.
		vec3 to_c = bh_centre - ray_origin;
		float cam_dist = max(length(to_c), 0.0001);
		vec3 disc_fwd = to_c / cam_dist;
		float facing_dot = max(dot(ray_dir, disc_fwd), 0.0001);
		vec3 on_disc = ray_origin + ray_dir * (cam_dist / facing_dot) - bh_centre;
		vec3 disc_right = normalize(INV_VIEW_MATRIX[0].xyz - disc_fwd * dot(INV_VIEW_MATRIX[0].xyz, disc_fwd));
		vec3 disc_up = cross(disc_right, disc_fwd);
		// The black circle's edge is the ray that just touches radius hz*R; where that ray crosses
		// the disc is slightly further out than hz*R, so scale by that instead
		float edge_sin = clamp(hz * sphere_radius / cam_dist, 0.0, 0.99);
		float disc_radius = max(hz * sphere_radius / sqrt(1.0 - edge_sin * edge_sin), 0.0001);
		vec2 circle_pos = vec2(dot(on_disc, disc_right), dot(on_disc, disc_up)) / disc_radius;

		// Picture coordinates for the fitted modes
		float rot = radians(portal_rotation);
		vec2 q = vec2(cos(rot) * circle_pos.x - sin(rot) * circle_pos.y, sin(rot) * circle_pos.x + cos(rot) * circle_pos.y);
		vec2 fit_uv = vec2(0.5) + vec2(q.x, -q.y) * 0.5 / max(portal_zoom, 0.01) + portal_offset;

		if (portal_mode == 1) {
			portal_color = texture(portal_image, fit_uv).rgb;
		} else if (portal_mode == 2) {
			// Seen in the direction you look; mip level worked out so the wrap-around seam is clean
			vec3 pd = rotate_y(ray_dir, radians(portal_rotation));
			vec2 p_uv = equirect_uv(pd);
			vec2 g_x = equirect_uv(normalize(pd + dFdx(pd))) - p_uv;
			vec2 g_y = equirect_uv(normalize(pd + dFdy(pd))) - p_uv;
			g_x.x = fract(g_x.x + 0.5) - 0.5;
			g_y.x = fract(g_y.x + 0.5) - 0.5;
			portal_color = textureGrad(portal_panorama, p_uv, g_x, g_y).rgb;
		} else {
			vec2 view_uv = (portal_mode == 3) ? SCREEN_UV : fit_uv;
			vec3 v = textureLod(portal_view, view_uv, 0.0).rgb;
			portal_color = portal_view_decode_srgb ? srgb_to_linear(v) : v;
		}

		portal_color *= portal_brightness;
		float edge_r = clamp(b_n / max(hz, 0.0001), 0.0, 1.0);
		portal_color *= 1.0 - portal_edge_darken * smoothstep(0.6, 1.0, edge_r);
	}

	// ═══════════════════════════════════════════════════════════
	// COLOR COMPOSITION
	// ═══════════════════════════════════════════════════════════
	vec3 final_color;
	float final_alpha;

	if (occluded) {
		// Opaque object in front - let the main scene show through
		final_color = plain_sample;
		final_alpha = 0.0;
	} else {
		// Darken near the black circle
		vec3 lit = lensed_sample * (1.0 - black_hole_mask * darkening_strength);

		// Rim glow hugging the black circle
		float rim_dist = max((b_n - hz) / max(hz, 0.0001), 0.0);
		float rim = exp(-rim_dist / max(rim_size, 0.0001) * 5.0);
		lit += rim_color.rgb * rim * rim_energy;

		// Smooth transition at edges where opaque geometry cuts in
		lit = mix(plain_sample, lit, depth_fade_factor);

		// Inside the black circle: pure black, or the portal
		final_color = mix(lit, portal_color, captured_amt);
		final_alpha = depth_fade_factor;
	}

	// Camera inside (or just reaching) the sphere: fade out so the scene stays visible
	if (fade_when_camera_inside) {
		float cam_dist = distance(CAMERA_POSITION_WORLD, bh_centre);
		final_alpha *= smoothstep(sphere_radius * (1.0 - inside_fade_width), sphere_radius, cam_dist);
	}

	// Debug overrides (see debug_view above)
	if (debug_view == 1) {
		final_color = plain_sample;
		final_alpha = 1.0;
	} else if (debug_view == 3) {
		final_color = mix(lensed_sample, vec3(1.0, 0.0, 0.0), 0.35 * inside_inner);
		final_color = mix(final_color, vec3(0.0, 0.0, 1.0), 0.6 * captured_amt);
		final_alpha = 1.0;
	} else if (debug_view == 2) {
		final_color = lensed_sample;
		final_alpha = 1.0;
	} else if (debug_view == 4) {
		final_color = raw_lens_sample;
		final_alpha = 1.0;
	}

	ALBEDO = final_color;
	ALPHA = final_alpha;
}
