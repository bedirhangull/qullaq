import { facts } from "@/lib/site";

/** A quiet strip of numbers between the product cards and the rest of the page. */
export function FactStrip() {
  return (
    <section aria-label="At a glance" className="border-t border-rule px-6 py-12 md:px-12 xl:px-8">
      <ul className="grid grid-cols-2 gap-y-10 sm:grid-cols-3 xl:grid-cols-6">
        {facts.map((fact) => (
          <li key={fact.label} className="group flex flex-col items-center gap-1 text-center">
            <span className="text-[22px]/none font-semibold tracking-[-0.04em] text-mute/80 transition-colors duration-150 group-hover:text-ink">
              {fact.value}
            </span>
            <span className="font-mono text-[10px]/3 tracking-[0.04em] text-mute uppercase">{fact.label}</span>
          </li>
        ))}
      </ul>
    </section>
  );
}
