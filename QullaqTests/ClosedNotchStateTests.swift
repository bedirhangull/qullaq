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
        func resolve(_ phase: MeetingRecorder.Phase, step: PipelineProgress.Step? = nil, prompt: Bool = false,
                     done: ClosedNotchState.DoneSummary? = nil) -> ClosedNotchState {
            ClosedNotchState.resolve(phase: phase, pipelineStep: step, hasPrompt: prompt, done: done)
        }
        XCTAssertEqual(resolve(.idle), .idle)
        XCTAssertEqual(resolve(.idle, prompt: true), .detected)
        XCTAssertEqual(resolve(.idle, done: summary), .done(summary))
        XCTAssertEqual(resolve(.idle, prompt: true, done: summary), .detected, "a new meeting wins")
        XCTAssertEqual(resolve(.preparing("Whisper hazırlanıyor…")), .processing(step: nil))
        XCTAssertEqual(resolve(.recording, prompt: true, done: summary), .recording)
        XCTAssertEqual(resolve(.failed("Mikrofon izni yok"), prompt: true, done: summary), .failed)
    }

    func testProcessingStepComesFromThePipeline() {
        // The step is the recorder's pipeline step, whatever its progress message says.
        XCTAssertEqual(ClosedNotchState.resolve(phase: .finishing("…"), pipelineStep: nil, hasPrompt: false, done: nil), .processing(step: 1))
        XCTAssertEqual(ClosedNotchState.resolve(phase: .analyzing("Metin düzeltiliyor…"), pipelineStep: .tasks, hasPrompt: false, done: nil), .processing(step: 2))
        XCTAssertEqual(ClosedNotchState.resolve(phase: .analyzing("x"), pipelineStep: .notion, hasPrompt: false, done: nil), .processing(step: 3))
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
