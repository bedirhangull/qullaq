// One example meeting, laid out the way the app shows it (Qullaq/UI/Views) and with the structure the
// app produces (AnalysisSchemas, LinearCommentFormatter). The app's labels are shown in English here.
// The same meeting runs through the hero and "After the call".

export const speakers = { me: "Me", them: "Them" } as const;

export type Line = { at: string; who: keyof typeof speakers; text: string };

export const meeting = {
  title: "Weekly product sync",
  with: "with Dana and Sam",
  // LinearCommentFormatter.sourceLine: date and time · attendee names
  source: "December 3, 2026, 14:00 · Dana Lee, Sam Ortiz",
  signature: "claude-code:claude-opus-5-5 · Dec 3, 14:31",
  transcript: [
    { at: "00:12", who: "them", text: "The onboarding crash still happens on first launch." },
    { at: "00:19", who: "me", text: "When the mic permission is denied?" },
    { at: "00:23", who: "them", text: "Yes. The next screen is empty, and then the app quits." },
    { at: "00:31", who: "me", text: "Let's show the permission screen again instead of crashing. Ship it this week." },
    { at: "00:40", who: "them", text: "QA needs a build by Thursday." },
    { at: "00:46", who: "me", text: "I'll cut one on Wednesday and tag you." },
    { at: "01:02", who: "them", text: "Customers keep asking for the summaries as PDF." },
    { at: "01:09", who: "me", text: "Markdown first, PDF later. Do they need page numbers?" },
    { at: "01:15", who: "them", text: "Not sure. I'll ask the two customers who asked." },
    { at: "01:31", who: "them", text: "Calendar sync misses meetings from shared calendars." },
    { at: "01:38", who: "me", text: "There's no issue for that yet. Let's open one." },
  ] satisfies Line[],
  summary:
    "The onboarding crash comes from a denied mic permission; the fix ships this week. PDF export waits until Markdown export is done. A new issue is needed for shared calendars.",
  decisions: ["Show the permission screen again instead of crashing.", "Export Markdown first, PDF later."],
  issues: [
    {
      id: "QLQ-12",
      title: "Onboarding crash",
      relevance: "high",
      summary: "When the mic permission is denied on first launch, the next screen is empty and the app quits. The fix ships this week.",
      decisions: ["Show the permission screen again instead of crashing.", "Ship the fix this week."],
      requirements: ["QA needs a build by Thursday."],
      openQuestions: [] as string[],
      actionItems: [{ text: "Cut a build on Wednesday and tag QA", owner: "Me" }],
      quotes: [{ speaker: "Them", text: "The next screen is empty, and then the app quits.", at: "00:23" }],
      lines: [0, 1, 2, 3, 4, 5],
    },
    {
      id: "QLQ-18",
      title: "Export summaries",
      relevance: "medium",
      summary: "Customers want meeting summaries as PDF. Markdown export comes first.",
      decisions: ["Markdown first, PDF later."],
      requirements: [] as string[],
      openQuestions: ["Does the PDF need page numbers?"],
      actionItems: [{ text: "Ask the two customers who requested it about page numbers", owner: "Them" }],
      quotes: [] as { speaker: string; text: string; at: string }[],
      lines: [6, 7, 8],
    },
  ],
  suggestion: {
    title: "Calendar sync misses shared calendars",
    description: "Events from shared calendars don't sync. It came up in the meeting and has no issue yet.",
    lines: [9, 10],
  },
};

export type MeetingIssue = (typeof meeting.issues)[number];

/** The comment the app posts for an issue, with the structure of LinearCommentFormatter.comment(for:session:). */
export function commentMarkdown(issue: MeetingIssue) {
  const out = [`### Qullaq meeting note: ${meeting.title}`, `_${meeting.source}_`, "", issue.summary];
  const bullets = (title: string, items: string[]) => {
    if (!items.length) return;
    out.push("", `**${title}**`, ...items.map((item) => `- ${item}`));
  };
  bullets("Decisions", issue.decisions);
  bullets("Requirements", issue.requirements);
  bullets("Open questions", issue.openQuestions);
  if (issue.actionItems.length) {
    out.push("", "**Action items**", ...issue.actionItems.map((item) => `- [ ] ${item.text} (${item.owner})`));
  }
  if (issue.quotes.length) {
    out.push("", "**Quotes**", ...issue.quotes.map((quote) => `> "${quote.text}" — ${quote.speaker}, ${quote.at}`));
  }
  out.push("", "---", "_Extracted from the meeting transcript by Qullaq._");
  return out.join("\n");
}

/** The four steps the app shows after you press "Finish and analyze". */
export const processing = [
  { label: "Transcribing the last of the audio", detail: "Whisper catches up on the final seconds." },
  { label: "Fetching your Linear issues", detail: "Open issues for you and the people in the meeting." },
  { label: "Splitting the transcript", detail: "Long meetings become chunks Claude can read." },
  { label: "Finding each issue's context", detail: "Claude maps chunks to issues, then merges the notes." },
];
