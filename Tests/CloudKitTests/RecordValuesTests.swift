// A record's encrypted values, copies and archived system fields, and the container's
// long-lived operations failing as on a signed-out device.
import Foundation
import Testing
import CloudKit

#if os(WASI)
import WebFoundation
#endif

@Suite struct RecordValuesTests {
    @Test func encryptedValuesStayApart() {
        let record = CKRecord(recordType: "Note")
        record["title"] = "Groceries"
        record.encryptedValues["pin"] = "1234"
        let pin: String? = record.encryptedValues["pin"]
        #expect(pin == "1234")
        #expect(record.object(forKey: "pin") == nil)
        #expect(record.allKeys() == ["title"])
        #expect(record.encryptedValues.allKeys() == ["pin"])
        #expect(record.encryptedValues.changedKeys() == ["pin"])
        record.encryptedValues["pin"] = nil
        #expect(record.encryptedValues.allKeys().isEmpty)

        let fields: any CKRecordKeyValueSetting = record
        fields["body"] = "Milk"
        let body: String? = fields["body"]
        #expect(body == "Milk")
        #expect(record.allKeys() == ["title", "body"])
    }

    @Test func copiesKeepEverything() throws {
        let record = CKRecord(recordType: "Note", recordID: CKRecord.ID(recordName: "n1", zoneID: CKRecordZone.ID(zoneName: "Notes")))
        record["title"] = "Groceries"
        record.encryptedValues["pin"] = "1234"
        let copy = try #require(record.copy() as? CKRecord)
        #expect(copy !== record)
        #expect(copy.recordID == record.recordID)
        #expect(copy.recordType == "Note")
        let title: String? = copy["title"]
        #expect(title == "Groceries")
        let pin: String? = copy.encryptedValues["pin"]
        #expect(pin == "1234")
        copy["title"] = "Errands"
        let original: String? = record["title"]
        #expect(original == "Groceries")

        let share = CKShare(rootRecord: record)
        share.publicPermission = .readOnly
        share.allowsAccessRequests = true
        share[CKShare.SystemFieldKey.title] = "Groceries"
        let shareCopy = try #require(share.copy() as? CKShare)
        #expect(shareCopy.recordID == share.recordID)
        #expect(shareCopy.publicPermission == .readOnly)
        #expect(shareCopy.allowsAccessRequests)
        let shareTitle: String? = shareCopy[CKShare.SystemFieldKey.title]
        #expect(shareTitle == "Groceries")
    }

    @Test func zonesEncryptPerRecord() {
        let zone = CKRecordZone(zoneName: "Notes")
        #expect(zone.encryptionScope == .perRecord)
        zone.encryptionScope = .perZone
        #expect(zone.encryptionScope.rawValue == 1)
    }

    #if os(WASI)
    @Test func systemFieldsNeedAnArchive() {
        // A bare coder holds no values, as an empty archive would.
        #expect(CKRecord(coder: WebFoundation.NSCoder()) == nil)
        #expect(CKShare(coder: WebFoundation.NSCoder()) == nil)
        #expect(CKShare.Metadata(coder: WebFoundation.NSCoder()) == nil)
        func requiresSecureCoding<T: WebFoundation.NSSecureCoding>(_: T.Type) -> Bool { T.supportsSecureCoding }
        #expect(requiresSecureCoding(CKShare.Metadata.self))
    }
    #else
    @Test func systemFieldsArchive() throws {
        let record = CKRecord(recordType: "Note", recordID: CKRecord.ID(recordName: "n1", zoneID: CKRecordZone.ID(zoneName: "Notes")))
        record["title"] = "Groceries"
        let archiver = NSKeyedArchiver(requiringSecureCoding: false)
        record.encodeSystemFields(with: archiver)
        archiver.finishEncoding()

        let unarchiver = try NSKeyedUnarchiver(forReadingFrom: archiver.encodedData)
        unarchiver.requiresSecureCoding = false
        let restored = try #require(CKRecord(coder: unarchiver))
        #expect(restored.recordType == "Note")
        #expect(restored.recordID == record.recordID)
        #expect(restored.recordChangeTag == nil)
        #expect(restored.creationDate == nil)
        #expect(restored.allKeys().isEmpty)
    }

    @Test func systemFieldsKeepTheCreatorAndLastModifier() throws {
        // A server-fetched record's archive, with the users who made and last changed it.
        let archiver = NSKeyedArchiver(requiringSecureCoding: false)
        archiver.encode("Note" as NSString, forKey: "CKRecordType")
        archiver.encode("n1" as NSString, forKey: "CKRecordName")
        archiver.encode("Notes" as NSString, forKey: "CKRecordZoneName")
        archiver.encode("_ada" as NSString, forKey: "CKRecordCreatorRecordName")
        archiver.encode("Users" as NSString, forKey: "CKRecordCreatorZoneName")
        archiver.encode("_owner" as NSString, forKey: "CKRecordCreatorZoneOwnerName")
        archiver.encode("_grace" as NSString, forKey: "CKRecordLastModifierRecordName")
        archiver.finishEncoding()
        let unarchiver = try NSKeyedUnarchiver(forReadingFrom: archiver.encodedData)
        unarchiver.requiresSecureCoding = false
        let fetched = try #require(CKRecord(coder: unarchiver))
        let creator = CKRecord.ID(recordName: "_ada", zoneID: CKRecordZone.ID(zoneName: "Users", ownerName: "_owner"))
        let modifier = CKRecord.ID(recordName: "_grace")
        #expect(fetched.creatorUserRecordID == creator)
        #expect(fetched.lastModifiedUserRecordID == modifier)

        // Archiving that record's system fields again keeps both.
        let again = NSKeyedArchiver(requiringSecureCoding: false)
        fetched.encodeSystemFields(with: again)
        again.finishEncoding()
        let reader = try NSKeyedUnarchiver(forReadingFrom: again.encodedData)
        reader.requiresSecureCoding = false
        let restored = try #require(CKRecord(coder: reader))
        #expect(restored.creatorUserRecordID == creator)
        #expect(restored.lastModifiedUserRecordID == modifier)
        #expect(restored.recordID == fetched.recordID)
    }

    @Test func shareMetadataArchivesSecurely() throws {
        func requiresSecureCoding<T: NSSecureCoding>(_: T.Type) -> Bool { T.supportsSecureCoding }
        #expect(requiresSecureCoding(CKShare.Metadata.self))

        // An invitation as a deferred accept flow would have kept it.
        let archiver = NSKeyedArchiver(requiringSecureCoding: false)
        archiver.encode(CKRecordTypeShare as NSString, forKey: "CKRecordType")
        archiver.encode("s1" as NSString, forKey: "CKRecordName")
        archiver.encode("Notes" as NSString, forKey: "CKRecordZoneName")
        archiver.encode("_owner" as NSString, forKey: "CKRecordZoneOwnerName")
        archiver.encode("iCloud.example.notes" as NSString, forKey: "CKShareMetadataContainerIdentifier")
        archiver.encode("n1" as NSString, forKey: "CKShareMetadataRootRecordName")
        archiver.encode("Notes" as NSString, forKey: "CKShareMetadataRootZoneName")
        archiver.encode("_owner" as NSString, forKey: "CKShareMetadataRootZoneOwnerName")
        archiver.encode(CKShare.ParticipantRole.privateUser.rawValue, forKey: "CKShareMetadataParticipantRole")
        archiver.encode(CKShare.ParticipantAcceptanceStatus.pending.rawValue, forKey: "CKShareMetadataParticipantStatus")
        archiver.encode(CKShare.ParticipantPermission.readWrite.rawValue, forKey: "CKShareMetadataParticipantPermission")
        archiver.encode("_owner" as NSString, forKey: "CKShareMetadataOwnerRecordName")
        archiver.finishEncoding()
        let reader = try NSKeyedUnarchiver(forReadingFrom: archiver.encodedData)
        reader.requiresSecureCoding = false
        let metadata = try #require(CKShare.Metadata(coder: reader))
        let zone = CKRecordZone.ID(zoneName: "Notes", ownerName: "_owner")
        #expect(metadata.containerIdentifier == "iCloud.example.notes")
        #expect(metadata.share.recordID == CKRecord.ID(recordName: "s1", zoneID: zone))
        #expect(metadata.hierarchicalRootRecordID == CKRecord.ID(recordName: "n1", zoneID: zone))
        #expect(metadata.participantRole == .privateUser && metadata.participantStatus == .pending)
        #expect(metadata.participantPermission == .readWrite)
        #expect(metadata.ownerIdentity.userRecordID == CKRecord.ID(recordName: "_owner"))
        #expect(metadata.rootRecord == nil)

        // Archiving it again keeps the same invitation.
        let again = NSKeyedArchiver(requiringSecureCoding: false)
        metadata.encode(with: again)
        again.finishEncoding()
        let second = try NSKeyedUnarchiver(forReadingFrom: again.encodedData)
        second.requiresSecureCoding = false
        let restored = try #require(CKShare.Metadata(coder: second))
        #expect(restored.share.recordID == metadata.share.recordID && restored.rootRecordID == metadata.rootRecordID)
        #expect(restored.participantRole == .privateUser && restored.participantPermission == .readWrite)
        #expect(restored.ownerIdentity.userRecordID == metadata.ownerIdentity.userRecordID)

        // An archive with no invitation in it gives none.
        let empty = NSKeyedArchiver(requiringSecureCoding: false)
        empty.finishEncoding()
        let nothing = try NSKeyedUnarchiver(forReadingFrom: empty.encodedData)
        #expect(CKShare.Metadata(coder: nothing) == nil)
    }
    #endif

    @Test func longLivedOperationsNeedAnAccount() async {
        let container = CKContainer(identifier: "iCloud.test")
        await #expect(throws: CKError(.notAuthenticated)) { _ = try await container.allLongLivedOperationIDs() }
        await #expect(throws: CKError(.notAuthenticated)) { _ = try await container.longLivedOperation(for: "op") }

        let ids = Box<any Error>()
        container.fetchAllLongLivedOperationIDs { _, error in ids.value = error }
        #expect((ids.value as? CKError)?.code == .notAuthenticated)
        let operation = Box<any Error>()
        container.fetchLongLivedOperation(withID: "op") { _, error in operation.value = error }
        #expect((operation.value as? CKError)?.code == .notAuthenticated)

        let fetch = CKFetchRecordZonesOperation.fetchAllRecordZonesOperation()
        fetch.configuration.isLongLived = true
        fetch.longLivedOperationWasPersistedBlock = { Issue.record("nothing is saved to run on") }
        #expect(fetch.longLivedOperationWasPersistedBlock != nil)
    }
}
