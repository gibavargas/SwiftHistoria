import Foundation
import os

enum NativeTursoCampaignPersistence {
    enum Kind: String, Sendable {
        case envelope
        case backup
        case legacy
    }

    struct Record: Sendable {
        let kind: Kind
        let data: Data
        let savedAt: String
    }

    struct Configuration: Equatable, Sendable {
        let databaseURL: URL
        let authToken: String

        var pipelineURL: URL {
            databaseURL.appendingPathComponent("v2/pipeline")
        }
    }

    static let tableName = "native_campaign_saves"
    private static let timeoutSeconds: TimeInterval = 1.5

    static func configuration(defaults: UserDefaults, environment: [String: String] = ProcessInfo.processInfo.environment) -> Configuration? {
        let rawURL = (defaults.string(forKey: NativeCampaignStore.tursoDatabaseURLKey) ?? environment[NativeCampaignStore.tursoDatabaseURLKey])?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let rawToken = (NativeSecretStore.string(forKey: NativeCampaignStore.tursoAuthTokenKey, defaults: defaults) ?? environment[NativeCampaignStore.tursoAuthTokenKey])?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard let rawURL, !rawURL.isEmpty, let rawToken, !rawToken.isEmpty else {
            return nil
        }
        let normalizedURL = rawURL.hasPrefix("libsql://")
            ? "https://" + rawURL.dropFirst("libsql://".count)
            : rawURL
        guard let url = URL(string: String(normalizedURL)) else {
            return nil
        }
        return Configuration(databaseURL: url, authToken: rawToken)
    }

    static func write(records: [Record], slot: Int, defaults: UserDefaults) {
        write(records: records, slot: slot, configuration: configuration(defaults: defaults))
    }

    static func write(records: [Record], slot: Int, configuration: Configuration?) {
        guard let configuration, !records.isEmpty else {
            return
        }
        let request = pipelineRequest(configuration: configuration, requests: writeRequests(records: records, slot: slot))
        Task.detached(priority: .utility) {
            _ = try? await execute(request: request)
        }
    }

    static func read(kind: Kind, slot: Int, defaults: UserDefaults) -> Data? {
        guard let configuration = configuration(defaults: defaults) else {
            return nil
        }
        // Never turn optional remote recovery into synchronous launch I/O.
        // `loadRemoteCampaignState` is the async path used after local misses.
        guard !Thread.isMainThread else { return nil }
        let request = pipelineRequest(configuration: configuration, requests: readRequests(kind: kind, slot: slot))
        let semaphore = DispatchSemaphore(value: 0)
        let resultLock = OSAllocatedUnfairLock<Data?>(initialState: nil)
        Task.detached(priority: .utility) {
            defer { semaphore.signal() }
            guard let response = try? await execute(request: request) else { return }
            let blob = dataBlob(fromPipelineResponse: response)
            resultLock.withLock { $0 = blob }
        }
        guard semaphore.wait(timeout: .now() + timeoutSeconds) == .success else { return nil }
        return resultLock.withLock { $0 }
    }

    static func readAsync(kind: Kind, slot: Int, defaults: UserDefaults) async -> Data? {
        guard let configuration = configuration(defaults: defaults) else {
            return nil
        }
        return await readAsync(kind: kind, slot: slot, configuration: configuration)
    }

    static func readAsync(kind: Kind, slot: Int, configuration: Configuration) async -> Data? {
        let request = pipelineRequest(configuration: configuration, requests: readRequests(kind: kind, slot: slot))
        guard let response = try? await execute(request: request) else { return nil }
        return dataBlob(fromPipelineResponse: response)
    }

    static func writeRequests(records: [Record], slot: Int) -> [[String: Any]] {
        var requests: [[String: Any]] = [
            [
                "type": "execute",
                "stmt": [
                    "sql": """
                    CREATE TABLE IF NOT EXISTS \(tableName) (
                        slot INTEGER NOT NULL,
                        kind TEXT NOT NULL,
                        saved_at TEXT NOT NULL,
                        data BLOB NOT NULL,
                        PRIMARY KEY (slot, kind)
                    )
                    """
                ]
            ]
        ]
        for record in records {
            requests.append([
                "type": "execute",
                "stmt": [
                    "sql": """
                    INSERT INTO \(tableName) (slot, kind, saved_at, data)
                    VALUES (?, ?, ?, ?)
                    ON CONFLICT(slot, kind) DO UPDATE SET
                        saved_at = excluded.saved_at,
                        data = excluded.data
                    """,
                    "args": [
                        ["type": "integer", "value": "\(slot)"],
                        ["type": "text", "value": record.kind.rawValue],
                        ["type": "text", "value": record.savedAt],
                        ["type": "blob", "base64": record.data.base64EncodedString()]
                    ]
                ]
            ])
        }
        requests.append(["type": "close"])
        return requests
    }

    /// Deletes every mirrored record for a slot (envelope/backup/legacy).
    /// Called on campaign reset / slot clear so a deleted campaign cannot
    /// resurrect via `recoverRemoteCampaignIfNeeded()` on the next launch.
    static func deleteSlot(slot: Int, defaults: UserDefaults) {
        guard let configuration = configuration(defaults: defaults) else {
            return
        }
        let requests: [[String: Any]] = [
            [
                "type": "execute",
                "stmt": [
                    "sql": "DELETE FROM \(tableName) WHERE slot = ?",
                    "args": [["type": "integer", "value": "\(slot)"]]
                ]
            ],
            ["type": "close"]
        ]
        let request = pipelineRequest(configuration: configuration, requests: requests)
        Task.detached(priority: .utility) {
            _ = try? await execute(request: request)
        }
    }

    static func readRequests(kind: Kind, slot: Int) -> [[String: Any]] {
        [
            [
                "type": "execute",
                "stmt": [
                    "sql": "SELECT data FROM \(tableName) WHERE slot = ? AND kind = ? ORDER BY saved_at DESC LIMIT 1",
                    "args": [
                        ["type": "integer", "value": "\(slot)"],
                        ["type": "text", "value": kind.rawValue]
                    ]
                ]
            ],
            ["type": "close"]
        ]
    }

    static func pipelineRequest(configuration: Configuration, requests: [[String: Any]]) -> URLRequest {
        var request = URLRequest(url: configuration.pipelineURL)
        request.httpMethod = "POST"
        request.timeoutInterval = timeoutSeconds
        request.setValue("Bearer \(configuration.authToken)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try? JSONSerialization.data(withJSONObject: ["requests": requests])
        return request
    }

    static func dataBlob(fromPipelineResponse data: Data) -> Data? {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let results = object["results"] as? [[String: Any]]
        else {
            return nil
        }
        for result in results {
            guard let rows = result["rows"] as? [[Any]],
                  let firstRow = rows.first,
                  let firstValue = firstRow.first as? [String: Any]
            else {
                continue
            }
            if let base64 = firstValue["base64"] as? String {
                return Data(base64Encoded: base64)
            }
            if let value = firstValue["value"] as? String {
                return Data(base64Encoded: value) ?? Data(value.utf8)
            }
        }
        return nil
    }

    private static func execute(request: URLRequest) async throws -> Data {
        let (data, response) = try await URLSession.shared.data(for: request)
        if let httpResponse = response as? HTTPURLResponse, !(200 ..< 300).contains(httpResponse.statusCode) {
            throw URLError(.badServerResponse)
        }
        return data
    }
}
