"use client";

import { useEffect, useRef } from "react";

// Two-tone ordered-dither scenes drawn by a WebGL fragment shader. Each scene is a small
// procedural picture of one part of Qullaq; the shader snaps it to a pixel grid and thresholds it
// against an 8×8 Bayer matrix, like the pixel-art ear in the app icon. It animates only while on
// screen, and holds one frame for reduced motion or when WebGL is missing.

export const SCENES = {
  notch: 0, // the notch, with sound rings spreading from it
  whisper: 1, // a waveform turning into lines of text as a scan passes
  voices: 2, // two sources, you and them, interfering
  issues: 3, // a grid of issues; the ones a sweep touches light up
  local: 4, // a lit sphere: everything stays inside
  tokens: 5, // bars falling steeply: 650k → 1.2k
  samples: 6, // a sine wave sampled into stems: 16 kHz
} as const;

export type Scene = keyof typeof SCENES;

const VERTEX = `
attribute vec2 a;
void main() { gl_Position = vec4(a, 0.0, 1.0); }
`;

const FRAGMENT = `
precision mediump float;
uniform vec2 u_res;
uniform float u_time;
uniform float u_px;
uniform int u_scene;
uniform vec3 u_fg;
uniform vec3 u_bg;

float bayer2(vec2 a) { a = floor(a); return fract(a.x / 2.0 + a.y * a.y * 0.75); }
float bayer4(vec2 a) { return bayer2(0.5 * a) * 0.25 + bayer2(a); }
float bayer8(vec2 a) { return bayer4(0.5 * a) * 0.25 + bayer2(a); }

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(float x) { float i = floor(x); float f = fract(x); return mix(hash(vec2(i, 0.0)), hash(vec2(i + 1.0, 0.0)), smoothstep(0.0, 1.0, f)); }

float box(vec2 p, vec2 b, float r) { vec2 q = abs(p) - b + r; return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r; }

// p: 0..1 from bottom-left, q: centred and aspect-corrected (x spans the aspect, y spans 1).
float scene(vec2 p, vec2 q, float aspect, float t) {
  if (u_scene == 0) {
    vec2 o = vec2(0.0, 0.5);
    float d = length((q - o) * vec2(0.8, 1.0));
    float rings = 0.5 + 0.5 * sin(d * 34.0 - t * 2.4);
    float v = rings * exp(-d * 1.9) * 0.95 + (1.0 - p.y) * 0.08;
    float pill = box(q - vec2(0.0, 0.47), vec2(0.36, 0.09), 0.09);
    v = mix(v, 0.0, smoothstep(0.012, 0.0, pill));
    v = max(v, smoothstep(0.012, 0.0, abs(pill + 0.004) - 0.006) * 0.9);
    return v;
  }
  if (u_scene == 1) {
    float scan = fract(t * 0.08) * (aspect + 0.6) - 0.3;
    float x = q.x + aspect * 0.5;
    float v = 0.06 + p.y * 0.06;
    if (x < scan) {
      float row = floor((q.y + 0.5) * 9.0);
      float yIn = fract((q.y + 0.5) * 9.0);
      float len = 0.25 + 0.7 * hash(vec2(row, 3.0));
      float line = step(0.38, yIn) * step(yIn, 0.62) * step(x, len * aspect) * step(0.06, x);
      v = max(v, line * (0.55 + 0.3 * hash(vec2(row, 7.0))));
    } else {
      float col = floor(x * 46.0);
      float amp = 0.08 + 0.36 * noise(col * 0.35 + t * 1.6) * (0.4 + 0.6 * noise(col * 0.05 + t * 0.3));
      float bar = step(fract(x * 46.0), 0.55) * step(abs(q.y), amp);
      v = max(v, bar * (0.95 - abs(q.y) * 0.6));
    }
    v += smoothstep(0.05, 0.0, abs(x - scan)) * 0.9;
    return v;
  }
  if (u_scene == 2) {
    vec2 a = vec2(-aspect * 0.28, -0.05);
    vec2 b = vec2(aspect * 0.28, 0.05);
    float wa = sin(length(q - a) * 17.0 - t * 1.8);
    float wb = sin(length(q - b) * 17.0 - t * 1.8 + 1.3);
    float v = 0.5 + 0.3 * (wa + wb) * 0.5 + 0.12 * wa * wb;
    v *= 0.45 + 0.55 * smoothstep(1.2, 0.0, length(q));
    v = max(v, smoothstep(0.05, 0.035, length(q - a)));
    v = max(v, smoothstep(0.05, 0.035, length(q - b)));
    return v;
  }
  if (u_scene == 3) {
    vec2 g = vec2(9.0, 7.0);
    vec2 cell = floor(p * g);
    vec2 f = fract(p * g) - 0.5;
    float card = smoothstep(0.02, 0.0, box(f, vec2(0.36, 0.3), 0.06));
    float sweep = sin((cell.x + cell.y * 0.6) * 0.55 - t * 1.2);
    float base = 0.12 + 0.22 * hash(cell);
    float matched = step(0.86, hash(cell + 11.0));
    float v = card * (base + 0.5 * smoothstep(0.6, 1.0, sweep) + matched * 0.6);
    v += (1.0 - card) * 0.05;
    return v;
  }
  if (u_scene == 4) {
    float r = 0.36;
    float d = length(q);
    if (d > r) return 0.06 + 0.12 * smoothstep(0.75, r, d);
    vec3 n = vec3(q / r, sqrt(1.0 - (d / r) * (d / r)));
    vec3 l = normalize(vec3(cos(t * 0.5), 0.6, 0.9 + 0.4 * sin(t * 0.5)));
    float diff = max(dot(n, l), 0.0);
    float spec = pow(max(dot(reflect(-l, n), vec3(0.0, 0.0, 1.0)), 0.0), 24.0);
    return 0.06 + diff * 0.85 + spec * 0.5;
  }
  if (u_scene == 5) {
    float x = q.x + aspect * 0.5;
    float n = 14.0;
    float i = floor(x / aspect * n);
    float fx = fract(x / aspect * n);
    float h = 0.85 * exp(-i * 0.55 - 0.05 * sin(t + i)) + 0.03;
    float y = q.y + 0.42;
    float bar = step(0.12, fx) * step(fx, 0.82) * step(y, h) * step(0.0, y);
    float top = bar * smoothstep(h - 0.05, h, y);
    float v = bar * (0.45 + 0.25 * fx) + top * 0.4;
    v += step(y, 0.0) * 0.08 + 0.04;
    return v;
  }
  float x = q.x + aspect * 0.5;
  float wave = 0.28 * sin(x * 7.0 - t * 1.1);
  float n = 26.0;
  float fx = fract(x / aspect * n);
  float cx = (floor(x / aspect * n) + 0.5) / n * aspect;
  float sy = 0.28 * sin(cx * 7.0 - t * 1.1);
  float stem = step(abs(fx - 0.5), 0.07) * step(min(0.0, sy), q.y) * step(q.y, max(0.0, sy));
  float head = smoothstep(0.03, 0.02, length(vec2((fx - 0.5) * aspect / n, q.y - sy)));
  float curve = smoothstep(0.03, 0.0, abs(q.y - wave)) * 0.35;
  float axis = smoothstep(0.006, 0.0, abs(q.y)) * 0.4;
  return 0.05 + max(max(stem * 0.8, head), max(curve, axis));
}

void main() {
  vec2 cell = floor(gl_FragCoord.xy / u_px);
  vec2 p = (cell * u_px + 0.5 * u_px) / u_res;
  float aspect = u_res.x / u_res.y;
  vec2 q = (p - 0.5) * vec2(aspect, 1.0);
  float v = clamp(scene(p, q, aspect, u_time), 0.0, 1.0);
  float on = step(bayer8(cell) + 0.001, v);
  gl_FragColor = vec4(mix(u_bg, u_fg, on), 1.0);
}
`;

function rgb(hex: string): [number, number, number] {
  const n = parseInt(hex.replace("#", ""), 16);
  return [((n >> 16) & 255) / 255, ((n >> 8) & 255) / 255, (n & 255) / 255];
}

export function DitherArt({
  scene,
  bg,
  fg = "#f4f2ec",
  cell = 3,
  className,
  label,
}: {
  scene: Scene;
  bg: string;
  fg?: string;
  /** Size of one dither pixel, in CSS pixels. */
  cell?: number;
  className?: string;
  /** Accessible description; the art is decorative when omitted. */
  label?: string;
}) {
  const ref = useRef<HTMLCanvasElement>(null);

  useEffect(() => {
    const canvas = ref.current;
    if (!canvas) return;
    const gl = canvas.getContext("webgl", { antialias: false, premultipliedAlpha: false, preserveDrawingBuffer: false });
    if (!gl) return;

    const compile = (type: number, source: string) => {
      const shader = gl.createShader(type)!;
      gl.shaderSource(shader, source);
      gl.compileShader(shader);
      return shader;
    };
    const program = gl.createProgram()!;
    gl.attachShader(program, compile(gl.VERTEX_SHADER, VERTEX));
    gl.attachShader(program, compile(gl.FRAGMENT_SHADER, FRAGMENT));
    gl.linkProgram(program);
    if (!gl.getProgramParameter(program, gl.LINK_STATUS)) return;
    gl.useProgram(program);

    const buffer = gl.createBuffer();
    gl.bindBuffer(gl.ARRAY_BUFFER, buffer);
    gl.bufferData(gl.ARRAY_BUFFER, new Float32Array([-1, -1, 3, -1, -1, 3]), gl.STATIC_DRAW);
    const attribute = gl.getAttribLocation(program, "a");
    gl.enableVertexAttribArray(attribute);
    gl.vertexAttribPointer(attribute, 2, gl.FLOAT, false, 0, 0);

    const u = (name: string) => gl.getUniformLocation(program, name);
    const uRes = u("u_res");
    const uTime = u("u_time");
    const uPx = u("u_px");
    gl.uniform1i(u("u_scene"), SCENES[scene]);
    gl.uniform3fv(u("u_fg"), rgb(fg));
    gl.uniform3fv(u("u_bg"), rgb(bg));

    const reduced = window.matchMedia("(prefers-reduced-motion: reduce)");
    let visible = false;
    let frame = 0;
    let start = performance.now();
    let elapsed = 6; // a settled-looking first frame

    const resize = () => {
      const dpr = Math.min(window.devicePixelRatio || 1, 2);
      const width = Math.max(1, Math.round(canvas.clientWidth * dpr));
      const height = Math.max(1, Math.round(canvas.clientHeight * dpr));
      if (canvas.width !== width || canvas.height !== height) {
        canvas.width = width;
        canvas.height = height;
      }
      gl.viewport(0, 0, width, height);
      gl.uniform2f(uRes, width, height);
      gl.uniform1f(uPx, Math.max(1, Math.round(cell * dpr)));
    };

    const draw = () => {
      gl.uniform1f(uTime, elapsed);
      gl.drawArrays(gl.TRIANGLES, 0, 3);
    };

    const loop = (now: number) => {
      elapsed = 6 + (now - start) / 1000;
      draw();
      frame = requestAnimationFrame(loop);
    };

    const sync = () => {
      cancelAnimationFrame(frame);
      if (visible && !reduced.matches) {
        start = performance.now() - (elapsed - 6) * 1000;
        frame = requestAnimationFrame(loop);
      } else {
        draw();
      }
    };

    const sizeObserver = new ResizeObserver(() => {
      resize();
      draw();
    });
    sizeObserver.observe(canvas);
    const viewObserver = new IntersectionObserver(([entry]) => {
      visible = entry.isIntersecting;
      sync();
    });
    viewObserver.observe(canvas);
    reduced.addEventListener("change", sync);
    resize();
    draw();

    return () => {
      cancelAnimationFrame(frame);
      sizeObserver.disconnect();
      viewObserver.disconnect();
      reduced.removeEventListener("change", sync);
      gl.getExtension("WEBGL_lose_context")?.loseContext();
    };
  }, [scene, bg, fg, cell]);

  return (
    <canvas
      ref={ref}
      className={className}
      style={{ background: bg, imageRendering: "pixelated" }}
      {...(label ? { role: "img", "aria-label": label } : { "aria-hidden": true })}
    />
  );
}
