"use client";

import { useEffect, useRef, useState, type KeyboardEvent } from "react";
import { commentMarkdown, meeting, processing, speakers, type MeetingIssue } from "@/lib/meeting";
import { SectionTitle } from "./action-link";

// The session screen (Qullaq/UI/Views/SessionDetailView.swift) for the example meeting, beside its
// transcript. Pointing at a card lights the lines it came from. "Add as comment" and "Create" run
// a local imitation of posting; nothing leaves the page.

type Post = "idle" | "busy" | "done";
type View = "panel" | "comment";

const VIEWS: { id: View; label: string }[] = [
  { id: "panel", label: "In the notch" },
  { id: "comment", label: "Posted to Linear" },
];

const RELEVANCE = {
  high: { label: "High", dot: "bg-[#30d158]" },
  medium: { label: "Medium", dot: "bg-[#ffd60a]" },
  low: { label: "Low", dot: "bg-white/36" },
} as const;

function useSimulatedPost(reduced: boolean) {
  const [state, setState] = useState<Record<string, Post>>({});
  const timers = useRef<number[]>([]);
  useEffect(() => () => timers.current.forEach(clearTimeout), []);
  const run = (key: string) => {
    if (state[key]) return;
    setState((s) => ({ ...s, [key]: "busy" }));
    timers.current.push(window.setTimeout(() => setState((s) => ({ ...s, [key]: "done" })), reduced ? 300 : 900));
  };
  return { state, run, reset: () => setState({}) };
}

function Bullets({ items }: { items: string[] }) {
  return (
    <ul className="flex flex-col gap-1">
      {items.map((item) => (
        <li key={item} className="grid grid-cols-[12px_1fr] text-[12.5px]/[1.45] text-white/92">
          <span className="text-white/36">•</span>
          {item}
        </li>
      ))}
    </ul>
  );
}

function Group({ title, items }: { title: string; items: string[] }) {
  if (!items.length) return null;
  return (
    <div className="flex flex-col gap-1">
      <span className="text-[11px] font-semibold text-white/36">{title}</span>
      <Bullets items={items} />
    </div>
  );
}

function Heading({ text, count }: { text: string; count?: number }) {
  return (
    <span className="flex items-center justify-between text-[11px] font-semibold tracking-[0.02em] text-white/58">
      {text}
      {count !== undefined ? <span className="font-mono font-normal tabular-nums">{count}</span> : null}
    </span>
  );
}

// All three labels share one grid cell and only the current one is visible, so the button keeps the
// size of its widest label and nothing beside or below it moves when the label changes.
function PostButton({ state, idle, busy, done, onClick }: { state: Post | undefined; idle: string; busy: string; done: string; onClick: () => void }) {
  const current: Post = state ?? "idle";
  const label = (of: Post) =>
    `col-start-1 row-start-1 inline-flex items-center justify-center gap-1.5 ${current === of ? "" : "invisible"}`;
  return (
    <button
      type="button"
      onClick={onClick}
      disabled={current !== "idle"}
      className={`press inline-grid h-7 items-center px-2.5 text-[12px] font-medium ${
        current === "done"
          ? "bg-transparent text-[#30d158]"
          : "bg-white/[0.1] text-white/92 hover:bg-white/[0.16] disabled:text-white/58 disabled:hover:bg-white/[0.1]"
      }`}
    >
      <span className={label("idle")}>{idle}</span>
      <span className={label("busy")}>
        <span className="size-2.5 animate-spin rounded-full border border-white/30 border-t-white/90 motion-reduce:animate-none" />
        {busy}
      </span>
      <span className={label("done")}>
        <svg viewBox="0 0 12 12" width="12" height="12" className="size-3" aria-hidden="true">
          <path
            d="m2.5 6.5 2.5 2.5 4.5-6"
            pathLength={1}
            className={current === "done" ? "check-draw" : undefined}
            fill="none"
            stroke="currentColor"
            strokeWidth="1.6"
          />
        </svg>
        {done}
      </span>
    </button>
  );
}

function IssueCard({
  issue,
  post,
  onPost,
  onFocus,
  active,
}: {
  issue: MeetingIssue;
  post: Post | undefined;
  onPost: () => void;
  onFocus: () => void;
  active: boolean;
}) {
  const [expanded, setExpanded] = useState(false);
  const relevance = RELEVANCE[issue.relevance as keyof typeof RELEVANCE];
  return (
    <div
      onMouseEnter={onFocus}
      onFocusCapture={onFocus}
      className={`flex flex-col gap-2 border p-3 transition-colors duration-150 ${active ? "border-[#b49cff]/50 bg-white/[0.06]" : "border-white/[0.06] bg-white/[0.04]"}`}
    >
      <div className="flex items-baseline gap-2">
        <span className="font-mono text-[11px] font-semibold text-[#b49cff]">{issue.id}</span>
        <span className="truncate text-[13px] font-semibold text-white/92">{issue.title}</span>
        <span className="ml-auto inline-flex h-5 shrink-0 items-center gap-1.5 bg-white/[0.08] px-1.5 text-[10.5px] text-white/58">
          <span className={`size-1.5 rounded-full ${relevance.dot}`} />
          {relevance.label}
        </span>
      </div>
      <p className="text-[12.5px]/[1.45] text-white/58">{issue.summary}</p>
      {/* Always rendered so it can open and close smoothly; -mt-2 cancels the card's gap while closed. */}
      <div
        inert={!expanded}
        className={`-mt-2 grid transition-[grid-template-rows,opacity] duration-200 ease-(--ease-out-strong) motion-reduce:transition-none ${
          expanded ? "grid-rows-[1fr] opacity-100" : "grid-rows-[0fr] opacity-0"
        }`}
      >
        <div className="min-h-0 overflow-hidden">
          <div className="flex flex-col gap-2.5 pt-3">
            <Group title="Decisions" items={issue.decisions} />
            <Group title="Requirements" items={issue.requirements} />
            <Group title="Open questions" items={issue.openQuestions} />
            <Group title="Action items" items={issue.actionItems.map((item) => `${item.owner}: ${item.text}`)} />
            {issue.quotes.length ? (
              <div className="flex flex-col gap-1">
                <span className="text-[11px] font-semibold text-white/36">Quotes</span>
                {issue.quotes.map((quote) => (
                  <div key={quote.text} className="grid grid-cols-[2px_1fr] gap-2">
                    <span className="bg-white/12" />
                    <span className="flex flex-col gap-0.5">
                      <span className="text-[12.5px]/[1.45] text-white/58 italic">“{quote.text}”</span>
                      <span className="font-mono text-[10px] text-white/36">
                        {quote.speaker} · {quote.at}
                      </span>
                    </span>
                  </div>
                ))}
              </div>
            ) : null}
          </div>
        </div>
      </div>
      <div className="flex items-center gap-3 pt-0.5">
        <button
          type="button"
          aria-expanded={expanded}
          onClick={() => setExpanded((value) => !value)}
          className="inline-flex items-center gap-1 text-[12px] font-medium text-white/58 transition-colors duration-150 hover:text-white/92"
        >
          {expanded ? "Less" : "Details"}
          <svg viewBox="0 0 10 10" className={`size-2.5 transition-transform duration-200 ${expanded ? "rotate-180" : ""}`} aria-hidden="true">
            <path d="m2 3.5 3 3 3-3" fill="none" stroke="currentColor" strokeWidth="1.4" />
          </svg>
        </button>
        <span className="ml-auto">
          <PostButton state={post} idle="Add as comment" busy="Adding…" done="Added" onClick={onPost} />
        </span>
      </div>
    </div>
  );
}

export function AfterDemo() {
  const [view, setView] = useState<View>("panel");
  const [focus, setFocus] = useState<string>(meeting.issues[0].id);
  const [reduced, setReduced] = useState(false);
  const tabs = useRef<(HTMLButtonElement | null)[]>([]);
  const posts = useSimulatedPost(reduced);

  useEffect(() => {
    const query = window.matchMedia("(prefers-reduced-motion: reduce)");
    setReduced(query.matches);
  }, []);

  const lit = new Set(
    focus === "suggestion" ? meeting.suggestion.lines : (meeting.issues.find((issue) => issue.id === focus)?.lines ?? []),
  );
  const commentIssue = meeting.issues.find((issue) => issue.id === focus) ?? meeting.issues[0];

  function onKeyDown(event: KeyboardEvent, index: number) {
    if (event.key !== "ArrowRight" && event.key !== "ArrowLeft") return;
    event.preventDefault();
    const next = (index + 1) % VIEWS.length;
    setView(VIEWS[next].id);
    tabs.current[next]?.focus();
  }

  return (
    <section data-reveal id="after" className="flex scroll-mt-16 flex-col gap-10 border-t border-rule px-6 py-16 md:px-12 xl:px-10 xl:py-20">
      <SectionTitle
        lead="After the call."
        rest="The meeting from the live view, analysed. Point at a card to see the lines it came from."
      />

      <ol className="grid border border-rule sm:grid-cols-2 xl:grid-cols-4">
        {processing.map((step, index) => (
          <li key={step.label} className="flex flex-col gap-1 border-rule p-4 max-sm:not-first:border-t sm:max-xl:nth-[n+3]:border-t sm:even:border-l xl:not-first:border-l">
            <span className="font-mono text-[11px] text-mute">{String(index + 1).padStart(2, "0")}</span>
            <span className="text-[14px] font-medium text-ink">{step.label}</span>
            <span className="text-[13px] text-mute">{step.detail}</span>
          </li>
        ))}
      </ol>

      <div className="grid border border-rule lg:grid-cols-[minmax(0,1fr)_minmax(0,440px)]">
        {/* Transcript */}
        <div className="flex flex-col border-rule max-lg:border-b lg:border-r">
          <div className="flex h-10 items-center justify-between border-b border-rule px-4 font-mono text-[11px] tracking-[0.04em] text-mute uppercase">
            <span>Transcript</span>
            <span>{meeting.transcript.length} lines</span>
          </div>
          <ol className="flex flex-col py-2">
            {meeting.transcript.map((line, index) => {
              const on = lit.has(index);
              return (
                <li
                  key={line.at}
                  className={`grid grid-cols-[48px_96px_1fr] gap-x-3 border-l-2 px-4 py-2 text-[14px]/[1.45] transition-[background-color,border-color,opacity] duration-150 max-sm:grid-cols-[44px_1fr] ${
                    on ? "border-cobalt bg-cobalt/[0.06] opacity-100" : "border-transparent opacity-45"
                  }`}
                >
                  <span className="font-mono text-[12px] leading-[20px] text-mute tabular-nums">{line.at}</span>
                  <span className={`text-[13px] font-medium max-sm:hidden ${line.who === "me" ? "text-ink" : "text-[#6b4fd8]"}`}>
                    {speakers[line.who]}
                  </span>
                  <span className="text-ink">{line.text}</span>
                </li>
              );
            })}
          </ol>
        </div>

        {/* The app's session screen, or the comment it posts */}
        <div className="flex min-w-0 flex-col">
          <div role="tablist" aria-label="Analysis view" className="relative flex h-10 border-b border-rule">
            {VIEWS.map((item, index) => (
              <button
                key={item.id}
                ref={(el) => {
                  tabs.current[index] = el;
                }}
                role="tab"
                id={`after-tab-${item.id}`}
                aria-selected={view === item.id}
                aria-controls={`after-panel-${item.id}`}
                tabIndex={view === item.id ? 0 : -1}
                onClick={() => setView(item.id)}
                onKeyDown={(event) => onKeyDown(event, index)}
                className={`relative flex-1 border-rule font-mono text-[11px] tracking-[0.04em] uppercase transition-colors duration-150 not-first:border-l focus-visible:z-10 ${
                  view === item.id ? "text-surface" : "text-mute hover:text-ink"
                }`}
              >
                {item.label}
              </button>
            ))}
            {/* The tabs again in the selected style, clipped to the selected one: the clip slides, so the
                fill and the text colour change together. */}
            <div
              aria-hidden="true"
              className="pointer-events-none absolute inset-0 flex bg-ink text-surface transition-[clip-path] duration-250 ease-(--ease-in-out-strong) motion-reduce:transition-none"
              style={{ clipPath: view === "panel" ? "inset(0 50% 0 0)" : "inset(0 0 0 50%)" }}
            >
              {VIEWS.map((item) => (
                <span
                  key={item.id}
                  className="flex flex-1 items-center justify-center border-transparent font-mono text-[11px] tracking-[0.04em] uppercase not-first:border-l"
                >
                  {item.label}
                </span>
              ))}
            </div>
          </div>

          <div role="tabpanel" id="after-panel-panel" aria-labelledby="after-tab-panel" hidden={view !== "panel"} className="bg-chip p-3 sm:p-4">
            <div className="flex flex-col gap-4 rounded-b-[22px] bg-black p-4 text-white sm:p-5">
              <div className="flex flex-col gap-1.5">
                <span className="inline-flex h-5 w-fit items-center bg-white/[0.08] px-1.5 text-[10.5px] text-white/58">Meeting</span>
                <span className="text-[16px] font-semibold tracking-[-0.01em] text-white/92">{meeting.title}</span>
                <span className="text-[11px] text-white/58">{meeting.source}</span>
              </div>
              <div className="flex flex-col gap-1.5">
                <Heading text="Summary" />
                <p className="text-[12.5px]/[1.5] text-white/92">{meeting.summary}</p>
              </div>
              <div className="flex flex-col gap-1.5">
                <Heading text="Decisions" />
                <Bullets items={meeting.decisions} />
              </div>
              <div className="flex flex-col gap-2">
                <Heading text="Related issues" count={meeting.issues.length} />
                {meeting.issues.map((issue) => (
                  <IssueCard
                    key={issue.id}
                    issue={issue}
                    active={focus === issue.id}
                    post={posts.state[issue.id]}
                    onPost={() => posts.run(issue.id)}
                    onFocus={() => setFocus(issue.id)}
                  />
                ))}
              </div>
              <div className="flex flex-col gap-2">
                <Heading text="Suggested new issues" count={1} />
                <div
                  onMouseEnter={() => setFocus("suggestion")}
                  onFocusCapture={() => setFocus("suggestion")}
                  className={`flex flex-col gap-1.5 border p-3 transition-colors duration-150 ${
                    focus === "suggestion" ? "border-[#b49cff]/50 bg-white/[0.06]" : "border-white/[0.06] bg-white/[0.04]"
                  }`}
                >
                  <span className="text-[13px] font-semibold text-white/92">{meeting.suggestion.title}</span>
                  <p className="text-[12.5px]/[1.45] text-white/58">{meeting.suggestion.description}</p>
                  <span className="flex justify-end pt-0.5">
                    <PostButton state={posts.state.suggestion} idle="Create" busy="Creating…" done="QLQ-24" onClick={() => posts.run("suggestion")} />
                  </span>
                </div>
              </div>
              <span className="font-mono text-[10px] text-white/36">{meeting.signature}</span>
            </div>
          </div>

          <div role="tabpanel" id="after-panel-comment" aria-labelledby="after-tab-comment" hidden={view !== "comment"} className="flex flex-col">
            <div className="flex flex-wrap gap-2 border-b border-rule px-4 py-3">
              {meeting.issues.map((issue) => (
                <button
                  key={issue.id}
                  type="button"
                  aria-pressed={commentIssue.id === issue.id}
                  onClick={() => setFocus(issue.id)}
                  className={`inline-flex h-7 items-center px-2.5 font-mono text-[12px] transition-colors duration-150 ${
                    commentIssue.id === issue.id ? "bg-ink text-surface" : "border border-rule text-ink-soft hover:border-ink/30"
                  }`}
                >
                  {issue.id}
                </button>
              ))}
            </div>
            <pre className="overflow-x-auto p-4 font-mono text-[12.5px]/[1.65] whitespace-pre-wrap text-ink">
              {commentMarkdown(commentIssue)}
            </pre>
          </div>
        </div>
      </div>

      <p className="flex flex-wrap items-center gap-3 font-mono text-[11px] text-mute">
        An example meeting, laid out as in the app. Nothing is sent from this page.
        {/* Always rendered so its line is reserved; hidden (and out of the tab order) until there is something to reset. */}
        <button
          type="button"
          onClick={posts.reset}
          className={`text-ink underline decoration-ink/30 underline-offset-4 ${Object.keys(posts.state).length ? "" : "invisible"}`}
        >
          Reset
        </button>
      </p>
    </section>
  );
}
