import Foundation

struct WeatherCity: Codable, Hashable, Identifiable, Sendable {
    var locationKey: String
    var name: String
    var parentName: String
    var country: String
    var isLocated: Bool = false

    var id: String { locationKey }
    var subtitle: String {
        [parentName, country]
            .filter { !$0.isEmpty && $0 != name }
            .joined(separator: "，")
    }
}

struct CurrentWeather: Codable, Hashable, Sendable {
    var temperatureC: Int
    var feelsLikeC: Int?
    var humidity: Int?
    var weatherCode: String
    var windDegrees: Double?
    var windSpeedKPH: Double?
    var publishedAt: Date
}

struct HourWeather: Codable, Hashable, Identifiable, Sendable {
    var date: Date
    var temperatureC: Int
    var weatherCode: String
    var isNight: Bool

    var id: Date { date }
}

struct DayWeather: Codable, Hashable, Identifiable, Sendable {
    var date: Date
    var lowC: Int
    var highC: Int
    var codeDay: String
    var codeNight: String

    var id: Date { date }
}

struct WeatherAlert: Codable, Hashable, Identifiable, Sendable {
    var title: String
    var type: String
    var level: String
    var detail: String
    var publishedAt: Date?

    var id: String { "\(title)-\(publishedAt?.timeIntervalSince1970 ?? 0)" }
}

struct WeatherSnapshot: Codable, Hashable, Sendable {
    var current: CurrentWeather
    var hourly: [HourWeather]
    var daily: [DayWeather]
    var alerts: [WeatherAlert]
    var aqi: Int?
    var pm25: Int?
    var uvIndex: String?
    var source: String
    var attributionURL: URL?
    var fetchedAt: Date
    /// The UTC offset carried by Xiaomi's ISO-8601 timestamps. Optional keeps old caches decodable.
    var timezoneOffsetSeconds: Int?

    var timeZone: TimeZone {
        TimeZone(secondsFromGMT: timezoneOffsetSeconds ?? TimeZone.current.secondsFromGMT()) ?? .current
    }
}

enum TemperatureUnit: String, Codable, Sendable {
    case celsius
    case fahrenheit

    func value(fromCelsius value: Int) -> Int {
        self == .celsius ? value : Int((Double(value) * 1.8 + 32).rounded())
    }

    var symbol: String { self == .celsius ? "℃" : "℉" }
}

enum WeatherTheme: String, Sendable {
    case sunny, cloud, rain, snow, foggy, haze, sandstorm

    init(code: String) {
        switch code {
        case "00": self = .sunny
        case "01": self = .cloud
        case "02", "03"..."12", "19", "21"..."25": self = .rain
        case "13"..."17", "26"..."28": self = .snow
        case "18", "32", "49", "57", "58": self = .foggy
        case "53"..."56": self = .haze
        case "20", "29"..."31": self = .sandstorm
        default: self = .sunny
        }
    }

    var topArtwork: String {
        switch self {
        case .sunny: "bg_weather_info_sunny.9"
        case .cloud: "bg_weather_info_cloud.9"
        case .rain: "bg_weather_info_rain.9"
        case .snow: "bg_weather_info_snow.9"
        case .foggy: "bg_weather_info_foggy.9"
        case .haze: "bg_weather_info_haze.9"
        case .sandstorm: "bg_weather_info_sandstorm.9"
        }
    }

    var forecastArtwork: String {
        switch self {
        case .sunny, .cloud: "bg_forecast_sunny.9"
        case .rain: "bg_forecast_rain.9"
        case .snow: "bg_forecast_snow.9"
        case .foggy: "bg_forecast_foggy.9"
        case .haze: "bg_forecast_haze.9"
        case .sandstorm: "bg_forecast_sandstorm.9"
        }
    }
}

enum WeatherVocabulary {
    static func smartisanCode(_ raw: Any?) -> String {
        let value: Int?
        if let number = raw as? NSNumber { value = number.intValue }
        else if let string = raw as? String { value = Int(string) }
        else { value = nil }
        guard let value else { return "99" }
        switch value {
        case 0...19: return String(format: "%02d", value)
        case 20: return "31"
        case 21...31: return "\(value)"
        case 35: return "18"
        case 49, 53...58, 99: return "\(value)"
        default: return "99"
        }
    }

    static func description(for code: String) -> String {
        [
            "00": "晴", "01": "多云", "02": "阴", "03": "阵雨", "04": "雷阵雨",
            "05": "冰雹", "06": "雨夹雪", "07": "小雨", "08": "中雨", "09": "大雨",
            "10": "暴雨", "11": "大暴雨", "12": "特大暴雨", "13": "阵雪", "14": "小雪",
            "15": "中雪", "16": "大雪", "17": "暴雪", "18": "雾", "19": "冻雨",
            "20": "沙尘", "21": "中雨", "22": "大雨", "23": "暴雨", "24": "大暴雨",
            "25": "特大暴雨", "26": "中雪", "27": "大雪", "28": "暴雪", "29": "浮尘",
            "30": "扬沙", "31": "沙尘暴", "32": "浓雾", "49": "强浓雾", "53": "霾",
            "54": "中度霾", "55": "重度霾", "56": "严重霾", "57": "大雾", "58": "特强浓雾"
        ][code] ?? "--"
    }

    static func iconName(for code: String, night: Bool = false) -> String {
        switch code {
        case "00": return night ? "little_icon_sunny_night" : "little_icon_sunny"
        case "01": return night ? "little_icon_cloudy_night" : "little_icon_cloudy"
        case "02": return "little_icon_overcast"
        case "03": return "little_icon_shower"
        case "04": return night ? "little_icon_thundershower_night" : "little_icon_thundershower"
        case "05": return night ? "little_icon_thundershowerhail_night" : "little_icon_thundershowerhail"
        case "06", "19": return "little_icon_icerain"
        case "07": return "little_icon_lightrain"
        case "08", "21": return "little_icon_moderaterain"
        case "09", "22": return "little_icon_heavyrain"
        case "10"..."12", "23"..."25": return "little_icon_storm"
        case "13": return night ? "little_icon_snow_night" : "little_icon_snow"
        case "14": return "little_icon_lightsnow"
        case "15", "26": return "little_icon_moderatesnow"
        case "16", "17", "27", "28": return "little_icon_heavysnow"
        case "18", "32", "49", "57", "58": return "little_icon_foggy"
        case "20", "29", "30", "31": return "little_icon_sandstorm"
        case "53"..."56": return "little_icon_haze"
        default: return "little_icon_unknown"
        }
    }

    static func aqiDescription(_ value: Int?) -> String {
        guard let value else { return "" }
        switch value {
        case ...50: return "优"
        case ...100: return "良"
        case ...150: return "轻度污染"
        case ...200: return "中度污染"
        case ...300: return "重度污染"
        default: return "严重污染"
        }
    }
}
