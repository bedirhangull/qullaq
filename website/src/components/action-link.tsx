import type { ReactNode } from "react";
import { Chevron } from "./icons";

/** "Read the docs ›" style link: underline on hover, chevron nudges right. */
export function ActionLink({
  href,
  children,
  className = "",
}: {
  href: string;
  children: ReactNode;
  className?: string;
}) {
  const external = href.startsWith("http");
  return (
    <a
      href={href}
      {...(external ? { target: "_blank", rel: "noreferrer" } : {})}
      className={`group/action inline-flex items-center gap-1 text-sm/5 font-medium tracking-[-0.01em] text-ink ${className}`}
    >
      <span className="hover-underline">{children}</span>
      <Chevron className="size-4 transition-transform duration-100 ease-out group-hover/action:translate-x-0.5" />
    </a>
  );
}

/** Two-tone section heading: the lead in ink, the rest in grey. */
export function SectionTitle({ lead, rest, action }: { lead: string; rest?: string; action?: ReactNode }) {
  return (
    <div className="flex flex-col gap-6 sm:flex-row sm:items-start sm:justify-between">
      <h2 className="max-w-3xl text-[22px]/[1.3] font-medium tracking-[-0.03em] text-balance text-ink md:text-2xl/[1.3]">
        {lead} {rest ? <span className="text-mute">{rest}</span> : null}
      </h2>
      {action ? <div className="shrink-0 sm:pt-1.5">{action}</div> : null}
    </div>
  );
}
