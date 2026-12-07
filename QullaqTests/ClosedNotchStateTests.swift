//
//  ClosedNotchStateTests.swift
//  QullaqTests
//

import XCTest
@testable import Qullaq

final class ClosedNotchStateTests: XCTestCase {
    private let summary = ClosedNotchState.DoneSummary(taskCount: 6, sentToNotion: true)

    func testWingsMatchTheSpecWidths() {
        // design/QullaqPanel.dc.html DIMS: idle 196, detected 256, recording 356, processing 316, done 356.
        let hardware: CGFloat = 196
        XCTAssertEqual(hardware + 2 * ClosedNotchState.idle.wing, 196)
        XCTAssertEqual(hardware + 2 * ClosedNotchState.detected.wing, 256)
        XCTAssertEqual(hardware + 2 * ClosedNotchState.recording.wing, 356)
        XCTAssertEqual(hardware + 2 * ClosedNotchState.processing(step: 1).wing, 316)
        XCTAssertEqual(hardware + 2 * ClosedNotchState.done(summary).wing, 356)
    }

    func testResolveFromRecorderPhase() {
        XCTAssertEqual(ClosedNotchState.resolve(phase: .idle, hasPrompt: false, done: nil), .idle)
        XCTAssertEqual(ClosedNotchState.resolve(phase: .idle, hasPrompt: true, done: nil), .detected)
        XCTAssertEqual(ClosedNotchState.resolve(phase: .idle, hasPrompt: false, done: summary), .done(summary))
        XCTAssertEqual(ClosedNotchState.resolve(phase: .idle, hasPrompt: true, done: summary), .detected, "a new meeting wins")
        XCTAssertEqual(ClosedNotchState.resolve(phase: .preparing("Whisper hazırlanıyor…"), hasPrompt: false, done: nil), .processing(step: nil))
        XCTAssertEqual(ClosedNotchState.resolve(phase: .recording, hasPrompt: true, done: summary), .recording)
        XCTAssertEqual(ClosedNotchState.resolve(phase: .finishing("Kalan ses yazıya dökülüyor…"), hasPrompt: false, done: nil), .processing(step: 1))
        XCTAssertEqual(ClosedNotchState.resolve(phase: .failed("Mikrofon izni yok"), hasPrompt: true, done: summary), .failed)
    }

    func testProcessingStepFollowsTheRecorderMessages() {
        func step(_ message: String) -> Int? { ClosedNotchState.processingStep(for: .analyzing(message)) }
        // Step 1: transcript.
        XCTAssertEqual(step("Claude bağlantısı kontrol ediliyor…"), 1)
        XCTAssertEqual(step("Linear görevlerin alınıyor…"), 1)
        XCTAssertEqual(step("Metin düzeltiliyor…"), 1)
        XCTAssertEqual(step("Metin düzeltiliyor (2/4)…"), 1)
        // Step 2: tasks (TaskContextExtractor progress).
        XCTAssertEqual(step("Claude toplantıyı okuyor…"), 2)
        XCTAssertEqual(step("Metin 3 parçaya bölündü"), 2)
        XCTAssertEqual(step("Claude parça 1/3'ü okuyor…"), 2)
        XCTAssertEqual(step("Claude 2/3 parçayı okudu"), 2)
        XCTAssertEqual(step("Bağlam birleştiriliyor…"), 2)
        // Step 3: Notion.
        XCTAssertEqual(step("Notion'a gönderiliyor…"), 3)
        XCTAssertNil(ClosedNotchState.processingStep(for: .recording))
    }

    func testKindIgnoresValues() {
        XCTAssertEqual(ClosedNotchState.processing(step: 1).kind, ClosedNotchState.processing(step: 3).kind)
        XCTAssertNotEqual(ClosedNotchState.processing(step: 1).kind, ClosedNotchState.recording.kind)
    }

    func testDoneDetails() {
        XCTAssertEqual(ClosedNotchState.doneDetails(summary), ["6 task · Notion", "6 task"])
        XCTAssertEqual(ClosedNotchState.doneDetails(.init(taskCount: 2, sentToNotion: false)), ["2 task"])
        XCTAssertEqual(ClosedNotchState.doneDetails(.init(taskCount: 0, sentToNotion: false)), ["Task yok"])
        XCTAssertEqual(ClosedNotchState.stepText(2), "2/3")
    }
}
