#version 300 es
// One step of the setup, drawn to be looked at: a ball by its density or the changing ball, or an arrow for each cell
// of the grid.
precision highp float;
precision highp int;
precision highp sampler2D;
//#include lib_swirl
//#include lib_swirl_grid
uniform vec3 uEye;
uniform mat3 uBasis;
uniform mat4 uClip;
uniform int uWhat;          // 0 the birth ball, 1 the changing ball, 2 the arrows
out vec3 vTone;
const int ROWS = 48;
const int COLS = 96;
void main() {
    vec3 p;
    if (uWhat == 2) {
        int n = int(uGrid.x);
        int c = gl_VertexID / 2;
        ivec3 cell = ivec3(c % n, (c / n) % n, c / (n * n));
        p = ((vec3(cell) + 0.5) / uGrid.x * 2.0 - 1.0) * uGrid.z;
        vec3 flow = swirlAt(p);
        float much = length(flow);
        // A slice through the middle.
        if (much < 0.04 || cell.z != n / 2) { gl_Position = vec4(2.0, 2.0, 2.0, 1.0); vTone = vec3(0.0); return; }
        bool tip = (gl_VertexID & 1) == 1;
        p += flow * (tip ? 3.6 : 0.0) * uGrid.z / uGrid.x;
        vTone = mix(vec3(0.15, 0.35, 0.9), vec3(1.0, 0.75, 0.3), much) * (tip ? 1.0 : 0.25);
    } else {
        int q = gl_VertexID / 6;
        int c = gl_VertexID % 6;
        vec2 g = vec2(float(q % COLS) + (c == 1 || c == 2 || c == 4 ? 1.0 : 0.0), float(q / COLS) + (c == 2 || c == 4 || c == 5 ? 1.0 : 0.0));
        float turn = g.x / float(COLS) * 6.2831853, down = g.y / float(ROWS) * 3.1415927;
        vec3 dir = vec3(sin(down) * cos(turn), cos(down), sin(down) * sin(turn));
        if (uWhat == 0) {
            p = uSource.xyz + dir * uSource.w * 0.985;
            vTone = mix(vec3(0.03, 0.035, 0.05), vec3(0.9), swirlDensity(dir)) * (0.45 + 0.55 * max(-dir.z, 0.0));
        } else {
            vec4 shell = swirlShell(dir);
            p = dir * shell.w;
            vTone = vec3(0.16, 0.18, 0.22) * (0.25 + 1.2 * max(dot(shell.xyz, normalize(vec3(-0.5, 0.7, -0.6))), 0.0));
        }
    }
    gl_Position = uClip * vec4((p - uEye) * uBasis, 1.0);
}
