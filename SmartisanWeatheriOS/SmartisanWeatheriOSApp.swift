import SwiftUI

@main
struct SmartisanWeatheriOSApp: App {
    @StateObject private var store = WeatherStore()
    @StateObject private var location = LocationService()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                .environmentObject(location)
        }
    }
}
