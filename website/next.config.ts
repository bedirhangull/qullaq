import type { NextConfig } from "next";

// Static export: `npm run build` writes plain HTML/CSS/JS to out/, ready for any static host.
// Set BASE_PATH (e.g. "/qullaq") when the site is served from a sub-path such as GitHub Pages.
// Cache Components and Partial Prefetching are not supported with static exports.
const basePath = process.env.BASE_PATH ?? "";

const nextConfig: NextConfig = {
  output: "export",
  basePath,
  env: { NEXT_PUBLIC_BASE_PATH: basePath },
  images: { unoptimized: true },
  turbopack: {
    rules: {
      "*.css": {
        loaders: ["@tailwindcss/turbopack"],
        as: "*.css",
      },
    },
  },
};

export default nextConfig;
