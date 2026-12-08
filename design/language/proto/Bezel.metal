#include <SwiftUI/SwiftUI_Metal.h>
#include <metal_stdlib>
using namespace metal;

// The ruler's bezel, computed: a polished round wire bent into a capsule around a sunken floor.
// Per pixel: distance to the capsule gives the position across the wire, which gives the normal of a
// round tube; the tube reflects a small studio (a softbox overhead, a dark horizon, a grey floor) and a
// point light. `tilt` (the phone's gravity x, y) moves the softbox and the light, so the highlight
// slides round the wire as the phone moves. One pass over one small view.

static float softbox(float3 r, float2 tilt) {
    // r: reflection direction. y < 0 is up on screen.
    float up = -r.y + tilt.y * 0.9;
    float side = r.x - tilt.x * 0.9;
    float box = smoothstep(0.25, 0.55, up) * (1.0 - smoothstep(0.80, 0.98, up));
    box *= 1.0 - 0.35 * smoothstep(0.2, 0.9, abs(side));
    float horizon = 1.0 - smoothstep(0.0, 0.22, abs(up + 0.02));
    float ground = smoothstep(0.1, 0.8, -up) * 0.30;
    return 0.16 + box * 0.95 + ground - horizon * 0.12;
}

[[ stitchable ]] half4 wireBezel(float2 pos, half4 color, float2 size, float wire, float2 tilt) {
    float r = size.y * 0.5;
    float2 p = pos - size * 0.5;
    float hx = size.x * 0.5 - r;
    float2 q = float2(max(abs(p.x) - hx, 0.0), p.y);
    float len = max(length(q), 0.0001);
    float d = len - r;                       // 0 on the outer edge, negative inside
    float2 g = float2(sign(p.x) * q.x, q.y) / len;   // outward direction in the plane

    float a = wire * 0.5;
    float t = (d + a) / a;                   // -1 inner edge of the wire, +1 outer edge
    float outer = 1.0 - smoothstep(-0.6, 0.4, d);            // coverage of the whole shape
    float onWire = smoothstep(-wire - 0.5, -wire + 0.5, d);  // 1 on the wire, 0 on the floor

    // Floor: deep matte black, a soft shadow under the wire from the top and the ends.
    float depth = -d - wire;                                  // distance in from the wire
    float shade = smoothstep(0.0, r * 0.75, depth);
    float topness = clamp(0.5 - p.y / size.y, 0.0, 1.0);      // 1 at the top
    float fl = mix(0.012, 0.085, shade * (1.0 - 0.75 * topness));
    float3 floorCol = float3(fl, fl, fl * 1.02);

    // Wire: a round tube.
    float tt = clamp(t, -1.0, 1.0);
    float nz = sqrt(max(1.0 - tt * tt, 0.0));
    float3 n = normalize(float3(g * tt, nz));
    float3 v = float3(0.0, 0.0, 1.0);
    float3 refl = reflect(-v, n);
    float env = softbox(refl, tilt);
    float3 l = normalize(float3(-0.35 + tilt.x * 1.2, -0.75 + tilt.y * 1.2, 0.65));
    float3 h = normalize(l + v);
    float spec = pow(max(dot(n, h), 0.0), 90.0) * 1.3;
    float lum = env * (0.55 + 0.45 * nz) + spec;
    float3 steel = float3(0.93, 0.94, 0.96) * lum;
    // The groove the wire sits in: a dark line either side.
    steel *= smoothstep(1.0, 0.72, abs(tt)) * 0.9 + 0.1;

    float3 c = mix(floorCol, steel, onWire);
    return half4(half3(c * outer), half(outer));
}
