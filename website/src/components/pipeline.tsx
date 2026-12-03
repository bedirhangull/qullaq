"use client";

import { useEffect, useRef, useState } from "react";
import { pipeline } from "@/lib/site";
import { SectionTitle } from "./action-link";
import { Figure } from "./figures";
import { Chevron } from "./icons";

const CYCLE_MS = 4000;

function FigLabel({ index }: { index: number }) {
  return (
    <p className="flex items-center gap-1.5 font-mono text-[13px]/5 text-mute">
      <svg viewBox="0 0 10 10" className="size-2.5" aria-hidden="true">
        <rect x="0.5" y="2.5" width="7" height="7" fill="none" stroke="currentColor" />
        <rect x="2.5" y="0.5" width="7" height="7" fill="currentColor" />
      </svg>
      FIG.{String(index + 1).padStart(2, "0")}
    </p>
  );
}

/**
 * Wide screens: one figure beside a numbered list. The figure follows the hovered or focused row
 * and otherwise steps through the rows on a timer (paused off screen and with reduced motion).
 * Narrower screens: every figure as its own card.
 */
export function Pipeline() {
  const [active, setActive] = useState(0);
  const [paused, setPaused] = useState(false);
  const [inView, setInView] = useState(false);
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
    const observer = new IntersectionObserver(([entry]) => setInView(entry.isIntersecting), { threshold: 0.4 });
    observer.observe(el);
    return () => observer.disconnect();
  }, []);

  useEffect(() => {
    if (paused || !inView || reduced) return;
    const id = window.setTimeout(() => setActive((i) => (i + 1) % pipeline.length), CYCLE_MS);
    return () => window.clearTimeout(id);
  }, [active, paused, inView, reduced]);

  const step = pipeline[active];

  return (
    <section id="pipeline" className="flex scroll-mt-16 flex-col gap-12 px-6 py-16 md:px-12 xl:px-10 xl:py-20">
      <SectionTitle
        lead="Qullaq. Free to download, quiet until you need it."
        rest="Start the meeting and forget about notes. We’ll handle everything else."
      />

      {/* Wide: figure + list */}
      <div ref={ref} className="hidden items-center gap-10 xl:grid xl:grid-cols-[315px_1fr]">
        <div className="flex flex-col gap-3">
          <FigLabel index={active} />
          <div key={active} className="animate-[fig-in_200ms_ease-out]">
            <Figure step={step} />
          </div>
        </div>
        <ol
          className="flex flex-col"
          onMouseLeave={() => setPaused(false)}
          onBlur={(event) => {
            if (!event.currentTarget.contains(event.relatedTarget as Node | null)) setPaused(false);
          }}
        >
          {pipeline.map((row, index) => {
            const isActive = index === active;
            return (
              <li key={row.title} className="border-b border-rule last:border-b-0">
                <a
                  href={row.href}
                  target="_blank"
                  rel="noreferrer"
                  onMouseEnter={() => {
                    setPaused(true);
                    setActive(index);
                  }}
                  onFocus={() => {
                    setPaused(true);
                    setActive(index);
                  }}
                  className={`grid h-14 grid-cols-[40px_182px_1fr_16px] items-center text-base font-medium transition-colors duration-150 ${
                    isActive ? "text-ink" : "text-ink-soft"
                  }`}
                >
                  <span className="font-mono text-[13px] text-mute">{String(index + 1).padStart(2, "0")}</span>
                  <span>{row.title}</span>
                  <span className={isActive ? "text-ink" : "text-mute"}>{row.body}</span>
                  <Chevron className={`size-4 transition-transform duration-100 ease-out ${isActive ? "translate-x-0.5 text-ink" : "text-mute"}`} />
                </a>
              </li>
            );
          })}
        </ol>
      </div>

      {/* Narrow: cards */}
      <ul className="grid gap-x-8 gap-y-10 sm:grid-cols-2 lg:grid-cols-3 xl:hidden">
        {pipeline.map((row) => (
          <li key={row.title} className="flex flex-col gap-4">
            <Figure step={row} />
            <div className="flex flex-col gap-1">
              <a href={row.href} target="_blank" rel="noreferrer" className="group/action inline-flex items-center gap-1 self-start text-base font-medium text-ink">
                <span className="underline decoration-ink/40 decoration-1 underline-offset-[0.2em]">{row.title}</span>
                <Chevron className="size-4 transition-transform duration-100 ease-out group-hover/action:translate-x-0.5" />
              </a>
              <p className="text-base/[1.5] font-medium text-mute">{row.body}</p>
            </div>
          </li>
        ))}
      </ul>
    </section>
  );
}
