import Testing
@testable import JoystickCore

@Suite("Volume buttons")
struct VolumeHoldTests {
    @Test func pressesDriveTheTVAndLeavingPutsTheVolumeBack() {
        var hold = VolumeHold()
        #expect(hold.start(current: 0.25) == [.set(0.5)])
        #expect(hold.volumeChanged(from: 0.25, to: 0.5) == [])
        #expect(hold.volumeChanged(from: 0.5, to: 0.5625) == [.press(.volumeUp), .set(0.5)])
        #expect(hold.volumeChanged(from: 0.5625, to: 0.5) == [])
        #expect(hold.volumeChanged(from: 0.5, to: 0.4375) == [.press(.volumeDown), .set(0.5)])
        #expect(hold.volumeChanged(from: 0.4375, to: 0.5) == [])
        #expect(hold.stop() == [.set(0.25)])
        #expect(hold.volumeChanged(from: 0.5, to: 0.25) == [.restored])
        #expect(hold.original == nil)
    }

    @Test func aPressArrivingAfterLeavingIsNotSentOrUndone() {
        var hold = VolumeHold()
        _ = hold.start(current: 0.25)
        _ = hold.volumeChanged(from: 0.25, to: 0.5)
        _ = hold.stop()
        #expect(hold.volumeChanged(from: 0.5, to: 0.5625) == [])
    }

    @Test func comingBackBeforeTheRestoreLandsKeepsThePersonsVolume() {
        // Pull down Control Centre and back: inactive, then active, faster than the restore.
        var hold = VolumeHold()
        _ = hold.start(current: 0.25)
        _ = hold.volumeChanged(from: 0.25, to: 0.5)
        #expect(hold.stop() == [.set(0.25)])
        #expect(hold.start(current: 0.5) == [])
        // The late restore is ours, not a press, and the volume goes back to resting.
        #expect(hold.volumeChanged(from: 0.5, to: 0.25) == [.set(0.5)])
        #expect(hold.volumeChanged(from: 0.25, to: 0.5) == [])
        #expect(hold.stop() == [.set(0.25)])
        #expect(hold.volumeChanged(from: 0.5, to: 0.25) == [.restored])
    }

    @Test func aVolumeChangedInAnotherAppIsTheOneRestoredNextTime() {
        var hold = VolumeHold()
        _ = hold.start(current: 0.25)
        _ = hold.stop()
        // The restore landed unseen, then the person turned it up elsewhere.
        #expect(hold.start(current: 0.75) == [.set(0.5)])
        #expect(hold.stop() == [.set(0.75)])
    }

    @Test func aPersonAlreadyAtRestingNeedsNothingPutBack() {
        var hold = VolumeHold()
        #expect(hold.start(current: 0.5) == [])
        #expect(hold.stop() == [.restored])
        #expect(hold.original == nil)
    }

    @Test func startAndStopAreIdempotent() {
        var hold = VolumeHold()
        #expect(hold.stop() == [])
        _ = hold.start(current: 0.25)
        #expect(hold.start(current: 0.5) == [])
        _ = hold.stop()
        #expect(hold.stop() == [])
    }
}
