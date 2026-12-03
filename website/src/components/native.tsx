import { native } from "@/lib/site";
import { ActionLink, SectionTitle } from "./action-link";
import { DitherArt } from "./dither-art";
import { Chevron } from "./icons";

/**
 * Bento of engineering facts: three numbers with a dither scene each, two plain cells between.
 * Hairlines come from the 1px gap over a rule-coloured background.
 */
export function Native() {
  return (
    <section data-reveal id="native" className="flex scroll-mt-16 flex-col gap-10 border-t border-rule px-6 py-16 md:px-12 xl:px-10 xl:py-20">
      <SectionTitle
        lead={native.lead}
        rest={native.rest}
        action={
          <div className="flex gap-6">
            {native.actions.map((action) => (
              <ActionLink key={action.label} href={action.href}>
                {action.label}
              </ActionLink>
            ))}
          </div>
        }
      />

      <ul className="grid gap-px border border-rule bg-rule md:grid-cols-6">
        {native.cells.map((cell, index) => {
          // Row 1: art (4) + text (2). Row 2: art (3) + art (3). Row 3: text (6), shown between.
          const span = ["md:col-span-4", "md:col-span-2", "md:col-span-3", "md:col-span-6 md:order-last", "md:col-span-3"][index];
          return (
            <li key={index} className={`bg-surface ${span}`}>
              <a href={cell.href} target="_blank" rel="noreferrer" className="group flex h-full flex-col">
                {cell.kind === "art" ? (
                  <>
                    <div className="relative">
                      <DitherArt scene={cell.scene} bg={cell.tint} className={`block w-full ${index === 0 ? "aspect-[16/8]" : "aspect-[16/9]"}`} />
                      <p className="absolute top-4 left-4 flex items-center gap-1.5 bg-black/70 px-1.5 py-1 font-mono text-[10px]/3 tracking-[0.04em] text-white uppercase">
                        {cell.label}
                      </p>
                      <p className="absolute bottom-4 left-4 bg-black/70 px-2 py-1 text-[28px]/none font-medium tracking-[-0.03em] text-white">{cell.value}</p>
                    </div>
                    <p className="flex flex-1 items-start justify-between gap-4 p-5 text-[14px]/[1.5] text-mute">
                      {cell.body}
                      <Chevron className="mt-0.5 size-4 shrink-0 text-mute transition-transform duration-100 ease-out group-hover:translate-x-0.5 group-hover:text-ink" />
                    </p>
                  </>
                ) : (
                  <div className="flex h-full flex-col justify-between gap-6 p-6">
                    <span className="font-mono text-[11px] tracking-[0.04em] text-mute uppercase">{index === 1 ? "Audio" : "Analysis"}</span>
                    <span className="flex flex-col gap-2">
                      <span className="flex items-center justify-between text-lg/[1.35] font-medium tracking-[-0.02em] text-ink">
                        {cell.title}
                        <Chevron className="size-4 shrink-0 text-mute transition-transform duration-100 ease-out group-hover:translate-x-0.5 group-hover:text-ink" />
                      </span>
                      <span className="text-[14px]/[1.5] text-mute">{cell.body}</span>
                    </span>
                  </div>
                )}
              </a>
            </li>
          );
        })}
      </ul>
    </section>
  );
}
