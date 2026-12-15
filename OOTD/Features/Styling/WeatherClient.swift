import CoreLocation
import Foundation

enum OpenMeteoDecoder {
    struct Response: Decodable {
        struct Daily: Decodable {
            var temperatureMax: [Double]
            var temperatureMin: [Double]
            var precipitationProbability: [Double]
            var weatherCode: [Int]

            enum CodingKeys: String, CodingKey {
                case temperatureMax = "temperature_2m_max"
                case temperatureMin = "temperature_2m_min"
                case precipitationProbability = "precipitation_probability_max"
                case weatherCode = "weather_code"
            }

            init(from decoder: Decoder) throws {
                let container = try decoder.container(keyedBy: CodingKeys.self)
                temperatureMax = Self.doubles(container, .temperatureMax)
                temperatureMin = Self.doubles(container, .temperatureMin)
                precipitationProbability = Self.doubles(container, .precipitationProbability)
                weatherCode = Self.ints(container, .weatherCode)
            }

            private static func doubles(
                _ container: KeyedDecodingContainer<CodingKeys>,
                _ key: CodingKeys
            ) -> [Double] {
                if let values = try? container.decode([Double].self, forKey: key) {
                    return values
                }
                if let values = try? container.decode([Int].self, forKey: key) {
                    return values.map(Double.init)
                }
                if let values = try? container.decode([Double?].self, forKey: key) {
                    return values.map { $0 ?? 0 }
                }
                return []
            }

            private static func ints(
                _ container: KeyedDecodingContainer<CodingKeys>,
                _ key: CodingKeys
            ) -> [Int] {
                if let values = try? container.decode([Int].self, forKey: key) {
                    return values
                }
                if let values = try? container.decode([Double].self, forKey: key) {
                    return values.map { Int($0.rounded()) }
                }
                return []
            }
        }

        var daily: Daily
    }

    static func weather(from data: Data, config: StylingConfig) throws -> DailyWeather {
        let response = try JSONDecoder().decode(Response.self, from: data)
        guard
            let high = response.daily.temperatureMax.first,
            let low = response.daily.temperatureMin.first
        else {
            throw DecodingError.dataCorrupted(
                .init(codingPath: [], debugDescription: "Open-Meteo daily arrays were empty")
            )
        }
        let code = response.daily.weatherCode.first
        let precip = response.daily.precipitationProbability.first ?? 0
        return DailyWeather(
            highC: high,
            lowC: low,
            precipitationProbability: precip,
            weatherCode: code,
            label: code.map { config.weatherLabel(for: $0) },
            isAvailable: true
        )
    }
}

/// When-in-use location, then today's Open-Meteo daily forecast. No API key.
@MainActor
final class WeatherService {
    private let location: LocationProviding
    private let session: URLSession
    private let config: StylingConfig

    init(
        location: LocationProviding? = nil,
        session: URLSession = .shared,
        config: StylingConfig = .loadBundled()
    ) {
        self.location = location ?? CoreLocationReader()
        self.session = session
        self.config = config
    }

    func today() async -> DailyWeather {
        let fallback = DailyWeather.unavailable(fallbackTemperatureC: config.fallbackTemperatureC)
        guard let coordinate = await location.currentCoordinate(timeout: 6) else {
            return fallback
        }
        var parts = URLComponents(string: "https://api.open-meteo.com/v1/forecast")
        parts?.queryItems = [
            URLQueryItem(name: "latitude", value: String(coordinate.latitude)),
            URLQueryItem(name: "longitude", value: String(coordinate.longitude)),
            URLQueryItem(
                name: "daily",
                value: "temperature_2m_max,temperature_2m_min,precipitation_probability_max,weather_code"
            ),
            URLQueryItem(name: "forecast_days", value: "1"),
            URLQueryItem(name: "timezone", value: "auto")
        ]
        guard let url = parts?.url else { return fallback }
        do {
            let (data, response) = try await session.data(from: url)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                return fallback
            }
            return try OpenMeteoDecoder.weather(from: data, config: config)
        } catch {
            return fallback
        }
    }
}

struct Coordinate: Equatable {
    var latitude: Double
    var longitude: Double
}

@MainActor
protocol LocationProviding: AnyObject {
    func currentCoordinate(timeout: TimeInterval) async -> Coordinate?
}

@MainActor
final class CoreLocationReader: NSObject, LocationProviding, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private var continuation: CheckedContinuation<Coordinate?, Never>?
    private var didResume = false

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
    }

    func currentCoordinate(timeout: TimeInterval) async -> Coordinate? {
        let status = manager.authorizationStatus
        if status == .denied || status == .restricted { return nil }

        return await withCheckedContinuation { continuation in
            self.continuation = continuation
            self.didResume = false
            let status = manager.authorizationStatus
            if status == .notDetermined {
                manager.requestWhenInUseAuthorization()
            } else if status == .authorizedAlways || status == .authorizedWhenInUse {
                manager.requestLocation()
            } else {
                finish(nil)
            }
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(timeout))
                self.finish(nil)
            }
        }
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        switch manager.authorizationStatus {
        case .authorizedAlways, .authorizedWhenInUse:
            manager.requestLocation()
        case .denied, .restricted:
            finish(nil)
        default:
            break
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.first else {
            finish(nil)
            return
        }
        finish(Coordinate(latitude: location.coordinate.latitude, longitude: location.coordinate.longitude))
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        finish(nil)
    }

    private func finish(_ coordinate: Coordinate?) {
        guard !didResume, let continuation else { return }
        didResume = true
        self.continuation = nil
        continuation.resume(returning: coordinate)
    }
}
