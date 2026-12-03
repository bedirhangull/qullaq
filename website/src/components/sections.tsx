import type { Release } from "@/lib/github";
import { site } from "@/lib/site";
import { ActionLink, SectionTitle } from "./action-link";
import { ArrowUpRight } from "./icons";

/** Changelog: every build CI published, newest first, on a vertical rule with square markers. */
export function Releases({ releases }: { releases: Release[] }) {
  return (
    <section data-reveal id="releases" className="flex scroll-mt-16 flex-col gap-10 border-t border-rule px-6 py-16 md:px-12 xl:px-10 xl:py-20">
      <SectionTitle
        lead="Changelog."
        rest="Every build comes straight from CI: the DMG you download is the one that passed the tests."
        action={<ActionLink href={site.releases}>All releases</ActionLink>}
      />
      <ol className="relative flex flex-col">
        <span aria-hidden="true" className="absolute top-2 bottom-2 left-[5px] w-px bg-rule md:left-[149px]" />
        {releases.map((release, index) => (
          <li key={release.tag} className="relative grid grid-cols-[11px_1fr] gap-x-5 pb-8 last:pb-0 md:grid-cols-[120px_11px_1fr] md:gap-x-[24px]">
            <span className="font-mono text-[12px] leading-6 text-mute tabular-nums max-md:col-start-2 max-md:row-start-2">{release.date}</span>
            <span
              aria-hidden="true"
              className={`relative mt-[7px] size-[11px] max-md:col-start-1 max-md:row-start-1 ${index === 0 ? "bg-ink" : "border border-ink/40 bg-surface"}`}
            />
            <a
              href={release.href}
              target="_blank"
              rel="noreferrer"
              className="group flex flex-wrap items-center gap-x-3 gap-y-1 max-md:col-start-2 max-md:row-start-1"
            >
              <span className="text-[15px] leading-6 font-medium text-ink group-hover:underline">{release.title}</span>
              <span
                className={`inline-flex h-5 items-center px-1.5 font-mono text-[10.5px] tracking-[0.04em] uppercase ${
                  release.chip === "Latest"
                    ? "bg-ink text-surface"
                    : release.chip === "Pre-release"
                      ? "border border-dashed border-ink/30 text-ink-soft"
                      : "bg-chip text-ink-soft"
                }`}
              >
                {release.chip}
              </span>
              <span className="font-mono text-[12px] text-mute">{release.channel}</span>
              <ArrowUpRight className="size-3.5 text-mute opacity-0 transition-opacity duration-150 group-hover:opacity-100" />
            </a>
          </li>
        ))}
      </ol>
    </section>
  );
}
