import { privacy } from "@/lib/site";
import { SectionTitle } from "./action-link";

/** Each part of a meeting against where it goes; the "On your Mac" column is the dark one. */
export function Privacy() {
  return (
    <section data-reveal id="privacy" className="flex scroll-mt-16 flex-col gap-10 border-t border-rule px-6 py-16 md:px-12 xl:px-10 xl:py-20">
      <SectionTitle lead={privacy.lead} rest={privacy.rest} />

      {/* Wide: a table. Narrow: one block per row. */}
      <table className="w-full border-collapse text-left max-md:hidden">
        <thead>
          <tr className="font-mono text-[11px] tracking-[0.04em] uppercase">
            <th scope="col" className="w-[28%] pb-3 font-normal text-mute">
              Part of the meeting
            </th>
            {privacy.columns.map((column, index) => (
              <th
                key={column}
                scope="col"
                className={`w-[24%] px-4 pt-3 pb-3 font-normal ${index === 0 ? "bg-ink text-surface/70" : "text-mute"}`}
              >
                {column}
              </th>
            ))}
          </tr>
        </thead>
        <tbody>
          {privacy.rows.map((row) => (
            <tr key={row.item} className="border-t border-rule">
              <th scope="row" className="py-4 pr-4 align-top text-[15px] font-medium text-ink">
                {row.item}
              </th>
              {row.cells.map((cell, index) => (
                <td
                  key={index}
                  className={`px-4 py-4 align-top text-[14px]/[1.45] ${
                    index === 0 ? "border-t border-white/10 bg-ink text-surface" : cell === "Never" ? "text-mute" : "text-ink-soft"
                  }`}
                >
                  {cell === "Never" ? <span className="font-mono text-[12px] tracking-[0.04em] uppercase">Never</span> : cell}
                </td>
              ))}
            </tr>
          ))}
        </tbody>
      </table>

      <ul className="flex flex-col border-t border-rule md:hidden">
        {privacy.rows.map((row) => (
          <li key={row.item} className="flex flex-col gap-3 border-b border-rule py-5">
            <span className="text-[15px] font-medium text-ink">{row.item}</span>
            <dl className="grid grid-cols-[112px_1fr] gap-x-3 gap-y-1.5 text-[14px]">
              {row.cells.map((cell, index) => (
                <div key={index} className="contents">
                  <dt className="font-mono text-[11px] leading-5 tracking-[0.04em] text-mute uppercase">{privacy.columns[index]}</dt>
                  <dd className={index === 0 ? "text-ink" : "text-ink-soft"}>{cell}</dd>
                </div>
              ))}
            </dl>
          </li>
        ))}
      </ul>

      <p className="max-w-[72ch] text-[14px]/[1.55] text-mute">{privacy.note}</p>
    </section>
  );
}
