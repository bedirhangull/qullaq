import type { CSSProperties } from "react";
import { asset, productCards } from "@/lib/site";
import { ActionLink } from "./action-link";
import { ArrowUpRight } from "./icons";

/** Four products in a row on wide screens, each with its own art height; two, then one, below. */
export function ProductCards() {
  return (
    <section id="features" aria-label="Features" className="scroll-mt-16">
      <ul className="grid px-6 md:grid-cols-2 md:px-0 xl:grid-cols-4">
        {productCards.map((card, index) => (
          <li
            key={card.title}
            className={`flex flex-col border-rule max-md:border-t max-md:first:border-t-0 md:odd:border-r xl:border-r xl:last:border-r-0 ${
              index > 1 ? "md:border-t xl:border-t-0" : ""
            }`}
          >
            <a href={card.href} target="_blank" rel="noreferrer" className="group flex flex-1 flex-col max-md:pt-10 max-md:first:pt-0">
              <div
                className="grain relative isolate h-60 overflow-hidden xl:h-(--art-height)"
                style={{ "--art-height": `${card.artHeight}px`, backgroundColor: card.tint } as CSSProperties}
              >
                {/* eslint-disable-next-line @next/next/no-img-element */}
                <img
                  src={asset(card.art)}
                  alt=""
                  width={1024}
                  height={1024}
                  loading={index < 2 ? "eager" : "lazy"}
                  decoding="async"
                  className="absolute inset-0 size-full object-cover transition-transform duration-500 ease-(--ease-out-strong) group-hover:scale-[1.02] motion-reduce:transition-none motion-reduce:group-hover:scale-100"
                />
              </div>
              <div className="flex flex-col gap-2 pt-6 pb-10 md:pr-20 md:pl-8">
                <h3 className="flex items-center gap-2 text-lg/[1.4] font-medium tracking-[-0.02em] text-ink">
                  {card.title}
                  <ArrowUpRight className="size-4 text-mute transition-transform duration-100 ease-out group-hover:translate-x-0.5 group-hover:-translate-y-0.5" />
                </h3>
                <p className="text-base/[1.5] font-medium tracking-[-0.01em] text-pretty text-mute">{card.body}</p>
              </div>
            </a>
            <div className="pb-10 md:pl-8">
              <ActionLink href={card.href}>{card.action}</ActionLink>
            </div>
          </li>
        ))}
      </ul>
    </section>
  );
}
