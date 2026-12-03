import { productCards } from "@/lib/site";
import { ActionLink } from "./action-link";
import { DitherArt } from "./dither-art";

/** Four features, each with a live dither scene and the label it carries in the app. */
export function ProductCards() {
  return (
    <section id="features" aria-label="Features" className="scroll-mt-16 border-t border-rule">
      <ul className="grid md:grid-cols-2 xl:grid-cols-4">
        {productCards.map((card, index) => {
          return (
            <li
              key={card.title}
              className={`flex flex-col border-rule max-md:border-t max-md:first:border-t-0 md:odd:border-r xl:border-r xl:last:border-r-0 ${
                index > 1 ? "md:border-t xl:border-t-0" : ""
              }`}
            >
              <div className="flex h-10 items-center justify-between border-b border-rule px-6 font-mono text-[11px] tracking-[0.04em] text-mute uppercase md:px-8 xl:px-6">
                <span>{String(index + 1).padStart(2, "0")}</span>
                <span>{card.scene}</span>
              </div>
              <DitherArt scene={card.scene} bg={card.tint} className="block aspect-[4/3] w-full" />
              <div className="flex flex-1 flex-col gap-3 px-6 pt-6 pb-8 md:px-8 xl:px-6">
                <h3 className="text-lg/[1.4] font-medium tracking-[-0.02em] text-ink">{card.title}</h3>
                <p className="text-base/[1.5] font-medium tracking-[-0.01em] text-pretty text-mute">{card.body}</p>
                <p className="mt-auto flex flex-wrap items-center gap-x-2 gap-y-1 pt-3">
                  <span className="inline-flex h-6 items-center gap-1.5 bg-coal px-2 text-[12px] font-medium text-white/90">
                    {card.ui.recording ? <span className="size-1.5 rounded-full bg-[#ff453a]" /> : null}
                    <span lang="tr">{card.ui.label}</span>
                  </span>
                  <span className="font-mono text-[11px] text-mute">{card.ui.meaning}</span>
                </p>
              </div>
              <div className="px-6 pb-10 md:px-8 xl:px-6">
                <ActionLink href={card.href}>
                  {card.action}
                </ActionLink>
              </div>
            </li>
          );
        })}
      </ul>
    </section>
  );
}
