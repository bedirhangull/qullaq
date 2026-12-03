"use client";

import { useState } from "react";

/** A dark terminal block with a copy button; each line of `code` is one command. */
export function CodeBlock({ code, title = "Terminal" }: { code: string; title?: string }) {
  const [copied, setCopied] = useState(false);

  async function copy() {
    try {
      await navigator.clipboard.writeText(code);
      setCopied(true);
      window.setTimeout(() => setCopied(false), 1600);
    } catch {
      setCopied(false);
    }
  }

  return (
    <div className="bg-coal text-white">
      <div className="flex h-9 items-center justify-between border-b border-white/10 pr-1 pl-4">
        <span className="font-mono text-[11px] tracking-[0.04em] text-white/50 uppercase">{title}</span>
        <button
          type="button"
          onClick={copy}
          className="inline-flex h-7 items-center px-2.5 font-mono text-[11px] tracking-[0.04em] text-white/60 uppercase transition-colors duration-150 hover:bg-white/10 hover:text-white"
        >
          {/* Both labels share one grid cell, so the button stays as wide as "Copied". */}
          <span aria-live="polite" className="inline-grid">
            <span className={`col-start-1 row-start-1 ${copied ? "invisible" : ""}`}>Copy</span>
            <span className={`col-start-1 row-start-1 ${copied ? "" : "invisible"}`}>Copied</span>
          </span>
        </button>
      </div>
      <pre className="overflow-x-auto px-4 py-4 font-mono text-[13px]/[1.7]">
        {code.split("\n").map((line, index) => (
          <div key={index} className="whitespace-pre">
            <span className="text-white/35 select-none">$ </span>
            {line}
          </div>
        ))}
      </pre>
    </div>
  );
}
