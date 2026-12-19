import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import XCTest
@testable import Worlds

final class LocalWeatherTests: XCTestCase {
    private let match = #"{"results":[{"name":"São Paulo","country":"Brazil","latitude":-23.55,"longitude":-46.63}]}"#

    func testSearchAndForecastRequests() async throws {
        var urls: [URL] = []
        let result = try await LocalWeather.lookup(city: "  São Paulo & A+B #1\n") { url in
            urls.append(url)
            let json = urls.count == 1 ? self.match : #"{"current":{"weather_code":63}}"#
            return (Data(json.utf8), 200)
        }
        XCTAssertEqual(result.place, "São Paulo, Brazil")
        XCTAssertEqual(result.weather, .rain)
        XCTAssertEqual(urls.count, 2)
        let searchURL = try XCTUnwrap(urls.first)
        let search = try XCTUnwrap(URLComponents(url: searchURL, resolvingAgainstBaseURL: false))
        XCTAssertEqual(search.scheme, "https")
        XCTAssertEqual(search.host, "geocoding-api.open-meteo.com")
        XCTAssertEqual(search.path, "/v1/search")
        XCTAssertEqual(search.queryItems, [
            URLQueryItem(name: "name", value: "São Paulo & A+B #1"),
            URLQueryItem(name: "count", value: "1")
        ])
        XCTAssertFalse(search.percentEncodedQuery?.contains("+") ?? true)
        let forecastURL = try XCTUnwrap(urls.last)
        let forecast = try XCTUnwrap(URLComponents(url: forecastURL, resolvingAgainstBaseURL: false))
        XCTAssertEqual(forecast.scheme, "https")
        XCTAssertEqual(forecast.host, "api.open-meteo.com")
        XCTAssertEqual(forecast.path, "/v1/forecast")
        XCTAssertEqual(forecast.queryItems, [
            URLQueryItem(name: "latitude", value: "-23.55"),
            URLQueryItem(name: "longitude", value: "-46.63"),
            URLQueryItem(name: "current", value: "weather_code")
        ])
    }

    func testWeatherCodesAndMissingCountry() async throws {
        let groups: [(Weather, [Int])] = [
            (.clear, [0, 1, 2, 3]),
            (.mist, [45, 48]),
            (.snow, [71, 73, 75, 77, 85, 86]),
            (.rain, [51, 53, 55, 56, 57, 61, 63, 65, 66, 67, 80, 81, 82, 95, 96, 97, 99])
        ]
        for (expected, codes) in groups {
            for code in codes {
                let result = try await LocalWeather.lookup(city: "Oslo") { url in
                    let json = url.path == "/v1/search"
                        ? #"{"results":[{"name":"Oslo","latitude":59.91,"longitude":10.75}]}"#
                        : #"{"current":{"weather_code":\#(code)}}"#
                    return (Data(json.utf8), 200)
                }
                XCTAssertEqual(result.place, "Oslo")
                XCTAssertEqual(result.weather, expected, "WMO code \(code)")
            }
        }
    }

    func testInvalidInputAndServiceErrors() async {
        await expectFailure("Enter a city name.", city: " \n\t", responses: [])
        for empty in ["{}", #"{"results":[]}"#] {
            await expectFailure("City not found. Check the spelling.", responses: [(empty, 200)])
        }
        let unavailable = "Weather unavailable. Try again later."
        await expectFailure(unavailable, responses: [(match, 429)])
        await expectFailure(unavailable, responses: [(match, 200), ("", 503)])
        let invalid = "Couldn’t read weather data."
        let badLocation = #"{"results":[{"name":"Oslo","latitude":91,"longitude":10}]}"#
        await expectFailure(invalid, responses: [(badLocation, 200)])
        for badForecast in ["invalid", #"{"current":{}}"#, #"{"current":{"weather_code":999}}"#] {
            await expectFailure(invalid, responses: [(match, 200), (badForecast, 200)])
        }
    }

    func testOfflineError() async {
        do {
            _ = try await LocalWeather.lookup(city: "Oslo") { _ in throw URLError(.notConnectedToInternet) }
            XCTFail("Expected a network error")
        } catch {
            XCTAssertEqual(error.localizedDescription, "Weather unavailable. Try again later.")
        }
    }

    func testCancellationIsPreserved() async {
        do {
            _ = try await LocalWeather.lookup(city: "Oslo") { _ in throw URLError(.cancelled) }
            XCTFail("Expected cancellation")
        } catch is CancellationError {
            // The caller can silently discard an obsolete lookup.
        } catch {
            XCTFail("Unexpected error \(error)")
        }
    }

    private func expectFailure(
        _ message: String, city: String = "Oslo", responses: [(String, Int)],
        file: StaticString = #filePath, line: UInt = #line
    ) async {
        var remaining = responses.makeIterator()
        do {
            _ = try await LocalWeather.lookup(city: city) { _ in
                guard let (body, status) = remaining.next() else {
                    XCTFail("Unexpected request", file: file, line: line)
                    throw URLError(.badURL)
                }
                return (Data(body.utf8), status)
            }
            XCTFail("Expected failure", file: file, line: line)
        } catch {
            XCTAssertEqual(error.localizedDescription, message, file: file, line: line)
        }
        XCTAssertNil(remaining.next(), file: file, line: line)
    }
}
