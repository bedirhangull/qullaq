"use client";

import { useEffect, useRef, useState, type KeyboardEvent } from "react";
import { install, site } from "@/lib/site";
import { SectionTitle } from "./action-link";
import { CodeBlock } from "./code-block";
import { Chevron } from "./icons";

const TABS = [
  { id: "download", label: "Download" },
  { id: "source", label: "Build from source" },
] as const;

type TabId = (typeof TABS)[number]["id"];

export function Install() {
  const [tab, setTab] = useState<TabId>("download");
  const refs = useRef<(HTMLButtonElement | null)[]>([]);
  const list = useRef<HTMLDivElement>(null);
  // Clip for the selected-style copy of the tabs, measured from the selected tab. Until it is measured
  // (first paint, no script) the selected tab draws its own underline.
  const [clip, setClip] = useState<string | null>(null);
  const index = TABS.findIndex((item) => item.id === tab);

  useEffect(() => {
    const el = list.current;
    if (!el) return;
    const measure = () => {
      const button = refs.current[index];
      if (!button) return;
      const right = el.clientWidth - (button.offsetLeft + button.offsetWidth);
      setClip(`inset(0 ${right}px 0 ${button.offsetLeft}px)`);
    };
    measure();
    const observer = new ResizeObserver(measure);
    observer.observe(el);
    return () => observer.disconnect();
  }, [index]);

  function onKeyDown(event: KeyboardEvent, index: number) {
    if (event.key !== "ArrowRight" && event.key !== "ArrowLeft") return;
    event.preventDefault();
    const next = (index + (event.key === "ArrowRight" ? 1 : -1) + TABS.length) % TABS.length;
    setTab(TABS[next].id);
    refs.current[next]?.focus();
  }

  return (
    <section data-reveal id="install" className="flex scroll-mt-16 flex-col gap-10 border-t border-rule px-6 py-16 md:px-12 xl:px-10 xl:py-20">
      <SectionTitle lead={install.lead} rest={install.rest} />

      <div className="flex flex-col gap-8">
        <div ref={list} role="tablist" aria-label="Install options" className="relative flex gap-6 border-b border-rule">
          {TABS.map((item, index) => {
            const selected = tab === item.id;
            return (
              <button
                key={item.id}
                ref={(el) => {
                  refs.current[index] = el;
                }}
                role="tab"
                id={`tab-${item.id}`}
                aria-selected={selected}
                aria-controls={`panel-${item.id}`}
                tabIndex={selected ? 0 : -1}
                onClick={() => setTab(item.id)}
                onKeyDown={(event) => onKeyDown(event, index)}
                className={`relative -mb-px border-b-2 pb-3 text-sm font-medium transition-colors duration-150 focus-visible:z-10 ${
                  selected ? "text-ink" : "text-mute hover:text-ink-soft"
                } ${selected && !clip ? "border-ink" : "border-transparent"}`}
              >
                {item.label}
              </button>
            );
          })}
          {/* The tabs again in the selected style, clipped to the selected one; the clip slides on change. */}
          <div
            aria-hidden="true"
            className={`pointer-events-none absolute inset-x-0 top-0 -bottom-px flex gap-6 transition-[clip-path] duration-250 ease-(--ease-in-out-strong) motion-reduce:transition-none ${
              clip ? "" : "invisible"
            }`}
            style={clip ? { clipPath: clip } : undefined}
          >
            {TABS.map((item) => (
              <span key={item.id} className="border-b-2 border-ink pb-3 text-sm font-medium text-ink">
                {item.label}
              </span>
            ))}
          </div>
        </div>

        <div role="tabpanel" id="panel-download" aria-labelledby="tab-download" hidden={tab !== "download"}>
          <div className="grid grid-cols-1 gap-10 lg:grid-cols-2 lg:gap-12">
            <ol className="flex flex-col">
              {install.download.steps.map((step, index) => (
                <li key={step.title} className="grid grid-cols-[40px_1fr] border-b border-rule py-5 first:pt-0 last:border-b-0">
                  <span className="font-mono text-[13px] leading-6 text-mute">{String(index + 1).padStart(2, "0")}</span>
                  <div className="flex flex-col gap-1">
                    <h3 className="text-base/6 font-medium text-ink">{step.title}</h3>
                    <p className="text-[15px]/[1.5] text-mute">{step.body}</p>
                  </div>
                </li>
              ))}
            </ol>
            <div className="flex flex-col gap-4">
              <a
                href={site.download}
                className="group flex h-12 items-center justify-between bg-ink px-4 text-[15px] font-medium text-surface press hover:bg-black"
              >
                <span>Download Qullaq.dmg</span>
                <span className="flex items-center gap-3 font-mono text-[11px] tracking-[0.04em] text-surface/60 uppercase">
                  Apple Silicon
                  <Chevron className="size-4 text-surface transition-transform duration-100 ease-out group-hover:translate-x-0.5" />
                </span>
              </a>
              <CodeBlock title="First launch" code={install.download.command} />
            </div>
          </div>
        </div>

        <div role="tabpanel" id="panel-source" aria-labelledby="tab-source" hidden={tab !== "source"}>
          <div className="grid grid-cols-1 gap-6 lg:grid-cols-2 lg:gap-12">
            <div className="flex flex-col gap-2">
              <h3 className="text-base/6 font-medium text-ink">Build it yourself</h3>
              <p className="text-[15px]/[1.5] text-mute">
                {install.source.requirements} Without a development team in <code className="font-mono text-[13px]">Local.xcconfig</code> the app is signed ad hoc, and macOS asks for permissions again after every build.
              </p>
            </div>
            <CodeBlock title="Terminal" code={install.source.command} />
          </div>
        </div>
      </div>
    </section>
  );
}
