import Foundation
import Photos

enum LivePhotoImportError: LocalizedError {
    case permissionDenied(PHAuthorizationStatus)
    case missingFile(String)
    case photoKitFailed(Error)
    case unknownFailure

    var errorDescription: String? {
        switch self {
        case .permissionDenied(let status):
            return "Photos permission denied (status rawValue=\(status.rawValue)). Enable Photos access in iOS Settings."
        case .missingFile(let detail):
            return "Missing local file: \(detail)"
        case .photoKitFailed(let err):
            let ns = err as NSError
            return "PhotoKit failed: domain=\(ns.domain) code=\(ns.code) — \(ns.localizedDescription)"
        case .unknownFailure:
            return "PHPhotoLibrary.performChanges returned false without an Error."
        }
    }
}

struct LivePhotoImportResult: Sendable {
    let localIdentifier: String?
    let verifiedAsPhotoLive: Bool?
    let mediaSubtypesRaw: UInt?
}

private final class IdentifierBox: @unchecked Sendable {
    var value: String?
}

final class LivePhotoSaver {
    /// Import a paired still photo (HEIC/JPG) and QuickTime MOV into the iOS Photos library
    /// using PhotoKit's `PHAssetCreationRequest` (.photo + .pairedVideo).
    static func savePairToPhotoLibrary(photoURL: URL, videoURL: URL) async throws -> LivePhotoImportResult {
        guard FileManager.default.fileExists(atPath: photoURL.path) else {
            throw LivePhotoImportError.missingFile(photoURL.lastPathComponent)
        }
        guard FileManager.default.fileExists(atPath: videoURL.path) else {
            throw LivePhotoImportError.missingFile(videoURL.lastPathComponent)
        }

        // Request readWrite so we can also read back `mediaSubtypes` to verify `.photoLive`.
        let status = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
        guard status == .authorized || status == .limited else {
            throw LivePhotoImportError.permissionDenied(status)
        }

        let idBox = IdentifierBox()

        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            PHPhotoLibrary.shared().performChanges({
                let request = PHAssetCreationRequest.forAsset()

                let photoOptions = PHAssetResourceCreationOptions()
                photoOptions.originalFilename = photoURL.lastPathComponent
                photoOptions.shouldMoveFile = false
                request.addResource(with: .photo, fileURL: photoURL, options: photoOptions)

                let videoOptions = PHAssetResourceCreationOptions()
                videoOptions.originalFilename = videoURL.lastPathComponent
                videoOptions.shouldMoveFile = false
                request.addResource(with: .pairedVideo, fileURL: videoURL, options: videoOptions)

                idBox.value = request.placeholderForCreatedAsset?.localIdentifier
            }, completionHandler: { success, error in
                if let error = error {
                    continuation.resume(throwing: LivePhotoImportError.photoKitFailed(error))
                } else if success {
                    continuation.resume(returning: ())
                } else {
                    continuation.resume(throwing: LivePhotoImportError.unknownFailure)
                }
            })
        }

        // Post-import verification: confirm iOS stored it as a unified Live Photo asset
        var verifiedLive: Bool? = nil
        var subtypesRaw: UInt? = nil
        if let lid = idBox.value {
            let fetched = PHAsset.fetchAssets(withLocalIdentifiers: [lid], options: nil)
            if let asset = fetched.firstObject {
                verifiedLive = asset.mediaSubtypes.contains(.photoLive)
                subtypesRaw = asset.mediaSubtypes.rawValue
            }
        }

        return LivePhotoImportResult(
            localIdentifier: idBox.value,
            verifiedAsPhotoLive: verifiedLive,
            mediaSubtypesRaw: subtypesRaw
        )
    }
}
