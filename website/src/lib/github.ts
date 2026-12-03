// Repository facts read from the GitHub API once, at build time (the site is a static export).
// Every call falls back to null or the static list, so a rate limit never breaks the build.
// In CI, GITHUB_TOKEN raises the rate limit; locally the anonymous limit is plenty.

import { releases as fallbackReleases, repo } from "./site";

const api = repo.replace("https://github.com/", "https://api.github.com/repos/");

async function get<T>(path: string): Promise<T | null> {
  try {
    const headers: Record<string, string> = { Accept: "application/vnd.github+json" };
    if (process.env.GITHUB_TOKEN) headers.Authorization = `Bearer ${process.env.GITHUB_TOKEN}`;
    const response = await fetch(`${api}${path}`, { headers, cache: "force-cache" });
    if (!response.ok) return null;
    return (await response.json()) as T;
  } catch {
    return null;
  }
}

export type RepoStats = { stars: number; forks: number; openIssues: number };

export async function getRepoStats(): Promise<RepoStats | null> {
  const data = await get<{ stargazers_count: number; forks_count: number; open_issues_count: number }>("");
  return data ? { stars: data.stargazers_count, forks: data.forks_count, openIssues: data.open_issues_count } : null;
}

export type Release = {
  date: string;
  title: string;
  chip: "Latest" | "Pre-release" | "Release";
  channel: string;
  tag: string;
  href: string;
};

type ApiRelease = {
  tag_name: string;
  name: string | null;
  html_url: string;
  prerelease: boolean;
  draft: boolean;
  published_at: string | null;
};

export async function getReleases(limit = 5): Promise<Release[]> {
  const [list, latest] = await Promise.all([
    get<ApiRelease[]>(`/releases?per_page=${limit + 2}`),
    get<ApiRelease>("/releases/latest"),
  ]);
  if (!list?.length) return fallbackReleases as Release[];
  return list
    .filter((release) => !release.draft)
    .sort((a, b) => (b.published_at ?? "").localeCompare(a.published_at ?? ""))
    .slice(0, limit)
    .map((release) => ({
      date: (release.published_at ?? "").slice(0, 10).replaceAll("-", "."),
      title: release.name ?? release.tag_name,
      chip: release.prerelease ? "Pre-release" : release.tag_name === latest?.tag_name ? "Latest" : "Release",
      channel: release.prerelease ? "staging" : "main",
      tag: release.tag_name,
      href: release.html_url,
    }));
}

/** 1234 → "1.2k" */
export function compact(value: number) {
  return value >= 1000 ? `${(value / 1000).toFixed(value >= 10000 ? 0 : 1)}k` : String(value);
}
