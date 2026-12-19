#if os(iOS)
import CoreTransferable
import Foundation
import SwiftUI
import UniformTypeIdentifiers

private nonisolated struct LocalWAVExport: Transferable {
    let bytes: Data
    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .wav) { $0.bytes }
    }
}

struct LocalTakeFilesControls: View {
    let model: PracticeModel
    let english: Bool
    @State private var picking = false
    @State private var exporting = false
    @State private var document: LocalWAVExport?
    @State private var pickerFailed = false
    private func t(_ vi: String, _ en: String) -> String { english ? en : vi }

    var body: some View {
        DisclosureGroup(t("Bản thu trong Tệp", "Recording in Files")) {
            VStack(alignment: .leading, spacing: 8) {
                Text(t("Chọn bản thu của bạn thay cho micrô, không phải bài nghe. Tối đa 45 giây, 32 MB. Chỉ xử lý trên máy.",
                       "Use your recording instead of the microphone, not as a listening lesson. Up to 45 seconds, 32 MB. Processed only on this device."))
                    .font(.footnote)
                Button(t("Chọn bản thu", "Choose recording")) { pickerFailed = false; picking = true }
                    .accessibilityIdentifier("today.take.import")
                if model.hasTake {
                    Button(t("Lưu bản WAV vào Tệp", "Save WAV to Files")) {
                        do { document = try LocalWAVExport(bytes: model.exportLocalTake()); exporting = true; pickerFailed = false }
                        catch { pickerFailed = true }
                    }.accessibilityIdentifier("today.take.export")
                }
                if model.importFailed || pickerFailed {
                    Text(t("Chưa mở hoặc lưu được bản thu. Hãy chọn tệp âm thanh ngắn, rõ tiếng. Bản trước vẫn còn.",
                           "Could not open or save that recording. Choose a short, audible audio file. Your previous take is unchanged."))
                        .font(.footnote).accessibilityIdentifier("today.take.file.error")
                }
            }.frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityIdentifier("today.take.files")
        .disabled(model.mode != .idle)
        .fileImporter(isPresented: $picking, allowedContentTypes: [.audio]) { result in
            switch result {
            case .success(let url): model.importLocalTake(url)
            case .failure(let error):
                if (error as NSError).code != NSUserCancelledError { pickerFailed = true }
            }
        }
        .fileExporter(isPresented: $exporting, item: document, contentTypes: [.wav],
                      defaultFilename: "Speakly-recording.wav", onCompletion: { result in
            if case .failure = result { pickerFailed = true }
            document = nil
        }, onCancellation: { document = nil })
    }
}
#endif
