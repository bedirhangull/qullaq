import { compact, type RepoStats } from "@/lib/github";
import { repo } from "@/lib/site";
import { Chevron, GitHubMark, PixelEar } from "./icons";

/** Dark closing band: the repository, with live counts from the build. */
export function GitHubBand({ stats }: { stats: RepoStats | null }) {
  const counts = stats?.stars
    ? [
        { label: "Stars", value: compact(stats.stars) },
        { label: "Forks", value: compact(stats.forks) },
        { label: "Open issues", value: compact(stats.openIssues) },
      ]
    : [];

  return (
    <section aria-label="Source on GitHub" className="grain relative isolate overflow-hidden bg-ink text-surface">
      <div className="grid gap-10 px-6 py-16 md:px-12 lg:grid-cols-[1fr_auto] lg:items-end xl:px-8 xl:py-20">
        <div className="flex flex-col gap-6">
          <PixelEar className="h-10 w-[30px] text-[#c9b8ff]" />
          <h2 className="max-w-xl text-[26px]/[1.25] font-medium tracking-[-0.03em] md:text-[32px]/[1.2]">
            Qullaq is built in the open. <span className="text-surface/50">Read the code, file an issue, follow every build.</span>
          </h2>
          <a
            href={repo}
            target="_blank"
            rel="noreferrer"
            className="w-fit font-mono text-[13px] text-surface/60 underline decoration-surface/30 underline-offset-4 transition-colors duration-150 hover:text-surface"
          >
            github.com/bedirhangull/qullaq
          </a>
        </div>

        <div className="flex flex-col gap-6 lg:items-end">
          {counts.length ? (
            <dl className="flex gap-8">
              {counts.map((count) => (
                <div key={count.label} className="flex flex-col gap-1">
                  <dt className="font-mono text-[10px]/3 tracking-[0.04em] text-surface/50 uppercase">{count.label}</dt>
                  <dd className="text-2xl/none font-medium tracking-[-0.03em] tabular-nums">{count.value}</dd>
                </div>
              ))}
            </dl>
          ) : null}
          <div className="flex flex-wrap gap-3">
            <a
              href={repo}
              target="_blank"
              rel="noreferrer"
              className="group inline-flex h-10 items-center gap-2 bg-surface px-4 text-sm font-medium text-ink transition-colors duration-150 hover:bg-white"
            >
              <GitHubMark className="size-4" />
              Star on GitHub
              <Chevron className="size-4 transition-transform duration-100 ease-out group-hover:translate-x-0.5" />
            </a>
            <a
              href={`${repo}/issues/new`}
              target="_blank"
              rel="noreferrer"
              className="inline-flex h-10 items-center border border-surface/25 px-4 text-sm font-medium text-surface transition-colors duration-150 hover:border-surface/60"
            >
              Open an issue
            </a>
          </div>
        </div>
      </div>
    </section>
  );
}
