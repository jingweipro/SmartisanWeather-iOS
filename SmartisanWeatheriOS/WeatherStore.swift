import CoreLocation
import Foundation
import SwiftUI

@MainActor
final class WeatherStore: ObservableObject {
    @Published private(set) var cities: [WeatherCity]
    @Published private(set) var weatherByKey: [String: WeatherSnapshot]
    @Published var selectedIndex = 0
    @Published private(set) var loadingKeys = Set<String>()
    @Published var lastError: String?
    @Published var searchResults: [WeatherCity] = []
    @Published var isSearching = false
    @Published var unit: TemperatureUnit
    @Published private(set) var refreshVersions: [String: Int] = [:]

    private let service = XiaomiWeatherService()
    private let defaults = UserDefaults.standard
    private let citiesKey = "smartisan.weather.cities.v1"
    private let cacheKey = "smartisan.weather.cache.v1"
    private let unitKey = "smartisan.weather.unit.v1"

    init() {
        let decoder = JSONDecoder()
        if let data = defaults.data(forKey: citiesKey),
           let stored = try? decoder.decode([WeatherCity].self, from: data), !stored.isEmpty {
            cities = stored
        } else {
            cities = [WeatherCity(locationKey: "weathercn:101010100", name: "北京", parentName: "北京", country: "中国")]
        }
        if let data = defaults.data(forKey: cacheKey),
           let stored = try? decoder.decode([String: WeatherSnapshot].self, from: data) {
            weatherByKey = stored
        } else {
            weatherByKey = [:]
        }
        unit = TemperatureUnit(rawValue: defaults.string(forKey: unitKey) ?? "") ?? .celsius
    }

    var currentCity: WeatherCity? { cities.indices.contains(selectedIndex) ? cities[selectedIndex] : nil }

    func start() async {
        await refreshAll(force: false)
    }

    func refreshCurrent(force: Bool = true) async {
        guard let city = currentCity else { return }
        await refresh(city, force: force)
    }

    func refreshAll(force: Bool) async {
        for city in cities { await refresh(city, force: force) }
    }

    func refresh(_ city: WeatherCity, force: Bool) async {
        if loadingKeys.contains(city.locationKey) { return }
        if !force, let cached = weatherByKey[city.locationKey], Date().timeIntervalSince(cached.fetchedAt) < 600 { return }
        loadingKeys.insert(city.locationKey)
        defer { loadingKeys.remove(city.locationKey) }
        do {
            let snapshot = try await service.fetchWeather(for: city)
            withAnimation(.easeInOut(duration: 0.4)) { weatherByKey[city.locationKey] = snapshot }
            refreshVersions[city.locationKey, default: 0] += 1
            lastError = nil
            persistCache()
        } catch {
            lastError = error.localizedDescription
        }
    }

    func search(_ query: String) async {
        let normalized = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalized.isEmpty else { searchResults = []; return }
        isSearching = true
        defer { isSearching = false }
        do {
            searchResults = try await service.searchCities(normalized)
            lastError = nil
        } catch {
            searchResults = []
            lastError = error.localizedDescription
        }
    }

    func add(_ city: WeatherCity) async {
        if let index = cities.firstIndex(where: { $0.locationKey == city.locationKey }) {
            selectedIndex = index
            return
        }
        guard cities.count < 12 else { lastError = "最多只能添加 12 个城市"; return }
        cities.append(city)
        selectedIndex = cities.count - 1
        persistCities()
        await refresh(city, force: true)
    }

    func delete(at offsets: IndexSet) {
        let protected = offsets.filter { cities[$0].isLocated }
        guard protected.isEmpty else { lastError = "定位城市不能删除"; return }
        for index in offsets.sorted(by: >) {
            let removed = cities.remove(at: index)
            weatherByKey.removeValue(forKey: removed.locationKey)
        }
        if cities.isEmpty {
            cities = [WeatherCity(locationKey: "weathercn:101010100", name: "北京", parentName: "北京", country: "中国")]
        }
        selectedIndex = min(selectedIndex, cities.count - 1)
        persistCities(); persistCache()
    }

    func move(from offsets: IndexSet, to destination: Int) {
        guard !offsets.contains(where: { cities[$0].isLocated }) else {
            lastError = "定位城市固定在列表顶部"
            return
        }
        withAnimation(SmartisanMotion.dragSwap) {
            cities.move(fromOffsets: offsets, toOffset: destination)
        }
        persistCities()
    }

    func focus(_ city: WeatherCity) {
        if let index = cities.firstIndex(of: city) { selectedIndex = index }
    }

    func toggleUnit() {
        withAnimation(.easeInOut(duration: 0.3)) {
            unit = unit == .celsius ? .fahrenheit : .celsius
        }
        defaults.set(unit.rawValue, forKey: unitKey)
    }

    func refreshVersion(for city: WeatherCity) -> Int {
        refreshVersions[city.locationKey, default: 0]
    }

    func resolveLocation(_ coordinate: CLLocationCoordinate2D) async {
        do {
            guard var city = try await service.city(latitude: coordinate.latitude, longitude: coordinate.longitude) else {
                lastError = "无法匹配当前位置的天气城市"
                return
            }
            city.isLocated = true
            if let old = cities.firstIndex(where: \.isLocated) {
                cities[old] = city
            } else {
                cities.insert(city, at: 0)
            }
            persistCities()
            selectedIndex = cities.firstIndex(of: city) ?? 0
            await refresh(city, force: true)
        } catch {
            lastError = error.localizedDescription
        }
    }

    private func persistCities() {
        if let data = try? JSONEncoder().encode(cities) { defaults.set(data, forKey: citiesKey) }
    }

    private func persistCache() {
        if let data = try? JSONEncoder().encode(weatherByKey) { defaults.set(data, forKey: cacheKey) }
    }
}
