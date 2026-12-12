import SwiftUI

@main
struct UyanAlarmApp: App {
    @StateObject private var store = AlarmStore.shared
    @StateObject private var mission = MissionController.shared
    @Environment(\.scenePhase) private var scenePhase

    init() {
        PhoneConnectivity.shared.activate()
        AlarmScheduler.shared.startObservingAlarms()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                .environmentObject(mission)
                .preferredColorScheme(.dark)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                AlarmScheduler.shared.checkForAlertingAlarms()
                AlarmStore.shared.resync()
            }
        }
    }
}

struct RootView: View {
    @EnvironmentObject private var mission: MissionController

    var body: some View {
        AlarmListView()
            .fullScreenCover(isPresented: Binding(
                get: { mission.state != nil },
                set: { _ in }
            )) {
                MissionView()
                    .interactiveDismissDisabled(true)
            }
    }
}
