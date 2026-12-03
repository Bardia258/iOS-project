import XCTest
@testable import ReceiptKit

final class SplitAssignmentTests: XCTestCase {
    func testMapsAValidPartialProposalToExistingIDs() throws {
        let request = try request()
        let result = try request.validated([.init(unitNumber: 3, participantNumbers: [1, 2])])
        XCTAssertEqual(result, [request.units[2].id: Set(request.participants.map(\.id))])
        XCTAssertNil(result[request.units[0].id])
        XCTAssertTrue(try request.validated([]).isEmpty)
    }

    func testRejectsUnknownOrRepeatedIDsAndEmptyGroups() throws {
        let request = try request()
        let valid = SplitAssignmentRequest.Proposal(unitNumber: 1, participantNumbers: [1])
        for invalid in [
            [valid, valid],
            [.init(unitNumber: 0, participantNumbers: [1])],
            [.init(unitNumber: request.units.count + 1, participantNumbers: [1])],
            [.init(unitNumber: 1, participantNumbers: [3])],
            [.init(unitNumber: 1, participantNumbers: [1, 1])],
            [.init(unitNumber: 1, participantNumbers: [])],
        ] {
            XCTAssertThrowsError(try request.validated(invalid)) {
                XCTAssertEqual($0 as? SplitError, .invalidAssignments)
            }
        }
    }

    func testInstructionsAndSpeakerAreValidated() throws {
        let request = try request()
        XCTAssertTrue(try request.prompt().contains("The speaker (\"I\") means P1."))
        let empty = try self.request(instructions: " \n ")
        XCTAssertThrowsError(try empty.prompt()) { XCTAssertEqual($0 as? SplitError, .emptyInstructions) }
        let long = try self.request(instructions: String(repeating: "x", count: 801))
        XCTAssertThrowsError(try long.prompt()) { XCTAssertEqual($0 as? SplitError, .inputTooLong) }
        XCTAssertFalse(SplitCalculator.validParticipants([SplitParticipant(name: "Alex"), SplitParticipant(name: "ÁLEX")]))
    }

    private func request(instructions: String = "Alex and I shared the fries.") throws -> SplitAssignmentRequest {
        let restaurant = try XCTUnwrap(SampleData.restaurant)
        let calculator = try SplitCalculator(receipt: restaurant)
        let people = [SplitParticipant(name: "You"), SplitParticipant(name: "Alex")]
        return SplitAssignmentRequest(units: calculator.units, participants: people,
                                      speakerID: people[0].id, instructions: instructions)
    }
}
