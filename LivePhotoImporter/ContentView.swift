import SwiftUI
import UniformTypeIdentifiers

struct LANManifest: Decodable {
    let variant: String
    let photo_filename: String
    let photo_url: String
    let photo_size: Int
    let video_filename: String
    let video_url: String
    let video_size: Int
}

struct ContentView: View {
    @State private var lanBaseURL: String = "http://192.168.1.100:8765"
    @State private var selectedPhotoURL: URL?
    @State private var selectedVideoURL: URL?
    @State private var showPhotoPicker = false
    @State private var showVideoPicker = false
    @State private var isBusy = false
    @State private var logs: [String] = [
        "Ready. Choose Mode 1 (Local Wi-Fi LAN from Windows CLI) or Mode 2 (Files Picker)."
    ]

    var body: some View {
        NavigationStack {
            Form {
                Section(header: Text("Mode 1: Local Wi-Fi LAN Pull (Zero Cloud)")) {
                    TextField("http://<Windows-LAN-IP>:8765", text: $lanBaseURL)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled(true)

                    Button {
                        Task { await pullFromLANAndImport() }
                    } label: {
                        Label("Pull Pair & Import to Photos", systemImage: "wifi.circle.fill")
                    }
                    .disabled(isBusy || lanBaseURL.trimmingCharacters(in: .whitespaces).isEmpty)
                }

                Section(header: Text("Mode 2: Local Files App Pair")) {
                    Button {
                        showPhotoPicker = true
                    } label: {
                        HStack {
                            Text("Still Photo (.HEIC / .JPG)")
                            Spacer()
                            Text(selectedPhotoURL?.lastPathComponent ?? "Select...")
                                .foregroundStyle(.secondary)
                        }
                    }
                    .fileImporter(
                        isPresented: $showPhotoPicker,
                        allowedContentTypes: [.heic, .jpeg, .image],
                        allowsMultipleSelection: false
                    ) { result in
                        handlePickedFile(result, isPhoto: true)
                    }

                    Button {
                        showVideoPicker = true
                    } label: {
                        HStack {
                            Text("Paired Video (.MOV)")
                            Spacer()
                            Text(selectedVideoURL?.lastPathComponent ?? "Select...")
                                .foregroundStyle(.secondary)
                        }
                    }
                    .fileImporter(
                        isPresented: $showVideoPicker,
                        allowedContentTypes: [.quickTimeMovie, .movie],
                        allowsMultipleSelection: false
                    ) { result in
                        handlePickedFile(result, isPhoto: false)
                    }

                    Button {
                        Task { await importSelectedFiles() }
                    } label: {
                        Label("Import Selected Pair to Photos", systemImage: "livephoto")
                    }
                    .disabled(isBusy || selectedPhotoURL == nil || selectedVideoURL == nil)
                }

                Section(header: Text("Diagnostic Log")) {
                    ForEach(Array(logs.enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .font(.system(.caption, design: .monospaced))
                            .textSelection(.enabled)
                    }
                }
            }
            .navigationTitle("LivePhoto Importer")
        }
    }

    private func appendLog(_ message: String) {
        let ts = DateFormatter.localizedString(from: Date(), dateStyle: .none, timeStyle: .medium)
        logs.append("[\(ts)] \(message)")
    }

    private func copyToTemp(from securityScopedURL: URL) throws -> URL {
        let accessed = securityScopedURL.startAccessingSecurityScopedResource()
        defer { if accessed { securityScopedURL.stopAccessingSecurityScopedResource() } }
        let dest = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString + "_" + securityScopedURL.lastPathComponent)
        if FileManager.default.fileExists(atPath: dest.path) {
            try FileManager.default.removeItem(at: dest)
        }
        try FileManager.default.copyItem(at: securityScopedURL, to: dest)
        return dest
    }

    private func handlePickedFile(_ result: Result<[URL], Error>, isPhoto: Bool) {
        switch result {
        case .success(let urls):
            guard let first = urls.first else { return }
            do {
                let localCopy = try copyToTemp(from: first)
                if isPhoto {
                    selectedPhotoURL = localCopy
                    appendLog("Staged photo: \(first.lastPathComponent)")
                } else {
                    selectedVideoURL = localCopy
                    appendLog("Staged video: \(first.lastPathComponent)")
                }
            } catch {
                appendLog("ERROR copying file: \(error.localizedDescription)")
            }
        case .failure(let err):
            appendLog("Picker error: \(err.localizedDescription)")
        }
    }

    @MainActor
    private func importSelectedFiles() async {
        guard let photoURL = selectedPhotoURL, let videoURL = selectedVideoURL else { return }
        isBusy = true
        defer { isBusy = false }
        await runPhotoKitImport(photoURL: photoURL, videoURL: videoURL)
    }

    @MainActor
    private func pullFromLANAndImport() async {
        isBusy = true
        defer { isBusy = false }

        let base = lanBaseURL
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard let manifestURL = URL(string: "\(base)/manifest.json") else {
            appendLog("ERROR: Invalid base URL \(base)")
            return
        }

        do {
            appendLog("Fetching \(manifestURL.absoluteString) ...")
            let (mData, mResp) = try await URLSession.shared.data(from: manifestURL)
            guard let http = mResp as? HTTPURLResponse, http.statusCode == 200 else {
                appendLog("ERROR: HTTP status error fetching manifest.json")
                return
            }
            let manifest = try JSONDecoder().decode(LANManifest.self, from: mData)
            appendLog("Manifest OK: variant=\(manifest.variant)")

            guard let photoRemote = URL(string: "\(base)\(manifest.photo_url)"),
                  let videoRemote = URL(string: "\(base)\(manifest.video_url)") else {
                appendLog("ERROR: Invalid asset URLs in manifest")
                return
            }

            let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)

            let (pTmp, _) = try await URLSession.shared.download(from: photoRemote)
            let localPhoto = tempDir.appendingPathComponent(manifest.photo_filename)
            try FileManager.default.moveItem(at: pTmp, to: localPhoto)
            appendLog("Downloaded photo: \(manifest.photo_filename)")

            let (vTmp, _) = try await URLSession.shared.download(from: videoRemote)
            let localVideo = tempDir.appendingPathComponent(manifest.video_filename)
            try FileManager.default.moveItem(at: vTmp, to: localVideo)
            appendLog("Downloaded video: \(manifest.video_filename)")

            await runPhotoKitImport(photoURL: localPhoto, videoURL: localVideo)
        } catch {
            appendLog("LAN Pull ERROR: \(error.localizedDescription)")
        }
    }

    @MainActor
    private func runPhotoKitImport(photoURL: URL, videoURL: URL) async {
        appendLog("Invoking PHAssetCreationRequest (.photo + .pairedVideo)...")
        do {
            let result = try await LivePhotoSaver.savePairToPhotoLibrary(photoURL: photoURL, videoURL: videoURL)
            appendLog("SUCCESS! localIdentifier=\(result.localIdentifier ?? "nil")")
            if let isLive = result.verifiedAsPhotoLive {
                appendLog("Verified PHAsset.mediaSubtypes.contains(.photoLive) = \(isLive) (raw=\(result.mediaSubtypesRaw ?? 0))")
            } else {
                appendLog("Note: Limited access or placeholder; check Photos app directly for LIVE badge.")
            }
        } catch {
            appendLog("IMPORT FAILED: \(error.localizedDescription)")
        }
    }
}
