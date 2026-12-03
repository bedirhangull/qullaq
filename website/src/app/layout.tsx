import type { Metadata, Viewport } from "next";
import { IBM_Plex_Mono, Instrument_Sans } from "next/font/google";
import { asset, site } from "@/lib/site";
import "./globals.css";

const instrument = Instrument_Sans({
  variable: "--font-instrument",
  subsets: ["latin"],
  weight: ["400", "500", "600"],
});

const plexMono = IBM_Plex_Mono({
  variable: "--font-plex-mono",
  subsets: ["latin"],
  weight: ["400", "500"],
});

export const metadata: Metadata = {
  metadataBase: new URL(site.url),
  title: "Qullaq · An ear in your MacBook's notch",
  description: site.description,
  icons: { icon: asset("/logo.png"), apple: asset("/logo.png") },
  openGraph: {
    title: "Qullaq",
    description: site.description,
    images: [{ url: asset("/og.png"), width: 1200, height: 630 }],
  },
};

export const viewport: Viewport = {
  themeColor: "#fdfdfc",
};

export default function RootLayout({ children }: LayoutProps<"/">) {
  return (
    <html lang="en" className={`${instrument.variable} ${plexMono.variable}`}>
      <body className="min-h-svh">{children}</body>
    </html>
  );
}
