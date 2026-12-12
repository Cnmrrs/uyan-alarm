import SwiftUI
import WatchKit

@main
struct UyanAlarmWatchApp: App {
    @WKApplicationDelegateAdaptor(WatchAppDelegate.self) private var appDelegate
    @StateObject private var store = WatchStore.shared
    @StateObject private var alarm = WatchAlarmController.shared
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            Group {
                if alarm.mission != nil {
                    WatchMissionView()
                } else {
                    WatchHomeView()
                }
            }
            .environmentObject(store)
            .environmentObject(alarm)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { alarm.reschedule(with: store.alarms) }
        }
    }
}

final class WatchAppDelegate: NSObject, WKApplicationDelegate {
    func applicationDidFinishLaunching() {
        WatchConnectivityManager.shared.activate()
    }

    /// Zamanlanmış akıllı alarm oturumu başlarken uygulama kapalıysa sistem burayı çağırır.
    func handle(_ extendedRuntimeSession: WKExtendedRuntimeSession) {
        Task { @MainActor in
            WatchAlarmController.shared.adopt(extendedRuntimeSession)
        }
    }
}
