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
  { label: "Privacy", href: "#privacy" },
  { label: "Install", href: "#install" },
  { label: "Source", href: repo, external: true },
];

export const sideNav = [
  { id: "pipeline", label: "How it works" },
  { id: "after", label: "After the call" },
  { id: "privacy", label: "Privacy" },
  { id: "native", label: "Built native" },
  { id: "install", label: "Install" },
  { id: "releases", label: "Changelog" },
  { id: "faq", label: "Questions" },
  { id: "source", label: "Source" },
];

export type ProductCard = {
  title: string;
  body: string;
  /** The label this feature carries in the app (the interface is Turkish), with its English meaning. */
  ui: { label: string; meaning: string; recording?: boolean };
  action: string;
  href: string;
  scene: "notch" | "whisper" | "voices" | "issues";
  tint: string;
};

export const productCards: ProductCard[] = [
  {
    title: "Lives in the notch",
    body: "Closed, it is part of the notch. A red dot and a waveform show only while it listens.",
    ui: { label: "Dinliyor", meaning: "Listening", recording: true },
    action: "Download for Mac",
    href: site.download,
    scene: "notch",
    tint: "#2b5bff",
  },
  {
    title: "Whisper on your Mac",
    body: "Large v3 Turbo runs on the Neural Engine. Speech becomes text locally and the audio is never uploaded.",
    ui: { label: "Large v3 Turbo · ~1,6 GB", meaning: "Downloaded once" },
    action: "Where your data goes",
    href: "#privacy",
    scene: "whisper",
    tint: "#e2401f",
  },
  {
    title: "Both sides, or the room",
    body: "A meeting is two tracks: your mic and the system audio. For a talk across the table, it listens with the mic alone.",
    ui: { label: "Toplantıyı dinle · Ortamı dinle", meaning: "Listen to the meeting · to the room" },
    action: "Read the docs",
    href: `${repo}#what-it-does`,
    scene: "voices",
    tint: "#111111",
  },
  {
    title: "Context for your issues",
    body: "When it ends, Claude matches what was said to your open Linear issues and drafts a comment for each one.",
    ui: { label: "Yorum olarak ekle", meaning: "Add as comment" },
    action: "See a meeting",
    href: "#after",
    scene: "issues",
    tint: "#7b8452",
  },
];

export const compare = {
  lead: "Stay in the conversation.",
  rest: "Qullaq takes the notes, finds the issues they belong to, and waits for your click.",
  before: {
    title: "Taking notes yourself",
    steps: [
      { title: "Open a doc beside the call", body: "Half the screen for the meeting, half for your notes." },
      { title: "Type while people talk", body: "You miss what is said while you write down the last thing." },
      { title: "Clean the notes up afterwards", body: "Turn fragments into something your team can read." },
      { title: "Find the issues it touched", body: "Search Linear for every topic that came up." },
      { title: "Paste into each one", body: "Copy decisions and to-dos into every issue by hand." },
    ],
    result: "Your attention on the doc, and the paperwork after the call.",
  },
  after: {
    title: "With Qullaq",
    steps: [
      { title: "The notch notices the meeting", body: "A calendar event starts, or another app starts using the mic.", ui: "Toplantıyı dinle" },
      { title: "You just talk", body: "Your mic and the other side are transcribed on your Mac as you go." },
      { title: "End it with one button", body: "Claude reads the transcript against your open Linear issues.", ui: "Bitir ve analiz et" },
      { title: "A draft lands on each issue", body: "Decisions, requirements, open questions, action items and quotes." },
      { title: "You post what you want", body: "Nothing reaches Linear until you click it.", ui: "Yorum olarak ekle" },
    ],
    result: "Your attention on the call. One click per issue afterwards.",
  },
};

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

// Where each part of a meeting goes. Source: Qullaq/Meeting, Qullaq/Intelligence, Qullaq/Storage.
export const privacy = {
  lead: "Where your meeting goes.",
  rest: "Audio stays on your Mac. Text goes to Claude once, when you end the session. Linear gets only what you click.",
  columns: ["On your Mac", "Sent to Claude", "Written to Linear"],
  rows: [
    { item: "Audio from your mic and the call", cells: ["Transcribed, then dropped", "Never", "Never"] },
    { item: "Transcript", cells: ["Kept with the session", "Once, at the end", "Never"] },
    { item: "Meeting title and attendees", cells: ["From your calendar", "Yes, for context", "In the comment's source line"] },
    { item: "Your open issues", cells: ["Fetched at the start, so Whisper can spell their titles", "Titles and summaries", "Read only"] },
    { item: "Drafted comments and new issues", cells: ["Kept with the session", "Claude writes them", "Only when you click"] },
  ],
  note: "Sessions are saved as JSON and Markdown in Application Support/Qullaq/Sessions; your Claude key and Linear login live in the Keychain. Claude sees up to 50 open issues assigned to you, plus up to 50 of the other people in the meeting (on by default, off in Settings).",
};

export const native = {
  lead: "Built native for the Mac.",
  rest: "Swift, SwiftUI and Core ML, from the notch down to the audio tap.",
  actions: [
    { label: "Read the source", href: repo },
    { label: "See the architecture", href: `${repo}#architecture` },
  ],
  cells: [
    {
      kind: "art",
      scene: "local",
      tint: "#111111",
      value: "0 bytes",
      label: "of audio uploaded",
      body: "WhisperKit runs Large v3 Turbo on the Neural Engine. The model downloads once; after that, transcription needs no network.",
      href: blob("Qullaq/Transcription/WhisperEngine.swift"),
    },
    {
      kind: "text",
      title: "A Core Audio process tap",
      body: "Hears the other side of the call straight from macOS. No virtual audio driver to install.",
      href: blob("Qullaq/Audio/SystemAudioCapture.swift"),
    },
    {
      kind: "art",
      scene: "tokens",
      tint: "#2b5bff",
      value: "1.2k",
      label: "tokens per Claude call",
      body: "Claude Code runs in safe mode with no tools, MCP servers or slash commands. Without that, one call loaded 650k tokens of config.",
      href: blob("Qullaq/Integrations/Claude/ClaudeCLI.swift"),
    },
    {
      kind: "text",
      title: "Map, then reduce",
      body: "Long meetings are split into chunks. Each chunk is matched to issues, then one pass merges the notes per issue.",
      href: blob("Qullaq/Intelligence/TaskContextExtractor.swift"),
    },
    {
      kind: "art",
      scene: "samples",
      tint: "#7b8452",
      value: "16 kHz",
      label: "mono, both tracks",
      body: "Each track is resampled before Whisper hears it, and an energy-based voice detector cuts it where people pause.",
      href: blob("Qullaq/Audio/AudioResampler.swift"),
    },
  ],
} as const;

// Mirrors `gh release list`; every build here was published by the Release workflow.
export const releases = [
  { date: "2026.12.03", title: "Qullaq 0.1.0 (build 10)", chip: "Pre-release", channel: "staging", tag: "staging" },
  { date: "2026.12.03", title: "Qullaq 0.1.0 (build 9)", chip: "Latest", channel: "main", tag: "v0.1.0-build.9" },
  { date: "2026.12.03", title: "Qullaq 0.1.0 (build 6)", chip: "Release", channel: "main", tag: "v0.1.0-build.6" },
  { date: "2026.12.03", title: "Qullaq 0.1.0 (build 4)", chip: "Release", channel: "main", tag: "v0.1.0-build.4" },
].map((release) => ({ ...release, href: `${repo}/releases/tag/${release.tag}` }));

// Folders under Qullaq/, as CLAUDE.md maps them.
export const sourceTree = [
  {
    path: "Qullaq/Notch",
    title: "Notch panel",
    body: "The window that lives in the notch: its geometry, shape, open and close, and which screen it sits on.",
    files: ["NotchPanel.swift", "NotchWindowController.swift", "NotchViewModel.swift", "NotchGeometry.swift", "NotchShape.swift"],
  },
  {
    path: "Qullaq/Audio",
    title: "Audio capture",
    body: "Your microphone, the system audio through a Core Audio process tap, and resampling both to 16 kHz mono.",
    files: ["MicrophoneCapture.swift", "SystemAudioCapture.swift", "AudioResampler.swift", "MicActivityMonitor.swift"],
  },
  {
    path: "Qullaq/Transcription",
    title: "Transcription",
    body: "Voice-activity chunks go to WhisperKit on the Neural Engine. A filter drops the phrases Whisper invents in silence.",
    files: ["SpeechChunker.swift", "WhisperEngine.swift", "WhisperModelManager.swift", "LiveTranscriber.swift", "HallucinationFilter.swift"],
  },
  {
    path: "Qullaq/Meeting",
    title: "Meetings",
    body: "Notices meetings from the calendar and the mic, and runs each session from listening to analysis.",
    files: ["MeetingWatcher.swift", "MeetingRecorder.swift", "Models.swift"],
  },
  {
    path: "Qullaq/Intelligence",
    title: "Issue context",
    body: "Splits the transcript, asks Claude for structured JSON chunk by chunk, merges it per issue, and formats the comments.",
    files: ["TranscriptChunker.swift", "TaskContextExtractor.swift", "AnalysisSchemas.swift", "AnalysisPrompts.swift", "LinearCommentFormatter.swift"],
  },
  {
    path: "Qullaq/Integrations/Claude",
    title: "Claude",
    body: "Calls the claude CLI in safe mode, or the Messages API with your key, and decodes the structured JSON it returns.",
    files: ["ClaudeService.swift", "ClaudeCLI.swift", "AnthropicAPIClient.swift"],
  },
  {
    path: "Qullaq/Integrations/Linear",
    title: "Linear",
    body: "OAuth with PKCE on a loopback port, or a personal key. Reads your open issues; writes only when you click.",
    files: ["LinearService.swift", "LinearClient.swift", "LinearOAuth.swift"],
  },
  {
    path: "Qullaq/Storage",
    title: "Storage",
    body: "Sessions as JSON and Markdown in Application Support, secrets in the Keychain, preferences in one settings type.",
    files: ["SessionStore.swift", "Keychain.swift", "AppSettings.swift"],
  },
].map((folder) => ({
  ...folder,
  href: tree(folder.path),
  files: folder.files.map((name) => ({ name, href: blob(`${folder.path}/${name}`) })),
}));

export const footer = {
  tagline: "An ear for your meetings.",
  columns: [
    {
      title: "Product",
      links: [
        { label: "Download", href: site.download },
        { label: "Releases", href: site.releases },
        { label: "Privacy", href: "#privacy" },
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
    q: "Is the app in English?",
    a: "Not yet: its interface is in Turkish, as in the demos on this page. Transcription follows the language you pick in Settings: automatic, Turkish or English. Claude writes the analysis in the language the meeting was held in; the headings of the Linear comment are Turkish.",
  },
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
