import CoreData
import Foundation
import ReceiptKit

/// Each Core Data row stores a receipt, budget or split snapshot. Encoding
/// the existing value types keeps nested items and assignments in the same
/// transaction as their parent and avoids a second set of model types.
@MainActor
public final class CoreDataReceiptStore: ReceiptStore, SplitBillStore {
    private enum Entity: String, CaseIterable {
        case receipt = "Receipt"
        case budget = "Budget"
        case split = "SplitBill"
    }

    private enum StoreError: LocalizedError {
        case unreadableRecord, changedReceipt

        var errorDescription: String? {
            switch self {
            case .unreadableRecord: "A saved record could not be read."
            case .changedReceipt: "The receipt has changed. Open it again to make a new split."
            }
        }
    }

    private let storeURL: URL?
    private var context: NSManagedObjectContext?

    public init(storeURL: URL? = nil) {
        self.storeURL = storeURL
    }

    public func fetchReceipts() async throws -> [ReceiptRecord] {
        let receipts = try fetch(ReceiptRecord.self, entity: .receipt)
        return receipts.sorted { ($0.date, $0.createdAt) > ($1.date, $1.createdAt) }
    }

    public func save(_ receipt: ReceiptRecord) async throws {
        guard try find(.receipt, id: receipt.id) == nil else { throw ReceiptStoreError.alreadyExists(receipt.id) }
        try write(receipt, entity: .receipt, id: receipt.id, to: nil)
    }

    public func update(_ receipt: ReceiptRecord) async throws {
        guard let row = try find(.receipt, id: receipt.id) else { throw ReceiptStoreError.notFound(receipt.id) }
        try write(receipt, entity: .receipt, id: receipt.id, to: row)
    }

    public func deleteReceipt(id: UUID) async throws {
        try delete(.receipt, id: id)
    }

    public func fetchBudgets() async throws -> [BudgetRecord] {
        let budgets = try fetch(BudgetRecord.self, entity: .budget)
        let categories = ReceiptCategory.allCases
        return budgets.sorted {
            let lhs = $0.category.flatMap { categories.firstIndex(of: $0) } ?? -1
            let rhs = $1.category.flatMap { categories.firstIndex(of: $0) } ?? -1
            return lhs < rhs
        }
    }

    public func save(_ budget: BudgetRecord) async throws {
        try write(budget, entity: .budget, id: budget.id, to: find(.budget, id: budget.id))
    }

    public func deleteBudget(id: UUID) async throws {
        try delete(.budget, id: id)
    }

    public func fetchSplits() async throws -> [SplitBillRecord] {
        try fetch(SplitBillRecord.self, entity: .split).sorted { $0.savedAt > $1.savedAt }
    }

    public func saveSplit(_ bill: SplitBillRecord, for receipt: ReceiptRecord) async throws {
        guard bill.receiptID == receipt.id,
              let row = try find(.receipt, id: receipt.id)
        else { throw ReceiptStoreError.notFound(receipt.id) }
        guard try decode(ReceiptRecord.self, row: row) == receipt else { throw StoreError.changedReceipt }
        guard try find(.split, id: bill.id) == nil else { throw ReceiptStoreError.alreadyExists(bill.id) }
        try write(bill, entity: .split, id: bill.id, to: nil)
    }

    public func deleteSplit(id: UUID) async throws {
        try delete(.split, id: id)
    }

    private func openContext() throws -> NSManagedObjectContext {
        if let context { return context }
        let url: URL
        if let storeURL {
            url = storeURL
        } else {
            let support = try FileManager.default.url(for: .applicationSupportDirectory,
                                                       in: .userDomainMask, appropriateFor: nil, create: true)
            url = support.appendingPathComponent("ReceiptManager.sqlite")
        }
        let model = NSManagedObjectModel()
        model.entities = Entity.allCases.map { kind in
            let entity = NSEntityDescription()
            entity.name = kind.rawValue
            entity.managedObjectClassName = NSStringFromClass(NSManagedObject.self)
            let id = NSAttributeDescription()
            id.name = "id"
            id.attributeType = .stringAttributeType
            id.isOptional = false
            let payload = NSAttributeDescription()
            payload.name = "payload"
            payload.attributeType = .binaryDataAttributeType
            payload.isOptional = false
            payload.allowsExternalBinaryDataStorage = kind == .receipt
            entity.properties = [id, payload]
            entity.uniquenessConstraints = [["id"]]
            return entity
        }
        let coordinator = NSPersistentStoreCoordinator(managedObjectModel: model)
        _ = try coordinator.addPersistentStore(type: .sqlite, at: url)
        let context = NSManagedObjectContext(concurrencyType: .mainQueueConcurrencyType)
        context.persistentStoreCoordinator = coordinator
        self.context = context
        return context
    }

    private func fetch<Record: Decodable>(_ type: Record.Type, entity: Entity) throws -> [Record] {
        let request = NSFetchRequest<NSManagedObject>(entityName: entity.rawValue)
        return try openContext().fetch(request).map { try decode(type, row: $0) }
    }

    private func decode<Record: Decodable>(_ type: Record.Type, row: NSManagedObject) throws -> Record {
        guard let payload = row.value(forKey: "payload") as? Data else { throw StoreError.unreadableRecord }
        do {
            return try JSONDecoder().decode(type, from: payload)
        } catch {
            throw StoreError.unreadableRecord
        }
    }

    private func find(_ entity: Entity, id: UUID) throws -> NSManagedObject? {
        let request = NSFetchRequest<NSManagedObject>(entityName: entity.rawValue)
        request.predicate = NSPredicate(format: "id == %@", id.uuidString)
        request.fetchLimit = 1
        return try openContext().fetch(request).first
    }

    private func write<Record: Encodable>(
        _ record: Record, entity: Entity, id: UUID, to existing: NSManagedObject?
    ) throws {
        let payload = try JSONEncoder().encode(record)
        let context = try openContext()
        let row = existing ?? NSEntityDescription.insertNewObject(forEntityName: entity.rawValue, into: context)
        row.setValue(id.uuidString, forKey: "id")
        row.setValue(payload, forKey: "payload")
        try commit(context)
    }

    private func delete(_ entity: Entity, id: UUID) throws {
        guard let row = try find(entity, id: id) else { throw ReceiptStoreError.notFound(id) }
        let context = try openContext()
        context.delete(row)
        try commit(context)
    }

    private func commit(_ context: NSManagedObjectContext) throws {
        do {
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
    }
}
