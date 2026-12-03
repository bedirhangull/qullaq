"use client";

import { useEffect, useState } from "react";
import { sideNav } from "@/lib/site";

/** Sticky section index on wide screens; the section in view gets the ink bar on the frame edge. */
export function SideNav() {
  const [active, setActive] = useState(sideNav[0].id);

  useEffect(() => {
    const sections = sideNav
      .map((item) => document.getElementById(item.id))
      .filter((el): el is HTMLElement => el !== null);
    const observer = new IntersectionObserver(
      (entries) => {
        const visible = entries.filter((e) => e.isIntersecting).sort((a, b) => a.boundingClientRect.top - b.boundingClientRect.top);
        if (visible[0]) setActive(visible[0].target.id);
      },
      { rootMargin: "-30% 0px -60% 0px" },
    );
    sections.forEach((section) => observer.observe(section));
    return () => observer.disconnect();
  }, []);

  return (
    <nav aria-label="On this page" className="sticky top-16 hidden self-start pt-10 xl:block">
      <ul className="flex flex-col">
        {sideNav.map((item) => {
          const isActive = item.id === active;
          return (
            <li key={item.id}>
              <a
                href={`#${item.id}`}
                aria-current={isActive ? "location" : undefined}
                className={`relative -ml-px flex h-9 items-center border-l-2 pl-8 text-sm font-medium transition-colors duration-150 ${
                  isActive ? "border-ink text-ink" : "border-transparent text-mute hover:text-ink-soft"
                }`}
              >
                {item.label}
              </a>
            </li>
          );
        })}
      </ul>
    </nav>
  );
}
