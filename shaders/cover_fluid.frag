#version 460 core
#include <flutter/runtime_effect.glsl>

precision highp float;

uniform vec2 uSize;
uniform vec4 uBend;
uniform vec4 uCurl;
uniform vec4 uCell;
uniform vec4 uQuiet;
uniform vec3 uInk;
uniform vec3 uRim;
uniform vec3 uGlow;
uniform float uGrain;

out vec4 fragColor;

vec2 swell(vec2 p, vec4 phase) {
  vec4 w = sin(vec4(1.93, -1.12, 2.35, -0.71) * p.x
             + vec4(1.27, 2.61, 0.83, 2.24) * p.y
             + phase);
  return vec2(w.x + w.y, w.z + w.w);
}

float speck(vec2 p) {
  vec2 q = fract(p * vec2(0.6271, 0.4153));
  q = fract(q * (q.yx * 83.0 + 31.0));
  return fract((q.x * 59.0 + 7.0) * (q.y * 47.0 + 11.0)) - 0.5;
}

void main() {
  vec2 frag = FlutterFragCoord().xy;
  vec2 p = (frag - 0.5 * uSize) / uSize.y;
  p = vec2(0.80 * p.x + 0.60 * p.y, 0.80 * p.y - 0.60 * p.x);
  p *= vec2(1.45, 2.6);

  vec2 bend = swell(p * 0.62, uBend);
  vec2 q = p + 0.56 * bend;
  vec2 r = q + 0.34 * swell(q.yx * 1.05, uCurl);
  vec2 cell = swell(r * 0.80, uCell);

  float hush = 1.0 - smoothstep(
    0.0,
    0.36 * uSize.y,
    distance(frag, clamp(frag, uQuiet.xy, uQuiet.zw))
  );
  float wall = 1.0 - 0.60 * abs(cell.x);
  float soft = mix(0.20, 0.64, smoothstep(-1.0, 1.0, bend.y));
  float light = smoothstep(0.62 - soft, 0.62 + soft, wall);
  float shade = mix(0.74, 1.0, smoothstep(-1.5, 1.2, bend.x + 0.45 * cell.y));

  vec3 color = mix(uInk, uRim, smoothstep(0.0, 0.6, light));
  color = mix(color, uGlow * shade, smoothstep(0.3, 1.0, light));
  float bright = dot(uGlow, vec3(0.30, 0.59, 0.11));
  color *= mix(1.0, min(0.5, 0.24 / bright), hush);
  color += speck(floor(frag * uGrain)) * (0.018 + 0.034 * light);
  fragColor = vec4(color, 1.0);
}
