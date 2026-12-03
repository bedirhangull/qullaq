import { compare } from "@/lib/site";

/** Taking notes yourself against letting the notch do it: two tracks of five steps, a hatched rail between. */
export function Compare() {
  return (
    <section data-reveal id="why" aria-labelledby="why-title" className="scroll-mt-16 border-t border-rule">
      <div className="flex flex-col gap-4 px-6 py-14 md:px-12 xl:px-8 xl:py-16">
        <p className="font-mono text-[11px] tracking-[0.04em] text-mute uppercase">Why it exists</p>
        <h2 id="why-title" className="max-w-3xl text-[26px]/[1.25] font-medium tracking-[-0.03em] text-balance text-ink md:text-[32px]/[1.2]">
          {compare.lead} <span className="text-mute">{compare.rest}</span>
        </h2>
      </div>

      <div className="grid border-t border-rule md:grid-cols-[1fr_44px_1fr]">
        {[compare.before, null, compare.after].map((track, column) =>
          track === null ? (
            <div
              key="rail"
              aria-hidden="true"
              className="hidden items-center justify-center border-x border-rule bg-[repeating-linear-gradient(135deg,var(--color-rule)_0_1px,transparent_1px_7px)] md:flex"
            >
              <span className="bg-surface px-1 py-2 font-mono text-[11px] text-mute [writing-mode:vertical-rl]">VS</span>
            </div>
          ) : (
            <div key={track.title} className={`flex flex-col ${column === 2 ? "max-md:border-t max-md:border-rule" : ""}`}>
              <h3 className="flex h-14 items-center border-b border-rule px-6 text-[17px] font-medium tracking-[-0.02em] text-ink md:px-8">
                {track.title}
              </h3>
              <ol className="flex flex-1 flex-col gap-5 px-6 py-8 md:px-8">
                {track.steps.map((step, index) => (
                  <li key={step.title} className="grid grid-cols-[28px_1fr] gap-x-4">
                    <span
                      className={`flex size-7 items-center justify-center font-mono text-[12px] ${
                        column === 2 ? "bg-ink text-surface" : "border border-rule text-mute"
                      }`}
                    >
                      {index + 1}
                    </span>
                    <span className="flex flex-col gap-0.5">
                      <span className="text-[15px] font-medium text-ink">
                        {step.title}
                        {"ui" in step ? (
                          <span className="ml-2 inline-flex h-5 items-center bg-coal px-1.5 align-[2px] text-[11px] font-medium text-white/90">
                            {String(step.ui)}
                          </span>
                        ) : null}
                      </span>
                      <span className="text-[14px]/[1.45] text-mute">{step.body}</span>
                    </span>
                  </li>
                ))}
              </ol>
              <p
                className={`flex min-h-14 items-center px-6 py-3 text-[14px] font-medium md:px-8 ${
                  column === 2 ? "bg-ink text-surface" : "border-t border-rule bg-chip text-ink-soft"
                }`}
              >
                {track.result}
              </p>
            </div>
          ),
        )}
      </div>
    </section>
  );
}
