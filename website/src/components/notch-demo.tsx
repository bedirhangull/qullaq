"use client";

import { useEffect, useRef, useState } from "react";
import { meeting, speakers } from "@/lib/meeting";

// The app's live view (Qullaq/UI/Views/LiveView.swift), redrawn: the notch notices the meeting,
// listens as a pill with a red dot and a waveform, then opens into the live transcript. It loops
// while on screen; with reduced motion it holds the open state.

type Phase = "idle" | "listening" | "open";

const PHASES: { phase: Phase; ms: number }[] = [
  { phase: "idle", ms: 1400 },
  { phase: "listening", ms: 2200 },
  { phase: "open", ms: 7600 },
];

const LINES = meeting.transcript.slice(3, 6);

// clip-path insets for each phase: a small pill, a wider pill with the dot and waveform, the panel.
const CLIP: Record<Phase, string> = {
  idle: "inset(0 calc(50% - 56px) calc(100% - 30px) calc(50% - 56px) round 0 0 15px 15px)",
  listening: "inset(0 calc(50% - 92px) calc(100% - 30px) calc(50% - 92px) round 0 0 15px 15px)",
  open: "inset(0 0 0 0 round 0 0 24px 24px)",
};

function Meter({ label, active }: { label: string; active: boolean }) {
  return (
    <div className="grid grid-cols-[76px_1fr] items-center gap-2">
      <span className="text-[11px] text-white/58">{label}</span>
      <span className="flex h-2 items-center gap-[2px]">
        {Array.from({ length: 24 }, (_, i) => (
          <span
            key={i}
            className={`h-full flex-1 rounded-[1px] ${i < 14 ? "bg-white/70" : "bg-white/12"} ${
              active ? "animate-[meter_1100ms_ease-in-out_infinite] motion-reduce:animate-none" : ""
            }`}
            style={{ animationDelay: `${(i % 7) * 90}ms` }}
          />
        ))}
      </span>
    </div>
  );
}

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
  const delay = (ms: number) => ({ transitionDelay: open && !reduced ? `${ms}ms` : "0ms" });
  const reveal = `transition-[opacity,translate] duration-300 ease-(--ease-out-strong) motion-reduce:transition-none ${
    open ? "translate-y-0 opacity-100" : "translate-y-1 opacity-0"
  }`;

  return (
    <figure className="flex flex-col gap-3">
      <div
        ref={ref}
        role="img"
        aria-label="Illustration of the app's live view: the notch opens into a live transcript of the meeting."
        className="relative aspect-[440/400] w-full overflow-hidden border border-rule bg-[radial-gradient(circle,#dddcd8_1px,transparent_1px)] bg-size-[14px_14px] bg-chip"
      >
        <div className="absolute inset-x-0 top-0 h-px bg-ink/20" />

        <div
          lang="tr"
          className="absolute inset-x-[6%] top-0 bottom-[6%] bg-black text-white transition-[clip-path] duration-500 ease-(--ease-out-strong) motion-reduce:transition-none"
          style={{ clipPath: CLIP[phase] }}
        >
          {/* Closed while listening: red dot left, waveform right */}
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

          {/* Open: LiveView — header, level meters, transcript, finish button */}
          <div className={`flex h-full flex-col gap-3.5 px-5 pt-10 pb-4 transition-opacity duration-200 ${open ? "opacity-100 delay-200" : "opacity-0"}`}>
            <div className="flex flex-col gap-1">
              <span className="flex items-center gap-1.5 text-[11px] font-semibold text-white/58">
                <span className="size-[7px] rounded-full bg-[#ff453a]" />
                Dinliyor
                <span className="font-mono font-normal tabular-nums">00:47</span>
              </span>
              <span className="text-[15px] font-semibold tracking-[-0.01em] text-white/92">{meeting.title}</span>
              <span className="text-[11px] text-white/58">{meeting.with}</span>
            </div>
            <div className="flex flex-col gap-[7px]">
              <Meter label={speakers.me} active={open && !reduced} />
              <Meter label={speakers.them} active={open && !reduced} />
            </div>
            <div className="h-px bg-white/10" />
            <ul className="flex min-h-0 flex-1 flex-col gap-2.5 overflow-hidden">
              {LINES.map((line, i) => (
                <li key={line.at} className={`grid grid-cols-[38px_1fr] gap-x-2.5 ${reveal}`} style={delay(450 + i * 700)}>
                  <span className="font-mono text-[10px] leading-[16px] text-white/36 tabular-nums">{line.at}</span>
                  <span className="flex flex-col gap-0.5">
                    <span className={`text-[11px] font-semibold ${line.who === "me" ? "text-white/92" : "text-[#b49cff]"}`}>
                      {speakers[line.who]}
                    </span>
                    <span className="text-[12.5px]/[1.35] text-white/92">{line.text}</span>
                  </span>
                </li>
              ))}
            </ul>
            <span
              className={`flex h-8 items-center justify-center gap-2 bg-white/[0.08] text-[12px] font-medium text-white/92 ${reveal}`}
              style={delay(2700)}
            >
              <span className="size-2 bg-white/92" />
              Bitir ve analiz et
            </span>
          </div>
        </div>
      </div>
      <figcaption className="flex justify-between font-mono text-[11px] text-mute">
        <span>Live view, as in the app</span>
        <span>Interface in Turkish</span>
      </figcaption>
    </figure>
  );
}
