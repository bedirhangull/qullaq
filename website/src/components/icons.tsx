import type { SVGProps } from "react";

type IconProps = SVGProps<SVGSVGElement>;

/** Small right chevron used after every action link. */
export function Chevron(props: IconProps) {
  return (
    <svg viewBox="0 0 16 16" fill="none" aria-hidden="true" {...props}>
      <path d="m6.5 4.5 3.5 3.5-3.5 3.5" stroke="currentColor" strokeWidth="1.5" strokeLinecap="square" />
    </svg>
  );
}

export function ArrowUpRight(props: IconProps) {
  return (
    <svg viewBox="0 0 16 16" fill="none" aria-hidden="true" {...props}>
      <path d="M5 11 11 5M6 5h5v5" stroke="currentColor" strokeWidth="1.25" />
    </svg>
  );
}

export function GitHubMark(props: IconProps) {
  return (
    <svg viewBox="0 0 16 16" fill="currentColor" aria-hidden="true" {...props}>
      <path d="M8 0C3.58 0 0 3.58 0 8c0 3.54 2.29 6.53 5.47 7.59.4.07.55-.17.55-.38 0-.19-.01-.82-.01-1.49-2.01.37-2.53-.49-2.69-.94-.09-.23-.48-.94-.82-1.13-.28-.15-.68-.52-.01-.53.63-.01 1.08.58 1.23.82.72 1.21 1.87.87 2.33.66.07-.52.28-.87.51-1.07-1.78-.2-3.64-.89-3.64-3.95 0-.87.31-1.59.82-2.15-.08-.2-.36-1.02.08-2.12 0 0 .67-.21 2.2.82.64-.18 1.32-.27 2-.27.68 0 1.36.09 2 .27 1.53-1.04 2.2-.82 2.2-.82.44 1.1.16 1.92.08 2.12.51.56.82 1.27.82 2.15 0 3.07-1.87 3.75-3.65 3.95.29.25.54.73.54 1.48 0 1.07-.01 1.93-.01 2.2 0 .21.15.46.55.38A8.013 8.013 0 0 0 16 8c0-4.42-3.58-8-8-8Z" />
    </svg>
  );
}

export function MenuIcon({ open, ...props }: IconProps & { open: boolean }) {
  return (
    <svg viewBox="0 0 20 20" fill="none" aria-hidden="true" {...props}>
      <path
        d={open ? "m5 5 10 10M15 5 5 15" : "M3 7h14M3 13h14"}
        stroke="currentColor"
        strokeWidth="1.5"
      />
    </svg>
  );
}

// The app icon's ear (Qullaq/UI/Components/PixelArt.swift, `earLarge`); '#' is a filled pixel.
const EAR = [
  "....######..",
  "..##########",
  ".###########",
  "####++++####",
  "###+####+###",
  "##+######+##",
  "##+###++#+##",
  "##+##+##+##.",
  "##+##+####..",
  "##+###+###..",
  "###+######..",
  "####+####...",
  "#####+##....",
  "########....",
  ".######.....",
  "..####......",
];

const EAR_RUNS = EAR.flatMap((row, y) => {
  const runs: { x: number; y: number; w: number }[] = [];
  let start = -1;
  [...row, "."].forEach((c, x) => {
    if (c === "#" && start < 0) start = x;
    if (c !== "#" && start >= 0) {
      runs.push({ x: start, y, w: x - start });
      start = -1;
    }
  });
  return runs;
});

/** The pixel ear, drawn crisp at any multiple of its 12×16 grid. */
export function PixelEar(props: IconProps) {
  return (
    <svg viewBox="0 0 12 16" shapeRendering="crispEdges" fill="currentColor" aria-hidden="true" {...props}>
      {EAR_RUNS.map((r) => (
        <rect key={`${r.x}-${r.y}`} x={r.x} y={r.y} width={r.w} height={1} />
      ))}
    </svg>
  );
}
