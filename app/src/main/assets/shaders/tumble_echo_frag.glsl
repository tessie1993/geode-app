#version 300 es
// The light the crystals leave behind them: the last picture, faded, drawn outward from the dish, wrung as the
// marble is and a little on in colour, under what is bright now. The brighter of the two stands, so it never adds up.
precision highp float;
precision highp sampler2D;
in vec2 vUv;
uniform sampler2D uLast;
uniform sampler2D uTex;
uniform vec2 uCentre;
uniform float uAspect;
uniform vec4 uMove;             // this frame's turn (cosine, sine), its shrinking, its bending
uniform vec4 uFade;             // what is kept, the hue's turn (cosine, sine), the least taken away
uniform float uFlow;
out vec4 fragColor;
void main() {
    vec2 at = (vUv - uCentre) * vec2(uAspect, 1.0);
    at += uMove.w * sin(at.yx * 7.0 + vec2(0.0, 1.6) + uFlow * vec2(0.7, -0.6));
    at = vec2(uMove.x * at.x - uMove.y * at.y, uMove.y * at.x + uMove.x * at.y) * uMove.z;
    vec2 from = at / vec2(uAspect, 1.0) + uCentre;
    vec2 in01 = step(abs(from - 0.5), vec2(0.5));
    // Spread a little each frame, so the steps of a fast crystal melt into one ribbon.
    vec2 wide = 0.8 / vec2(textureSize(uLast, 0));
    vec3 last = 0.25 * (texture(uLast, from + wide).rgb + texture(uLast, from - wide).rgb +
                        texture(uLast, from + vec2(wide.x, -wide.y)).rgb + texture(uLast, from + vec2(-wide.x, wide.y)).rgb);
    last *= in01.x * in01.y;
    const vec3 grey = vec3(0.57735);
    last = last * uFade.y + cross(grey, last) * uFade.z + grey * dot(grey, last) * (1.0 - uFade.y);
    last = max(last * uFade.x - uFade.w, 0.0);
    vec4 body = texture(uTex, vUv);
    float high = max(body.r, max(body.g, body.b));
    fragColor = vec4(max(last, body.rgb * smoothstep(0.30, 0.95, high)), 1.0);
}
