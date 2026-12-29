import SwiftUI

struct RootView: View {
    @EnvironmentObject private var controller: ScooterController
    @EnvironmentObject private var tripRecorder: TripRecorder
    @EnvironmentObject private var energyLogger: EnergyLogger

    var body: some View {
        TabView {
            ContentView()
                .tabItem { Label("Scooter", systemImage: "bolt.circle") }
            TripsListView()
                .tabItem { Label("Trips", systemImage: "map") }
            BatteryView()
                .tabItem { Label("Battery", systemImage: "battery.100.bolt") }
            SettingsView()
                .tabItem { Label("Settings", systemImage: "gearshape") }
        }
        .onAppear {
            tripRecorder.bind(controller: controller)
            energyLogger.bind(controller: controller, tripRecorder: tripRecorder)
        }
    }
}
