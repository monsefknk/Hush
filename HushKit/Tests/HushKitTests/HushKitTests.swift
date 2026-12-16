import XCTest
@testable import HushKit

final class MuteTests: XCTestCase {
    let builtIn = InputDevice(id: 82, uid: "BuiltInMicrophoneDevice", name: "MacBook Air Microphone",
                              hasMuteSwitch: true, hasVolume: true, isMuted: false, volume: 0.3)
    let usb = InputDevice(id: 90, uid: "usb-mic", name: "USB Mic", hasMuteSwitch: false, hasVolume: true, volume: 0.6)
    let iphone = InputDevice(id: 87, uid: "iphone", name: "iPhone Microphone", hasMuteSwitch: false, hasVolume: false)

    func testMutesBySwitchWhenAvailableAndByVolumeOtherwise() {
        var book = MuteBook(muted: true)
        let changes = book.plan([builtIn, usb, iphone])
        XCTAssertEqual(changes, [.setMute(device: 82, muted: true), .setVolume(device: 90, volume: 0)])
        XCTAssertEqual(book.savedVolumes, ["usb-mic": 0.6], "the switch device's volume is left alone")
        XCTAssertFalse(iphone.isMutable)
    }

    func testPlanIsIdempotent() {
        var book = MuteBook(muted: true)
        _ = book.plan([builtIn, usb])
        var mutedBuiltIn = builtIn; mutedBuiltIn.isMuted = true
        var silentUSB = usb; silentUSB.volume = 0
        XCTAssertEqual(book.plan([mutedBuiltIn, silentUSB]), [])
        XCTAssertEqual(book.savedVolumes["usb-mic"], 0.6, "a second pass must not overwrite the saved level with 0")
    }

    func testUnmuteRestoresExactVolume() {
        var book = MuteBook(muted: true)
        _ = book.plan([usb])
        book.muted = false
        var silentUSB = usb; silentUSB.volume = 0
        XCTAssertEqual(book.plan([silentUSB]), [.setVolume(device: 90, volume: 0.6)])
        XCTAssertTrue(book.savedVolumes.isEmpty)
    }

    func testReMutesWhenACallAppRaisesTheVolume() {
        var book = MuteBook(muted: true)
        _ = book.plan([usb])
        var raised = usb; raised.volume = 0.8
        XCTAssertEqual(book.plan([raised]), [.setVolume(device: 90, volume: 0)])
        XCTAssertEqual(book.savedVolumes["usb-mic"], 0.8, "the newest level the user (or app) chose is what comes back")
    }

    func testUnmuteLeavesUntouchedDevicesAlone() {
        var book = MuteBook(muted: false)
        var quiet = usb; quiet.volume = 0
        XCTAssertEqual(book.plan([quiet, builtIn]), [], "Hush never raises a volume it didn't lower")
    }

    func testNewHeadsetWhileMutedIsMutedToo() {
        var book = MuteBook(muted: true)
        let airpods = InputDevice(id: 120, uid: "airpods", name: "AirPods", hasMuteSwitch: true, hasVolume: false)
        XCTAssertEqual(book.plan([airpods]), [.setMute(device: 120, muted: true)])
    }

    func testLiveHushLeavesAnOutsideMuteAlone() {
        var book = MuteBook(muted: false)
        var headsetMuted = builtIn; headsetMuted.isMuted = true
        XCTAssertEqual(book.plan([headsetMuted]), [], "a mic muted by the user or a headset button stays muted")
    }

    func testMicMutedBeforeHushStaysMutedAfterUnmute() {
        var alreadyMuted = builtIn; alreadyMuted.isMuted = true
        var book = MuteBook(muted: true)
        XCTAssertEqual(book.plan([alreadyMuted]), [])
        XCTAssertTrue(book.mutedSwitches.isEmpty, "Hush didn't mute it, so it won't unmute it")
        book.muted = false
        XCTAssertEqual(book.plan([alreadyMuted]), [])
    }

    func testUnmuteReversesOnlyHushsOwnSwitches() {
        var book = MuteBook(muted: true)
        XCTAssertEqual(book.plan([builtIn]), [.setMute(device: 82, muted: true)])
        XCTAssertEqual(book.mutedSwitches, ["BuiltInMicrophoneDevice"])
        book.muted = false
        var nowMuted = builtIn; nowMuted.isMuted = true
        XCTAssertEqual(book.plan([nowMuted]), [.setMute(device: 82, muted: false)])
        XCTAssertTrue(book.mutedSwitches.isEmpty)
    }

    func testOldSavedBookWithoutSwitchesStillDecodes() throws {
        let old = Data(#"{"muted":true,"savedVolumes":{"a":0.5}}"#.utf8)
        let book = try JSONDecoder().decode(MuteBook.self, from: old)
        XCTAssertEqual(book, MuteBook(muted: true, savedVolumes: ["a": 0.5]))
    }

    func testIsSilent() {
        var d = builtIn
        XCTAssertFalse(d.isSilent)
        d.isMuted = true
        XCTAssertTrue(d.isSilent)
        var v = usb; v.volume = 0
        XCTAssertTrue(v.isSilent)
        XCTAssertFalse(iphone.isSilent)
    }

    func testBookRoundTripsThroughJSON() throws {
        let book = MuteBook(muted: true, savedVolumes: ["a": 0.5], mutedSwitches: ["b"])
        let back = try JSONDecoder().decode(MuteBook.self, from: JSONEncoder().encode(book))
        XCTAssertEqual(back, book)
    }
}

final class GestureTests: XCTestCase {
    func testTapToggles() {
        var g = HotkeyGesture()
        XCTAssertEqual(g.press(at: 0, muted: false), true, "mutes immediately on key-down")
        XCTAssertNil(g.release(at: 0.1), "a tap keeps the new state")
        XCTAssertEqual(g.press(at: 1, muted: true), false)
        XCTAssertNil(g.release(at: 1.2))
    }

    func testHoldWhileMutedIsPushToTalk() {
        var g = HotkeyGesture()
        XCTAssertEqual(g.press(at: 0, muted: true), false, "live as soon as the key goes down")
        XCTAssertEqual(g.release(at: 2.5), true, "muted again on release")
    }

    func testHoldWhileLiveIsCoughButton() {
        var g = HotkeyGesture()
        XCTAssertEqual(g.press(at: 0, muted: false), true)
        XCTAssertEqual(g.release(at: 0.35), false, "exactly the threshold counts as a hold")
    }

    func testKeyRepeatIsIgnored() {
        var g = HotkeyGesture()
        _ = g.press(at: 0, muted: false)
        XCTAssertNil(g.press(at: 0.05, muted: true))
        XCTAssertTrue(g.isPressed)
        var fresh = HotkeyGesture()
        XCTAssertNil(fresh.release(at: 1), "release without press does nothing")
    }
}

final class ListenerTests: XCTestCase {
    func testAppBundleFindsOutermostApp() {
        XCTAssertEqual(Listeners.appBundle(forExecutable: "/Applications/Google Chrome.app/Contents/Frameworks/Google Chrome Framework.framework/Versions/131/Helpers/Google Chrome Helper (Renderer).app/Contents/MacOS/Google Chrome Helper (Renderer)"),
                       "/Applications/Google Chrome.app")
        XCTAssertEqual(Listeners.appBundle(forExecutable: "/Applications/zoom.us.app/Contents/MacOS/zoom.us"), "/Applications/zoom.us.app")
        XCTAssertEqual(Listeners.appBundle(forExecutable: "/Applications/Foo.app"), "/Applications/Foo.app")
        XCTAssertNil(Listeners.appBundle(forExecutable: "/usr/sbin/coreaudiod"))
        XCTAssertEqual(Listeners.displayName(appPath: "/Applications/zoom.us.app"), "zoom.us")
    }

    func testMergeCollapsesHelpersAndDropsSelf() {
        let chrome = "/Applications/Google Chrome.app"
        let list = [
            Listener(pid: 10, bundleID: "com.google.Chrome.helper", appPath: chrome, name: "Google Chrome"),
            Listener(pid: 11, bundleID: "com.google.Chrome.helper.renderer", appPath: chrome, name: "Google Chrome"),
            Listener(pid: 12, bundleID: "dev.portfolio.hush", appPath: "/Applications/Hush.app", name: "Hush"),
            Listener(pid: 13, bundleID: "us.zoom.xos", appPath: "/Applications/zoom.us.app", name: "zoom.us"),
            Listener(pid: 14, bundleID: nil, appPath: nil, name: "sox"),
        ]
        XCTAssertEqual(Listeners.merge(list, excludingBundleID: "dev.portfolio.hush").map(\.name), ["Google Chrome", "sox", "zoom.us"])
    }

    func testSentences() {
        func l(_ n: String) -> Listener { Listener(pid: 1, bundleID: n, appPath: nil, name: n) }
        XCTAssertEqual(Listeners.sentence([], muted: false), "No app is using the microphone.")
        XCTAssertEqual(Listeners.sentence([l("Zoom")], muted: false), "Zoom is listening to you.")
        XCTAssertEqual(Listeners.sentence([l("Zoom")], muted: true), "Zoom is listening, but hears only silence.")
        XCTAssertEqual(Listeners.sentence([l("Zoom"), l("Slack")], muted: true), "Zoom and Slack are listening, but hear only silence.")
        XCTAssertEqual(Listeners.sentence([l("A"), l("B"), l("C"), l("D")], muted: false), "A, B and 2 more are listening to you.")
    }
}
