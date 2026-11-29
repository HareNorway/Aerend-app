// Sporing · the globe (Live Tracking step plan Step 22, MSA §11, v1.1 §8.8): the design's own WebGL scene
// (`gmKlodeInit` / `gmKlodeTegn` in «Ærend Kunde Bergen»), ported as is — stars, the mint atmosphere, the fjord
// ocean with the coast's glow, muted-mint land with grain, ice, drifting clouds, the northern lights at 69° N in the
// evening, the rain cloud over Bergen in rain, and the soft shadow under Ægil.
// Only the dialect changed (Impeller rules learned in Design (9)): uniforms one per line, no uniform arrays (the
// rotation is three vec3 rows), FlutterFragCoord (top-left, so p is the design pixel), fragColor, texture(), loops
// indexed by their own counter only.
#version 460 core
#include <flutter/runtime_effect.glsl>
precision highp float;

uniform vec2 uRes;
uniform float uDpr;
uniform float uT;
uniform vec2 uC;
uniform vec2 uA;
uniform float uR;
uniform float uNord;
uniform float uRegn;
uniform float uNatt;
uniform vec3 uM0;
uniform vec3 uM1;
uniform vec3 uM2;
uniform vec3 uB;
uniform sampler2D uL;
out vec4 fragColor;

float hs(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float hs3(vec3 p) { return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453); }
float vn(vec3 p) {
  vec3 i = floor(p);
  vec3 f = fract(p);
  f = f * f * (3.0 - 2.0 * f);
  return mix(mix(mix(hs3(i), hs3(i + vec3(1.0, 0.0, 0.0)), f.x), mix(hs3(i + vec3(0.0, 1.0, 0.0)), hs3(i + vec3(1.0, 1.0, 0.0)), f.x), f.y),
             mix(mix(hs3(i + vec3(0.0, 0.0, 1.0)), hs3(i + vec3(1.0, 0.0, 1.0)), f.x), mix(hs3(i + vec3(0.0, 1.0, 1.0)), hs3(i + vec3(1.0, 1.0, 1.0)), f.x), f.y), f.z);
}
float fbm(vec3 p) {
  float s = 0.0;
  float a = 0.5;
  for (int i = 0; i < 4; i++) {
    s += a * vn(p);
    p = p * 2.03 + 7.1;
    a *= 0.5;
  }
  return s;
}

void main() {
  vec2 p = FlutterFragCoord().xy / uDpr;
  vec2 d = (p - uC) / uR;
  float r = length(d);
  vec3 col = mix(vec3(0.018, 0.082, 0.104), vec3(0.027, 0.125, 0.153), p.y / uRes.y);
  vec2 sc = floor(p / 9.0);
  float h = hs(sc);
  if (h > 0.9) {
    vec2 so = (vec2(hs(sc + 3.1), hs(sc + 7.7)) * 0.7 + 0.15) * 9.0;
    float sd = length(p - (sc * 9.0 + so));
    float tw = 0.65 + 0.35 * sin(uT * (0.8 + h * 2.0) + h * 80.0);
    col += vec3(0.86, 0.95, 0.96) * smoothstep(0.55 + (h - 0.9) * 8.0, 0.0, sd) * tw * (0.4 + (h - 0.9) * 6.0);
  }
  col += vec3(0.42, 0.90, 0.80) * 0.32 * exp(-max(r - 1.0, 0.0) * uR / 6.5) * step(1.0, r);
  if (r < 1.0) {
    vec3 n = vec3(d.x, -d.y, sqrt(1.0 - r * r));
    // g = n · M (the design's `n * uM` with M passed column by column).
    vec3 g = n.x * uM0 + n.y * uM1 + n.z * uM2;
    float lat = asin(clamp(g.y, -1.0, 1.0));
    float lon = atan(g.x, g.z);
    vec4 t = texture(uL, vec2(lon / 6.2831853 + 0.5, 0.5 - lat / 3.14159265));
    float land = smoothstep(0.35, 0.65, t.r);
    float kyst = t.g * (1.0 - land);
    float nz = fbm(g * 5.0);
    vec3 hav = mix(vec3(0.070, 0.225, 0.268), vec3(0.118, 0.310, 0.361), 0.4 + 0.6 * n.z);
    hav = mix(hav, vec3(0.165, 0.430, 0.470), kyst * 0.85);
    vec3 jord = mix(vec3(0.300, 0.590, 0.520), vec3(0.480, 0.770, 0.660), nz);
    jord = mix(jord, vec3(0.870, 0.925, 0.905), smoothstep(1.13, 1.30, abs(lat) + (nz - 0.5) * 0.14) * 0.85);
    vec3 c = mix(hav, jord, land);
    c = mix(c, vec3(0.86, 0.92, 0.91), smoothstep(1.38, 1.47, abs(lat) + (nz - 0.5) * 0.06) * (1.0 - land) * 0.75);
    vec3 L = normalize(vec3(-0.42, 0.50, 0.76));
    float dif = clamp(dot(n, L), 0.0, 1.0);
    c *= mix(0.50, 1.08, dif) * mix(1.0, 0.86, uNatt);
    c += vec3(0.75, 0.95, 0.90) * pow(clamp(reflect(-L, n).z, 0.0, 1.0), 24.0) * 0.16 * (1.0 - land);
    float sk = fbm(g * 2.4 + vec3(uT * 0.012, 0.0, uT * 0.007));
    sk = smoothstep(0.52, 0.74, sk + (fbm(g * 6.0 - uT * 0.01) - 0.5) * 0.18);
    c = mix(c, vec3(0.93, 0.96, 0.95) * mix(0.62, 1.05, dif), sk * 0.7);
    if (uNord > 0.0) {
      float la = lat * 57.29578;
      float lo = lon * 57.29578;
      float inn = smoothstep(64.0, 34.0, abs(lo - 16.0));
      float baand = exp(-pow((la - 69.0 - 2.2 * sin(lo * 0.09 + uT * 0.15)) / 3.0, 2.0)) * inn;
      float gard = 0.5 + 0.5 * sin(lo * 0.55 + uT * 0.7 + 5.0 * vn(vec3(lo * 0.12, uT * 0.2, 1.0)));
      c += (vec3(0.36, 0.88, 0.72) * baand * (0.55 + 0.45 * gard) * 0.62 + vec3(0.30, 0.78, 0.80) * exp(-pow((la - 69.0) / 8.0, 2.0)) * inn * 0.2) * uNord;
    }
    vec2 q = (p - uA) / vec2(32.0, 7.0);
    c *= 1.0 - 0.34 * exp(-dot(q, q));
    c = mix(c, vec3(0.55, 0.93, 0.84), pow(1.0 - n.z, 3.0) * 0.62);
    col = mix(col, c, smoothstep(1.0, 1.0 - 1.6 / uR, r));
  }
  if (uRegn > 0.0 && uB.z > 0.12) {
    vec2 e = p - (uC + uR * vec2(uB.x, -uB.y) + vec2(0.0, -9.0));
    float sd = min(min(length(e - vec2(-4.2, 1.0)) - 3.3, length(e - vec2(0.2, -1.2)) - 4.4), length(e - vec2(4.4, 1.2)) - 3.1);
    sd = min(sd, max(abs(e.x) - 5.0, abs(e.y - 2.4) - 1.9));
    float sx = e.x + (e.y - 4.0) * 0.25;
    float dr = smoothstep(0.75, 0.25, abs(mod(sx + 5.5, 3.0) - 1.5)) * step(abs(sx), 5.5) * step(4.6, e.y) * step(e.y, 11.5);
    dr *= step(0.45, fract(e.y / 4.0 - uT * 2.2 + floor((sx + 5.5) / 3.0) * 0.37));
    col = mix(col, vec3(0.70, 0.86, 0.92), dr * 0.85 * uRegn);
    col = mix(col, mix(vec3(0.62, 0.70, 0.74), vec3(0.90, 0.94, 0.95), smoothstep(3.0, -3.5, e.y)), smoothstep(0.6, -0.6, sd) * uRegn);
  }
  fragColor = vec4(col, 1.0);
}
