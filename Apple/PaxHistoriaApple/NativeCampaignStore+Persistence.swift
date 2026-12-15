import Foundation
import OSLog
import SwiftUI

private struct NativePersistenceSnapshot: Sendable {
    let state: NativeCampaignState
    let slot: Int
    let persistenceDirectory: URL
    let previousDefaultsEnvelope: Data?
    let tursoConfiguration: NativeTursoCampaignPersistence.Configuration?
}

private actor NativePersistenceWriter {
    static let shared = NativePersistenceWriter()

    func write(_ snapshot: NativePersistenceSnapshot) -> Data? {
        NativeCampaignStore.writeStateFilesToDisk(
            snapshot.state,
            slot: snapshot.slot,
            persistenceDirectory: snapshot.persistenceDirectory,
            previousDefaultsEnvelope: snapshot.previousDefaultsEnvelope,
            tursoConfiguration: snapshot.tursoConfiguration
        )
    }
}

/// File I/O, persistence, and campaign-state loading.
extension NativeCampaignStore {
    static func removePersistedCampaignState(defaults: UserDefaults, persistenceDirectory: URL) {
        // Remove all slots' data
        for slot in 1 ... 3 {
            let suffix = slot == 1 ? "" : ".slot\(slot)"
            defaults.removeObject(forKey: selectedCountryKey + suffix)
            defaults.removeObject(forKey: selectedLanguageKey + suffix)
            defaults.removeObject(forKey: selectedScenarioKey + suffix)
            defaults.removeObject(forKey: campaignStateKey + suffix)
            defaults.removeObject(forKey: campaignStateEnvelopeKey + suffix)
            defaults.removeObject(forKey: campaignStateBackupKey + suffix)
        }
        for fileName in [campaignStateEnvelopeFileName, campaignStateBackupFileName, campaignStateLegacyFileName] {
            try? FileManager.default.removeItem(at: persistenceDirectory.appendingPathComponent(fileName))
            // Also remove slot-suffixed files
            for slot in 2 ... 3 {
                let slotFile = fileName.replacingOccurrences(of: ".json", with: "-slot\(slot).json")
                try? FileManager.default.removeItem(at: persistenceDirectory.appendingPathComponent(slotFile))
            }
        }
        defaults.removeObject(forKey: activeSlotKey)
    }

    func persistState() {
        guard let state else {
            defaults.removeObject(forKey: slotKey(Self.campaignStateKey))
            defaults.removeObject(forKey: slotKey(Self.campaignStateEnvelopeKey))
            defaults.removeObject(forKey: slotKey(Self.campaignStateBackupKey))
            removePersistedCampaignFiles()
            return
        }

        // Cancel any pending debounced write — only the latest state matters.
        persistDebounceTask?.cancel()
        persistenceRevision &+= 1
        let revision = persistenceRevision
        let activeSlot = saveSlot
        let snapshot = makePersistenceSnapshot(state: state, slot: activeSlot)
        persistDebounceTask = Task { @MainActor [weak self] in
            // 500 ms debounce: coalesces rapid mutations (e.g. delete 3 actions)
            // into a single JSON encode + disk write.
            do {
                try await Task.sleep(nanoseconds: 500_000_000)
            } catch {
                return
            }
            guard !Task.isCancelled, self?.persistenceRevision == revision else { return }
            if let envelopeData = await NativePersistenceWriter.shared.write(snapshot) {
                self?.mirrorEnvelopeToDefaults(envelopeData, slot: activeSlot)
            }
        }
    }

    /// Immediate persistence for critical mutations (turn advance, new game).
    /// The snapshot is queued without making the main actor wait for JSON
    /// encoding, backup decoding, or atomic file writes.
    func persistStateImmediately() {
        guard let state else {
            persistState()
            return
        }
        persistDebounceTask?.cancel()
        persistenceRevision &+= 1
        let activeSlot = saveSlot
        let snapshot = makePersistenceSnapshot(state: state, slot: activeSlot)
        let previousImmediate = persistImmediateTask
        persistImmediateTask = Task { @MainActor [weak self] in
            await previousImmediate?.value
            if let envelopeData = await NativePersistenceWriter.shared.write(snapshot) {
                self?.mirrorEnvelopeToDefaults(envelopeData, slot: activeSlot)
            }
        }
    }

    /// Synchronous flush for app-lifecycle hooks (scene phase changes,
    /// NSApplication.willTerminateNotification). The willTerminate
    /// notification is synchronous and the process may exit before any
    /// awaited task resumes, so this cancels the debounce task and writes
    /// the latest state inline. Guarantees Cmd+Q / background / crash
    /// cannot lose the sub-second mutation window.
    func flushPendingPersistence() {
        persistDebounceTask?.cancel()
        persistDebounceTask = nil
        guard let state else { return }
        persistenceRevision &+= 1
        let activeSlot = saveSlot
        let snapshot = makePersistenceSnapshot(state: state, slot: activeSlot)
        if let envelopeData = Self.writeStateFilesToDisk(
            snapshot.state,
            slot: snapshot.slot,
            persistenceDirectory: snapshot.persistenceDirectory,
            previousDefaultsEnvelope: snapshot.previousDefaultsEnvelope,
            tursoConfiguration: snapshot.tursoConfiguration
        ) {
            mirrorEnvelopeToDefaults(envelopeData, slot: activeSlot)
        }
    }

    /// Waits for the latest queued write. The app normally does not need to
    /// await persistence, but this is useful for lifecycle handoff and
    /// deterministic integration tests.
    func waitForPersistence() async {
        let pendingDebounce = persistDebounceTask
        let pendingImmediate = persistImmediateTask
        await pendingDebounce?.value
        await pendingImmediate?.value
    }

    private func makePersistenceSnapshot(state: NativeCampaignState, slot: Int) -> NativePersistenceSnapshot {
        NativePersistenceSnapshot(
            state: state,
            slot: slot,
            persistenceDirectory: persistenceDirectory,
            previousDefaultsEnvelope: defaults.data(forKey: Self.slotKey(Self.campaignStateEnvelopeKey, slot: slot)),
            tursoConfiguration: NativeTursoCampaignPersistence.configuration(defaults: defaults)
        )
    }

    private func mirrorEnvelopeToDefaults(_ envelopeData: Data, slot: Int) {
        defaults.removeObject(forKey: Self.slotKey(Self.campaignStateBackupKey, slot: slot))
        Self.storeDefaultsFallback(
            envelopeData,
            forKey: Self.slotKey(Self.campaignStateEnvelopeKey, slot: slot),
            defaults: defaults
        )
        defaults.removeObject(forKey: Self.slotKey(Self.campaignStateKey, slot: slot))
    }

    fileprivate nonisolated static func writeStateFilesToDisk(
        _ state: NativeCampaignState,
        slot activeSlot: Int,
        persistenceDirectory: URL,
        previousDefaultsEnvelope: Data?,
        tursoConfiguration: NativeTursoCampaignPersistence.Configuration?
    ) -> Data? {
        // Persistence is deliberately redundant: primary versioned envelope,
        // last-good envelope backup, and a direct legacy state blob. The read
        // path tries them in that order so corrupt primary data can be recovered
        // without losing old-save compatibility.
        let encoder = JSONEncoder()
        let decoder = JSONDecoder()
        let logger = Logger(subsystem: "com.gibavargas.SwiftHistoria", category: "NativeCampaignStore")
        let envelope = CampaignStateEnvelope(
            schemaVersion: 2,
            savedAt: NativeGameEngine.todayStamp(),
            state: state
        )
        let envelopeData: Data
        let legacyData: Data
        do {
            envelopeData = try encoder.encode(envelope)
            legacyData = try encoder.encode(state)
        } catch {
            logger.error("Native campaign encode failed")
            return nil
        }

        let previousPrimary = Self.readPersistenceData(
            fileName: Self.slotFileName(Self.campaignStateEnvelopeFileName, slot: activeSlot),
            directory: persistenceDirectory
        ) ?? previousDefaultsEnvelope
        let backupData: Data = if let previousPrimary,
                                  let previousEnvelope = try? decoder.decode(CampaignStateEnvelope.self, from: previousPrimary),
                                  previousEnvelope.schemaVersion == 2
        {
            previousPrimary
        } else {
            envelopeData
        }

        do {
            try Self.writePersistenceData(
                backupData,
                fileName: Self.slotFileName(Self.campaignStateBackupFileName, slot: activeSlot),
                directory: persistenceDirectory
            )
            try Self.writePersistenceData(
                envelopeData,
                fileName: Self.slotFileName(Self.campaignStateEnvelopeFileName, slot: activeSlot),
                directory: persistenceDirectory
            )
            try Self.writePersistenceData(
                legacyData,
                fileName: Self.slotFileName(Self.campaignStateLegacyFileName, slot: activeSlot),
                directory: persistenceDirectory
            )
            NativeTursoCampaignPersistence.write(
                records: [
                    .init(kind: .backup, data: backupData, savedAt: envelope.savedAt),
                    .init(kind: .envelope, data: envelopeData, savedAt: envelope.savedAt),
                    .init(kind: .legacy, data: legacyData, savedAt: envelope.savedAt)
                ],
                slot: activeSlot,
                configuration: tursoConfiguration
            )
            logger.info("Native campaign persisted round=\(state.round, privacy: .public) timeline=\(state.timeline.count, privacy: .public)")
            return envelopeData
        } catch {
            logger.error("Native campaign file persistence failed")
            return nil
        }
    }

    static func loadSelectedCountry(
        from defaults: UserDefaults,
        decoder: JSONDecoder,
        key: String = selectedCountryKey
    ) -> PlayerCountry? {
        guard let data = defaults.data(forKey: key) else {
            return nil
        }

        return try? decoder.decode(PlayerCountry.self, from: data)
    }

    func removePersistedCampaignFiles() {
        for fileName in [
            Self.campaignStateEnvelopeFileName,
            Self.campaignStateBackupFileName,
            Self.campaignStateLegacyFileName
        ] {
            do {
                try Self.removePersistenceData(fileName: slotFileName(fileName), directory: persistenceDirectory)
            } catch {
                logger.error("Native campaign persistence cleanup failed")
            }
        }
    }

    static func loadCampaignState(
        from defaults: UserDefaults,
        decoder: JSONDecoder,
        persistenceDirectory: URL,
        slotKey: (String) -> String = { $0 },
        slotFileName: (String) -> String = { $0 }
    ) -> CampaignLoadResult {
        let envelopeKey = slotKey(campaignStateEnvelopeKey)
        let backupKey = slotKey(campaignStateBackupKey)
        let legacyKey = slotKey(campaignStateKey)

        let primarySources = persistenceSources(
            defaults: defaults,
            key: envelopeKey,
            fileName: slotFileName(campaignStateEnvelopeFileName),
            directory: persistenceDirectory,
            tursoKind: .envelope,
            slot: Self.slotNumber(from: envelopeKey)
        )
        if let primary = newestEnvelope(from: primarySources, decoder: decoder) {
            let notice: String? = switch primary.sourceLabel {
            case "file":
                nil
            case "turso":
                "Loaded the campaign save from Turso because no local copy was available."
            default:
                "Loaded the newest campaign save from user-defaults because it is newer than the file copy."
            }
            return CampaignLoadResult(state: primary.envelope.state, notice: notice)
        }

        let backupSources = persistenceSources(
            defaults: defaults,
            key: backupKey,
            fileName: slotFileName(campaignStateBackupFileName),
            directory: persistenceDirectory,
            tursoKind: .backup,
            slot: Self.slotNumber(from: backupKey)
        )
        if let backup = newestEnvelope(from: backupSources, decoder: decoder) {
            let notice = primarySources.isEmpty
                ? "Loaded the last-good campaign backup because the primary save was missing."
                : "Recovered the campaign from the last-good backup because the primary save was corrupt."
            return CampaignLoadResult(state: backup.envelope.state, notice: "\(notice) Source: \(backup.sourceLabel).")
        }

        let legacySources = persistenceSources(
            defaults: defaults,
            key: legacyKey,
            fileName: slotFileName(campaignStateLegacyFileName),
            directory: persistenceDirectory,
            tursoKind: .legacy,
            slot: Self.slotNumber(from: legacyKey)
        )
        for source in legacySources {
            if let state = try? decoder.decode(NativeCampaignState.self, from: source.data) {
                let notice = primarySources.isEmpty
                    ? "Loaded a legacy campaign save and will upgrade it on the next save."
                    : "Loaded a legacy campaign save because the versioned save could not be read."
                return CampaignLoadResult(state: state, notice: "\(notice) Source: \(source.label).")
            }
        }

        if !primarySources.isEmpty || !backupSources.isEmpty || !legacySources.isEmpty {
            return CampaignLoadResult(
                state: nil,
                notice: "Saved campaign data could not be read. A new campaign was not created until you choose a country."
            )
        }

        return CampaignLoadResult(state: nil, notice: nil)
    }

    /// Remote recovery is deliberately asynchronous. Local files and
    /// UserDefaults remain the launch path; this helper is only used after a
    /// local miss so a slow provider cannot hold the main actor.
    nonisolated static func loadRemoteCampaignState(
        configuration: NativeTursoCampaignPersistence.Configuration,
        decoder: JSONDecoder,
        slot: Int
    ) async -> CampaignLoadResult {
        async let envelopeData = NativeTursoCampaignPersistence.readAsync(kind: .envelope, slot: slot, configuration: configuration)
        async let backupData = NativeTursoCampaignPersistence.readAsync(kind: .backup, slot: slot, configuration: configuration)
        async let legacyData = NativeTursoCampaignPersistence.readAsync(kind: .legacy, slot: slot, configuration: configuration)
        let (envelope, backup, legacy) = await (envelopeData, backupData, legacyData)

        if let envelope,
           let decoded = try? decoder.decode(CampaignStateEnvelope.self, from: envelope),
           decoded.schemaVersion == 2
        {
            return CampaignLoadResult(
                state: decoded.state,
                notice: "Loaded the campaign save from Turso because no local copy was available."
            )
        }

        if let backup,
           let decoded = try? decoder.decode(CampaignStateEnvelope.self, from: backup),
           decoded.schemaVersion == 2
        {
            return CampaignLoadResult(
                state: decoded.state,
                notice: "Loaded the campaign backup from Turso because no local primary save was available."
            )
        }

        if let legacy,
           let decoded = try? decoder.decode(NativeCampaignState.self, from: legacy)
        {
            return CampaignLoadResult(
                state: decoded,
                notice: "Loaded a legacy campaign save from Turso and will upgrade it on the next save."
            )
        }

        return CampaignLoadResult(state: nil, notice: nil)
    }

    static func defaultPersistenceDirectory(fileManager: FileManager = .default) -> URL {
        let baseDirectory = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first ??
            URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
        return baseDirectory
            .appendingPathComponent("SwiftHistoria", isDirectory: true)
            .appendingPathComponent("NativeCampaigns", isDirectory: true)
    }

    nonisolated static func primaryPersistenceData(
        from defaults: UserDefaults,
        persistenceDirectory: URL,
        slotKey: (String) -> String = { $0 },
        slotFileName: (String) -> String = { $0 }
    ) -> Data? {
        let sources = persistenceSources(
            defaults: defaults,
            key: slotKey(campaignStateEnvelopeKey),
            fileName: slotFileName(campaignStateEnvelopeFileName),
            directory: persistenceDirectory,
            tursoKind: .envelope,
            slot: Self.slotNumber(from: slotKey(campaignStateEnvelopeKey)),
            includeTurso: false
        )
        return newestEnvelope(from: sources, decoder: JSONDecoder())?.sourceData ?? sources.first?.data
    }

    nonisolated static func storeDefaultsFallback(_ data: Data, forKey key: String, defaults: UserDefaults) {
        if data.count <= maximumUserDefaultsCampaignBlobBytes {
            defaults.set(data, forKey: key)
        } else {
            defaults.removeObject(forKey: key)
        }
    }

    nonisolated static func newestEnvelope(
        from sources: [PersistenceDataSource],
        decoder: JSONDecoder
    ) -> (envelope: CampaignStateEnvelope, sourceLabel: String, sourceData: Data)? {
        let formatter = ISO8601DateFormatter()
        var newest: (envelope: CampaignStateEnvelope, sourceLabel: String, sourceData: Data, savedDate: Date)?
        for source in sources {
            guard let envelope = try? decoder.decode(CampaignStateEnvelope.self, from: source.data),
                  envelope.schemaVersion == 2
            else {
                continue
            }
            let savedDate = formatter.date(from: envelope.savedAt) ?? .distantPast
            if newest == nil || savedDate > newest!.savedDate {
                newest = (envelope, source.label, source.data, savedDate)
            }
        }
        guard let newest else { return nil }
        return (newest.envelope, newest.sourceLabel, newest.sourceData)
    }

    nonisolated static func persistenceSources(
        defaults: UserDefaults,
        key: String,
        fileName: String,
        directory: URL,
        tursoKind: NativeTursoCampaignPersistence.Kind? = nil,
        slot: Int = 1,
        includeTurso: Bool = true
    ) -> [PersistenceDataSource] {
        var sources: [PersistenceDataSource] = []
        if let data = readPersistenceData(fileName: fileName, directory: directory) {
            sources.append(PersistenceDataSource(data: data, label: "file"))
        }
        if let data = defaults.data(forKey: key) {
            sources.append(PersistenceDataSource(data: data, label: "user-defaults"))
        }
        if includeTurso,
           sources.isEmpty,
           let tursoKind,
           let data = NativeTursoCampaignPersistence.read(kind: tursoKind, slot: slot, defaults: defaults)
        {
            sources.append(PersistenceDataSource(data: data, label: "turso"))
        }
        return sources
    }

    nonisolated static func persistenceURL(fileName: String, directory: URL) -> URL {
        directory.appendingPathComponent(fileName, isDirectory: false)
    }

    nonisolated static func readPersistenceData(fileName: String, directory: URL) -> Data? {
        try? Data(contentsOf: persistenceURL(fileName: fileName, directory: directory))
    }

    nonisolated static func writePersistenceData(_ data: Data, fileName: String, directory: URL) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try data.write(to: persistenceURL(fileName: fileName, directory: directory), options: [.atomic])
    }

    nonisolated static func removePersistenceData(fileName: String, directory: URL) throws {
        let url = persistenceURL(fileName: fileName, directory: directory)
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        try FileManager.default.removeItem(at: url)
    }

    nonisolated static func slotNumber(from key: String) -> Int {
        guard let markerRange = key.range(of: ".slot", options: .backwards) else {
            return 1
        }
        return Int(key[markerRange.upperBound...]) ?? 1
    }

    nonisolated static func writeTursoPersistenceData(
        envelopeData: Data,
        backupData: Data,
        legacyData: Data,
        savedAt: String,
        slot: Int,
        defaults: UserDefaults
    ) {
        NativeTursoCampaignPersistence.write(
            records: [
                .init(kind: .backup, data: backupData, savedAt: savedAt),
                .init(kind: .envelope, data: envelopeData, savedAt: savedAt),
                .init(kind: .legacy, data: legacyData, savedAt: savedAt)
            ],
            slot: slot,
            defaults: defaults
        )
    }
}
