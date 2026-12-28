import Foundation

public struct MediaClient: Sendable {
    private let client: ONVIFClient
    public init(endpoint: URL, credentials: ONVIFCredentials? = nil) throws {
        client = try ONVIFClient(endpoint: endpoint, credentials: credentials)
    }
    public func profileDetails() async throws -> [MediaProfile] {
        let data = try await client.send(ONVIFMedia.profiles(), action: ONVIFMedia.namespace + "/GetProfiles")
        let profiles = MediaProfile.parse(data)
        guard !profiles.isEmpty else { throw ONVIFClientError.invalidResponse }
        return profiles
    }
    public func profiles() async throws -> [String] {
        let data = try await client.send(ONVIFMedia.profiles(), action: ONVIFMedia.namespace + "/GetProfiles")
        let tokens = ONVIFMedia.parseProfiles(data)
        guard !tokens.isEmpty else { throw ONVIFClientError.invalidResponse }
        return tokens
    }
    public func streamURI(profileToken: String) async throws -> URL {
        let data = try await client.send(ONVIFMedia.streamURI(profileToken: profileToken), action: ONVIFMedia.namespace + "/GetStreamUri")
        guard let uri = ONVIFMedia.parseStreamURI(data) else { throw ONVIFClientError.invalidResponse }
        return uri
    }
}
