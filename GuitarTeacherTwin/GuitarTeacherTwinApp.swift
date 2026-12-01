import SwiftUI

@main
struct GuitarTeacherTwinApp: App {
    @State private var library = StudioLibrary.appLibrary()
    @State private var pass = StudioPass()

    var body: some Scene {
        WindowGroup {
            ContentView().environment(library).environment(pass).task { await pass.start() }
            #if DEBUG
                .defaultAppStorage(StudioLibrary.testLibraryID.flatMap { UserDefaults(suiteName: "FretroomUITest-" + $0.uuidString) } ?? .standard)
            #endif
            #if os(macOS)
                .frame(minWidth: 640, minHeight: 520)
            #endif
        }
        #if os(macOS)
        .defaultSize(width: 1080, height: 780)
        #endif
    }
}
