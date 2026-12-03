"use client";

import { useEffect, useRef, useState } from "react";
import { PixelEar } from "./icons";

// An illustration of the app, not a screenshot: the notch notices a meeting, listens, opens into the
// live transcript, then shows which issue the talk belongs to. It loops while on screen; with
// reduced motion it holds the open state.

type Phase = "idle" | "listening" | "open";

const PHASES: { phase: Phase; ms: number }[] = [
  { phase: "idle", ms: 1600 },
  { phase: "listening", ms: 2200 },
  { phase: "open", ms: 6400 },
];

const LINES = [
  { who: "Me", text: "Let’s ship the onboarding fix this week." },
  { who: "Them", text: "Then QA needs a build by Thursday." },
  { who: "Me", text: "I’ll cut it Wednesday and tag you." },
];

// clip-path insets for each phase: a small pill, a wider pill with the dot and waveform, the panel.
const CLIP: Record<Phase, string> = {
  idle: "inset(0 calc(50% - 56px) calc(100% - 30px) calc(50% - 56px) round 0 0 15px 15px)",
  listening: "inset(0 calc(50% - 92px) calc(100% - 30px) calc(50% - 92px) round 0 0 15px 15px)",
  open: "inset(0 0 0 0 round 0 0 26px 26px)",
};

export function NotchDemo() {
  const [step, setStep] = useState(0);
  const [running, setRunning] = useState(false);
  const [reduced, setReduced] = useState(false);
  const ref = useRef<HTMLDivElement>(null);

  useEffect(() => {
    const query = window.matchMedia("(prefers-reduced-motion: reduce)");
    const sync = () => setReduced(query.matches);
    sync();
    query.addEventListener("change", sync);
    return () => query.removeEventListener("change", sync);
  }, []);

  useEffect(() => {
    const el = ref.current;
    if (!el) return;
    const observer = new IntersectionObserver(([entry]) => setRunning(entry.isIntersecting), { threshold: 0.3 });
    observer.observe(el);
    return () => observer.disconnect();
  }, []);

  useEffect(() => {
    if (!running || reduced) return;
    const id = window.setTimeout(() => setStep((s) => (s + 1) % PHASES.length), PHASES[step].ms);
    return () => window.clearTimeout(id);
  }, [step, running, reduced]);

  const phase: Phase = reduced ? "open" : PHASES[step].phase;
  const open = phase === "open";

  return (
    <div
      ref={ref}
      role="img"
      aria-label="Illustration: the notch opens into a live transcript and links the meeting to an issue."
      className="relative aspect-[440/340] w-full overflow-hidden border border-rule bg-[radial-gradient(circle,#dddcd8_1px,transparent_1px)] bg-size-[14px_14px] bg-chip"
    >
      {/* Screen edge */}
      <div className="absolute inset-x-0 top-0 h-px bg-ink/20" />

      {/* The notch: one black surface, clipped from a pill into the panel. */}
      <div
        className="absolute inset-x-[7%] top-0 bottom-[9%] bg-black text-white transition-[clip-path] duration-500 ease-(--ease-out-strong) motion-reduce:transition-none"
        style={{ clipPath: CLIP[phase] }}
      >
        {/* Closed: dot left, waveform right */}
        <div
          className={`absolute top-0 left-1/2 flex h-[30px] w-[184px] -translate-x-1/2 items-center justify-between px-3.5 transition-opacity duration-200 ${
            phase === "listening" ? "opacity-100" : "opacity-0"
          }`}
        >
          <span className="size-2 rounded-full bg-[#ff453a]" />
          <span className="flex h-3 items-center gap-[3px]">
            {[0, 1, 2, 3, 4].map((i) => (
              <span
                key={i}
                className="h-full w-[3px] origin-center animate-[notch-wave_900ms_ease-in-out_infinite] rounded-full bg-white/85 motion-reduce:animate-none"
                style={{ animationDelay: `${i * 110}ms` }}
              />
            ))}
          </span>
        </div>

        {/* Open: header, transcript, match */}
        <div
          className={`flex h-full flex-col gap-4 px-5 pt-11 pb-5 transition-opacity duration-200 ${open ? "opacity-100 delay-200" : "opacity-0"}`}
        >
          <div className="flex items-center justify-between">
            <span className="flex items-center gap-2 text-[13px] font-semibold tracking-[-0.01em]">
              <PixelEar className="h-4 w-3 text-[#c9b8ff]" />
              Qullaq
            </span>
            <span className="flex items-center gap-1.5 font-mono text-[11px] text-white/60">
              <span className="size-1.5 rounded-full bg-[#ff453a]" />
              Listening · 12:04
            </span>
          </div>
          <ul className="flex flex-col gap-2.5">
            {LINES.map((line, i) => (
              <li
                key={line.text}
                className={`grid grid-cols-[44px_1fr] text-[13px]/[1.35] transition-[opacity,translate] duration-300 ease-(--ease-out-strong) motion-reduce:transition-none ${
                  open ? "translate-y-0 opacity-100" : "translate-y-1 opacity-0"
                }`}
                style={{ transitionDelay: open && !reduced ? `${450 + i * 650}ms` : "0ms" }}
              >
                <span className={`font-mono text-[11px] leading-[17px] ${line.who === "Me" ? "text-white/50" : "text-[#b49cff]"}`}>{line.who}</span>
                <span className="text-white/90">{line.text}</span>
              </li>
            ))}
          </ul>
          <div
            className={`mt-auto flex items-center justify-between bg-white/[0.08] px-3 py-2 text-[12px] transition-[opacity,translate] duration-300 ease-(--ease-out-strong) motion-reduce:transition-none ${
              open ? "translate-y-0 opacity-100" : "translate-y-1 opacity-0"
            }`}
            style={{ transitionDelay: open && !reduced ? "2500ms" : "0ms" }}
          >
            <span className="flex min-w-0 items-center gap-2 text-white/80">
              <span className="size-2 shrink-0 bg-[#b49cff]" />
              <span className="truncate">
                <span className="max-sm:hidden">Related to </span>
                <span className="font-medium text-white">QLQ-12 · Onboarding crash</span>
              </span>
            </span>
            <span className="shrink-0 pl-3 text-white/50">Comment ›</span>
          </div>
        </div>
      </div>
    </div>
  );
}
