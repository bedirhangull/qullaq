"use client";

import { useEffect } from "react";

// Wipes each [data-reveal] section in once, as it enters the viewport (CSS in globals.css).
// Sections already on screen or above it are marked shown before anything is hidden, so nothing
// visible ever disappears; with reduced motion this does nothing at all.
const DURATION_MS = 600 + 140 + 60;

export function Reveal() {
  useEffect(() => {
    if (window.matchMedia("(prefers-reduced-motion: reduce)").matches) return;
    const timers: number[] = [];
    const show = (el: HTMLElement) => {
      el.dataset.revealed = "";
      timers.push(window.setTimeout(() => (el.dataset.revealDone = ""), DURATION_MS));
    };

    const observer = new IntersectionObserver(
      (entries) => {
        for (const entry of entries) {
          if (!entry.isIntersecting) continue;
          show(entry.target as HTMLElement);
          observer.unobserve(entry.target);
        }
      },
      { rootMargin: "0px 0px -12% 0px" },
    );

    for (const el of document.querySelectorAll<HTMLElement>("[data-reveal]")) {
      if (el.getBoundingClientRect().top < window.innerHeight * 0.88) {
        el.dataset.revealed = "";
        el.dataset.revealDone = "";
      } else {
        observer.observe(el);
      }
    }
    document.documentElement.dataset.revealOn = "";

    return () => {
      observer.disconnect();
      timers.forEach(clearTimeout);
    };
  }, []);

  return null;
}
