#version 300 es
// The crystals over the light they leave behind and the colour field.
precision highp float;
precision highp sampler2D;
in vec2 vUv;
uniform float uHueRange;
uniform float uColorShift;
uniform float uPalBase;
uniform float uPalRange;
//#include lib_palette
//#include lib_dream
//#include lib_body_edge
uniform sampler2D uEcho;
uniform float uEchoOn;
uniform mat3 uBasis;
uniform vec2 uSpread;           // the view's half width and half height at distance 1
out vec4 fragColor;
void main() {
    vec4 body = bodyAt(vUv);
    vec2 at = vUv * 2.0 - 1.0;
    vec3 back = dream(normalize(uBasis * vec3(at * uSpread, 1.0)));
    // Darker to the corners, so the dish holds the eye.
    back *= 1.0 - 0.55 * smoothstep(0.45, 1.45, length(at));
    vec3 echo = uEchoOn * texture(uEcho, vUv).rgb;
    vec3 behind = back * (1.0 - 0.6 * max(echo.r, max(echo.g, echo.b))) + 0.75 * echo;
    vec3 col = behind * (1.0 - body.a) + body.rgb + 0.10 * echo * body.a;
    // What is brighter than the screen can show is pressed together by its brightest channel, so a glint keeps its hue
    // where a cut-off would turn it yellow, cyan or white.
    float peak = max(col.r, max(col.g, col.b));
    col *= peak > 0.7 ? (0.7 + 0.3 * (1.0 - exp((0.7 - peak) / 0.3))) / peak : 1.0;
    col += (bodyDither(gl_FragCoord.xy) + bodyDither(gl_FragCoord.xy + 57.0) - 1.0) / 255.0;
    fragColor = vec4(max(col, 0.0), 1.0);
}
