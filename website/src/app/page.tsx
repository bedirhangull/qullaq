import { AfterDemo } from "@/components/after-demo";
import { Compare } from "@/components/compare";
import { Faq } from "@/components/faq";
import { Footer } from "@/components/footer";
import { GitHubBand } from "@/components/github-band";
import { Header } from "@/components/header";
import { Hero } from "@/components/hero";
import { Install } from "@/components/install";
import { Native } from "@/components/native";
import { Pipeline } from "@/components/pipeline";
import { Privacy } from "@/components/privacy";
import { ProductCards } from "@/components/product-cards";
import { Reveal } from "@/components/reveal";
import { Releases } from "@/components/sections";
import { SideNav } from "@/components/side-nav";
import { SourceExplorer } from "@/components/source-explorer";
import { getReleases, getRepoStats } from "@/lib/github";

export default async function Home() {
  const [stats, releases] = await Promise.all([getRepoStats(), getReleases()]);
  const stars = stats?.stars ?? null;

  return (
    <div id="top" className="mx-auto flex min-h-svh w-full max-w-7xl flex-col border-rule lg:border-x">
      <Header stars={stars} />
      <main className="flex-1">
        <Hero stars={stars} />
        <ProductCards />
        <Compare />
        <div className="border-t border-rule xl:grid xl:grid-cols-[213px_1fr]">
          <SideNav />
          <div className="min-w-0 border-rule xl:border-l">
            <Pipeline />
            <AfterDemo />
            <Privacy />
            <Native />
            <Install />
            <Releases releases={releases} />
            <Faq />
            <SourceExplorer />
          </div>
        </div>
        <GitHubBand stats={stats} />
      </main>
      <Footer />
      <Reveal />
    </div>
  );
}
