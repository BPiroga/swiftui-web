// Virtual conference providers: the extension a conferencing app adds so Calendar can offer its
// rooms and put a join link on an event. A page runs no extensions and has no Calendar to ask, so
// nothing calls a provider here; the types exist so the app's provider and its descriptors compile
// and can be built and read in its own code.
@_exported import WebFoundation

/// The identifier a provider gives a room type, of its own choosing.
public typealias EKVirtualConferenceRoomTypeIdentifier = String

/// A room a provider's conferences take place in: a title people see and the provider's identifier.
public final class EKVirtualConferenceRoomTypeDescriptor: NSObject, @unchecked Sendable {
    /// The name people see, such as Personal Room.
    public let title: String
    /// The identifier the provider chose for the room.
    public let identifier: EKVirtualConferenceRoomTypeIdentifier
    public init(title: String, identifier: EKVirtualConferenceRoomTypeIdentifier) {
        self.title = title
        self.identifier = identifier
        super.init()
    }
}

/// A way to join a conference: a link and an optional title for it.
public final class EKVirtualConferenceURLDescriptor: NSObject, @unchecked Sendable {
    /// The link's name, if any.
    public let title: String?
    /// The link that joins the conference.
    public let url: URL
    public init(title: String?, url: URL) {
        self.title = title
        self.url = url
        super.init()
    }
    /// The same descriptor, with the link labelled `URL` as Objective-C names it.
    public convenience init(title: String?, URL: URL) { self.init(title: title, url: URL) }
}

/// A conference in one of a provider's rooms: its name, the links that join it (the first is
/// the one Calendar prefers) and any details for the people invited.
public final class EKVirtualConferenceDescriptor: NSObject, @unchecked Sendable {
    public let title: String?
    public let urlDescriptors: [EKVirtualConferenceURLDescriptor]
    public let conferenceDetails: String?
    public init(title: String?, urlDescriptors: [EKVirtualConferenceURLDescriptor], conferenceDetails: String?) {
        self.title = title
        self.urlDescriptors = urlDescriptors
        self.conferenceDetails = conferenceDetails
        super.init()
    }
    /// The same descriptor, with the links labelled `URLDescriptors` as Objective-C names them.
    public convenience init(title: String?, URLDescriptors: [EKVirtualConferenceURLDescriptor], conferenceDetails: String?) {
        self.init(title: title, urlDescriptors: URLDescriptors, conferenceDetails: conferenceDetails)
    }
}

/// The principal class of a virtual conference extension, which an app subclasses to list its
/// rooms and to make a conference in the room a person picks. Nothing asks a provider on a page;
/// one that is not overridden offers no rooms and makes no conference.
open class EKVirtualConferenceProvider: NSObject, @unchecked Sendable {
    public override init() { super.init() }

    /// The provider's rooms; none unless the app's provider lists them.
    open func fetchAvailableRoomTypes(completionHandler: @escaping @Sendable ([EKVirtualConferenceRoomTypeDescriptor]?, (any Error)?) -> Void) {
        completionHandler([], nil)
    }

    /// The conference for a room the person picked; none unless the app's provider makes one.
    open func fetchVirtualConference(identifier: EKVirtualConferenceRoomTypeIdentifier,
                                     completionHandler: @escaping @Sendable (EKVirtualConferenceDescriptor?, (any Error)?) -> Void) {
        completionHandler(nil, nil)
    }

    /// The provider's rooms, as the completion-handler form gives them.
    open func fetchAvailableRoomTypes() async throws -> [EKVirtualConferenceRoomTypeDescriptor] {
        try await withCheckedThrowingContinuation { continuation in
            fetchAvailableRoomTypes { rooms, error in
                if let error { continuation.resume(throwing: error) } else { continuation.resume(returning: rooms ?? []) }
            }
        }
    }

    /// The conference for a room, as the completion-handler form gives it; an error when it makes none.
    open func fetchVirtualConference(identifier: EKVirtualConferenceRoomTypeIdentifier) async throws -> EKVirtualConferenceDescriptor {
        try await withCheckedThrowingContinuation { continuation in
            fetchVirtualConference(identifier: identifier) { conference, error in
                if let conference { continuation.resume(returning: conference) }
                else { continuation.resume(throwing: error ?? EKError(.internalFailure)) }
            }
        }
    }
}
