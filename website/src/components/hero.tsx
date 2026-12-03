import { compact } from "@/lib/github";
import { repo, site } from "@/lib/site";
import { Chevron, GitHubMark } from "./icons";
import { NotchDemo } from "./notch-demo";

export function Hero({ stars }: { stars: number | null }) {
  return (
    <section className="grid gap-12 px-6 pt-16 pb-16 md:px-12 md:pt-24 lg:grid-cols-[1fr_minmax(0,460px)] lg:items-center lg:gap-16 lg:pt-28 lg:pb-24 xl:px-8">
      <div className="flex flex-col">
        <p className="flex items-center gap-2 font-mono text-[11px] tracking-[0.04em] text-mute uppercase">
          <span className="inline-block h-[11px] w-1.5 bg-vermilion" />
          macOS notch app · open source
        </p>
        <h1 className="mt-6 text-[30px]/[1.15] font-medium tracking-[-0.032em] text-balance text-ink md:text-[44px]/[1.1]">
          Qullaq hears your meetings and keeps your issues up to date.
        </h1>
        <div className="mt-8 flex max-w-[560px] flex-col gap-5 text-[17px]/[1.5] text-ink-soft">
          <p>
            An ear in your MacBook&rsquo;s notch. It notices when a meeting starts and transcribes it{" "}
            <a className="text-link" href="#privacy">
              on your Mac
            </a>
            , so the audio never leaves your machine.
          </p>
          <p>
            When the meeting ends, it relates what was said to your{" "}
            <a className="text-link" href="#after">
              Linear issues
            </a>
            , each comment ready to post with one click.
          </p>
        </div>

        <div className="mt-10 flex flex-wrap gap-3">
          <a
            href={site.download}
            className="group inline-flex h-11 items-center gap-2 bg-ink px-4 text-[15px] font-medium text-surface transition-colors duration-150 hover:bg-black"
          >
            Download for Mac
            <Chevron className="size-4 transition-transform duration-100 ease-out group-hover:translate-x-0.5" />
          </a>
          <a
            href={repo}
            target="_blank"
            rel="noreferrer"
            className="inline-flex h-11 items-stretch border border-ink/15 text-[15px] font-medium text-ink transition-colors duration-150 hover:border-ink/40"
          >
            <span className="flex items-center gap-2 px-4">
              <GitHubMark className="size-4" />
              Star on GitHub
            </span>
            {stars ? (
              <span className="flex items-center border-l border-ink/15 px-3 font-mono text-[13px] text-ink-soft tabular-nums">
                {compact(stars)}
              </span>
            ) : null}
          </a>
        </div>
        <p className="mt-5 font-mono text-[12px] text-mute">Free · Apple Silicon · macOS 15+ · SHA-256 checksums</p>
      </div>

      <NotchDemo />
    </section>
  );
}
