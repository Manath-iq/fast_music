import XCTest
import AVFoundation
@testable import FastMusic

@MainActor
final class NextTrackBufferTests: XCTestCase {
    private let first = Track(id: "first", title: "First", artist: "Test", duration: 10)
    private let second = Track(id: "second", title: "Second", artist: "Test", duration: 10)

    func testPreloadedPlayerIsConsumedOnlyOnce() async {
        let buffer = NextTrackBuffer()
        let player = AVPlayer()
        buffer.prepare(first) { _ in player }
        await Task.yield()
        XCTAssertTrue(buffer.take(first) === player)
        XCTAssertNil(buffer.take(first))
    }

    func testLateRequestCannotReplaceNewQueue() async {
        let buffer = NextTrackBuffer()
        var oldRequest: CheckedContinuation<AVPlayer, Never>?
        buffer.prepare(first) { _ in
            await withCheckedContinuation { oldRequest = $0 }
        }
        await Task.yield()
        let player = AVPlayer()
        buffer.prepare(second) { _ in player }
        await Task.yield()
        oldRequest?.resume(returning: AVPlayer())
        await Task.yield()
        XCTAssertTrue(buffer.take(second) === player)
        XCTAssertNil(buffer.take(first))
    }

    func testClearingDuringRequestDoesNotResurrectBuffer() async {
        let buffer = NextTrackBuffer()
        var request: CheckedContinuation<AVPlayer, Never>?
        buffer.prepare(first) { _ in await withCheckedContinuation { request = $0 } }
        await Task.yield()
        buffer.clear()
        request?.resume(returning: AVPlayer())
        await Task.yield()
        XCTAssertNil(buffer.take(first))
    }
}
