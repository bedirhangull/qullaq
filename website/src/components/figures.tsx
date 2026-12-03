import type { PipelineStep } from "@/lib/site";

// One small chart per pipeline step, in the style of a lab figure: a framed panel with a value,
// a two-line caption, a faint grid and one shape that draws itself in when the figure appears.

const W = 274;
const H = 104;

const tones = {
  cobalt: { bg: "bg-cobalt", text: "text-white", line: "rgba(255,255,255,0.28)", ink: "#ffffff", accent: "#ffffff", soft: "rgba(255,255,255,0.45)" },
  coal: { bg: "bg-coal", text: "text-white", line: "rgba(255,255,255,0.16)", ink: "#ffffff", accent: "#2b5bff", soft: "rgba(255,255,255,0.55)" },
  mist: { bg: "bg-mist", text: "text-ink", line: "rgba(33,32,28,0.14)", ink: "#21201c", accent: "#2b5bff", soft: "rgba(33,32,28,0.28)" },
} as const;

type Tone = (typeof tones)[keyof typeof tones];

function Grid({ tone }: { tone: Tone }) {
  const columns = [1, 2, 3, 4, 5].map((k) => (W / 6) * k);
  const rows = [1, 2, 3].map((k) => (H / 4) * k);
  const ticks = Array.from({ length: Math.floor(W / 9) }, (_, i) => 4 + i * 9);
  return (
    <g stroke={tone.line} strokeWidth={1} vectorEffect="non-scaling-stroke">
      {columns.map((x) => (
        <line key={`c${x}`} x1={x} x2={x} y1={0} y2={H} vectorEffect="non-scaling-stroke" />
      ))}
      {rows.map((y) => (
        <line key={`r${y}`} x1={0} x2={W} y1={y} y2={y} vectorEffect="non-scaling-stroke" />
      ))}
      {ticks.map((x) => (
        <line key={`t${x}`} x1={x} x2={x} y1={H - 3} y2={H} vectorEffect="non-scaling-stroke" />
      ))}
    </g>
  );
}

// Deterministic "waveform" heights, so server and client render the same bars.
const wave = (count: number, seed: number) =>
  Array.from({ length: count }, (_, i) => {
    const v = Math.abs(Math.sin(i * 1.7 + seed) * 0.6 + Math.sin(i * 0.37 + seed * 2) * 0.4);
    return 0.15 + v * 0.85;
  });

function Chart({ kind, tone }: { kind: PipelineStep["figure"]["kind"]; tone: Tone }) {
  switch (kind) {
    case "detect":
      return (
        <g>
          <line x1={0} x2={W} y1={78} y2={78} stroke={tone.soft} strokeWidth={1} vectorEffect="non-scaling-stroke" />
          <path
            className="fig-draw"
            pathLength={1}
            d={`M0 78 H64 C92 78 98 40 126 40 H${W}`}
            fill="none"
            stroke={tone.accent}
            strokeWidth={1.5}
            vectorEffect="non-scaling-stroke"
          />
          <circle cx={126} cy={40} r={3} fill={tone.accent} />
        </g>
      );
    case "capture": {
      const top = wave(34, 1);
      const bottom = wave(34, 4);
      return (
        <g>
          {top.map((h, i) => (
            <rect key={`a${i}`} className="fig-grow" style={{ animationDelay: `${i * 12}ms` }} x={6 + i * 7.8} y={32 - h * 18} width={3.6} height={h * 36} fill={tone.ink} opacity={0.9} />
          ))}
          {bottom.map((h, i) => (
            <rect key={`b${i}`} className="fig-grow" style={{ animationDelay: `${i * 12 + 80}ms` }} x={6 + i * 7.8} y={78 - h * 16} width={3.6} height={h * 32} fill={tone.accent} />
          ))}
        </g>
      );
    }
    case "transcribe": {
      const bars = wave(14, 2);
      const lines = [104, 86, 112, 64];
      return (
        <g>
          {bars.map((h, i) => (
            <rect key={`w${i}`} className="fig-grow" style={{ animationDelay: `${i * 18}ms` }} x={12 + i * 8} y={52 - h * 30} width={4} height={h * 60} fill={tone.accent} />
          ))}
          <path d="M134 52 h10 m-4 -4 l4 4 l-4 4" fill="none" stroke={tone.soft} strokeWidth={1.25} vectorEffect="non-scaling-stroke" />
          {lines.map((w, i) => (
            <rect key={`l${i}`} className="fig-grow-x" style={{ animationDelay: `${200 + i * 90}ms` }} x={156} y={22 + i * 18} width={w} height={6} fill={tone.ink} opacity={0.32} />
          ))}
        </g>
      );
    }
    case "chunk": {
      const bars = wave(44, 3);
      const silence = (i: number) => (i >= 13 && i <= 15) || (i >= 29 && i <= 31);
      const chunks = [
        [4, 104],
        [128, 230],
        [254, 270],
      ];
      return (
        <g>
          {bars.map((h, i) => (
            <rect
              key={`c${i}`}
              className="fig-grow"
              style={{ animationDelay: `${i * 10}ms` }}
              x={4 + i * 6.1}
              y={46 - (silence(i) ? 0.06 : h) * 30}
              width={2.6}
              height={(silence(i) ? 0.06 : h) * 60}
              fill={tone.ink}
              opacity={0.85}
            />
          ))}
          {chunks.map(([from, to], i) => (
            <rect key={`k${i}`} className="fig-grow-x" style={{ animationDelay: `${300 + i * 120}ms` }} x={from} y={90} width={to - from} height={3} fill={tone.accent} />
          ))}
        </g>
      );
    }
    case "context": {
      const left = [16, 38, 60, 82];
      const right = [34, 70];
      const links: [number, number][] = [
        [0, 0],
        [1, 0],
        [2, 1],
        [3, 1],
        [1, 1],
      ];
      return (
        <g>
          {links.map(([a, b], i) => (
            <path
              key={`p${i}`}
              className="fig-draw"
              style={{ animationDelay: `${i * 90}ms` }}
              pathLength={1}
              d={`M34 ${left[a]} C120 ${left[a]} 150 ${right[b]} 236 ${right[b]}`}
              fill="none"
              stroke={tone.soft}
              strokeWidth={1}
              vectorEffect="non-scaling-stroke"
            />
          ))}
          {left.map((y) => (
            <rect key={`l${y}`} x={18} y={y - 5} width={16} height={10} fill={tone.ink} opacity={0.9} />
          ))}
          {right.map((y) => (
            <rect key={`r${y}`} x={236} y={y - 7} width={22} height={14} fill={tone.accent} stroke={tone.ink} strokeWidth={1} vectorEffect="non-scaling-stroke" />
          ))}
        </g>
      );
    }
    case "writeback":
      return (
        <g>
          <rect x={18} y={44} width={238} height={16} fill={tone.ink} opacity={0.08} />
          <rect className="fig-grow-x" x={18} y={44} width={238} height={16} fill={tone.accent} />
          <path d="M261 52 l3 3 l6 -7" fill="none" stroke={tone.accent} strokeWidth={1.5} vectorEffect="non-scaling-stroke" />
        </g>
      );
  }
}

export function Figure({ step, className = "" }: { step: PipelineStep; className?: string }) {
  const tone = tones[step.figure.tone];
  return (
    <div className={`aspect-[315/198] p-[6.35%] ${tone.bg} ${tone.text} ${className}`}>
      <div className="flex h-full flex-col border" style={{ borderColor: tone.line }}>
        <div className="flex h-[33%] shrink-0 items-start justify-between border-b px-[4%] pt-[4%]" style={{ borderColor: tone.line }}>
          <span className="text-2xl/none font-medium tracking-[-0.03em]">{step.figure.value}</span>
          <span className="pt-0.5 text-right font-mono text-[6.5px]/[9px] tracking-[0.04em] uppercase opacity-75">
            {step.figure.caption[0]}
            <br />
            {step.figure.caption[1]}
          </span>
        </div>
        <svg viewBox={`0 0 ${W} ${H}`} preserveAspectRatio="none" className="block min-h-0 w-full flex-1" aria-hidden="true">
          <Grid tone={tone} />
          <Chart kind={step.figure.kind} tone={tone} />
        </svg>
      </div>
    </div>
  );
}
