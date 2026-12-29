// A piece of clear glass that lies on the page. Its middle is flat, its edge is round and bends the
// light, so what is behind it seems to flow around the edge.
#include <flutter/runtime_effect.glsl>

precision highp float;

// The first two are set by the engine: the size of the picture behind the glass, and that picture.
uniform vec2 u_size;
uniform vec4 u_rect;        // middle and half of the size, in pixels of the picture
uniform float u_radius;
uniform float u_bevel;      // how wide the round edge is
uniform float u_bend;       // how far the edge moves what is behind it
uniform float u_dispersion; // how much the colours come apart there
uniform float u_zoom;       // of the flat part
uniform float u_pixel;      // one point of the design in pixels
uniform float u_blur;       // how far what is behind it is spread
uniform vec4 u_tint;
uniform vec4 u_look;        // light on the rim, shade at the edge, colour strength, light inside
uniform sampler2D u_behind;

out vec4 frag_color;

float distanceToEdge(vec2 p, vec2 b, float r) {
  vec2 q = abs(p) - b + r;
  return min(max(q.x, q.y), 0.0) + length(max(q, 0.0)) - r;
}

vec4 behind(vec2 position) {
  // Flutter's documentation says to turn y over for OpenGL. The renderer does that by itself now.
  return texture(u_behind, clamp(position, vec2(0.5), u_size - 0.5) / u_size);
}

// The points of a sunflower: even, but never in lines, so that letters do not double.
const int kPoints = 48;
const float kGoldenAngle = 2.39996323;

vec4 softly(vec2 position, vec2 split) {
  if (u_blur < 0.3) {
    vec4 middle = behind(position);
    if (dot(split, split) < 0.06) return middle;
    return vec4(behind(position + split).r, middle.g, behind(position - split).b, middle.a);
  }
  bool splits = dot(split, split) > 0.25;
  vec4 sum = vec4(0.0);
  float all = 0.0;
  for (int i = 0; i < kPoints; i++) {
    float along = (float(i) + 0.5) / float(kPoints);
    float angle = float(i) * kGoldenAngle;
    vec2 at = position + vec2(cos(angle), sin(angle)) * sqrt(along) * 2.1 * u_blur;
    float weight = exp(-2.2 * along);
    vec4 middle = behind(at);
    if (splits) {
      middle.r = behind(at + split).r;
      middle.b = behind(at - split).b;
    }
    sum += middle * weight;
    all += weight;
  }
  return sum / all;
}

void main() {
  vec2 position = FlutterFragCoord().xy;
  vec2 p = position - u_rect.xy;
  float d = distanceToEdge(p, u_rect.zw, u_radius);

  // Which way is out.
  vec2 q = abs(p) - u_rect.zw + u_radius;
  vec2 way = min(q.x, q.y) > 0.0
      ? normalize(q)
      : (q.x > q.y ? vec2(1.0, 0.0) : vec2(0.0, 1.0));
  vec2 outward = way * vec2(p.x < 0.0 ? -1.0 : 1.0, p.y < 0.0 ? -1.0 : 1.0);

  float t = clamp(-d / u_bevel, 0.0, 1.0);
  float edge = 1.0 - t;
  // The surface of a drop: steep at the edge, flat soon after.
  float bend = u_bend * (1.0 - sqrt(max(0.0, 1.0 - edge * edge * edge)));

  vec2 at = u_rect.xy + p / u_zoom;
  vec4 seen = softly(at - outward * bend, outward * bend * u_dispersion);
  vec3 color = seen.rgb;
  float solid = seen.a; // Nothing is behind it while a whole page fades in.

  float grey = dot(color, vec3(0.2126, 0.7152, 0.0722));
  color = max(vec3(0.0), mix(vec3(grey), color, u_look.z));
  color = mix(color, u_tint.rgb, u_tint.a);
  solid = mix(solid, 1.0, u_tint.a);

  // The light comes from the upper left, and leaves at the lower right.
  float facing = dot(outward, vec2(-0.5145, -0.8575));
  float lit = 0.24 + 0.76 * (facing > 0.0 ? facing * facing : 0.72 * facing * facing);
  float depth = max(0.0, -d) / u_pixel;
  color *= 1.0 - u_look.y * edge * edge * (1.0 - 0.45 * lit);
  color += solid * u_look.w * lit * exp(-depth * 0.32);
  float rim = clamp((1.0 - smoothstep(0.55, 1.65, depth)) * lit * u_look.x, 0.0, 1.0);
  color = mix(color, vec3(1.0), rim);
  solid = mix(solid, 1.0, rim);

  frag_color = vec4(clamp(color, 0.0, solid), solid);
}
