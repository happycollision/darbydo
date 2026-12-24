import AVFoundation
import SwiftUI

@main
struct DarbyDoApp: App {
    init() {
        // .ambient: the ringer/mute switch silences the game, and it mixes
        // with other audio instead of interrupting it. Errors are ignored.
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.ambient, mode: .default, options: [])
        try? session.setActive(true)
    }

    var body: some Scene {
        WindowGroup {
            GameWebView()
                .ignoresSafeArea()
                .background(Color.black.ignoresSafeArea())
                .statusBarHidden(true)
                .persistentSystemOverlays(.hidden)
                .defersSystemGestures(on: .all)
        }
    }
}
