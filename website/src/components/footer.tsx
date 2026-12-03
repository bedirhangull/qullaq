import { footer, repo } from "@/lib/site";
import { GitHubMark, PixelEar } from "./icons";

export function Footer() {
  const external = (href: string) => (href.startsWith("http") ? { target: "_blank", rel: "noreferrer" } : {});
  return (
    <footer className="border-t border-rule px-6 pt-10 pb-8 md:px-12 xl:px-8">
      <div className="grid gap-10 md:grid-cols-4 xl:grid-cols-[221px_repeat(3,252px)] xl:gap-x-0">
        <div className="flex flex-col gap-4">
          <PixelEar className="h-8 w-6 text-ink" />
          <p className="max-w-40 text-sm/5 text-mute">{footer.tagline}</p>
        </div>
        {footer.columns.map((column) => (
          <div key={column.title} className="flex flex-col gap-3">
            <h2 className="text-sm/6 font-medium text-ink">{column.title}</h2>
            <ul className="flex flex-col">
              {column.links.map((link) => (
                <li key={link.label}>
                  <a
                    href={link.href}
                    {...external(link.href)}
                    className="inline-flex h-8 items-center text-sm font-medium text-ink-soft transition-colors duration-150 hover:text-ink"
                  >
                    {link.label}
                  </a>
                </li>
              ))}
            </ul>
          </div>
        ))}
      </div>

      <div className="mt-16 flex flex-col gap-4 text-[13px] text-mute md:flex-row md:items-center md:justify-between xl:grid xl:grid-cols-[221px_1fr_auto] xl:gap-0">
        <p>© 2026 Qullaq</p>
        <ul className="flex gap-6">
          {footer.legal.map((link) => (
            <li key={link.label}>
              <a href={link.href} {...external(link.href)} className="transition-colors duration-150 hover:text-ink">
                {link.label}
              </a>
            </li>
          ))}
        </ul>
        <a href={repo} target="_blank" rel="noreferrer" aria-label="Qullaq on GitHub" className="text-ink-soft transition-colors duration-150 hover:text-ink">
          <GitHubMark className="size-[18px]" />
        </a>
      </div>
    </footer>
  );
}
