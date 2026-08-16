import Foundation

enum WeatherServiceError: LocalizedError {
    case invalidURL
    case invalidResponse
    case malformedData

    var errorDescription: String? {
        switch self {
        case .invalidURL: "天气服务地址无效"
        case .invalidResponse: "天气服务暂时不可用"
        case .malformedData: "天气数据格式异常"
        }
    }
}

actor XiaomiWeatherService {
    private let session: URLSession
    private let isoFormatter = ISO8601DateFormatter()

    init(session: URLSession = .shared) {
        self.session = session
        isoFormatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    }

    func fetchWeather(for city: WeatherCity) async throws -> WeatherSnapshot {
        let global = city.locationKey.hasPrefix("accu:")
        let data = try await request(
            path: "weather/all",
            query: [
                "latitude": "0", "longitude": "0", "locationKey": city.locationKey,
                "days": "15", "appKey": "weather20151024",
                "sign": "zUFJoAR2ZVrDy1vF3D07", "isGlobal": global ? "true" : "false",
                "locale": "zh_cn"
            ]
        )
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let currentJSON = root["current"] as? [String: Any],
              let temp = Self.measureInt(currentJSON["temperature"]),
              let pubTime = Self.date(currentJSON["pubTime"]) else {
            throw WeatherServiceError.malformedData
        }

        let weatherCode = WeatherVocabulary.smartisanCode(currentJSON["weather"])
        let wind = currentJSON["wind"] as? [String: Any]
        let current = CurrentWeather(
            temperatureC: temp,
            feelsLikeC: Self.measureInt(currentJSON["feelsLike"]),
            humidity: Self.measureInt(currentJSON["humidity"]),
            weatherCode: weatherCode,
            windDegrees: Self.measureDouble(wind?["direction"]),
            windSpeedKPH: Self.measureDouble(wind?["speed"]),
            publishedAt: pubTime
        )

        let dailyJSON = root["forecastDaily"] as? [String: Any]
        let daily = Self.parseDaily(dailyJSON, fallbackDate: pubTime)
        let hourly = Self.parseHourly(root["forecastHourly"] as? [String: Any], fallbackDate: pubTime)
        let alerts = Self.parseAlerts(root["alerts"] as? [[String: Any]])
        let aqiJSON = root["aqi"] as? [String: Any]
        let brands = ((root["brandInfo"] as? [String: Any])?["brands"] as? [[String: Any]]) ?? []
        let brandNames = brands.compactMap { ($0["names"] as? [String: Any])?["zh_CN"] as? String }
        let source = (["小米天气"] + brandNames).uniqued().joined(separator: "、")
        let brandURL = brands.compactMap { ($0["url"] as? String).flatMap(URL.init(string:)) }.first

        return WeatherSnapshot(
            current: current,
            hourly: hourly,
            daily: daily,
            alerts: alerts,
            aqi: Self.intValue(aqiJSON?["aqi"]),
            pm25: Self.intValue(aqiJSON?["pm25"]),
            uvIndex: currentJSON["uvIndex"] as? String,
            source: source,
            attributionURL: brandURL,
            fetchedAt: .now,
            timezoneOffsetSeconds: Self.timezoneOffsetSeconds(currentJSON["pubTime"])
        )
    }

    func searchCities(_ query: String) async throws -> [WeatherCity] {
        let data = try await request(path: "location/city/search", query: ["name": query, "locale": "zh_cn"])
        return try Self.parseCities(data)
    }

    func city(latitude: Double, longitude: Double) async throws -> WeatherCity? {
        let data = try await request(
            path: "location/city/geo",
            query: ["latitude": String(latitude), "longitude": String(longitude), "locale": "zh_cn"]
        )
        return try Self.parseCities(data).first
    }

    private func request(path: String, query: [String: String]) async throws -> Data {
        guard var components = URLComponents(string: "https://weatherapi.market.xiaomi.com/wtr-v3/\(path)") else {
            throw WeatherServiceError.invalidURL
        }
        components.queryItems = query.sorted(by: { $0.key < $1.key }).map {
            URLQueryItem(name: $0.key, value: $0.value)
        }
        guard let url = components.url else { throw WeatherServiceError.invalidURL }

        var lastError: Error?
        for attempt in 0..<3 {
            do {
                var request = URLRequest(url: url)
                request.timeoutInterval = 15
                request.setValue("application/json", forHTTPHeaderField: "Accept")
                let (data, response) = try await session.data(for: request)
                guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
                    throw WeatherServiceError.invalidResponse
                }
                return data
            } catch {
                lastError = error
                if attempt < 2 { try await Task.sleep(for: .milliseconds(200 * (attempt + 1))) }
            }
        }
        throw lastError ?? WeatherServiceError.invalidResponse
    }

    private static func parseCities(_ data: Data) throws -> [WeatherCity] {
        guard let rows = try JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
            throw WeatherServiceError.malformedData
        }
        var seen = Set<String>()
        return rows.compactMap { row in
            guard intValue(row["status"]) == 0,
                  let rawKey = (row["locationKey"] ?? row["key"]) as? String,
                  rawKey.hasPrefix("weathercn:") || rawKey.hasPrefix("accu:"),
                  let rawName = row["name"] as? String, !rawName.isEmpty,
                  seen.insert(rawKey).inserted else { return nil }
            let name = conciseName(rawName)
            let parts = ((row["affiliation"] as? String) ?? "")
                .split(separator: ",").map { conciseName(String($0).trimmingCharacters(in: .whitespaces)) }
            let isGlobal = rawKey.hasPrefix("accu:")
            let country = parts.last ?? (isGlobal ? "" : "中国")
            let parents = parts.last == country ? Array(parts.dropLast()) : parts
            let parent = parents.first(where: { $0 != name }) ?? country
            return WeatherCity(locationKey: rawKey, name: name, parentName: parent, country: country)
        }
    }

    private static func parseDaily(_ root: [String: Any]?, fallbackDate: Date) -> [DayWeather] {
        let weatherValues = (((root?["weather"] as? [String: Any])?["value"]) as? [[String: Any]]) ?? []
        let tempValues = (((root?["temperature"] as? [String: Any])?["value"]) as? [[String: Any]]) ?? []
        let base = date(root?["pubTime"]) ?? fallbackDate
        let start = Calendar(identifier: .gregorian).startOfDay(for: base)
        return zip(weatherValues, tempValues).enumerated().compactMap { index, pair in
            guard let high = intValue(pair.1["from"]), let low = intValue(pair.1["to"]),
                  let day = Calendar(identifier: .gregorian).date(byAdding: .day, value: index, to: start) else { return nil }
            return DayWeather(
                date: day, lowC: low, highC: high,
                codeDay: WeatherVocabulary.smartisanCode(pair.0["from"]),
                codeNight: WeatherVocabulary.smartisanCode(pair.0["to"])
            )
        }
    }

    private static func parseHourly(_ root: [String: Any]?, fallbackDate: Date) -> [HourWeather] {
        guard let weather = root?["weather"] as? [String: Any],
              let temperatures = root?["temperature"] as? [String: Any],
              let weatherValues = weather["value"] as? [Any],
              let tempValues = temperatures["value"] as? [Any] else { return [] }
        let base = date(temperatures["pubTime"]) ?? date(weather["pubTime"]) ?? fallbackDate
        return zip(weatherValues, tempValues).enumerated().compactMap { index, pair in
            guard let temp = intValue(pair.1),
                  let hour = Calendar(identifier: .gregorian).date(byAdding: .hour, value: index, to: base) else { return nil }
            let localHour = Calendar.current.component(.hour, from: hour)
            return HourWeather(
                date: hour, temperatureC: temp,
                weatherCode: WeatherVocabulary.smartisanCode(pair.0),
                isNight: localHour < 6 || localHour >= 19
            )
        }
    }

    private static func parseAlerts(_ rows: [[String: Any]]?) -> [WeatherAlert] {
        (rows ?? []).compactMap { row in
            let detail = (row["detail"] as? String) ?? (row["title"] as? String) ?? ""
            guard !detail.isEmpty else { return nil }
            return WeatherAlert(
                title: (row["title"] as? String) ?? "天气预警",
                type: (row["type"] as? String) ?? "",
                level: (row["level"] as? String) ?? "",
                detail: detail,
                publishedAt: date(row["pubTime"])
            )
        }.sorted { ($0.publishedAt ?? .distantPast) > ($1.publishedAt ?? .distantPast) }
    }

    private static func measureInt(_ value: Any?) -> Int? {
        intValue((value as? [String: Any])?["value"])
    }

    private static func measureDouble(_ value: Any?) -> Double? {
        let raw = (value as? [String: Any])?["value"]
        if let number = raw as? NSNumber { return number.doubleValue }
        if let string = raw as? String { return Double(string) }
        return nil
    }

    private static func intValue(_ value: Any?) -> Int? {
        if let number = value as? NSNumber { return number.intValue }
        if let string = value as? String, let double = Double(string) { return Int(double.rounded()) }
        return nil
    }

    private static func date(_ value: Any?) -> Date? {
        guard let string = value as? String else { return nil }
        let withFractional = ISO8601DateFormatter()
        withFractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let result = withFractional.date(from: string) { return result }
        let standard = ISO8601DateFormatter()
        standard.formatOptions = [.withInternetDateTime]
        return standard.date(from: string)
    }

    private static func timezoneOffsetSeconds(_ value: Any?) -> Int? {
        guard let string = value as? String else { return nil }
        if string.hasSuffix("Z") { return 0 }
        guard let signIndex = string.lastIndex(where: { $0 == "+" || $0 == "-" }),
              string.distance(from: signIndex, to: string.endIndex) == 6 else { return nil }
        let offset = String(string[signIndex...])
        guard let hours = Int(offset.dropFirst().prefix(2)),
              let minutes = Int(offset.suffix(2)) else { return nil }
        let seconds = hours * 3600 + minutes * 60
        return offset.first == "-" ? -seconds : seconds
    }

    private static func conciseName(_ value: String) -> String {
        let suffixes = ["省", "市", "县", "区"]
        guard value.count > 2, let suffix = suffixes.first(where: value.hasSuffix) else { return value }
        return String(value.dropLast(suffix.count))
    }
}

private extension Array where Element: Hashable {
    func uniqued() -> [Element] {
        var seen = Set<Element>()
        return filter { seen.insert($0).inserted }
    }
}
