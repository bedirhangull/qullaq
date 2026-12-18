//
//  PipelineProgressTests.swift
//  QullaqTests
//

import XCTest
@testable import Qullaq

final class PipelineProgressTests: XCTestCase {
    private let t0 = Date(timeIntervalSince1970: 1_000)

    func testStepsAdvanceWithDetails() {
        var p = PipelineProgress(startedAt: t0)
        XCTAssertEqual(p.step, .transcript)
        XCTAssertEqual(p.state(of: .transcript), .running)
        XCTAssertEqual(p.state(of: .tasks), .pending)
        XCTAssertNil(p.detail(of: .transcript))

        p.finishTranscript(at: t0.addingTimeInterval(1.2))
        XCTAssertEqual(p.step, .tasks)
        XCTAssertEqual(p.state(of: .transcript), .done)
        XCTAssertEqual(p.detail(of: .transcript), "1,2 sn")
        XCTAssertEqual(p.state(of: .tasks), .running)

        p.finishTasks(count: 6, notionTotal: 6)
        XCTAssertEqual(p.step, .notion)
        XCTAssertEqual(p.detail(of: .tasks), "6 task")
        XCTAssertEqual(p.detail(of: .notion), "0/6")
        p.notionPageCreated()
        p.notionPageCreated()
        XCTAssertEqual(p.detail(of: .notion), "2/6")
        XCTAssertEqual(p.state(of: .notion), .running)
        p.finishNotion()
        XCTAssertEqual(p.state(of: .notion), .done)
        XCTAssertEqual(p.fraction, 1)
    }

    func testNotionSkippedWhenNothingIsSent() {
        var p = PipelineProgress(startedAt: t0)
        p.finishTranscript(at: t0)
        p.finishTasks(count: 0, notionTotal: nil)
        XCTAssertEqual(p.state(of: .notion), .skipped)
        XCTAssertEqual(p.detail(of: .notion), "Atlandı")
        XCTAssertEqual(p.fraction, 1)
    }

    func testFractionCountsTheRunningStepAsFourTenths() {
        var p = PipelineProgress(startedAt: t0)
        XCTAssertEqual(p.fraction, 0.4 / 3, accuracy: 0.0001)
        p.finishTranscript(at: t0)
        XCTAssertEqual(p.fraction, 1.4 / 3, accuracy: 0.0001)
    }

    func testSecondsFormatting() {
        XCTAssertEqual(PipelineProgress.seconds(1.24), "1,2 sn")
        XCTAssertEqual(PipelineProgress.seconds(48), "48 sn")
        XCTAssertEqual(PipelineProgress.seconds(125), "2 dk 5 sn")
        XCTAssertEqual(PipelineProgress.seconds(120), "2 dk")
    }
}
