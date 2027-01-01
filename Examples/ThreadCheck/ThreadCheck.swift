import SwiftUI
import UIKit

/// The checks, one after another, each on a thread opened anew.
@MainActor
final class ThreadCheck {
    private let conversation: Conversation
    private var frames: FrameWatch?
    private var failed = 0

    init(_ conversation: Conversation) { self.conversation = conversation }

    func run() async {
        await pause(1)
        guard let window = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.windows.first }).first else { return print("no window") }
        frames = FrameWatch(window)
        await opening()
        await comingBack()
        await theKeyboard()
        await theKeyboardWhileReading()
        await lettingGoAtTheEnd()
        await lettingGoWhileReading()
        await rowsBelowWhileReading()
        await aPageAtTheTop()
        await readingUp()
        print("ThreadCheck: \(failed == 0 ? "passed" : "FAILED, \(failed) of them")")
        fflush(stdout)
        exit(failed == 0 ? 0 : 1)
    }

    /// A thread opened with pages to catch up on is on its end in every
    /// frame, from the first that shows a row.
    private func opening() async {
        for round in 1...3 {
            let first = round * 1000
            conversation.open()
            await pause(0.5)
            let seen = await watch(.last) {
                self.conversation.hold(first..<(first + 100), catchUp: true)
                await self.pause(0.5)
                for count in [200, 300, 600] {
                    self.conversation.hold(first..<(first + count), catchUp: true)
                    await self.pause(0.7)
                }
            }
            say("opened with pages to catch up on, \(round)", seen)
            ended("and it ends at the composer, \(round)")
        }
    }

    /// A thread come back to: what it held is shown, then all it missed comes
    /// at once, as a turn is found to be on, and the oldest rows are let go of.
    private func comingBack() async {
        for round in 1...3 {
            let first = round * 2000
            await open(first..<(first + 400))
            let seen = await watch(.last) {
                self.conversation.hold((first + 300)..<(first + 700), catchUp: true, works: true)
                await self.pause(1.5)
            }
            say("come back to, with rows missed and a turn on, \(round)", seen)
            ended("and it ends at the composer, \(round)")
        }
    }

    /// The thread is at its end, not short of it.
    private func ended(_ what: String) {
        guard let scroller else { return check(what, false, "no thread") }
        let end = scroller.contentSize.height - scroller.bounds.height + scroller.adjustedContentInset.bottom
        let short = end - scroller.contentOffset.y
        check(what, abs(short) <= 1, "\(Int(short.rounded())) points short")
    }

    /// The thread's end goes up with the keyboard and down with it, and no
    /// further than that on the way.
    private func theKeyboard() async {
        await open(1900..<2000)
        // The first takes a simulator seconds to bring up.
        for round in 0...2 {
            for up in [true, false] {
                let seen = await watch(.last) {
                    self.conversation.writes = up
                    await self.pause(round == 0 ? 4 : 2.5)
                }
                guard round > 0 else { continue }
                say("the keyboard \(up ? "up" : "down"), \(round)", seen)
                ended("and it ends at the composer, \(round)")
            }
        }
    }

    /// Further up, what is read stays where it is, whatever room is left.
    private func theKeyboardWhileReading() async {
        await open(1900..<2000)
        await scroll(by: -3000)
        for up in [true, false] {
            say("the keyboard \(up ? "up" : "down"), while reading", await watch(.shown) {
                self.conversation.writes = up
                await self.pause(2.5)
            })
        }
    }

    private func lettingGoAtTheEnd() async {
        await open(2000..<3000)
        say("rows far above let go of, on the end", await watch(.last) {
            self.conversation.hold(2600..<3000)
            await self.pause(0.8)
        })
    }

    private func lettingGoWhileReading() async {
        await open(2000..<3000)
        await scroll(by: -4000)
        say("rows far above let go of, while reading", await watch(.shown) {
            for first in [2500, 2700, 2900] {
                self.conversation.hold(first..<3000)
                await self.pause(0.7)
            }
        })
    }

    private func rowsBelowWhileReading() async {
        await open(2000..<2900)
        await scroll(by: -4000)
        say("rows come in below, while reading", await watch(.shown) {
            for last in [2901, 2950, 3000] {
                self.conversation.hold(2000..<last)
                await self.pause(0.7)
            }
        })
    }

    /// Read up to the very top, where the page is late, and stay there; then
    /// it goes in above what is read, and brings no other with it. Its border
    /// is in a run of tool calls: the top row is one that earlier calls join.
    private func aPageAtTheTop() async {
        await open(2950..<3000)
        conversation.isLate = true
        await scrollToTheTop()
        await pause(1)
        let asked = conversation.asked
        check("the spinner is in view as the page is late", frames?.spins == true, "")
        let seen = await watch(.shown) {
            self.conversation.isLate = false
            await self.pause(3)
        }
        say("a page comes in at the very top", seen)
        check("one page for it, not page after page", conversation.held == 2900..<3000 && conversation.asked <= max(asked, 1),
              "rows from \(conversation.held.lowerBound), \(conversation.asked) asked for")
        check("the spinner is out of view after it", frames?.spins == false, "")
    }

    /// Read up to the top again and again, pages coming in on the way as they
    /// would: left alone there, at most the one on its way comes.
    private func readingUp() async {
        await open(2950..<3000)
        for round in 1...4 {
            await scrollToTheTop()
            let held = conversation.held.lowerBound
            await pause(2.5)
            let pages = (held - conversation.held.lowerBound) / Conversation.page
            check("left alone at the top, no page after page, \(round)", pages <= 1 && frames?.spins == false, "\(pages) pages came")
        }
    }

    // MARK: How

    private func pause(_ seconds: Double) async { try? await Task.sleep(for: .seconds(seconds)) }

    private func open(_ rows: Range<Int>) async {
        conversation.open()
        await pause(0.3)
        conversation.hold(rows, catchUp: true)
        await pause(1.2)
    }

    private var scroller: UIScrollView? { frames?.scroller }
    private var fromTheTop: CGFloat { (scroller?.contentOffset.y ?? 0) + (scroller?.adjustedContentInset.top ?? 0) }

    private func scrollToTheTop() async {
        for _ in 0..<400 where fromTheTop > 0 { await scroll(by: -300, rest: 0.016) }
    }

    /// In steps, as a finger would.
    private func scroll(by points: CGFloat, rest: Double = 0.8) async {
        var left = points
        while left != 0, let scroller {
            let step = max(-300, min(300, left)), top = -scroller.adjustedContentInset.top
            let end = scroller.contentSize.height - scroller.bounds.height + scroller.adjustedContentInset.bottom
            scroller.setContentOffset(CGPoint(x: 0, y: min(max(top, scroller.contentOffset.y + step), end)), animated: false)
            left -= step
            await pause(0.016)
        }
        await pause(rest)
    }

    private func watch(_ part: FrameWatch.Part, _ change: () async -> Void) async -> FrameWatch.Seen {
        guard let frames else { return FrameWatch.Seen() }
        frames.begin(part)
        await change()
        // A busy simulator may draw one frame a second, with the keyboard on
        // its way above all: seen until there is something to go by.
        for _ in 0..<120 where frames.count < 2 * FrameWatch.Seen.least { await pause(0.5) }
        return frames.end()
    }

    private func say(_ what: String, _ seen: FrameWatch.Seen) {
        check(what, seen.isStill, "\(seen)")
    }

    private func check(_ what: String, _ holds: Bool, _ found: String) {
        if !holds { failed += 1 }
        print("ThreadCheck: \(holds ? "ok    " : "FAILED") \(what): \(found)")
        fflush(stdout)
    }
}
