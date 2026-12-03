"use client";

import { useRef, useState, type KeyboardEvent } from "react";
import { repo, sourceTree } from "@/lib/site";
import { ActionLink, SectionTitle } from "./action-link";
import { ArrowUpRight } from "./icons";

/** A small file browser over the app's folders: pick one on the left, read about it on the right. */
export function SourceExplorer() {
  const [selected, setSelected] = useState(0);
  const refs = useRef<(HTMLButtonElement | null)[]>([]);
  const folder = sourceTree[selected];

  function onKeyDown(event: KeyboardEvent, index: number) {
    const step = event.key === "ArrowDown" || event.key === "ArrowRight" ? 1 : event.key === "ArrowUp" || event.key === "ArrowLeft" ? -1 : 0;
    if (!step) return;
    event.preventDefault();
    const next = (index + step + sourceTree.length) % sourceTree.length;
    setSelected(next);
    refs.current[next]?.focus();
  }

  return (
    <section data-reveal id="source" className="flex scroll-mt-16 flex-col gap-10 border-t border-rule px-6 py-16 md:px-12 xl:px-10 xl:py-20">
      <SectionTitle
        lead="Read the source."
        rest="Every part of the ear, one folder at a time."
        action={<ActionLink href={repo}>Browse on GitHub</ActionLink>}
      />

      <div className="grid grid-cols-1 border border-rule md:grid-cols-[260px_minmax(0,1fr)]">
        <div className="flex min-w-0 flex-col border-rule max-md:border-b md:border-r">
          <div className="flex h-10 items-center border-b border-rule px-4 font-mono text-[11px] tracking-[0.04em] text-mute uppercase">
            qullaq/Qullaq
          </div>
          <div role="tablist" aria-orientation="vertical" aria-label="Folders" className="flex flex-col py-2 max-md:flex-row max-md:overflow-x-auto">
            {sourceTree.map((item, index) => {
              const on = index === selected;
              return (
                <button
                  key={item.path}
                  ref={(el) => {
                    refs.current[index] = el;
                  }}
                  role="tab"
                  id={`src-tab-${index}`}
                  aria-selected={on}
                  aria-controls="src-panel"
                  tabIndex={on ? 0 : -1}
                  onClick={() => setSelected(index)}
                  onKeyDown={(event) => onKeyDown(event, index)}
                  className={`flex h-9 shrink-0 items-center gap-2 border-l-2 px-4 text-left font-mono text-[13px] whitespace-nowrap transition-colors duration-150 ${
                    on ? "border-ink bg-chip text-ink" : "border-transparent text-mute hover:text-ink"
                  }`}
                >
                  <svg viewBox="0 0 16 16" className="size-3.5 shrink-0" aria-hidden="true">
                    <path d="M1.5 3.5h5l1.5 1.5h6.5v8h-13z" fill={on ? "currentColor" : "none"} stroke="currentColor" strokeWidth="1.2" />
                  </svg>
                  {item.path.replace("Qullaq/", "")}
                </button>
              );
            })}
          </div>
        </div>

        <div role="tabpanel" id="src-panel" aria-labelledby={`src-tab-${selected}`} className="flex min-w-0 flex-col">
          <div className="flex h-10 items-center justify-between gap-4 border-b border-rule px-5 font-mono text-[12px] text-mute">
            <span className="truncate">{folder.path}</span>
            <a href={folder.href} target="_blank" rel="noreferrer" className="inline-flex shrink-0 items-center gap-1 text-ink hover:underline">
              Open folder
              <ArrowUpRight className="size-3.5" />
            </a>
          </div>
          <div className="flex flex-col gap-6 p-5 md:p-6">
            <div className="flex flex-col gap-2">
              <h3 className="text-xl/[1.3] font-medium tracking-[-0.02em] text-ink">{folder.title}</h3>
              <p className="max-w-[62ch] text-[15px]/[1.55] text-mute">{folder.body}</p>
            </div>
            <ul className="flex flex-col border-t border-rule">
              {folder.files.map((file) => (
                <li key={file.name} className="border-b border-rule">
                  <a
                    href={file.href}
                    target="_blank"
                    rel="noreferrer"
                    className="group flex h-11 items-center justify-between gap-4 font-mono text-[13px] text-ink-soft transition-colors duration-150 hover:text-ink"
                  >
                    <span className="flex items-center gap-2.5">
                      <span className="text-[10px] text-mute">swift</span>
                      {file.name}
                    </span>
                    <ArrowUpRight className="size-3.5 opacity-0 transition-opacity duration-150 group-hover:opacity-100 group-focus-visible:opacity-100" />
                  </a>
                </li>
              ))}
            </ul>
          </div>
        </div>
      </div>
    </section>
  );
}
