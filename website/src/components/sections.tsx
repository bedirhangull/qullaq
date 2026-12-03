import type { Release } from "@/lib/github";
import { asset, inside, native, repo, site, source } from "@/lib/site";
import { ActionLink, SectionTitle } from "./action-link";
import { Chevron } from "./icons";

const sectionPad = "px-6 py-16 md:px-12 xl:px-10 xl:py-20";

export function Native() {
  return (
    <section id="native" className="scroll-mt-16 border-t border-rule">
      <div className={`flex flex-col gap-12 ${sectionPad} xl:pb-16`}>
        <SectionTitle lead={native.lead} rest={native.rest} />
        <div className="flex flex-wrap gap-x-8 gap-y-3">
          {native.actions.map((action) => (
            <ActionLink key={action.label} href={action.href}>
              {action.label}
            </ActionLink>
          ))}
        </div>
      </div>
      <ul className="grid border-t border-rule md:grid-cols-3">
        {native.columns.map((column) => (
          <li
            key={column.title}
            className="flex flex-col gap-2 border-rule px-6 py-10 max-md:border-t max-md:first:border-t-0 md:border-l md:px-10 md:first:border-l-0"
          >
            <h3 className="text-lg/[1.4] font-medium tracking-[-0.02em] text-ink">{column.title}</h3>
            <p className="text-base/[1.5] font-medium tracking-[-0.01em] text-pretty text-mute">{column.body}</p>
          </li>
        ))}
      </ul>
    </section>
  );
}

export function Inside() {
  return (
    <section id="inside" className={`flex scroll-mt-16 flex-col gap-12 border-t border-rule ${sectionPad}`}>
      <SectionTitle lead="Inside Qullaq." rest="Real numbers from building it, measured on the pipeline that ships." />
      <ul className="grid items-start gap-x-6 gap-y-12 md:grid-cols-3">
        {inside.map((card, index) => (
          <li key={card.label} className={index === 1 ? "md:mt-16" : ""}>
            <a href={card.href} target="_blank" rel="noreferrer" className="group flex flex-col gap-4">
              <div className={`relative overflow-hidden bg-cobalt text-white ${index === 1 ? "aspect-[313/280]" : "aspect-[313/182]"}`}>
                {/* eslint-disable-next-line @next/next/no-img-element */}
                <img
                  src={asset(card.art)}
                  alt=""
                  width={1200}
                  height={896}
                  loading="lazy"
                  decoding="async"
                  className="absolute inset-0 size-full object-cover object-right transition-transform duration-500 ease-(--ease-out-strong) group-hover:scale-[1.03] motion-reduce:transition-none motion-reduce:group-hover:scale-100"
                />
                <div className="absolute inset-2.5 border border-white/25" />
                <p className="absolute top-5 left-5 flex items-center gap-1.5 bg-cobalt pr-1.5 font-mono text-[10px]/3 tracking-[0.04em] uppercase">
                  <span className="inline-block h-[11px] w-1.5 bg-white" />
                  {card.label}
                </p>
                <p className="absolute bottom-4 left-5 text-2xl/none font-medium tracking-[-0.03em]">{card.value}</p>
              </div>
              <div className="flex flex-col gap-1">
                <h3 className="inline text-base/[1.4] font-medium text-ink">
                  {card.title}
                  <Chevron className="ml-1 inline size-4 align-[-3px] text-mute transition-transform duration-100 ease-out group-hover:translate-x-0.5" />
                </h3>
                <p className="text-sm/5 font-medium text-mute">{card.meta}</p>
              </div>
            </a>
          </li>
        ))}
      </ul>
    </section>
  );
}

export function Releases({ releases }: { releases: Release[] }) {
  return (
    <section id="releases" className={`flex scroll-mt-16 flex-col gap-12 border-t border-rule ${sectionPad}`}>
      <SectionTitle
        lead="Releases."
        rest="Every build comes straight from CI."
        action={<ActionLink href={site.releases}>See all releases</ActionLink>}
      />
      <ul className="flex flex-col">
        {releases.map((release) => (
          <li key={release.tag} className="border-b border-rule last:border-b-0">
            <a
              href={release.href}
              target="_blank"
              rel="noreferrer"
              className="group grid min-h-14 grid-cols-[1fr_16px] items-center gap-x-4 gap-y-1 py-3 md:grid-cols-[136px_1fr_200px_160px_16px] md:py-0"
            >
              <span className="text-sm text-mute tabular-nums max-md:order-2 max-md:col-span-2">{release.date}</span>
              <span className="text-[15px] font-medium text-ink">{release.title}</span>
              <span className="hidden md:block">
                <span
                  className={`inline-flex h-5 items-center px-1.5 font-mono text-[11px] tracking-[0.04em] uppercase ${
                    release.chip === "Latest"
                      ? "bg-ink text-surface"
                      : release.chip === "Pre-release"
                        ? "border border-dashed border-ink/30 text-ink-soft"
                        : "bg-chip text-ink-soft"
                  }`}
                >
                  {release.chip}
                </span>
              </span>
              <span className="hidden font-mono text-[13px] text-mute md:block">{release.channel}</span>
              <Chevron className="size-4 text-mute transition-[translate,color] duration-100 ease-out group-hover:translate-x-0.5 group-hover:text-ink max-md:row-start-1 max-md:col-start-2" />
            </a>
          </li>
        ))}
      </ul>
    </section>
  );
}

export function Source() {
  return (
    <section id="source" className={`flex scroll-mt-16 flex-col gap-12 border-t border-rule ${sectionPad}`}>
      <SectionTitle
        lead="Read the source."
        rest="Every part of the ear, one folder at a time."
        action={<ActionLink href={repo}>Browse on GitHub</ActionLink>}
      />
      <ul className="flex flex-col">
        {source.map((row) => (
          <li key={row.path} className="border-b border-rule last:border-b-0">
            <a
              href={row.href}
              target="_blank"
              rel="noreferrer"
              className="group grid min-h-14 grid-cols-[1fr_auto] items-center gap-x-4 gap-y-1 py-3 text-mute transition-colors duration-150 hover:text-ink md:grid-cols-[1fr_200px_1fr_auto] md:py-0"
            >
              <span className="text-[15px] font-medium">{row.title}</span>
              <span className="hidden text-[15px] md:block">{row.area}</span>
              <span className="font-mono text-[13px] max-md:order-3 max-md:col-span-2">{row.path}</span>
              <span className="inline-flex items-center gap-1 text-sm font-medium">
                <span className="opacity-0 transition-opacity duration-150 group-hover:opacity-100 group-focus-visible:opacity-100 max-md:hidden">View</span>
                <Chevron className="size-4 transition-transform duration-100 ease-out group-hover:translate-x-0.5" />
              </span>
            </a>
          </li>
        ))}
      </ul>
    </section>
  );
}
