// One example meeting, shown the way the app shows it. The app's interface is Turkish, so the
// strings below are the app's own labels (from Qullaq/UI/Views) and a Turkish conversation; the page
// around them explains them in English. The same meeting runs through the hero and "After the call".

export const speakers = { me: "Ben", them: "Karşı taraf" } as const;

export type Line = { at: string; who: keyof typeof speakers; text: string };

export const meeting = {
  title: "Haftalık ürün toplantısı",
  with: "Deniz ve Ece ile",
  // LinearCommentFormatter.sourceLine: date (tr_TR, "d MMMM yyyy, HH:mm") · attendee names
  source: "3 Aralık 2026, 14:00 · Deniz Yılmaz, Ece Kaya",
  signature: "claude-code:claude-opus-5-5 · 3 Ara 14:31",
  transcript: [
    { at: "00:12", who: "them", text: "Onboarding’deki çökme hâlâ ilk açılışta oluyor." },
    { at: "00:19", who: "me", text: "Mikrofon izni reddedilince mi?" },
    { at: "00:23", who: "them", text: "Evet, sonraki ekran boş kalınca uygulama kapanıyor." },
    { at: "00:31", who: "me", text: "Çökmek yerine izin ekranını tekrar gösterelim. Bu hafta çıkaralım." },
    { at: "00:40", who: "them", text: "QA’nın perşembeye kadar bir build’e ihtiyacı var." },
    { at: "00:46", who: "me", text: "Çarşamba build alıp seni etiketlerim." },
    { at: "01:02", who: "them", text: "Müşteriler özetleri PDF olarak da istiyor." },
    { at: "01:09", who: "me", text: "Önce Markdown, PDF sonra. Sayfa numarası gerekiyor mu?" },
    { at: "01:15", who: "them", text: "Bilmiyorum, isteyen iki müşteriye soracağım." },
    { at: "01:31", who: "them", text: "Takvim senkronu paylaşılan takvimlerdeki toplantıları kaçırıyor." },
    { at: "01:38", who: "me", text: "Bunun için bir görev yok, açalım." },
  ] satisfies Line[],
  summary:
    "Onboarding çökmesinin kaynağı reddedilen mikrofon izni; düzeltme bu hafta çıkacak. PDF dışa aktarma Markdown’dan sonraya kaldı. Paylaşılan takvimler için yeni bir görev açılacak.",
  decisions: ["Çökme yerine izin ekranı yeniden gösterilecek.", "Dışa aktarmada önce Markdown, PDF sonra."],
  issues: [
    {
      id: "QLQ-12",
      title: "Onboarding çökmesi",
      relevance: "high",
      summary: "İlk açılışta mikrofon izni reddedilince sonraki ekran boş kalıyor ve uygulama kapanıyor. Düzeltme bu hafta çıkacak.",
      decisions: ["Çökmek yerine izin ekranı tekrar gösterilecek.", "Düzeltme bu hafta yayınlanacak."],
      requirements: ["QA’nın perşembeye kadar bir build’e ihtiyacı var."],
      openQuestions: [] as string[],
      actionItems: [{ text: "Çarşamba build al ve QA’yı etiketle", owner: "Ben" }],
      quotes: [{ speaker: "Karşı taraf", text: "Sonraki ekran boş kalınca uygulama kapanıyor.", at: "00:23" }],
      lines: [0, 1, 2, 3, 4, 5],
    },
    {
      id: "QLQ-18",
      title: "Özetleri dışa aktar",
      relevance: "medium",
      summary: "Müşteriler toplantı özetlerini PDF olarak istiyor; önce Markdown dışa aktarma yapılacak.",
      decisions: ["Önce Markdown, PDF sonra."],
      requirements: [] as string[],
      openQuestions: ["PDF’te sayfa numarası gerekiyor mu?"],
      actionItems: [{ text: "İsteyen iki müşteriye sayfa numarasını sor", owner: "Karşı taraf" }],
      quotes: [] as { speaker: string; text: string; at: string }[],
      lines: [6, 7, 8],
    },
  ],
  suggestion: {
    title: "Paylaşılan takvimlerdeki toplantılar senkronlanmıyor",
    description: "Takvim senkronu, paylaşılan takvimlerdeki etkinlikleri kaçırıyor. Toplantıda konuşuldu, mevcut bir görevi yok.",
    lines: [9, 10],
  },
};

export type MeetingIssue = (typeof meeting.issues)[number];

/** The comment the app posts for an issue: LinearCommentFormatter.comment(for:session:), verbatim. */
export function commentMarkdown(issue: MeetingIssue) {
  const out = [`### Qullaq toplantı notu: ${meeting.title}`, `_${meeting.source}_`, "", issue.summary];
  const bullets = (title: string, items: string[]) => {
    if (!items.length) return;
    out.push("", `**${title}**`, ...items.map((item) => `- ${item}`));
  };
  bullets("Kararlar", issue.decisions);
  bullets("Gereksinimler", issue.requirements);
  bullets("Açık sorular", issue.openQuestions);
  if (issue.actionItems.length) {
    out.push("", "**Aksiyonlar**", ...issue.actionItems.map((item) => `- [ ] ${item.text} (${item.owner})`));
  }
  if (issue.quotes.length) {
    out.push("", "**Alıntılar**", ...issue.quotes.map((quote) => `> "${quote.text}" — ${quote.speaker}, ${quote.at}`));
  }
  out.push("", "---", "_Toplantı transkriptinden Qullaq ile çıkarıldı._");
  return out.join("\n");
}

/** The four steps ProcessingView shows after you press "Bitir ve analiz et". */
export const processing = [
  { label: "Kalan ses yazıya dökülüyor", meaning: "Transcribing the last of the audio" },
  { label: "Linear görevlerin alınıyor", meaning: "Fetching your Linear issues" },
  { label: "Metin parçalanıyor", meaning: "Splitting the transcript" },
  { label: "Claude görev bağlamını çıkarıyor", meaning: "Claude finds each issue’s context" },
];

/** English for the app's section labels, shown beside the demo. */
export const glossary = [
  ["Özet", "Summary"],
  ["Kararlar", "Decisions"],
  ["İlgili görevler", "Related issues"],
  ["Yeni görev önerileri", "Suggested new issues"],
  ["Yorum olarak ekle", "Add as comment"],
] as const;
