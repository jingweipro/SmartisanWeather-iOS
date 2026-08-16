import AppIntents
import SwiftUI
import UIKit
import WidgetKit

enum WidgetTemperatureUnit: String, AppEnum {
    case celsius
    case fahrenheit

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "温度单位"
    static var caseDisplayRepresentations: [Self: DisplayRepresentation] = [
        .celsius: "摄氏度",
        .fahrenheit: "华氏度"
    ]

    func convert(_ celsius: Int) -> Int {
        self == .celsius ? celsius : Int((Double(celsius) * 1.8 + 32).rounded())
    }
}

struct WeatherWidgetIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "天气窗"
    static var description = IntentDescription("选择一个城市，在桌面查看实时天气和逐小时预报。")

    @Parameter(title: "城市", default: "北京")
    var cityName: String

    @Parameter(title: "温度单位", default: .celsius)
    var unit: WidgetTemperatureUnit
}

private struct WidgetHour: Hashable {
    var date: Date
    var temperatureC: Int
    var code: String
}

private struct WeatherWidgetEntry: TimelineEntry {
    var date: Date
    var city: String
    var temperatureC: Int
    var lowC: Int?
    var highC: Int?
    var weatherCode: String
    var aqi: Int?
    var hours: [WidgetHour]
    var unit: WidgetTemperatureUnit
    var failed = false

    static func placeholder(unit: WidgetTemperatureUnit = .celsius) -> Self {
        .init(
            date: .now,
            city: "北京",
            temperatureC: 25,
            lowC: 18,
            highC: 29,
            weatherCode: "01",
            aqi: 42,
            hours: (1...4).map { .init(date: .now.addingTimeInterval(Double($0) * 3600), temperatureC: 24 + $0, code: $0 > 2 ? "00" : "01") },
            unit: unit
        )
    }
}

private struct WeatherWidgetProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> WeatherWidgetEntry { .placeholder() }

    func snapshot(for configuration: WeatherWidgetIntent, in context: Context) async -> WeatherWidgetEntry {
        if context.isPreview { return .placeholder(unit: configuration.unit) }
        return await load(configuration)
    }

    func timeline(for configuration: WeatherWidgetIntent, in context: Context) async -> Timeline<WeatherWidgetEntry> {
        let entry = await load(configuration)
        return Timeline(entries: [entry], policy: .after(.now.addingTimeInterval(30 * 60)))
    }

    private func load(_ configuration: WeatherWidgetIntent) async -> WeatherWidgetEntry {
        do {
            return try await WidgetWeatherService.fetch(city: configuration.cityName, unit: configuration.unit)
        } catch {
            var fallback = WeatherWidgetEntry.placeholder(unit: configuration.unit)
            fallback.city = configuration.cityName.isEmpty ? "北京" : configuration.cityName
            fallback.failed = true
            return fallback
        }
    }
}

@main
struct SmartisanWeatherWidgetBundle: WidgetBundle {
    var body: some Widget {
        SmartisanWeatherWidget()
    }
}

private struct SmartisanWeatherWidget: Widget {
    let kind = "SmartisanWeatherWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: kind, intent: WeatherWidgetIntent.self, provider: WeatherWidgetProvider()) { entry in
            WeatherWidgetView(entry: entry)
                .containerBackground(for: .widget) { Color.clear }
        }
        .configurationDisplayName("天气窗")
        .description("当前天气和未来数小时预报")
        .supportedFamilies([.systemSmall, .systemMedium])
        .contentMarginsDisabled()
    }
}

private struct WeatherWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: WeatherWidgetEntry

    var body: some View {
        ZStack {
            WidgetArtwork(name: artworkName)
            LinearGradient(colors: [.black.opacity(0.04), .black.opacity(0.22)], startPoint: .top, endPoint: .bottom)
            if family == .systemMedium { medium } else { small }
        }
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .widgetURL(URL(string: "smartisanweather://city?name=\(entry.city.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? "")"))
    }

    private var small: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(entry.city).font(.system(size: 15, weight: .semibold))
                Spacer()
                WidgetArtwork(name: WidgetVocabulary.icon(entry.weatherCode)).frame(width: 34, height: 34)
            }
            Spacer(minLength: 2)
            Text("\(entry.unit.convert(entry.temperatureC))°")
                .font(.system(size: 47, weight: .light, design: .rounded))
                .monospacedDigit()
            Text(WidgetVocabulary.description(entry.weatherCode))
                .font(.system(size: 13, weight: .semibold))
            HStack(spacing: 7) {
                if let low = entry.lowC, let high = entry.highC {
                    Text("\(entry.unit.convert(low))° / \(entry.unit.convert(high))°")
                }
                if let aqi = entry.aqi { Text("AQI \(aqi)") }
            }
            .font(.system(size: 10, weight: .medium))
            .foregroundStyle(.white.opacity(0.72))
            if entry.failed { Text("更新失败 · 显示示例").font(.system(size: 8)).foregroundStyle(.white.opacity(0.52)) }
        }
        .foregroundStyle(.white)
        .padding(15)
    }

    private var medium: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(entry.city).font(.system(size: 16, weight: .semibold))
                Text("\(entry.unit.convert(entry.temperatureC))°")
                    .font(.system(size: 50, weight: .light, design: .rounded))
                    .monospacedDigit()
                Text(WidgetVocabulary.description(entry.weatherCode))
                    .font(.system(size: 13, weight: .semibold))
                if let aqi = entry.aqi {
                    Text("空气质量 \(aqi)  \(WidgetVocabulary.aqi(aqi))")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(.white.opacity(0.72))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 5) {
                ForEach(Array(entry.hours.prefix(4).enumerated()), id: \.offset) { _, hour in
                    VStack(spacing: 5) {
                        Text(hour.date, format: .dateTime.hour(.twoDigits(amPM: .omitted)))
                        WidgetArtwork(name: WidgetVocabulary.icon(hour.code)).frame(width: 27, height: 34)
                        Text("\(entry.unit.convert(hour.temperatureC))°")
                    }
                    .font(.system(size: 10, weight: .semibold))
                    .frame(width: 40)
                }
            }
        }
        .foregroundStyle(.white)
        .padding(17)
    }

    private var artworkName: String {
        switch entry.weatherCode {
        case "01": "bg_weather_info_cloud.9"
        case "02"..."12", "19", "21"..."25": "bg_weather_info_rain.9"
        case "13"..."17", "26"..."28": "bg_weather_info_snow.9"
        case "18", "32", "49", "57", "58": "bg_weather_info_foggy.9"
        case "53"..."56": "bg_weather_info_haze.9"
        case "20", "29"..."31": "bg_weather_info_sandstorm.9"
        default: "bg_weather_info_sunny.9"
        }
    }
}

private struct WidgetArtwork: View {
    let name: String

    var body: some View {
        if let image = WidgetAssets.image(name) {
            Image(uiImage: image).resizable().scaledToFill()
        } else {
            LinearGradient(colors: [Color(red: 0.39, green: 0.63, blue: 0.91), Color(red: 0.27, green: 0.48, blue: 0.79)], startPoint: .top, endPoint: .bottom)
        }
    }
}

private enum WidgetAssets {
    static func image(_ name: String) -> UIImage? {
        let ninePatch = name.hasSuffix(".9")
        let resource = ninePatch ? name : String(name.split(separator: ".").first ?? Substring(name))
        guard let path = Bundle.main.path(forResource: resource, ofType: "png", inDirectory: "WidgetAssets"),
              let image = UIImage(contentsOfFile: path) else { return nil }
        guard ninePatch, let source = image.cgImage,
              let cropped = source.cropping(to: CGRect(x: 1, y: 1, width: source.width - 2, height: source.height - 2)) else { return image }
        return UIImage(cgImage: cropped, scale: image.scale, orientation: image.imageOrientation)
    }
}

private enum WidgetVocabulary {
    static func normalize(_ raw: Any?) -> String {
        let number = (raw as? NSNumber)?.intValue ?? Int(raw as? String ?? "") ?? 99
        return number < 20 ? String(format: "%02d", number) : String(number)
    }

    static func description(_ code: String) -> String {
        ["00":"晴", "01":"多云", "02":"阴", "03":"阵雨", "04":"雷阵雨", "05":"冰雹", "06":"雨夹雪", "07":"小雨", "08":"中雨", "09":"大雨", "10":"暴雨", "13":"阵雪", "14":"小雪", "15":"中雪", "16":"大雪", "17":"暴雪", "18":"雾", "19":"冻雨", "29":"浮尘", "30":"扬沙", "31":"沙尘暴", "53":"霾", "54":"中度霾", "55":"重度霾", "56":"严重霾"][code] ?? "天气"
    }

    static func icon(_ code: String) -> String {
        switch code {
        case "00": "little_icon_sunny"
        case "01": "little_icon_cloudy"
        case "02": "little_icon_overcast"
        case "03": "little_icon_shower"
        case "04": "little_icon_thundershower"
        case "05": "little_icon_thundershowerhail"
        case "06", "19": "little_icon_icerain"
        case "07": "little_icon_lightrain"
        case "08", "21": "little_icon_moderaterain"
        case "09", "22": "little_icon_heavyrain"
        case "10"..."12", "23"..."25": "little_icon_storm"
        case "13": "little_icon_snow"
        case "14": "little_icon_lightsnow"
        case "15", "26": "little_icon_moderatesnow"
        case "16", "17", "27", "28": "little_icon_heavysnow"
        case "18", "32", "49", "57", "58": "little_icon_foggy"
        case "20", "29"..."31": "little_icon_sandstorm"
        case "53"..."56": "little_icon_haze"
        default: "little_icon_unknown"
        }
    }

    static func aqi(_ value: Int) -> String {
        switch value { case ...50: "优"; case ...100: "良"; case ...150: "轻度污染"; case ...200: "中度污染"; default: "重度污染" }
    }
}

private enum WidgetWeatherService {
    static func fetch(city: String, unit: WidgetTemperatureUnit) async throws -> WeatherWidgetEntry {
        let query = city.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "北京" : city
        var search = URLComponents(string: "https://weatherapi.market.xiaomi.com/wtr-v3/location/city/search")!
        search.queryItems = [URLQueryItem(name: "name", value: query), URLQueryItem(name: "locale", value: "zh_cn")]
        let (cityData, _) = try await URLSession.shared.data(from: search.url!)
        guard let rows = try JSONSerialization.jsonObject(with: cityData) as? [[String: Any]],
              let row = rows.first(where: { (($0["status"] as? NSNumber)?.intValue ?? 1) == 0 }),
              let locationKey = (row["locationKey"] ?? row["key"]) as? String else { throw URLError(.cannotParseResponse) }
        let displayName = (row["name"] as? String) ?? query

        var weather = URLComponents(string: "https://weatherapi.market.xiaomi.com/wtr-v3/weather/all")!
        weather.queryItems = [
            .init(name: "latitude", value: "0"), .init(name: "longitude", value: "0"),
            .init(name: "locationKey", value: locationKey), .init(name: "days", value: "15"),
            .init(name: "appKey", value: "weather20151024"), .init(name: "sign", value: "zUFJoAR2ZVrDy1vF3D07"),
            .init(name: "isGlobal", value: locationKey.hasPrefix("accu:") ? "true" : "false"), .init(name: "locale", value: "zh_cn")
        ]
        let (data, _) = try await URLSession.shared.data(from: weather.url!)
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let current = root["current"] as? [String: Any],
              let currentTemp = integer((current["temperature"] as? [String: Any])?["value"]) else { throw URLError(.cannotParseResponse) }
        let code = WidgetVocabulary.normalize(current["weather"])
        let daily = root["forecastDaily"] as? [String: Any]
        let temps = ((daily?["temperature"] as? [String: Any])?["value"] as? [[String: Any]])?.first
        let hourly = root["forecastHourly"] as? [String: Any]
        let hourTemps = (hourly?["temperature"] as? [String: Any])?["value"] as? [Any] ?? []
        let hourCodes = (hourly?["weather"] as? [String: Any])?["value"] as? [Any] ?? []
        let base = ISO8601DateFormatter().date(from: ((hourly?["temperature"] as? [String: Any])?["pubTime"] as? String) ?? "") ?? .now
        let hours = zip(hourTemps, hourCodes).prefix(4).enumerated().compactMap { index, pair -> WidgetHour? in
            guard let temperature = integer(pair.0) else { return nil }
            return .init(date: base.addingTimeInterval(Double(index) * 3600), temperatureC: temperature, code: WidgetVocabulary.normalize(pair.1))
        }
        return .init(
            date: .now,
            city: displayName,
            temperatureC: currentTemp,
            lowC: integer(temps?["to"]),
            highC: integer(temps?["from"]),
            weatherCode: code,
            aqi: integer((root["aqi"] as? [String: Any])?["aqi"]),
            hours: hours,
            unit: unit
        )
    }

    private static func integer(_ value: Any?) -> Int? {
        if let number = value as? NSNumber { return number.intValue }
        if let string = value as? String, let double = Double(string) { return Int(double.rounded()) }
        return nil
    }
}
