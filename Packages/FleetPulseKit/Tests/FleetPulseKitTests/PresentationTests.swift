import Foundation
import Testing
@testable import FleetPulseKit

/// Replaces U+202F (narrow no-break space, used before AM/PM) with a plain space.
private func plain(_ text: String) -> String {
    text.replacingOccurrences(of: "\u{202F}", with: " ")
}

@Suite("Formatters")
struct FormatterTests {
    private func formatters(_ locale: String = "en_US", zone: String = "UTC") -> Formatters {
        Formatters(locale: Locale(identifier: locale), timeZone: TimeZone(identifier: zone)!, calendar: Calendar(identifier: .gregorian))
    }

    @Test func temperatureUsesOneDecimalAndTheLocaleSeparator() {
        #expect(formatters("en_US").temperature(4.1) == "4.1 °C")
        #expect(formatters("en_US").temperature(-18) == "-18.0 °C")
        #expect(formatters("de_DE").temperature(4.1) == "4,1 °C")
    }

    @Test func spokenTemperatureSaysDegreesCelsius() {
        #expect(formatters("en_US").temperatureSpoken(8.9) == "8.9 degrees Celsius")
    }

    @Test func percentAndSignal() {
        let f = formatters()
        #expect(f.battery(74) == "74 %")
        #expect(f.humidity(47.5) == "48 %" || f.humidity(47.5) == "47 %", "rounded to whole percent")
        #expect(f.signal(-63).hasSuffix("dBm"))
        #expect(f.signal(-63).contains("63"))
    }

    @Test func timesAreShownInTheRequestedTimeZone() {
        let instant = utc("2026-12-22T10:00:00Z")
        #expect(plain(formatters(zone: "UTC").time(instant)) == "10:00 AM")
        #expect(plain(formatters(zone: "Asia/Kolkata").time(instant)) == "3:30 PM")
        #expect(plain(formatters(zone: "America/Los_Angeles").time(instant)) == "2:00 AM")
    }

    @Test func englishTimesUseANarrowNoBreakSpaceBeforeTheMeridiem() {
        // Not a plain space: comparing against "10:00 AM" typed on a keyboard fails (see docs/findings.md).
        let text = formatters().time(utc("2026-12-22T10:00:00Z"))
        #expect(text == "10:00\u{202F}AM")
        #expect(text != "10:00 AM")
    }

    @Test func twentyFourHourLocalesDropTheMeridiem() {
        #expect(formatters("de_DE", zone: "Europe/Berlin").time(utc("2026-12-22T10:00:00Z")) == "11:00")
    }

    @Test func dayAndTimeAddsTheDateOnlyWhenNotToday() {
        let f = formatters()
        let now = utc("2026-12-22T10:00:00Z")
        #expect(plain(f.dayAndTime(utc("2026-12-22T08:00:00Z"), now: now)) == "8:00 AM")
        #expect(plain(f.dayAndTime(utc("2026-12-21T08:00:00Z"), now: now)) == "Dec 21 at 8:00 AM")
    }

    @Test func relativeTimeUsesTheInjectedClock() {
        let f = formatters()
        let now = utc("2026-12-22T10:00:00Z")
        #expect(f.relative(utc("2026-12-22T09:22:00Z"), to: now) == "38m ago")
        #expect(f.relativeSpoken(utc("2026-12-22T09:22:00Z"), to: now) == "38 minutes ago")
        #expect(f.relative(utc("2026-12-22T09:59:40Z"), to: now) == "now")
    }
}

@Suite("Status and badge mapping")
struct StatusMappingTests {
    @Test func everyStatusHasTextIconAndToneNotJustColour() {
        let ok = StatusPresentation(.ok)
        let warn = StatusPresentation(.warn)
        let offline = StatusPresentation(.offline)

        #expect([ok.label, warn.label, offline.label] == ["OK", "WARN", "OFFLINE"])
        #expect([ok.tone, warn.tone, offline.tone] == [.good, .caution, .neutral])
        #expect(Set([ok.symbolName, warn.symbolName, offline.symbolName]).count == 3, "icons differ per status")
        #expect(Set([ok.label, warn.label, offline.label]).count == 3)
    }

    @Test func spokenStatusIsAWordNotAnAbbreviation() {
        #expect(StatusPresentation(.warn).spokenLabel == "Warning")
        #expect(StatusPresentation(.offline).spokenLabel == "Offline")
    }

    @Test func sourceBadgeSaysAIForClaudeAndRulesForRules() {
        #expect(SourceBadge(.claude).label == "AI")
        #expect(SourceBadge(.rules).label == "Rules")
        #expect(SourceBadge(.claude).symbolName != SourceBadge(.rules).symbolName)
    }

    @Test func severityPresentation() {
        #expect(SeverityPresentation(.info).tone == .good)
        #expect(SeverityPresentation(.warning).tone == .caution)
        #expect(SeverityPresentation(.critical).tone == .critical)
        #expect(InsightSeverity.critical > .warning && InsightSeverity.warning > .info)
    }

    @Test(arguments: [(-110, SignalQuality.weak), (-86, .weak), (-85, .fair), (-76, .fair), (-75, .good), (-61, .good), (-60, .strong), (-30, .strong)])
    func signalBoundaries(rssi: Int, expected: SignalQuality) {
        #expect(SignalQuality(rssiDbm: rssi) == expected)
    }

    @Test(arguments: [(100, "battery.100percent"), (88, "battery.100percent"), (87, "battery.75percent"), (63, "battery.75percent"),
                      (50, "battery.50percent"), (25, "battery.25percent"), (13, "battery.25percent"), (12, "battery.0percent"), (0, "battery.0percent")])
    func batterySymbols(percent: Int, symbol: String) {
        #expect(BatteryLevel.symbolName(for: percent) == symbol)
    }

    @Test func lowBatteryMatchesTheContractThreshold() {
        #expect(BatteryLevel.isLow(19))
        #expect(!BatteryLevel.isLow(20))
    }

    @Test func anomalyKindsHaveTitlesAndIcons() {
        for kind in AnomalyKind.allCases {
            #expect(!kind.title.isEmpty)
            #expect(!kind.symbolName.isEmpty)
        }
    }
}

@Suite("Device rows")
struct DeviceRowTests {
    private let now = utc("2026-12-22T10:00:00Z")
    private let formatters = Formatters(locale: Locale(identifier: "en_US"), timeZone: TimeZone(identifier: "UTC")!, calendar: Calendar(identifier: .gregorian))

    @Test func fixtureDevicesMapToRows() throws {
        let list = try Fixture.decode(DeviceList.self, "devices")
        let rows = list.items.map { DeviceRowPresentation($0, formatters: formatters, now: now) }

        #expect(rows.map(\.status.label) == ["OK", "WARN", "WARN", "OFFLINE"])
        #expect(rows[1].temperature == "8.9 °C")
        #expect(rows[1].temperatureIsOutOfRange)
        #expect(!rows[0].temperatureIsOutOfRange)
        #expect(rows[2].batteryIsLow)
        #expect(!rows[1].batteryIsLow)
        #expect(rows[3].lastSeen == "38m ago")
    }

    @Test func accessibilityLabelCarriesEveryFact() throws {
        let list = try Fixture.decode(DeviceList.self, "devices")
        let fridge = DeviceRowPresentation(list.items[1], formatters: formatters, now: now)
        #expect(fridge.accessibilityLabel == "Vaccine Fridge, Clinic. Status Warning. Temperature 8.9 degrees Celsius. Battery 74 percent. Signal good")

        let dairy = DeviceRowPresentation(list.items[2], formatters: formatters, now: now)
        #expect(dairy.accessibilityLabel.contains("Battery 14 percent, low"))

        let dock = DeviceRowPresentation(list.items[3], formatters: formatters, now: now)
        #expect(dock.accessibilityLabel.contains("Status Offline"))
        #expect(dock.accessibilityLabel.hasSuffix("Last seen 38 minutes ago"))
    }

    @Test func deviceThatNeverReportedHasNoTemperature() {
        let device = Device(id: "dev-009", name: "New", location: "Lab", status: .offline, batteryPct: 100, rssiDbm: -50, lastSeenAt: now, latest: nil)
        let row = DeviceRowPresentation(device, formatters: formatters, now: now)
        #expect(row.temperature == nil)
        #expect(row.accessibilityLabel.contains("No reading yet"))
    }
}

@Suite("Temperature series")
struct TemperatureSeriesTests {
    private let formatters = Formatters(locale: Locale(identifier: "en_US"), timeZone: TimeZone(identifier: "UTC")!, calendar: Calendar(identifier: .gregorian))

    private func fixtureSeries() throws -> TemperatureSeries {
        TemperatureSeries(readings: try Fixture.decode(ReadingList.self, "readings-dev-002").items)
    }

    @Test func extremesAndLatest() throws {
        let series = try fixtureSeries()
        #expect(series.lowest?.temperatureC == 5.0)
        #expect(series.highest?.temperatureC == 8.9)
        #expect(series.latest?.temperatureC == 8.9)
        #expect(series.timeSpan == utc("2026-12-22T09:05:00Z")...utc("2026-12-22T10:00:00Z"))
    }

    @Test func excursionStartMatchesTheInsightFixture() throws {
        // The contract's insight fixture says the excursion began at 09:50. 8.0 at 09:45 is on the
        // boundary and the band is inclusive, so the first reading outside it is 8.4 at 09:50.
        let series = try fixtureSeries()
        let insight = try Fixture.decode(Insight.self, "insight-dev-002")
        #expect(series.currentExcursionStart == insight.anomalies[0].at)
    }

    @Test func noExcursionWhenTheLatestReadingIsInsideTheBand() {
        let readings = [
            Reading(at: utc("2026-12-22T09:50:00Z"), temperatureC: 9.0, humidityPct: 50, batteryPct: 80, rssiDbm: -60),
            Reading(at: utc("2026-12-22T09:55:00Z"), temperatureC: 7.0, humidityPct: 50, batteryPct: 80, rssiDbm: -60),
        ]
        #expect(TemperatureSeries(readings: readings).currentExcursionStart == nil)
    }

    @Test func excursionBelowTheBandIsDescribedAsBelow() {
        let readings = [
            Reading(at: utc("2026-12-22T09:50:00Z"), temperatureC: 1.5, humidityPct: 50, batteryPct: 80, rssiDbm: -60),
            Reading(at: utc("2026-12-22T09:55:00Z"), temperatureC: 1.0, humidityPct: 50, batteryPct: 80, rssiDbm: -60),
        ]
        #expect(TemperatureSeries(readings: readings).summary(formatters: formatters).contains("below the safe range"))
    }

    @Test func yDomainAlwaysContainsTheBandAndTheData() throws {
        #expect(try fixtureSeries().yDomain == 1...10)
        let calm = TemperatureSeries(readings: [Reading(at: .now, temperatureC: 4, humidityPct: 50, batteryPct: 80, rssiDbm: -60)])
        #expect(calm.yDomain == 1...9)
        #expect(TemperatureSeries(readings: []).yDomain == 1...9)
        let freezer = TemperatureSeries(readings: [Reading(at: .now, temperatureC: -18, humidityPct: 50, batteryPct: 80, rssiDbm: -60)])
        #expect(freezer.yDomain == -19...9)
    }

    @Test func summaryDescribesRangeLatestAndExcursion() throws {
        let summary = try fixtureSeries().summary(formatters: formatters)
        #expect(plain(summary) == "Temperature over the last hour, 12 readings from 9:05 AM to 10:00 AM. Lowest 5.0 degrees Celsius, highest 8.9 degrees Celsius. Latest 8.9 degrees Celsius, above the safe range of 2 to 8 degrees Celsius since 9:50 AM.")
    }

    @Test func summaryForAnEmptySeries() {
        #expect(TemperatureSeries(readings: []).summary(formatters: formatters) == "No temperature readings in the last hour.")
    }

    @Test func axisTicksAreQuarterHoursOnTheClock() throws {
        let ticks = try fixtureSeries().axisTicks  // 09:05 to 10:00 UTC
        #expect(ticks == ["2026-12-22T09:15:00Z", "2026-12-22T09:30:00Z", "2026-12-22T09:45:00Z", "2026-12-22T10:00:00Z"].map(utc))
    }

    @Test func axisTicksFallBackToTheEndsForAShortSpan() {
        let a = Reading(at: utc("2026-12-22T09:01:00Z"), temperatureC: 5, humidityPct: 50, batteryPct: 80, rssiDbm: -60)
        let b = Reading(at: utc("2026-12-22T09:06:00Z"), temperatureC: 5, humidityPct: 50, batteryPct: 80, rssiDbm: -60)
        #expect(TemperatureSeries(readings: [a, b]).axisTicks == [a.at, b.at])
        #expect(TemperatureSeries(readings: []).axisTicks.isEmpty)
    }

    @Test func readingsAreKeptOldestFirst() {
        let late = Reading(at: utc("2026-12-22T10:00:00Z"), temperatureC: 5, humidityPct: 50, batteryPct: 80, rssiDbm: -60)
        let early = Reading(at: utc("2026-12-22T09:00:00Z"), temperatureC: 4, humidityPct: 50, batteryPct: 80, rssiDbm: -60)
        #expect(TemperatureSeries(readings: [late, early]).readings == [early, late])
    }
}

@Suite("Base URL validation")
struct BaseURLTests {
    @Test(arguments: [
        ("http://localhost:8080", "http://localhost:8080"),
        ("  http://localhost:8099/  ", "http://localhost:8099"),
        ("HTTP://LOCALHOST:8099", "http://localhost:8099"),
        ("https://fleet.example.com", "https://fleet.example.com"),
        ("https://fleet.example.com/api/", "https://fleet.example.com/api"),
        ("https://192.0.2.10:8443", "https://192.0.2.10:8443"),
        ("http://127.0.0.1:8099", "http://127.0.0.1:8099"),
        ("http://[::1]:8099", "http://[::1]:8099"),
    ])
    func accepts(input: String, normalised: String) {
        #expect(BaseURL.validate(input) == .success(URL(string: normalised)!))
    }

    @Test(arguments: [
        ("", BaseURL.ValidationError.empty),
        ("   ", .empty),
        ("localhost:8080", .unsupportedScheme),
        ("ftp://localhost", .unsupportedScheme),
        ("file:///etc/passwd", .unsupportedScheme),
        ("http://", .missingHost),
        ("https://user:pass@fleet.example.com", .hasCredentials),
        ("https://fleet.example.com?x=1", .hasQueryOrFragment),
        ("https://fleet.example.com/#top", .hasQueryOrFragment),
        ("http://fleet.example.com", .cleartextNotAllowed(host: "fleet.example.com")),
        ("http://192.168.1.20:8080", .cleartextNotAllowed(host: "192.168.1.20")),
    ])
    func rejects(input: String, reason: BaseURL.ValidationError) {
        #expect(BaseURL.validate(input) == .failure(reason))
    }

    @Test func theDefaultIsValid() {
        #expect(BaseURL.validate(BaseURL.defaultString) == .success(URL(string: "http://localhost:8080")!))
    }

    @Test func everyErrorHasAMessage() {
        let errors: [BaseURL.ValidationError] = [.empty, .notAURL, .unsupportedScheme, .missingHost, .hasCredentials, .hasQueryOrFragment, .cleartextNotAllowed(host: "x")]
        for error in errors { #expect(!error.message.isEmpty) }
    }
}

@Suite("FakeFleetRepository")
struct FakeRepositoryTests {
    @Test func scriptedFailuresAreConsumedInOrder() async throws {
        let fake = FakeFleetRepository(failures: [.devices: [.unexpectedStatus(500), .transport(.timedOut)]])
        await #expect(throws: FleetError.unexpectedStatus(500)) { try await fake.devices() }
        await #expect(throws: FleetError.transport(.timedOut)) { try await fake.devices() }
        #expect(try await fake.devices().count == 4)
        #expect(await fake.callCount(.devices) == 3)
    }

    @Test func nilEntriesLetACallSucceedInTheMiddleOfTheScript() async throws {
        let fake = FakeFleetRepository(failures: [.devices: [nil, .unexpectedStatus(503)]])
        #expect(try await fake.devices().count == 4)
        await #expect(throws: FleetError.unexpectedStatus(503)) { try await fake.devices() }
        #expect(try await fake.devices().count == 4)
    }

    @Test func unknownDevicesAreProblemDetails404() async {
        let fake = FakeFleetRepository()
        await #expect {
            try await fake.device(id: "dev-999")
        } throws: { error in
            guard case .problem(let problem) = error as? FleetError else { return false }
            return problem.status == 404 && problem.detail == "No device with id dev-999."
        }
    }

    @Test func readingsAreLimitedToTheRequestedWindow() async throws {
        let fake = FakeFleetRepository()
        let all = try await fake.readings(deviceID: "dev-002", lastMinutes: 60)
        let recent = try await fake.readings(deviceID: "dev-002", lastMinutes: 15)
        #expect(all.count == 12)
        #expect(recent.count == 4)
    }

    @Test func sampleDataMatchesTheContractStatusRules() async throws {
        let devices = try await FakeFleetRepository().devices()
        for device in devices {
            let expected: DeviceStatus
            if device.lastSeenAt.timeIntervalSinceNow < -5 * 60 { expected = .offline }
            else if let t = device.latest?.temperatureC, !Thresholds.safeTemperatureRange.contains(t) { expected = .warn }
            else if BatteryLevel.isLow(device.batteryPct) || device.rssiDbm < Thresholds.weakSignalBelowDbm { expected = .warn }
            else { expected = .ok }
            #expect(device.status == expected, "\(device.id) is \(device.status) but the rules say \(expected)")
        }
    }
}
