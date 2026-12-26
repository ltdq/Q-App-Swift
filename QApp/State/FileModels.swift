import Foundation
import SwiftUI
import UniformTypeIdentifiers

/// `.fileImporter` 选中、等待确认的文件；确认前不读取内容。
struct PendingImport: Identifiable {
    let id = UUID()
    let url: URL
    let suggestedName: String
}

/// `.fileExporter` 使用的 JSON 文档；内容来自 `StudyStore.exportBank(id:)`。
struct JSONExportDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    var text: String

    init(text: String) {
        self.text = text
    }

    init(configuration: ReadConfiguration) throws {
        if let data = configuration.file.regularFileContents {
            text = String(decoding: data, as: UTF8.self)
        } else {
            text = ""
        }
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: Data(text.utf8))
    }
}
