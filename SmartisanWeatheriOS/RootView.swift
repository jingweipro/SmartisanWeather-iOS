import SwiftUI
import UIKit

struct RootView: View {
    @EnvironmentObject private var store: WeatherStore
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("smartisan.weather.didAcknowledgePrivacy.v1") private var didAcknowledgePrivacy = false
    @State private var showsSearch = false
    @State private var showsCities = false
    @State private var didStart = false
    @State private var locksPaging = false

    private var currentTheme: WeatherTheme {
        guard let city = store.currentCity,
              let snapshot = store.weatherByKey[city.locationKey] else { return .sunny }
        return WeatherTheme(code: snapshot.current.weatherCode)
    }

    var body: some View {
        ZStack {
            LinearGradient(
                colors: SmartisanPalette.pageGradient(for: currentTheme, scheme: colorScheme),
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()
            .animation(SmartisanMotion.background, value: currentTheme)
            .animation(.easeInOut(duration: 0.25), value: colorScheme)

            if store.cities.isEmpty {
                ProgressView("正在载入天气")
            } else {
                SmartisanCityPager(count: store.cities.count, selection: $store.selectedIndex, isLocked: $locksPaging) { index in
                    WeatherPage(
                        city: store.cities[index],
                        showsSearch: $showsSearch,
                        showsCities: $showsCities,
                        locksPaging: $locksPaging
                    )
                }
            }
        }
        .task {
            guard !didStart else { return }
            didStart = true
            await store.start()
        }
        .task(id: scenePhase) {
            guard scenePhase == .active else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(600))
                guard !Task.isCancelled else { return }
                await store.refreshAll(force: true)
            }
        }
        .sheet(isPresented: $showsSearch) { CitySearchView() }
        .sheet(isPresented: $showsCities) { CityListView() }
        .sheet(isPresented: Binding(get: { !didAcknowledgePrivacy }, set: { if !$0 { didAcknowledgePrivacy = true } })) {
            FirstLaunchNotice { didAcknowledgePrivacy = true }
                .interactiveDismissDisabled()
        }
        .onOpenURL { url in
            guard url.scheme == "smartisanweather",
                  let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
                  let name = components.queryItems?.first(where: { $0.name == "name" })?.value,
                  let index = store.cities.firstIndex(where: { $0.name == name }) else { return }
            withAnimation(SmartisanMotion.pager) { store.selectedIndex = index }
        }
        .alert("天气", isPresented: Binding(get: { store.lastError != nil }, set: { if !$0 { store.lastError = nil } })) {
            Button("好") { store.lastError = nil }
        } message: { Text(store.lastError ?? "") }
    }
}

private struct WeatherPage: View {
    @EnvironmentObject private var store: WeatherStore
    @EnvironmentObject private var location: LocationService
    @Environment(\.colorScheme) private var colorScheme
    let city: WeatherCity
    @Binding var showsSearch: Bool
    @Binding var showsCities: Bool
    @Binding var locksPaging: Bool
    @State private var showsAlerts = false
    @State private var showsDetails = false
    @State private var refreshAngle = 0.0

    private var snapshot: WeatherSnapshot? { store.weatherByKey[city.locationKey] }
    private var theme: WeatherTheme { WeatherTheme(code: snapshot?.current.weatherCode ?? "00") }
    private var isLoading: Bool { store.loadingKeys.contains(city.locationKey) }

    var body: some View {
        GeometryReader { geometry in
            ScrollView(showsIndicators: false) {
                VStack(spacing: 0) {
                    title
                    controls
                    currentCard
                    forecastCard
                    indicators
                }
                .frame(maxWidth: min(480, geometry.size.width))
                .frame(maxWidth: .infinity)
                .padding(.bottom, 18)
            }
            .refreshable { await store.refresh(city, force: true) }
        }
        .fullScreenCover(isPresented: $showsAlerts) {
            AlertListView(city: city, alerts: snapshot?.alerts ?? [])
        }
    }

    private var title: some View {
        VStack(spacing: 8) {
            HStack(spacing: 5) {
                if city.isLocated { Image(systemName: "location.fill").font(.system(size: 9)) }
                Text(city.name).font(.system(size: 18, weight: .semibold, design: .default))
            }
            .foregroundStyle(SmartisanPalette.primary(colorScheme))
            Rectangle().fill(SmartisanPalette.secondary(colorScheme).opacity(0.18)).frame(width: 108, height: 0.67)
        }
        .frame(height: 48)
        .padding(.top, 2)
    }

    private var controls: some View {
        HStack(spacing: 8) {
            Button {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                store.toggleUnit()
            } label: {
                HStack(spacing: 5) {
                    Text("℃").opacity(store.unit == .celsius ? 1 : 0.28)
                    ZStack(alignment: store.unit == .celsius ? .leading : .trailing) {
                        Capsule().fill(SmartisanPalette.secondary(colorScheme).opacity(0.18)).frame(width: 31, height: 17)
                        Circle()
                            .fill(colorScheme == .dark ? Color(hex: 0xD9DCE1) : .white)
                            .shadow(color: .black.opacity(0.22), radius: 1, y: 1)
                            .frame(width: 15, height: 15)
                            .padding(.horizontal, 1)
                    }
                    .animation(SmartisanMotion.unit, value: store.unit)
                    Text("℉").opacity(store.unit == .fahrenheit ? 1 : 0.28)
                }
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(SmartisanPalette.secondary(colorScheme))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(store.unit == .celsius ? "当前摄氏度，切换到华氏度" : "当前华氏度，切换到摄氏度")

            Spacer()

            actionButton("location", label: "定位") {
                Task {
                    do { await store.resolveLocation(try await location.coordinate()) }
                    catch { store.lastError = error.localizedDescription }
                }
            }
            actionButton("arrow.clockwise", label: "刷新") {
                withAnimation(.linear(duration: 0.7)) { refreshAngle += 360 }
                Task { await store.refresh(city, force: true) }
            }
            .rotationEffect(.degrees(refreshAngle))
            actionButton("plus", label: "添加城市") { showsSearch = true }
            actionButton("list.bullet", label: "城市列表") { showsCities = true }
        }
        .padding(.horizontal, 25)
        .frame(height: 42)
    }

    private func actionButton(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(SmartisanPalette.secondary(colorScheme))
                .frame(width: 26, height: 26)
                .background(
                    Circle()
                        .fill(colorScheme == .dark ? Color(hex: 0x34383E) : .white.opacity(0.90))
                        .shadow(color: .black.opacity(colorScheme == .dark ? 0.34 : 0.12), radius: 2, y: 1)
                )
        }
        .buttonStyle(SmartisanPressButtonStyle())
        .accessibilityLabel(label)
    }

    private var currentCard: some View {
        ZStack(alignment: .topLeading) {
            NinePatchBackground(name: theme.topArtwork)
            RoundedRectangle(cornerRadius: 9).fill(SmartisanPalette.cardOverlay(colorScheme))
            if let snapshot {
                VStack(alignment: .leading, spacing: 0) {
                    Button { withAnimation(SmartisanMotion.content) { showsDetails.toggle() } } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            RollingTemperatureDigits(
                                value: store.unit.value(fromCelsius: snapshot.current.temperatureC),
                                unit: store.unit,
                                refreshVersion: store.refreshVersion(for: city)
                            )
                            HStack(spacing: 7) {
                                Text(WeatherVocabulary.description(for: snapshot.current.weatherCode))
                                if let aqi = snapshot.aqi {
                                    Text("空气质量 \(aqi)")
                                    Text(WeatherVocabulary.aqiDescription(aqi))
                                        .font(.system(size: 10, weight: .bold))
                                        .foregroundStyle(Color(hex: 0x4E84E8))
                                        .padding(.horizontal, 5).padding(.vertical, 2)
                                        .background(.white.opacity(0.84), in: RoundedRectangle(cornerRadius: 3))
                                }
                            }
                            .font(.system(size: 13.5, weight: .bold))
                            .foregroundStyle(.white)

                            if let alert = snapshot.alerts.first {
                                Button { showsAlerts = true } label: {
                                    HStack(spacing: 5) {
                                        SmartisanImage(name: "alert_left_icon").frame(width: 12, height: 12)
                                        Text("\(alert.type)\(alert.level)预警").lineLimit(1)
                                        Image(systemName: "chevron.right")
                                    }
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundStyle(.white.opacity(0.86))
                                }
                                .buttonStyle(.plain)
                                .padding(.top, 5)
                            }

                            Text("更新于 \(SmartisanDate.time(snapshot.current.publishedAt, timeZone: snapshot.timeZone))")
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(.white.opacity(0.60))
                                .padding(.top, 5)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    if showsDetails {
                        HStack(spacing: 18) {
                            metric("体感", snapshot.current.feelsLikeC.map { "\(store.unit.value(fromCelsius: $0))\(store.unit.symbol)" } ?? "--")
                            metric("湿度", snapshot.current.humidity.map { "\($0)%" } ?? "--")
                            metric("风速", snapshot.current.windSpeedKPH.map { String(format: "%.0f km/h", $0) } ?? "--")
                            metric("PM2.5", snapshot.pm25.map(String.init) ?? "--")
                        }
                        .transition(.opacity.combined(with: .move(edge: .top)))
                        .padding(.top, 10)
                    }
                }
                .padding(.leading, 24).padding(.top, 18).padding(.trailing, 15)
            } else if isLoading {
                ProgressView().tint(.white).frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                VStack(spacing: 8) {
                    Image(systemName: "wifi.exclamationmark").font(.title2)
                    Text("暂时无法获取天气").font(.system(size: 13, weight: .semibold))
                    Button("重新加载") { Task { await store.refresh(city, force: true) } }
                        .font(.system(size: 11, weight: .bold))
                }
                .foregroundStyle(.white.opacity(0.88))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 9))
        .frame(height: showsDetails ? 205 : 164)
        .padding(.horizontal, 21)
        .animation(SmartisanMotion.content, value: showsDetails)
    }

    private func metric(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.system(size: 8)).opacity(0.56)
            Text(value).font(.system(size: 10, weight: .bold))
        }
        .foregroundStyle(.white)
    }

    private var forecastCard: some View {
        Group {
            if let snapshot {
                VStack(spacing: 0) {
                    todayHeader(snapshot)
                    Divider().overlay(SmartisanPalette.forecastText(colorScheme).opacity(0.25)).padding(.horizontal, 15)
                    hourlyRow(snapshot.hourly, timeZone: snapshot.timeZone)
                    Divider().overlay(SmartisanPalette.forecastText(colorScheme).opacity(0.25)).padding(.horizontal, 15)
                    dailyRows(snapshot.daily, timeZone: snapshot.timeZone)
                    if let url = snapshot.attributionURL {
                        Link("数据来源：\(snapshot.source)", destination: url)
                            .font(.system(size: 8))
                            .foregroundStyle(SmartisanPalette.secondary(colorScheme).opacity(0.70))
                            .padding(.vertical, 10)
                    } else {
                        Text("数据来源：\(snapshot.source)")
                            .font(.system(size: 8))
                            .foregroundStyle(SmartisanPalette.secondary(colorScheme).opacity(0.70))
                            .padding(.vertical, 10)
                    }
                }
                .padding(.top, 14)
                .background {
                    ZStack {
                        NinePatchBackground(name: theme.forecastArtwork)
                        RoundedRectangle(cornerRadius: 9).fill(SmartisanPalette.cardOverlay(colorScheme))
                    }
                }
            } else {
                Color.clear.frame(height: 180)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 9))
        .padding(.horizontal, 21)
        .padding(.top, 10)
    }

    private func todayHeader(_ snapshot: WeatherSnapshot) -> some View {
        HStack {
            Text(SmartisanDate.weekday(snapshot.current.publishedAt, timeZone: snapshot.timeZone))
                .font(.system(size: 13.5, weight: .bold))
            Text("今天").font(.system(size: 10, weight: .bold)).foregroundStyle(SmartisanPalette.secondary(colorScheme))
            Spacer()
            if let day = snapshot.daily.first {
                Text("\(store.unit.value(fromCelsius: day.lowC))°")
                Text("\(store.unit.value(fromCelsius: day.highC))°")
            }
        }
        .font(.system(size: 12, weight: .semibold))
        .foregroundStyle(SmartisanPalette.forecastText(colorScheme))
        .padding(.horizontal, 17).padding(.bottom, 11)
    }

    private func hourlyRow(_ hours: [HourWeather], timeZone: TimeZone) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 3) {
                ForEach(hours.prefix(18)) { hour in
                    VStack(spacing: 4) {
                        Text(SmartisanDate.hour(hour.date, timeZone: timeZone))
                        SmartisanImage(name: WeatherVocabulary.iconName(for: hour.weatherCode, night: hour.isNight))
                            .frame(width: 30, height: 48)
                        Text("\(store.unit.value(fromCelsius: hour.temperatureC))°")
                    }
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(SmartisanPalette.forecastText(colorScheme))
                    .frame(width: 48, height: 94)
                }
            }
            .padding(.horizontal, 15)
        }
        .simultaneousGesture(
            DragGesture(minimumDistance: 2)
                .onChanged { value in if abs(value.translation.width) > abs(value.translation.height) { locksPaging = true } }
                .onEnded { _ in locksPaging = false }
        )
    }

    private func dailyRows(_ days: [DayWeather], timeZone: TimeZone) -> some View {
        VStack(spacing: 0) {
            ForEach(days.dropFirst()) { day in
                HStack {
                    Text(SmartisanDate.monthDay(day.date, timeZone: timeZone))
                    Text(SmartisanDate.weekday(day.date, timeZone: timeZone))
                    Spacer()
                    SmartisanImage(name: WeatherVocabulary.iconName(for: day.codeDay))
                        .frame(width: 27, height: 36)
                    Text("\(store.unit.value(fromCelsius: day.lowC))°").frame(width: 40, alignment: .trailing)
                    Text("\(store.unit.value(fromCelsius: day.highC))°").frame(width: 40, alignment: .trailing)
                }
                .font(.system(size: 13.5, weight: .semibold))
                .foregroundStyle(SmartisanPalette.forecastText(colorScheme))
                .frame(height: 42)
                .padding(.horizontal, 17)
            }
        }
    }

    private var indicators: some View {
        HStack(spacing: 5) {
            ForEach(store.cities.indices, id: \.self) { index in
                Circle()
                    .fill(SmartisanPalette.secondary(colorScheme).opacity(index == store.selectedIndex ? 0.72 : 0.24))
                    .frame(width: 5, height: 5)
            }
        }
        .padding(.top, 10)
    }
}

private struct SmartisanPressButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.92 : 1)
            .opacity(configuration.isPressed ? 0.75 : 1)
            .animation(.easeOut(duration: 0.10), value: configuration.isPressed)
    }
}

private enum SmartisanDate {
    static func formatter(_ format: String, timeZone: TimeZone) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.timeZone = timeZone
        formatter.dateFormat = format
        return formatter
    }

    static func time(_ date: Date, timeZone: TimeZone) -> String { formatter("HH:mm", timeZone: timeZone).string(from: date) }
    static func hour(_ date: Date, timeZone: TimeZone) -> String { formatter("HH", timeZone: timeZone).string(from: date) }
    static func monthDay(_ date: Date, timeZone: TimeZone) -> String { formatter("MM/dd", timeZone: timeZone).string(from: date) }
    static func weekday(_ date: Date, timeZone: TimeZone) -> String { formatter("EEEE", timeZone: timeZone).string(from: date) }
}

private struct FirstLaunchNotice: View {
    let accept: () -> Void

    var body: some View {
        VStack(spacing: 18) {
            Spacer()
            SmartisanImage(name: "little_icon_sunny").frame(width: 82, height: 82)
            Text("天气").font(.system(size: 28, weight: .semibold))
            Text("复刻 Smartisan 天气的界面与交互。天气数据由小米天气及其合作方提供；定位只在你主动点击定位按钮时使用，城市和缓存保存在本机。")
                .font(.system(size: 15))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .lineSpacing(5)
                .padding(.horizontal, 30)
            Spacer()
            Button("同意并开始使用", action: accept)
                .buttonStyle(.borderedProminent)
                .tint(Color(hex: 0xE65C53))
                .controlSize(.large)
                .padding(.bottom, 28)
        }
        .presentationDetents([.large])
    }
}
