#version 440
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 color;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float phase;
    float variant;
    float aspect;
} ub;

// Slow periodic movement. One full-screen pass, no noise textures or feedback.
void main() {
    vec2 uv = qt_TexCoord0;
    vec2 p = (uv - 0.5) * vec2(min(ub.aspect, 2.0), min(1.0 / ub.aspect, 2.0));
    float t = ub.phase;
    vec3 c = vec3(0.018, 0.027, 0.060);
    if (ub.variant < 1.5) {
        float ridge = p.y + 0.19*sin(p.x*3.4 + t) + 0.09*sin(5.1*p.x - t);
        float light = 0.55 + 0.45*cos(p.x*3.0 - 2.0*t);
        c += vec3(0.025,0.32,0.28)*exp(-abs(ridge)*6.0)*light;
        c += vec3(0.16,0.11,0.33)*exp(-abs(ridge - 0.23)*4.0)*(1.0-light*0.55);
    } else if (ub.variant < 2.5) {
        vec2 a = p - vec2(0.50*cos(t),0.26*sin(2.0*t));
        vec2 b = p + vec2(0.36*cos(t),0.32*sin(t));
        c += vec3(0.44,0.17,0.095)*exp(-4.8*dot(a,a));
        c += vec3(0.25,0.095,0.32)*exp(-5.0*dot(b,b));
    } else {
        float wave = p.y + 0.18*sin(3.6*p.x - t) + 0.06*sin(6.0*p.y + 2.0*t);
        float edge = smoothstep(0.80,1.0,cos(50.0*wave + 3.0*t));
        c += vec3(0.085,0.21,0.32)*(1.0 + 0.32*edge)*exp(-abs(wave)*3.8);
    }
    color = vec4(c, 1.0) * ub.qt_Opacity;
}
