#version 300 es
// The swirl on its grid, one layer beside the other. For a cell: the way from it to each of some skin points near it,
// crossed with the way out of the skin there. Where the skin stands level that is nothing; on the side of a bump it runs
// round the bump. The sum fades with the distance from the skin, to nothing at the grid's sides.
precision highp float;
precision highp int;
//#include lib_swirl
uniform vec4 uGrid;         // cells a side, tiles a row, half a side in world units, padding
uniform vec2 uGather;       // how far round the skin points lie, what keeps weak places weak
out vec4 outFlow;
const int NEAR = 9;
void main() {
    ivec2 at = ivec2(gl_FragCoord.xy);
    int n = int(uGrid.x);
    ivec2 tile = at / n;
    ivec3 cell = ivec3(at - tile * n, tile.y * int(uGrid.y) + tile.x);
    outFlow = vec4(0.0);
    if (cell.z >= n) return;
    vec3 p = ((vec3(cell) + 0.5) / uGrid.x * 2.0 - 1.0) * uGrid.z;
    float far = max(length(p), 1.0e-4);
    vec3 dir = p / far;
    vec3 side = normalize(abs(dir.y) < 0.9 ? cross(dir, vec3(0.0, 1.0, 0.0)) : cross(dir, vec3(1.0, 0.0, 0.0)));
    vec3 other = cross(dir, side);
    vec3 sum = vec3(0.0);
    float skin = 0.0;
    for (int i = 0; i < NEAR; i++) {
        float turn = 2.399963 * float(i);
        float off = uGather.x * sqrt(float(i) / float(NEAR - 1));
        vec3 way = normalize(dir + off * (cos(turn) * side + sin(turn) * other));
        vec4 shell = swirlShell(way);
        vec3 to = way * shell.w - p;
        // The skin's own cells look neither in nor out: they take the way they stand in.
        to = to / max(length(to), 1.0e-3);
        to *= sign(shell.w - far) == 0.0 ? 1.0 : sign(shell.w - far);
        sum += cross(to, shell.xyz);
        skin += shell.w;
    }
    skin /= float(NEAR);
    sum /= float(NEAR);
    sum /= length(sum) + uGather.y;
    float left = 1.0 - smoothstep(0.0, uGrid.w, abs(far - skin));
    outFlow = vec4(sum * left, left);
}
