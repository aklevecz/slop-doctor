import PhotosUI
import SwiftUI
import UIKit

/// A photo prepared for upload: the shrunk, metadata-free JPEG and a preview of it.
struct PreparedPhoto {
    let data: Data
    let preview: UIImage
}

/// Picks a photo from the library or the camera and hands over its original bytes, so the
/// form can read the EXIF data before shrinking it.
struct PhotoField: View {
    let label: String
    let existingURL: URL?
    let preview: UIImage?
    let processing: Bool
    let error: String?
    /// True while a picked library photo is still being transferred (iCloud can be slow).
    /// The form keeps Save disabled until it is false and `processing` has finished.
    @Binding var loading: Bool
    let onPick: (Data) -> Void

    @State private var item: PhotosPickerItem?
    @State private var showCamera = false
    @State private var loadError: String?

    private var hasPhoto: Bool { preview != nil || existingURL != nil }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(verbatim: label).capsLabel()

            if let preview {
                Image(uiImage: preview)
                    .resizable()
                    .scaledToFit()
                    // Border the photo itself, not the full-width box it sits in.
                    .inkBorder()
                    .frame(maxWidth: .infinity, maxHeight: 220, alignment: .leading)
                    .accessibilityLabel("Chosen photo")
                    .accessibilityIdentifier("photo.preview")
            } else if let existingURL {
                RemoteImage(url: existingURL, contentMode: .fit)
                    .frame(height: 220)
                    .inkBorder()
                    .accessibilityHidden(true)
            }

            let pickLabel = hasPhoto ? "Replace" : "Choose photo"
            HStack(spacing: 8) {
                PhotosPicker(selection: $item, matching: .images) {
                    Text(pickLabel)
                }
                .buttonStyle(.inkGhost)
                .accessibilityIdentifier("photo.library")

                if CameraPicker.isAvailable {
                    Button("Camera") { showCamera = true }
                        .buttonStyle(.inkGhost)
                        .accessibilityIdentifier("photo.camera")
                }

                #if DEBUG
                if let url = TestHooks.testPhotoURL {
                    Button("Use test photo") {
                        if let data = try? Data(contentsOf: url) {
                            loadError = nil
                            onPick(data)
                        } else {
                            loadError = "The test photo couldn’t be read."
                        }
                    }
                    .buttonStyle(.inkGhost)
                    .accessibilityIdentifier("photo.useTest")
                }
                #endif
            }

            if loading || processing {
                HStack(spacing: 8) {
                    ProgressView()
                    Text("Preparing photo…").capsLabel()
                }
                .accessibilityElement(children: .combine)
            }
            if let message = error ?? loadError {
                ErrorText(message: message)
            }
        }
        .onChange(of: item) { _, newItem in
            guard let newItem else { return }
            loading = true
            Task {
                defer { loading = false }
                do {
                    if let data = try await newItem.loadTransferable(type: Data.self) {
                        loadError = nil
                        onPick(data)
                    } else {
                        loadError = "That photo couldn’t be loaded."
                    }
                } catch {
                    loadError = "That photo couldn’t be loaded."
                }
                item = nil
            }
        }
        .fullScreenCover(isPresented: $showCamera) {
            CameraPicker { data in
                loadError = nil
                onPick(data)
            }
            .ignoresSafeArea()
        }
    }
}
