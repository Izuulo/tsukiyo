// sand.frag — a skewed wallpaper slice that crumbles into sand (SandyView.qml).
//
// The effect quad is bigger than the slice (room below and to the sides for the
// grains to fall into). The slice is a "/" parallelogram: its top edge starts
// `skew` px in from the left, its bottom edge ends `skew` px short of the right.
//
// progress 0 = the slice whole, 1 = all of it gone to sand. Run backwards
// (1 -> 0) the same grains fly up and assemble the slice.
//
// The slice is cut into square grain cells. Each cell breaks off at its own
// moment (a sweep from one side plus hashed noise), then falls with a little
// wind, shrinking and fading. Drawing is a gather: for a pixel we walk back up
// the path a grain would have taken (fall is vertical + wind * fall, plus a
// sway of at most one cell) and ask each candidate cell whether its grain is
// here now.
#version 440

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

// qt_Matrix + qt_Opacity first, then floats only, then the vec4s
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float progress;   // 0 whole .. 1 all sand, gone
    float cell;       // grain cell size, px
    float qw;         // effect quad, px
    float qh;
    float sx;         // slice rect inside the quad, px (width includes the skew)
    float sy;
    float sw;
    float sh;
    float skew;       // px
    float fall;       // px a grain falls by the time it has faded
    float wind;       // sideways px per px of fall (signed)
    float dir;        // which side breaks first: -1 left, +1 right, 0 all over
    float ready;      // 1 once the image has loaded (else the base colour)
    float seed;
    vec4 crop;        // texture uv = crop.xy + slice uv * crop.zw (cover crop)
    vec4 base;        // backing colour while the image loads (premultiplied)
};
layout(binding = 1) uniform sampler2D source;

const int MAXSTEP = 64;   // the caller keeps fall / cell under this

float hash(vec2 p) {
    p = fract(p * vec2(123.34, 456.21) + seed * 0.137);
    p += dot(p, p + 45.32);
    return fract(p.x * p.y);
}

// coverage of the parallelogram at slice-local px l (1 px anti-aliasing)
float inside(vec2 l) {
    float left = skew * (1.0 - l.y / max(1.0, sh));
    float right = left + sw - skew;
    float a = clamp(l.x - left + 0.5, 0.0, 1.0) * clamp(right - l.x + 0.5, 0.0, 1.0);
    return a * clamp(l.y + 0.5, 0.0, 1.0) * clamp(sh - l.y + 0.5, 0.0, 1.0);
}

vec4 colourAt(vec2 l) {
    vec2 uv = crop.xy + (l / vec2(sw, sh)) * crop.zw;
    return mix(base, texture(source, uv), ready);
}

// 0 not broken off yet .. 1 faded away
float lifeOf(vec2 c, float h) {
    float cx = (c.x + 0.5) * cell / max(1.0, sw);
    float sweep = dir > 0.0 ? 1.0 - cx : (dir < 0.0 ? cx : 0.5);
    float start = sweep * 0.5 + h * 0.2;          // <= 0.7
    return clamp((progress - start) / 0.3, 0.0, 1.0);
}

void main() {
    vec2 p = qt_TexCoord0 * vec2(qw, qh);
    vec2 l = p - vec2(sx, sy);                     // slice-local px

    // the slice itself, where its cell hasn't broken off yet
    vec2 own = floor(l / cell);
    vec4 col = vec4(0.0);
    if (l.y >= -1.0 && l.y <= sh + 1.0 && l.x >= -1.0 && l.x <= sw + 1.0) {
        float t = lifeOf(own, hash(own));
        if (t <= 0.0)
            col = colourAt(l) * inside(l);
    }

    // grains that are here now
    if (progress > 0.0 && col.a < 0.999) {
        // floats only: GLSL 1.20 has no integer min(), and strict drivers (NVIDIA)
        // refuse the int/float casts the cross-compiler would add for it
        float steps = min(float(MAXSTEP), ceil(fall / cell) + 1.0);
        for (int k = 0; k <= MAXSTEP; ++k) {
            if (float(k) > steps) break;
            float cy = own.y - float(k);
            if (cy < 0.0) break;
            if (cy * cell > sh) continue;
            float bx = own.x - floor(wind * float(k) + 0.5);
            for (int j = -1; j <= 1; ++j) {
                vec2 c = vec2(bx + float(j), cy);
                if (c.x < 0.0 || c.x * cell > sw) continue;
                vec2 centre = (c + 0.5) * cell;
                if (inside(centre) < 0.5) continue;
                float h = hash(c);
                float t = lifeOf(c, h);
                if (t <= 0.0 || t >= 1.0) continue;
                float h2 = hash(c + 17.0);
                float dy = fall * (0.55 + 0.9 * h2) * pow(t, 1.4) / 1.45;
                float sway = sin(t * 6.2831 * (0.5 + h) + h2 * 6.2831) * cell * 0.45 * t;
                vec2 pos = centre + vec2(wind * dy + sway, dy);
                float r = cell * (0.55 - 0.25 * t);
                float d = length(l - pos);
                if (d < r) {
                    float a = (1.0 - smoothstep(0.62, 1.0, t)) * clamp(r - d, 0.0, 1.0);
                    vec4 g = colourAt(centre);
                    g.rgb *= 1.0 + 0.25 * (1.0 - t);    // freshly broken grains catch the light
                    col = col + g * a * (1.0 - col.a);
                    if (col.a >= 0.999) break;
                }
            }
            if (col.a >= 0.999) break;
        }
    }

    fragColor = col * qt_Opacity;
}
