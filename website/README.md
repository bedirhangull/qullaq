# qullaq.com

The Qullaq landing page: Next.js 16 with Tailwind CSS 4, exported as a static site and served by GitHub Pages.

```bash
npm install
npm run dev     # http://localhost:3000
npm run build   # static export in out/
```

- All copy and links live in `src/lib/site.ts`.
- `src/lib/github.ts` reads the release list and repository counts from the GitHub API at build time. If the API is unreachable it falls back to the static list in `site.ts`, so the build never fails on it.
- The art is drawn live by `src/components/dither-art.tsx`: small WebGL scenes with 8×8 Bayer ordered dithering, paused off screen and frozen for reduced motion.
- The demos (`notch-demo.tsx`, `after-demo.tsx`) use the app's own Turkish labels and one example meeting from `src/lib/meeting.ts`; keep them in step with `Qullaq/UI/Views`.
- `.github/workflows/website.yml` deploys on every push to `main` that touches `website/`, after each Release run, and once a day.
- For a project-page preview under a sub-path, build with `BASE_PATH=/qullaq npm run build`.
