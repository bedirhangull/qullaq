"use client";

import { useEffect, useState } from "react";
import { compact } from "@/lib/github";
import { nav, repo, site } from "@/lib/site";
import { ArrowUpRight, Chevron, GitHubMark, MenuIcon, PixelEar } from "./icons";

export function Header({ stars }: { stars: number | null }) {
  const [scrolled, setScrolled] = useState(false);
  const [open, setOpen] = useState(false);

  useEffect(() => {
    const onScroll = () => setScrolled(window.scrollY > 8);
    onScroll();
    window.addEventListener("scroll", onScroll, { passive: true });
    return () => window.removeEventListener("scroll", onScroll);
  }, []);

  useEffect(() => {
    if (!open) return;
    const onKey = (event: KeyboardEvent) => event.key === "Escape" && setOpen(false);
    window.addEventListener("keydown", onKey);
    return () => window.removeEventListener("keydown", onKey);
  }, [open]);

  return (
    <header
      className={`sticky top-0 z-50 border-b bg-surface/95 backdrop-blur-sm transition-colors duration-200 ${
        scrolled || open ? "border-rule" : "border-transparent"
      }`}
    >
      <div className="flex h-16 items-center justify-between px-6 md:px-12 xl:px-8">
        <div className="flex items-center gap-6">
          <a href="#top" aria-label="Qullaq home" className="-m-1 p-1 text-ink">
            <PixelEar className="h-8 w-6" />
          </a>
          <nav aria-label="Main" className="hidden items-center gap-2 md:flex">
            {nav.map((item) => (
              <a
                key={item.label}
                href={item.href}
                {...(item.external ? { target: "_blank", rel: "noreferrer" } : {})}
                className="inline-flex h-8 items-center gap-1 px-2 text-sm/5 font-medium text-ink-soft transition-colors duration-150 hover:text-ink"
              >
                {item.label}
                {item.external ? <ArrowUpRight className="size-3.5 opacity-60" /> : null}
              </a>
            ))}
          </nav>
        </div>

        <div className="flex items-center gap-2">
          <a
            href={repo}
            target="_blank"
            rel="noreferrer"
            aria-label={stars ? `GitHub repository, ${stars} stars` : "GitHub repository"}
            className="inline-flex h-8 items-center gap-1.5 border border-ink/15 px-2.5 text-sm/none font-medium text-ink transition-colors duration-150 hover:border-ink/40"
          >
            <GitHubMark className="size-4" />
            {stars ? <span className="font-mono text-[12px] text-ink-soft tabular-nums">{compact(stars)}</span> : null}
          </a>
          <a
            href={site.download}
            className="group hidden h-8 items-center gap-2 bg-ink px-3 text-sm/none font-medium text-surface transition-colors duration-150 hover:bg-black active:scale-[0.98] sm:inline-flex"
          >
            Download for Mac
            <Chevron className="size-4 transition-transform duration-100 ease-out group-hover:translate-x-0.5" />
          </a>
          <button
            type="button"
            aria-label={open ? "Close menu" : "Open menu"}
            aria-expanded={open}
            aria-controls="mobile-menu"
            onClick={() => setOpen((value) => !value)}
            className="-mr-2 inline-flex size-10 items-center justify-center text-ink md:hidden"
          >
            <MenuIcon open={open} className="size-5" />
          </button>
        </div>
      </div>

      <div
        id="mobile-menu"
        hidden={!open}
        className="border-t border-rule px-6 pt-2 pb-6 md:hidden"
      >
        <nav aria-label="Mobile" className="flex flex-col">
          {nav.map((item) => (
            <a
              key={item.label}
              href={item.href}
              onClick={() => setOpen(false)}
              {...(item.external ? { target: "_blank", rel: "noreferrer" } : {})}
              className="flex h-12 items-center justify-between border-b border-rule text-base font-medium text-ink"
            >
              {item.label}
              {item.external ? <ArrowUpRight className="size-4 text-mute" /> : <Chevron className="size-4 text-mute" />}
            </a>
          ))}
        </nav>
        <a
          href={site.download}
          className="mt-6 flex h-11 items-center justify-center gap-2 bg-ink text-sm font-medium text-surface"
        >
          Download for Mac
          <Chevron className="size-4" />
        </a>
      </div>
    </header>
  );
}
