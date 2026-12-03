// Every piece of copy and data on the page lives here, so the components stay presentational.

export const repo = "https://github.com/bedirhangull/qullaq";
const blob = (path: string) => `${repo}/blob/main/${path}`;
const tree = (path: string) => `${repo}/tree/main/${path}`;

/** Prefixes a public asset with the base path, for builds served from a sub-path. */
export function asset(path: string) {
  return `${process.env.NEXT_PUBLIC_BASE_PATH ?? ""}${path}`;
}

export const site = {
  url: "https://qullaq.com",
  description:
    "Qullaq is an AI meeting note taker that lives in your MacBook's notch, transcribes on your Mac and ties what was said to your Linear issues.",
  download: `${repo}/releases/latest/download/Qullaq.dmg`,
  releases: `${repo}/releases`,
  readme: `${repo}#readme`,
};

export const nav = [
  { label: "Features", href: "#features" },
  { label: "How it works", href: "#pipeline" },
  { label: "Install", href: "#install" },
  { label: "Releases", href: "#releases" },
  { label: "Source", href: repo, external: true },
];

export const sideNav = [
  { id: "pipeline", label: "How it works" },
  { id: "install", label: "Install" },
  { id: "native", label: "Built native" },
  { id: "inside", label: "Inside" },
  { id: "releases", label: "Releases" },
  { id: "faq", label: "Questions" },
  { id: "source", label: "Source" },
];

export type ProductCard = {
  title: string;
  body: string;
  action: string;
  href: string;
  art: string;
  /** Background behind the art while it loads; matches the art's flat field. */
  tint: string;
  /** Art height in the four-column layout, in px; uneven on purpose. */
  artHeight: number;
};

export const productCards: ProductCard[] = [
  {
    title: "Lives in the notch",
    body: "Blends into the hardware notch, and shows a red dot only while it listens.",
    action: "Download for Mac",
    href: site.download,
    art: "/art/card-notch.webp",
    tint: "#2b5bff",
    artHeight: 308,
  },
  {
    title: "Local Whisper",
    body: "Speech becomes text on your Mac. Audio never leaves it.",
    action: "How it stays private",
    href: `${repo}#privacy`,
    art: "/art/card-transcribe.webp",
    tint: "#e2401f",
    artHeight: 400,
  },
  {
    title: "Both sides of the call",
    body: "Your microphone is you, system audio is them. Or listen to the room.",
    action: "Read the docs",
    href: `${repo}#what-it-does`,
    art: "/art/card-voices.webp",
    tint: "#111111",
    artHeight: 216,
  },
  {
    title: "Context for your issues",
    body: "Each part of the meeting, matched to the Linear issue it belongs to.",
    action: "Connect Linear",
    href: `${repo}#linear-login`,
    art: "/art/card-linear.webp",
    tint: "#7b8452",
    artHeight: 330,
  },
];

export const facts = [
  { value: "16 kHz", label: "mono audio" },
  { value: "Core ML", label: "on-device" },
  { value: "0 bytes", label: "audio uploaded" },
  { value: "macOS 15+", label: "required" },
  { value: "M-series", label: "Apple Silicon" },
  { value: "1 click", label: "to post" },
];

export type FigureKind = "detect" | "capture" | "transcribe" | "chunk" | "context" | "writeback";

export type PipelineStep = {
  title: string;
  body: string;
  href: string;
  figure: {
    kind: FigureKind;
    value: string;
    caption: [string, string];
    tone: "cobalt" | "coal" | "mist";
  };
};

export const pipeline: PipelineStep[] = [
  {
    title: "Meeting detection",
    body: "Calendar events and mic in use",
    href: tree("Qullaq/Meeting"),
    figure: { kind: "detect", value: "09:30", caption: ["calendar", "mic in use"], tone: "cobalt" },
  },
  {
    title: "Two-track capture",
    body: "Your microphone and the other side",
    href: tree("Qullaq/Audio"),
    figure: { kind: "capture", value: "2 tracks", caption: ["me", "them"], tone: "coal" },
  },
  {
    title: "Local transcription",
    body: "Whisper on Core ML, offline",
    href: tree("Qullaq/Transcription"),
    figure: { kind: "transcribe", value: "large-v3", caption: ["turbo", "on device"], tone: "mist" },
  },
  {
    title: "Chunking",
    body: "Voice activity splits the talk",
    href: blob("Qullaq/Transcription/SpeechChunker.swift"),
    figure: { kind: "chunk", value: "16 kHz", caption: ["mono", "energy vad"], tone: "coal" },
  },
  {
    title: "Issue context",
    body: "Claude relates each chunk to your issues",
    href: blob("Qullaq/Intelligence/TaskContextExtractor.swift"),
    figure: { kind: "context", value: "map → reduce", caption: ["chunks", "to issues"], tone: "cobalt" },
  },
  {
    title: "Write-back",
    body: "Comments and issues, only on click",
    href: tree("Qullaq/Integrations/Linear"),
    figure: { kind: "writeback", value: "1 click", caption: ["you confirm", "then it posts"], tone: "mist" },
  },
];

export const native = {
  lead: "Built native for the Mac.",
  rest: "Swift, SwiftUI and Core ML, from the notch down to the audio tap.",
  actions: [
    { label: "Read the source", href: repo },
    { label: "See the architecture", href: `${repo}#architecture` },
  ],
  columns: [
    {
      title: "Lives where you look.",
      body: "Closed, it blends into the hardware notch. A red dot and a waveform appear only while it listens.",
    },
    {
      title: "Private by default.",
      body: "Whisper runs on your Mac and no audio file is kept. Only text goes to Claude, when the session ends.",
    },
    {
      title: "Nothing without a click.",
      body: "Qullaq drafts comments and new issues, but nothing reaches Linear until you confirm it.",
    },
  ],
};

export const inside = [
  {
    label: "Tokens per call",
    value: "1.2k",
    title: "650k down to 1.2k tokens per Claude call.",
    meta: "Claude Code, safe mode",
    href: blob("Qullaq/Integrations/Claude/ClaudeCLI.swift"),
    art: "/art/stat-stairs.webp",
  },
  {
    label: "Audio uploaded",
    value: "0 bytes",
    title: "Whisper on Core ML: the whole meeting is transcribed without a network call.",
    meta: "Local transcription",
    href: blob("Qullaq/Transcription/WhisperEngine.swift"),
    art: "/art/stat-chip.webp",
  },
  {
    label: "Sample rate",
    value: "16 kHz",
    title: "Both tracks resampled to 16 kHz mono before Whisper hears them.",
    meta: "Audio pipeline",
    href: blob("Qullaq/Audio/AudioResampler.swift"),
    art: "/art/stat-jump.webp",
  },
];

// Mirrors `gh release list`; every build here was published by the Release workflow.
export const releases = [
  { date: "2026.12.03", title: "Qullaq 0.1.0 (build 10)", chip: "Pre-release", channel: "staging", tag: "staging" },
  { date: "2026.12.03", title: "Qullaq 0.1.0 (build 9)", chip: "Latest", channel: "main", tag: "v0.1.0-build.9" },
  { date: "2026.12.03", title: "Qullaq 0.1.0 (build 6)", chip: "Release", channel: "main", tag: "v0.1.0-build.6" },
  { date: "2026.12.03", title: "Qullaq 0.1.0 (build 4)", chip: "Release", channel: "main", tag: "v0.1.0-build.4" },
].map((release) => ({ ...release, href: `${repo}/releases/tag/${release.tag}` }));

export const source = [
  { title: "Notch panel", area: "Interface", path: "Qullaq/Notch" },
  { title: "Audio capture", area: "Audio", path: "Qullaq/Audio" },
  { title: "Transcription", area: "Audio", path: "Qullaq/Transcription" },
  { title: "Issue context", area: "Intelligence", path: "Qullaq/Intelligence" },
  { title: "Linear client", area: "Integrations", path: "Qullaq/Integrations/Linear" },
  { title: "Claude client", area: "Integrations", path: "Qullaq/Integrations/Claude" },
  { title: "Sessions and Keychain", area: "Storage", path: "Qullaq/Storage" },
].map((row) => ({ ...row, href: tree(row.path) }));

export const footer = {
  tagline: "An ear for your meetings.",
  columns: [
    {
      title: "Product",
      links: [
        { label: "Download", href: site.download },
        { label: "Releases", href: site.releases },
        { label: "Privacy", href: `${repo}#privacy` },
      ],
    },
    {
      title: "Docs",
      links: [
        { label: "Setup", href: `${repo}#setup-development` },
        { label: "Permissions", href: `${repo}#permissions` },
        { label: "Claude login", href: `${repo}#claude-login` },
        { label: "Linear login", href: `${repo}#linear-login` },
      ],
    },
    {
      title: "Source",
      links: [
        { label: "GitHub", href: repo },
        { label: "Architecture", href: `${repo}#architecture` },
        { label: "Branching", href: blob("docs/BRANCHING.md") },
        { label: "Third-party code", href: blob("NOTICE") },
      ],
    },
  ],
  legal: [
    { label: "Checksums", href: `${repo}/releases/latest/download/SHA256SUMS.txt` },
    { label: "CI", href: `${repo}/actions` },
  ],
};

export const install = {
  lead: "Install in a minute.",
  rest: "Download the latest build from CI, or build it yourself from the source.",
  download: {
    steps: [
      { title: "Download Qullaq.dmg", body: "The latest release, built and checked by CI. Apple Silicon, macOS 15 or later." },
      { title: "Drag it into Applications", body: "Open the disk image and drop the ear on the Applications folder." },
      {
        title: "Allow the first launch",
        body: "Builds aren’t notarized yet, so macOS asks once. Click Open Anyway in System Settings → Privacy & Security, or run:",
      },
    ],
    command: "xattr -dr com.apple.quarantine /Applications/Qullaq.app",
  },
  source: {
    requirements: "Apple Silicon, macOS 15+, Xcode 26 and XcodeGen.",
    command: [
      "brew install xcodegen",
      `git clone ${repo}.git && cd qullaq`,
      "cp Configs/Local.xcconfig.example Configs/Local.xcconfig",
      "make run",
    ].join("\n"),
  },
};

export const faq = [
  {
    q: "Does any audio leave my Mac?",
    a: "No. Whisper runs on your Mac and no audio file is kept. When a session ends, only text goes to Claude: the transcript, the meeting title and attendees, and your issues’ titles and summaries.",
  },
  {
    q: "Will it post to Linear on its own?",
    a: "Never. Qullaq drafts a comment per issue and suggests new issues, but every write needs your click.",
  },
  {
    q: "Which Claude account does it use?",
    a: "By default your existing Claude Code login, through the official claude CLI in safe mode with no tools or MCP servers. You can use an Anthropic API key instead; it’s stored in the Keychain.",
  },
  {
    q: "Why does macOS block the first launch?",
    a: "Builds aren’t notarized by Apple yet. Open System Settings → Privacy & Security and click Open Anyway once; every release lists SHA-256 checksums you can verify.",
  },
  {
    q: "What does it need from my Mac?",
    a: "An Apple Silicon Mac on macOS 15 or later, and three permissions: the microphone for your voice, system audio recording for the other side, and the calendar for meeting titles.",
  },
  {
    q: "Can I read the code?",
    a: "Yes, the repository is public on GitHub. A license hasn’t been chosen yet, so all rights are reserved for now; third-party code is listed in NOTICE.",
  },
];
