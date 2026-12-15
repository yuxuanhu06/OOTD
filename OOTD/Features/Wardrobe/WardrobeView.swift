import PhotosUI
import SwiftUI

/// Page 1: the closet. Heart-pattern wallpaper, a camera button in the top
/// right, and one dashed-separated row per garment category.
struct WardrobeView: View {
    @Bindable var viewModel: WardrobeViewModel

    @State private var pickedPhoto: PhotosPickerItem?

    var body: some View {
        ZStack(alignment: .top) {
            HeartPatternBackground()
                .ignoresSafeArea()

            closetRows
                .safeAreaInset(edge: .top, spacing: 0) {
                    topBar
                }
        }
        .overlay {
            if viewModel.isProcessing {
                ProcessingOverlay(message: viewModel.processingMessage)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: viewModel.isProcessing)
        .fullScreenCover(item: $viewModel.review) { review in
            GarmentReviewView(review: review) {
                viewModel.confirmReview()
            } onCancel: {
                viewModel.cancelReview()
            }
        }
        .fullScreenCover(item: $viewModel.selectedGarment) { garment in
            GarmentDetailView(
                garment: garment,
                onSave: viewModel.saveDetail,
                onDelete: viewModel.deleteGarment,
                onCancel: viewModel.closeDetail
            )
        }
        .confirmationDialog(
            "Add a garment",
            isPresented: $viewModel.isChoosingSource,
            titleVisibility: .visible
        ) {
            if CameraAvailability.isCameraAvailable {
                Button("Take Photo") { viewModel.takePhoto() }
            }
            Button("Upload Photo") { viewModel.uploadPhoto() }
            Button("Cancel", role: .cancel) {}
        }
        .alert("No clothing detected", isPresented: $viewModel.showsNoClothingAlert) {
            Button("Try another photo") {
                viewModel.retryNoClothingCapture()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Nothing in this photo looks like a garment, so it was not added. Try another photo.")
        }
        .fullScreenCover(isPresented: $viewModel.isCapturing) {
            CameraCaptureView(
                onCapture: { image in
                    Task { await viewModel.handleCapturedImage(image) }
                },
                onCancel: { viewModel.cancelCapture() }
            )
            .ignoresSafeArea()
        }
        .photosPicker(
            isPresented: $viewModel.isPickingPhoto,
            selection: $pickedPhoto,
            matching: .images
        )
        .onChange(of: pickedPhoto) { _, item in
            guard let item else { return }
            Task { await load(item) }
        }
        .onAppear {
            viewModel.applyLaunchOverridesIfNeeded()
        }
    }

    private var topBar: some View {
        HStack {
            Text("Closet")
                .font(.system(size: 28, weight: .bold, design: .rounded))
                .foregroundStyle(Theme.primary)

            Spacer()

            captureButton
        }
        .padding(.horizontal, Theme.Metrics.screenHorizontalPadding)
        .padding(.top, 8)
        .padding(.bottom, 12)
        .background {
            Theme.background
                .ignoresSafeArea(edges: .top)
        }
    }

    private var captureButton: some View {
        PhotoSourceMenu(onTakePhoto: viewModel.takePhoto, onUpload: viewModel.uploadPhoto) {
            CameraGlyph()
                .stroke(Theme.primary, style: Theme.boldLineArtStroke)
                .frame(width: 26, height: 26)
                .padding(9)
                .background(Circle().fill(Theme.highlight))
        }
        .accessibilityLabel("Add a garment")
    }

    private var closetRows: some View {
        ScrollView(.vertical) {
            LazyVStack(spacing: 0) {
                DashedDivider()
                    .padding(.horizontal, Theme.Metrics.screenHorizontalPadding)

                ForEach(viewModel.categories) { category in
                    CategoryRowView(
                        category: category,
                        garments: viewModel.garments(in: category),
                        highlightedGarmentID: viewModel.lastAddedGarment?.id,
                        onSelect: { viewModel.openDetail(for: $0) },
                        onTakePhoto: { viewModel.takePhoto(preset: category) },
                        onUpload: { viewModel.uploadPhoto(preset: category) }
                    )

                    DashedDivider()
                        .padding(.horizontal, Theme.Metrics.screenHorizontalPadding)
                }
            }
            .padding(.bottom, 16)
        }
        .scrollIndicators(.hidden)
    }

    @MainActor
    private func load(_ item: PhotosPickerItem) async {
        defer { pickedPhoto = nil }

        guard
            let data = try? await item.loadTransferable(type: Data.self),
            let image = UIImage(data: data)
        else { return }

        await viewModel.handleCapturedImage(image)
    }
}

#Preview("Closet") {
    WardrobeView(viewModel: WardrobeViewModel())
}
