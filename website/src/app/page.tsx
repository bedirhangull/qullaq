import { Faq } from "@/components/faq";
import { FactStrip } from "@/components/fact-strip";
import { Footer } from "@/components/footer";
import { GitHubBand } from "@/components/github-band";
import { Header } from "@/components/header";
import { Hero } from "@/components/hero";
import { Install } from "@/components/install";
import { Pipeline } from "@/components/pipeline";
import { ProductCards } from "@/components/product-cards";
import { Inside, Native, Releases, Source } from "@/components/sections";
import { SideNav } from "@/components/side-nav";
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
        <FactStrip />
        <div className="border-t border-rule xl:grid xl:grid-cols-[213px_1fr]">
          <SideNav />
          <div className="min-w-0 border-rule xl:border-l">
            <Pipeline />
            <Install />
            <Native />
            <Inside />
            <Releases releases={releases} />
            <Faq />
            <Source />
          </div>
        </div>
        <GitHubBand stats={stats} />
      </main>
      <Footer />
    </div>
  );
}
