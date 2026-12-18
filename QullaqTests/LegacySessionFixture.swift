//
//  LegacySessionFixture.swift
//  QullaqTests
//
//  A session exactly as Qullaq v0.1.0 wrote it (pretty-printed, sorted keys, ISO 8601 dates).
//  New model fields must stay optional so files like this keep loading.
//

import Foundation

enum LegacySessionFixture {
    static let id = UUID(uuidString: "6F1D2C3B-4A59-4E21-9C3D-2B1A0F9E8D7C")!

    static let json = """
    {
      "analysis" : {
        "decisions" : [
          "Davet maili yarın sabah çıkacak"
        ],
        "generatedAt" : "2026-12-01T10:42:00Z",
        "generatedBy" : "claude-code:claude-opus-5-5",
        "newTaskSuggestions" : [
          {
            "description" : "Ödeme ekranındaki hata için rapor.",
            "id" : "0B7B5C1E-1D2A-4C3B-8E9F-1A2B3C4D5E6F",
            "title" : "Ödeme hatası raporu"
          }
        ],
        "summary" : "Sprint planlaması ve davet maili.",
        "taskContexts" : [
          {
            "actionItems" : [
              {
                "owner" : "Sara",
                "text" : "Testleri bitir"
              }
            ],
            "decisions" : [
              "Yarın sabah gönderilecek"
            ],
            "issueId" : "issue-uuid-1",
            "issueIdentifier" : "HRP-684",
            "issueTitle" : "Invite mail",
            "issueURL" : "https://linear.app/x/issue/HRP-684",
            "openQuestions" : [],
            "postedCommentURL" : "https://linear.app/x/issue/HRP-684#comment-1",
            "quotes" : [
              {
                "speaker" : "Sara",
                "text" : "Testleri bitirdik.",
                "timestamp" : "00:12"
              }
            ],
            "relevance" : "high",
            "requirements" : [],
            "summary" : "Davet maili hazır."
          }
        ]
      },
      "calendarEvent" : {
        "attendees" : [
          {
            "email" : "sara@example.com",
            "name" : "Sara Yılmaz"
          }
        ],
        "end" : "2026-12-01T11:00:00Z",
        "id" : "event-1",
        "start" : "2026-12-01T10:00:00Z",
        "title" : "Sprint planning"
      },
      "endedAt" : "2026-12-01T10:40:00Z",
      "id" : "6F1D2C3B-4A59-4E21-9C3D-2B1A0F9E8D7C",
      "mode" : "meeting",
      "segments" : [
        {
          "end" : 3.5,
          "id" : "9A8B7C6D-5E4F-4A3B-2C1D-0E9F8A7B6C5D",
          "source" : "them",
          "start" : 0.5,
          "text" : "Testleri bitirdik."
        },
        {
          "end" : 6,
          "id" : "1A2B3C4D-5E6F-4A7B-8C9D-0E1F2A3B4C5D",
          "source" : "me",
          "start" : 4,
          "text" : "Süper, yarın gönderelim."
        }
      ],
      "startedAt" : "2026-12-01T10:00:00Z",
      "status" : "done",
      "title" : "Sprint planning"
    }
    """

    /// Writes the fixture into `directory` as the store would.
    static func write(to directory: URL) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try Data(json.utf8).write(to: directory.appendingPathComponent("\(id.uuidString).json"))
    }
}
