import { faq } from "@/lib/site";
import { SectionTitle } from "./action-link";

/** Native <details> rows: keyboard and screen-reader friendly with no script. */
export function Faq() {
  return (
    <section data-reveal id="faq" className="flex scroll-mt-16 flex-col gap-10 border-t border-rule px-6 py-16 md:px-12 xl:px-10 xl:py-20">
      <SectionTitle lead="Questions." rest="The short answers, before you let an ear into your meetings." />
      <div className="flex flex-col border-t border-rule">
        {faq.map((item) => (
          <details key={item.q} className="disclosure group border-b border-rule">
            <summary className="flex min-h-14 cursor-pointer list-none items-center justify-between gap-6 py-4 text-base font-medium text-ink [&::-webkit-details-marker]:hidden">
              {item.q}
              <svg viewBox="0 0 16 16" className="size-4 shrink-0 text-mute transition-transform duration-200 ease-(--ease-out-strong) group-open:rotate-45" aria-hidden="true">
                <path d="M8 3v10M3 8h10" stroke="currentColor" strokeWidth="1.5" />
              </svg>
            </summary>
            <p className="max-w-[68ch] pb-6 text-[15px]/[1.6] text-mute">{item.a}</p>
          </details>
        ))}
      </div>
    </section>
  );
}
