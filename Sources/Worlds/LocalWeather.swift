import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

public enum LocalWeather {
    public static func lookup(city: String) async throws -> (place: String, weather: Weather) {
        let session = URLSession(configuration: .ephemeral)
        defer { session.finishTasksAndInvalidate() }
        return try await lookup(city: city) { url in
            let (data, response) = try await session.data(for: URLRequest(url: url, timeoutInterval: 12))
            guard let http = response as? HTTPURLResponse else { throw Failure.unavailable }
            return (data, http.statusCode)
        }
    }

    static func lookup(
        city: String, fetch: (URL) async throws -> (Data, Int)
    ) async throws -> (place: String, weather: Weather) {
        let query = city.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { throw Failure.emptyCity }

        func load<T: Decodable>(_ endpoint: String, _ items: [URLQueryItem]) async throws -> T {
            try Task.checkCancellation()
            guard var components = URLComponents(string: endpoint) else { throw Failure.unavailable }
            components.queryItems = items
            // Form-style query parsers interpret an unescaped plus as a space.
            components.percentEncodedQuery = components.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
            guard let url = components.url else { throw Failure.unavailable }
            let (data, status): (Data, Int)
            do {
                (data, status) = try await fetch(url)
            } catch is CancellationError {
                throw CancellationError()
            } catch let error as URLError where error.code == .cancelled {
                throw CancellationError()
            } catch {
                throw Failure.unavailable
            }
            try Task.checkCancellation()
            guard (200..<300).contains(status) else { throw Failure.unavailable }
            guard let result = try? JSONDecoder().decode(T.self, from: data) else {
                throw Failure.invalidResponse
            }
            return result
        }

        let search: Search = try await load("https://geocoding-api.open-meteo.com/v1/search", [
            URLQueryItem(name: "name", value: query),
            URLQueryItem(name: "count", value: "1")
        ])
        guard let match = search.results?.first else { throw Failure.notFound }
        let name = match.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, (-90...90).contains(match.latitude),
              (-180...180).contains(match.longitude) else { throw Failure.invalidResponse }

        let forecast: Forecast = try await load("https://api.open-meteo.com/v1/forecast", [
            URLQueryItem(name: "latitude", value: String(match.latitude)),
            URLQueryItem(name: "longitude", value: String(match.longitude)),
            URLQueryItem(name: "current", value: "weather_code")
        ])
        let country = match.country?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let place = country.isEmpty || country == name ? name : "\(name), \(country)"
        return (place, try weather(for: forecast.current.weather_code))
    }

    // Open-Meteo WMO codes. Cloud cover alone leaves the scene free of particles.
    private static func weather(for code: Int) throws -> Weather {
        switch code {
        case 0...3: return .clear
        case 45, 48: return .mist
        case 71, 73, 75, 77, 85, 86: return .snow
        case 51, 53, 55, 56, 57, 61, 63, 65, 66, 67, 80...82, 95...97, 99: return .rain
        default: throw Failure.invalidResponse
        }
    }

    private struct Search: Decodable {
        struct Match: Decodable {
            let name: String
            let country: String?
            let latitude: Double
            let longitude: Double
        }
        let results: [Match]?
    }

    private struct Forecast: Decodable {
        struct Conditions: Decodable {
            let weather_code: Int
        }
        let current: Conditions
    }

    private enum Failure: LocalizedError {
        case emptyCity, notFound, unavailable, invalidResponse

        var errorDescription: String? {
            switch self {
            case .emptyCity: return NSLocalizedString("Enter a city name.", comment: "Weather search")
            case .notFound: return NSLocalizedString("City not found. Check the spelling.", comment: "Weather search")
            case .unavailable: return NSLocalizedString("Weather unavailable. Try again later.", comment: "Weather service")
            case .invalidResponse: return NSLocalizedString("Couldn’t read weather data.", comment: "Weather service")
            }
        }
    }
}
