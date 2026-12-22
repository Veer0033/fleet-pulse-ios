import Foundation
import Testing
@testable import FleetPulseKit

@MainActor
@Suite("Resource state rules")
struct ResourceTests {
    @Test func firstLoadGoesLoadingThenLoaded() async {
        let resource = Resource<Int>(now: { Date(timeIntervalSince1970: 100) })
        #expect(resource.state == .idle)

        var observed: [LoadState<Int>] = []
        await resource.load {
            observed.append(resource.state)
            return 7
        }

        #expect(observed == [.loading])
        #expect(resource.state == .loaded(7))
        #expect(resource.lastUpdated == Date(timeIntervalSince1970: 100))
    }

    @Test func firstLoadFailureIsFailed() async {
        let resource = Resource<Int>()
        await resource.load { throw FleetError.transport(.cannotConnectToHost) }
        #expect(resource.state == .failed(.transport(.cannotConnectToHost)))
        #expect(resource.refreshError == nil)
    }

    @Test func retryAfterFailureRecovers() async {
        let resource = Resource<Int>()
        await resource.load { throw FleetError.unexpectedStatus(503) }
        await resource.load { 1 }
        #expect(resource.state == .loaded(1))
    }

    @Test func failedReloadKeepsTheValueAndRecordsTheError() async {
        let resource = Resource<Int>()
        await resource.load { 1 }
        await resource.load { throw FleetError.unexpectedStatus(503) }

        #expect(resource.state == .loaded(1))
        #expect(resource.refreshError == .unexpectedStatus(503))
        #expect(resource.isRefreshing == false)

        await resource.load { 2 }
        #expect(resource.state == .loaded(2))
        #expect(resource.refreshError == nil, "a later success clears the banner")
    }

    @Test func reloadKeepsShowingTheValueWhileInFlight() async {
        let resource = Resource<Int>()
        await resource.load { 1 }
        var duringReload: (LoadState<Int>, Bool)?
        await resource.load {
            duringReload = (resource.state, resource.isRefreshing)
            return 2
        }
        #expect(duringReload?.0 == .loaded(1))
        #expect(duringReload?.1 == true)
    }

    @Test func cancellationIsNotAnError() async {
        let resource = Resource<Int>()
        await resource.load { throw CancellationError() }
        #expect(resource.state == .idle)

        await resource.load { 1 }
        await resource.load { throw CancellationError() }
        #expect(resource.state == .loaded(1))
        #expect(resource.refreshError == nil)
    }

    @Test func overlappingLoadsLetTheNewestWin() async {
        let resource = Resource<String>()
        let slow = Gate()
        let first = Task { await resource.load { await slow.wait(); return "old" } }
        #expect(await eventually { resource.state == .loading })

        await resource.load { "new" }
        await slow.open()
        await first.value

        #expect(resource.state == .loaded("new"), "the older, slower response must not overwrite the newer one")
    }

    @Test func unknownErrorsAreWrapped() async {
        struct Boom: Error {}
        let resource = Resource<Int>()
        await resource.load { throw Boom() }
        guard case .failed(.unknown) = resource.state else {
            Issue.record("expected .failed(.unknown), got \(resource.state)")
            return
        }
    }
}
