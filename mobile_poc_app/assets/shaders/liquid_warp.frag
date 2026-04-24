#include <flutter/runtime_effect.glsl>

uniform vec2 uSize;
uniform float uTime;

out vec4 fragColor;

void main() {
  vec2 uv = FlutterFragCoord().xy / uSize;

  float waveA = sin((uv.x + (uTime * 0.12)) * 11.0) * 0.020;
  float waveB = cos((uv.y - (uTime * 0.16)) * 14.0) * 0.014;
  float flow = clamp(uv.y + waveA + waveB, 0.0, 1.0);

  vec3 deep = vec3(0.02, 0.09, 0.20);
  vec3 mid = vec3(0.03, 0.34, 0.56);
  vec3 bright = vec3(0.30, 0.77, 0.86);

  vec3 color = mix(deep, mid, smoothstep(0.0, 0.75, flow));
  color = mix(color, bright, smoothstep(0.25, 1.0, 1.0 - abs(flow - 0.35)) * 0.28);

  float vignette = smoothstep(0.95, 0.2, distance(uv, vec2(0.5, 0.5)));
  color *= vignette;

  fragColor = vec4(color, 1.0);
}
