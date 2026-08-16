import SwiftUI

struct CitySearchView: View {
    @EnvironmentObject private var store: WeatherStore
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @Environment(\.colorScheme) private var colorScheme

    private let hotCities = [
        WeatherCity(locationKey: "weathercn:101010100", name: "北京", parentName: "北京", country: "中国"),
        WeatherCity(locationKey: "weathercn:101020100", name: "上海", parentName: "上海", country: "中国"),
        WeatherCity(locationKey: "weathercn:101030100", name: "天津", parentName: "天津", country: "中国"),
        WeatherCity(locationKey: "weathercn:101280101", name: "广州", parentName: "广东", country: "中国"),
        WeatherCity(locationKey: "weathercn:101040100", name: "重庆", parentName: "重庆", country: "中国"),
        WeatherCity(locationKey: "weathercn:101190101", name: "南京", parentName: "江苏", country: "中国"),
        WeatherCity(locationKey: "weathercn:101210101", name: "杭州", parentName: "浙江", country: "中国"),
        WeatherCity(locationKey: "weathercn:101190401", name: "苏州", parentName: "江苏", country: "中国"),
        WeatherCity(locationKey: "weathercn:101280601", name: "深圳", parentName: "广东", country: "中国"),
        WeatherCity(locationKey: "weathercn:101230201", name: "厦门", parentName: "福建", country: "中国")
    ]

    var body: some View {
        NavigationStack {
            List {
                if query.isEmpty {
                    Section("热门城市") {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 4), spacing: 10) {
                            ForEach(hotCities) { city in
                                Button(city.name) { add(city) }
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundStyle(SmartisanPalette.primary(colorScheme))
                                    .frame(maxWidth: .infinity, minHeight: 34)
                                    .background(
                                        NinePatchBackground(name: store.cities.contains(where: { $0.locationKey == city.locationKey }) ? "bg_hot_city_item_selected.9" : "bg_hot_city_item_default.9")
                                    )
                                    .buttonStyle(.plain)
                            }
                        }
                        .padding(.vertical, 8)
                    }
                } else if store.isSearching {
                    HStack { Spacer(); ProgressView(); Spacer() }
                } else if store.searchResults.isEmpty {
                    ContentUnavailableView("没有找到城市", systemImage: "magnifyingglass", description: Text("试试城市、区县或英文名称"))
                } else {
                    ForEach(store.searchResults) { city in
                        Button { add(city) } label: {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(city.name).foregroundStyle(.primary)
                                if !city.subtitle.isEmpty { Text(city.subtitle).font(.caption).foregroundStyle(.secondary) }
                            }
                        }
                    }
                }
            }
            .listStyle(.plain)
            .scrollBounceBehavior(.always)
            .navigationTitle("添加城市")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } } }
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "输入城市名称")
            .task(id: query) {
                guard !query.isEmpty else { store.searchResults = []; return }
                try? await Task.sleep(for: .milliseconds(350))
                guard !Task.isCancelled else { return }
                await store.search(query)
            }
        }
    }

    private func add(_ city: WeatherCity) {
        Task { await store.add(city); dismiss() }
    }
}

struct CityListView: View {
    @EnvironmentObject private var store: WeatherStore
    @Environment(\.dismiss) private var dismiss
    @State private var editMode: EditMode = .active
    @State private var showsSearch = false
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        NavigationStack {
            List {
                ForEach(store.cities) { city in
                    Button {
                        store.focus(city); dismiss()
                    } label: {
                        HStack(spacing: 11) {
                            if city.isLocated { Image(systemName: "location.fill").foregroundStyle(.secondary) }
                            VStack(alignment: .leading, spacing: 3) {
                                Text(city.name).font(.system(size: 16, weight: .semibold)).foregroundStyle(.primary)
                                if let weather = store.weatherByKey[city.locationKey] {
                                    Text("\(WeatherVocabulary.description(for: weather.current.weatherCode))  \(store.unit.value(fromCelsius: weather.current.temperatureC))\(store.unit.symbol)")
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                            }
                            Spacer()
                            if let weather = store.weatherByKey[city.locationKey] {
                                SmartisanImage(name: WeatherVocabulary.iconName(for: weather.current.weatherCode))
                                    .frame(width: 28, height: 34)
                            }
                            SmartisanImage(name: city.isLocated ? "list_icon_move_disable" : "list_icon_move")
                                .frame(width: 18, height: 28)
                                .opacity(0.72)
                        }
                    }
                    .buttonStyle(.plain)
                    .listRowBackground(SmartisanPalette.surface(colorScheme))
                    .moveDisabled(city.isLocated)
                }
                .onDelete(perform: store.delete)
                .onMove(perform: store.move)
            }
            .environment(\.editMode, $editMode)
            .scrollContentBackground(.hidden)
            .background(SmartisanPalette.surface(colorScheme))
            .navigationTitle("城市列表")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("添加") { showsSearch = true } }
                ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } }
            }
            .sheet(isPresented: $showsSearch) { CitySearchView() }
        }
    }
}

struct AlertListView: View {
    @Environment(\.dismiss) private var dismiss
    let city: WeatherCity
    let alerts: [WeatherAlert]
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: 12) {
                    if alerts.isEmpty {
                        ContentUnavailableView("暂无天气预警", systemImage: "checkmark.shield")
                    }
                    ForEach(alerts) { alert in
                        VStack(alignment: .leading, spacing: 10) {
                            Text(alert.title).font(.headline)
                            if let date = alert.publishedAt {
                                Text(date.formatted(date: .abbreviated, time: .shortened)).font(.caption).foregroundStyle(.secondary)
                            }
                            Divider()
                            Text(alert.detail).font(.system(size: 15)).lineSpacing(5)
                        }
                        .padding(16)
                        .background(SmartisanPalette.surface(colorScheme), in: RoundedRectangle(cornerRadius: 10))
                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(colorScheme == .dark ? .white.opacity(0.08) : .black.opacity(0.08)))
                    }
                }
                .padding()
            }
            .background(colorScheme == .dark ? Color(hex: 0x17191C) : Color(red: 0.96, green: 0.96, blue: 0.96))
            .navigationTitle("\(city.name)天气预警")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } } }
        }
    }
}
