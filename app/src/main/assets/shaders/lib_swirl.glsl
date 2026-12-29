// The chord swirl's two balls (core/viz/styles/swirl): the one pieces are born on, dense in places, and the slowly
// changing one the swirl goes round. Noise that knows its own slope, repeating after 256 of its cells.
uniform vec4 uSource;       // the birth ball: its middle, its radius
uniform vec4 uPatches;      // its density: how fine, empty below, full above, and
uniform vec3 uPatchAt;      // where in the noise this seed looks
uniform vec4 uShell;        // the changing ball: radius, bumps, their detail, how far they have changed
uint swirlBits(uint x) {
    x ^= x >> 16;
    x *= 0x7feb352du;
    x ^= x >> 15;
    x *= 0x846ca68bu;
    return x ^ (x >> 16);
}
// The slope, and the value in w, about -1..1.
vec4 swirlNoise(vec3 p) {
    ivec3 cell = ivec3(floor(p));
    vec3 f = fract(p);
    vec3 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
    vec3 du = 30.0 * f * f * (f * (f - 2.0) + 1.0);
    vec4 sum = vec4(0.0);
    for (int i = 0; i < 8; i++) {
        ivec3 c = ivec3(i & 1, (i >> 1) & 1, i >> 2);
        uvec3 k = uvec3((cell + c) & 255);
        uint h = swirlBits(k.x | (k.y << 8) | (k.z << 16));
        vec3 g = vec3(uvec3(h, h >> 8, h >> 16) & 255u) / 127.5 - 1.0;
        vec3 on = vec3(c);
        vec3 w = mix(1.0 - u, u, on);
        vec3 dw = du * (2.0 * on - 1.0) * w.yzx * w.zxy;
        float d = dot(g, f - on);
        float all = w.x * w.y * w.z;
        sum += vec4(all * g + dw * d, all * d);
    }
    return sum * 1.5;
}
// How dense the birth ball's skin is that way, 0..1.
float swirlDensity(vec3 dir) {
    return smoothstep(uPatches.y, uPatches.z, swirlNoise(dir * uPatches.x + uPatchAt).w);
}
// The changing ball's skin that way: the way out of it, and how far off it lies in w.
vec4 swirlShell(vec3 dir) {
    vec4 n = swirlNoise(dir * uShell.z + vec3(17.3, uShell.w, 5.1));
    float r = uShell.x * (1.0 + uShell.y * n.w);
    vec3 slope = (n.xyz - dir * dot(n.xyz, dir)) * (uShell.x * uShell.y * uShell.z);
    return vec4(normalize(dir - slope / max(r, 0.01)), r);
}
