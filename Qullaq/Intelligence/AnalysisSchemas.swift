//
//  AnalysisSchemas.swift
//  Qullaq
//
//  JSON schemas for Claude structured outputs. Every object closes with
//  additionalProperties:false and lists every property as required; optional
//  values are nullable instead.
//

import Foundation

enum AnalysisSchemas {
    static let string: [String: Any] = ["type": "string"]
    static let nullableString: [String: Any] = ["anyOf": [["type": "string"], ["type": "null"]]]
    static let relevance: [String: Any] = ["type": "string", "enum": ["high", "medium", "low"]]

    static func object(_ properties: [String: Any]) -> [String: Any] {
        [
            "type": "object",
            "properties": properties,
            "required": properties.keys.sorted(),
            "additionalProperties": false,
        ]
    }

    static func array(_ items: [String: Any]) -> [String: Any] {
        ["type": "array", "items": items]
    }

    static let stringList = array(string)

    static let actionItem = object([
        "text": string,
        "owner": nullableString,
    ])

    static let quote = object([
        "speaker": string,
        "text": string,
        "timestamp": nullableString,
    ])

    static let suggestion = object([
        "title": string,
        "description": string,
    ])

    static let taskCategory: [String: Any] = ["type": "string", "enum": TaskCategory.allCases.map(\.rawValue)]

    /// A task from the conversation, categorized, with a short supporting quote.
    static let task = object([
        "title": string,
        "category": taskCategory,
        "owner": nullableString,
        "quote": ["anyOf": [quote, ["type": "null"]]] as [String: Any],
        "linearIssueIdentifier": nullableString,
    ])

    /// Output of one map call over a transcript chunk.
    static let chunkNotes = object([
        "chunkSummary": string,
        "mentions": array(object([
            "issueIdentifier": string,
            "relevance": relevance,
            "evidence": array(quote),
            "decisions": stringList,
            "requirements": stringList,
            "openQuestions": stringList,
            "actionItems": array(actionItem),
        ])),
        "unmatchedWork": array(suggestion),
        "tasks": array(task),
    ])

    /// Final analysis, produced in one pass (one chunk) or by the reduce call.
    static let finalAnalysis = object([
        "summary": string,
        "decisions": stringList,
        "taskContexts": array(object([
            "issueIdentifier": string,
            "relevance": relevance,
            "summary": string,
            "decisions": stringList,
            "requirements": stringList,
            "openQuestions": stringList,
            "actionItems": array(actionItem),
            "quotes": array(quote),
        ])),
        "newTaskSuggestions": array(suggestion),
        "tasks": array(task),
    ])
}

// MARK: - Decoded shapes

struct ChunkNotesOutput: Codable, Hashable {
    struct Mention: Codable, Hashable {
        var issueIdentifier: String
        var relevance: String
        var evidence: [QuoteOutput]
        var decisions: [String]
        var requirements: [String]
        var openQuestions: [String]
        var actionItems: [ActionItemOutput]
    }
    var chunkSummary: String
    var mentions: [Mention]
    var unmatchedWork: [SuggestionOutput]
    var tasks: [TaskOutput]?
}

struct FinalAnalysisOutput: Codable, Hashable {
    struct Context: Codable, Hashable {
        var issueIdentifier: String
        var relevance: String
        var summary: String
        var decisions: [String]
        var requirements: [String]
        var openQuestions: [String]
        var actionItems: [ActionItemOutput]
        var quotes: [QuoteOutput]
    }
    var summary: String
    var decisions: [String]
    var taskContexts: [Context]
    var newTaskSuggestions: [SuggestionOutput]
    var tasks: [TaskOutput]?
}

struct TaskOutput: Codable, Hashable {
    var title: String
    var category: String
    var owner: String?
    var quote: QuoteOutput?
    var linearIssueIdentifier: String?
}

struct ActionItemOutput: Codable, Hashable {
    var text: String
    var owner: String?
}

struct QuoteOutput: Codable, Hashable {
    var speaker: String
    var text: String
    var timestamp: String?
}

struct SuggestionOutput: Codable, Hashable {
    var title: String
    var description: String
}
