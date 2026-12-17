import Foundation
import Testing
@testable import SpeaklyCore

struct AdvancedPracticeTests {
    @Test func v60PackAndShapeGuard() throws {
        let pack = try #require(AdvancedPack.bundled)
        #expect(pack.clips.count == 8)
        let creditedClips = pack.clips.compactMap(\.attribution)
        let rounds = pack.contrasts.flatMap(\.rounds)
        let echoSteps = pack.echo.flatMap(\.steps)
        let shadows = echoSteps.filter { $0.mode == .shadow }
        #expect(creditedClips.count == 5)
        #expect(rounds.count == 80)
        #expect(shadows.count == 5)
        #expect(pack.storyPairs.count == 4)
        let bad = AdvancedSnapshot.json.replacingOccurrences(of: #""answer": 1"#, with: #""answer": 9"#)
        #expect(throws: PracticeError.content) { try AdvancedPack.decode(Data(bad.utf8)) }
    }

    @Test func alignmentAndChunkBoundaries() throws {
        let pack = try #require(AdvancedPack.bundled)
        for clip in pack.clips {
            let result = try AdvancedAlignment(clip: clip, typed: clip.text.uppercased())
            #expect(result.matches == result.total)
            #expect(result.gaps.isEmpty)
            let blank = try AdvancedAlignment(clip: clip, typed: "")
            #expect(blank.matches == 0)
            #expect(blank.gaps.count == 1)
        }
        let missed = try AdvancedAlignment(
            clip: pack.clips[0],
            typed: "I suggested on Friday and asking people to flag decisions in advance. Please."
        )
        #expect(missed.gaps.count == 2)
        #expect(missed.gaps.first?.expected == "sharing a short agenda")
        #expect(missed.gaps.last?.actual == "Please")
        #expect(missed.extra == 1)
        let variant = try AdvancedAlignment(
            clip: pack.clips[3],
            typed: "What brings you to the land of the gate keepers? Uh, I am searching for someone."
        )
        #expect(variant.gaps.isEmpty)
        #expect(throws: PracticeError.content) {
            try AdvancedAlignment(clip: pack.clips[0], typed: String(repeating: "a", count: 401))
        }
    }

    @Test func gistNeedsTwoPlaysAndKeepsHelpFlag() {
        var run = AdvancedGistRun()
        run.select(0)
        #expect(run.answers.isEmpty)
        run.didHear()
        run.showTranscript()
        run.select(1)
        run.select(2)
        #expect(!run.complete)
        run.didHear()
        run.select(-1)
        run.select(2)
        #expect(run.complete && run.assisted)
        #expect(run.answers == [1, 2])
    }

    @Test func allGapBranchesRequireAValidAgreementInBothRoles() throws {
        let pack = try #require(AdvancedPack.bundled)
        for scene in pack.gap {
            var dialogue = AdvancedConversation(scene)
            for role in 0...1 {
                #expect(dialogue.role == role)
                dialogue.swap()
                #expect(dialogue.role == role)
                for step in 0...2 {
                    for (index, choice) in dialogue.options.enumerated() where !choice.advances {
                        dialogue.select(index, step: step)
                        #expect(dialogue.path.count == step)
                        #expect(dialogue.partner == choice.reply)
                    }
                    let advancingIndex = dialogue.options.firstIndex { $0.advances }
                    let index = try #require(advancingIndex)
                    dialogue.select(index, step: step)
                    dialogue.select(index, step: step)
                    #expect(dialogue.path.count == step + 1)
                    #expect(dialogue.retry == nil)
                }
                #expect(dialogue.done)
                dialogue.swap()
            }
            #expect(dialogue.role == 1 && dialogue.done)
        }
    }

    @Test func retellBothPacesAndOptionalNotes() {
        for gentle in [false, true] {
            var run = AdvancedRetell(gentle: gentle)
            let limits = gentle ? [30, 30, 30] : [240, 180, 120, 120]
            for (i, limit) in limits.enumerated() {
                #expect(run.index == i)
                #expect(run.seconds == limit)
                run.finish(elapsed: 0)
                run.advance()
                #expect(run.index == i && !run.finished)
                run.finish(elapsed: limit + 1)
                run.finish(elapsed: 1)
                run.toggle(0)
                run.toggle(2)
                run.toggle(2)
                run.toggle(4)
                #expect(run.results[i].seconds == limit)
                #expect(run.results[i].checked == [0])
                run.advance()
            }
            #expect(run.transfer && run.finished)
            #expect(run.results.count == limits.count)
        }
    }
}
