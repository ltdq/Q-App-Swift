import Foundation
import Observation

public struct ToastMessage: Identifiable, Equatable, Sendable {
    public let id: UUID
    public let text: String

    public init(_ text: String) {
        self.id = UUID()
        self.text = text
    }
}

public struct ExportPayload: Equatable, Sendable {
    public let name: String
    public let text: String

    public init(name: String, text: String) {
        self.name = name
        self.text = text
    }
}

/// 串行化数据库访问，避免 SQLite 操作占用主线程。
private actor LibraryService {
    private let path: String
    private var library: Library?

    init(path: String) {
        self.path = path
    }

    private func db() throws -> Library {
        if let library { return library }
        let opened = try Library(path: path)
        library = opened
        return opened
    }

    func initialize() throws -> Study? { try db().initialize() }
    func banks() throws -> [Bank] { try db().banks() }
    func load() throws -> Study? { try db().load() }
    func select(id: QID) throws -> Study { try db().select(id: id) }
    func importBank(source: String, name: String?) throws -> Study { try db().importBank(source: source, name: name) }
    func createList(name: String, ids: [QID]) throws -> Bank { try db().createList(name: name, ids: ids) }
    func remove(id: QID) throws -> Study? { try db().remove(id: id) }
    func rename(id: QID, name: String) throws { try db().rename(id: id, name: name) }
    func toggleList(id: QID, item: Item) throws -> Study? { try db().toggleList(id: id, item: item) }
    func saveProgress(_ study: Study) throws { try db().saveProgress(study) }
    func search(query: String, after: Int64) throws -> [SearchHit] { try db().search(query: query, after: after) }
    func exportBank(id: QID) throws -> String { try db().exportBank(id: id) }
    func close() {
        library?.close()
        library = nil
    }
}

/// UI 状态层：所有可变状态在 MainActor 上发布，数据库读写经 `LibraryService` actor 串行执行。
/// `init` 默认自动加载；测试/预览可传 `autoLoad: false` 后显式 `await load()`。
@MainActor
@Observable
public final class StudyStore {
    public private(set) var study: Study?
    public private(set) var banks: [Bank] = []
    public private(set) var isLoaded = false
    public private(set) var loadError: String?
    public private(set) var toast: ToastMessage?

    @ObservationIgnored private let path: String
    @ObservationIgnored private var service: LibraryService?
    @ObservationIgnored private var toastQueue: [ToastMessage] = []

    public init(path: String, autoLoad: Bool = true) {
        self.path = path
        if autoLoad {
            Task { [weak self] in
                _ = await self?.load()
            }
        }
    }

    public convenience init(autoLoad: Bool = true) {
        self.init(path: StudyStore.defaultDatabasePath(), autoLoad: autoLoad)
    }

    /// Application Support/library.db；目录不存在时创建。
    public nonisolated static func defaultDatabasePath() -> String {
        let fm = FileManager.default
        let base = (try? fm.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true))
            ?? fm.temporaryDirectory
        return base.appendingPathComponent("library.db", isDirectory: false).path
    }

    /// 导入前由文件名预填名称：去掉结尾的 `.json`（不区分大小写）。
    public nonisolated static func suggestedImportName(for url: URL) -> String {
        let file = url.lastPathComponent
        if file.lowercased().hasSuffix(".json") {
            return String(file.dropLast(5))
        }
        return file
    }

    // MARK: - Loading

    @discardableResult
    public func load() async -> Bool {
        loadError = nil
        do {
            let loaded = try await connection().initialize()
            try await apply(loaded)
            isLoaded = true
            return true
        } catch {
            fail(error, fallback: "无法打开题库，请检查设备存储空间。")
            return false
        }
    }

    // MARK: - Catalogue actions

    @discardableResult
    public func select(_ id: QID) async -> Bool {
        do {
            let selected = try await connection().select(id: id)
            study = selected
            banks = selected.banks
            return true
        } catch {
            fail(error, fallback: "无法打开这个题库。")
            return false
        }
    }

    @discardableResult
    public func openQuestion(bankId: QID, id: QID) async -> Bool {
        guard let active = study else {
            failMessage("无法打开这道题。")
            return false
        }
        let service = connection()
        do {
            let source = active.bank.id == bankId ? active : try await service.select(id: bankId)
            guard let next = source.focus(id: id) else {
                // 搜索结果可能已过期：回到数据库当前状态，避免界面继续显示已移除的题目。
                if let refreshed = try? await service.load() {
                    study = refreshed
                    banks = refreshed.banks
                } else if let catalogue = try? await service.banks() {
                    study = nil
                    banks = catalogue
                }
                emitToast("无法打开这道题。")
                return false
            }
            if source.current.id != id {
                try await service.saveProgress(next)
            }
            study = next
            banks = next.banks
            return true
        } catch {
            fail(error, fallback: "无法打开这道题。")
            return false
        }
    }

    @discardableResult
    public func createList(name: String, ids: [QID]) async -> Bool {
        let service = connection()
        do {
            _ = try await service.createList(name: name.trimmed, ids: ids)
            try await apply(try await service.load())
            return true
        } catch {
            fail(error, fallback: "未能创建题单。")
            return false
        }
    }

    @discardableResult
    public func remove(_ id: QID) async -> Bool {
        let service = connection()
        do {
            let updated = try await service.remove(id: id)
            try await apply(updated)
            return true
        } catch {
            fail(error, fallback: "未能移除题库。")
            return false
        }
    }

    @discardableResult
    public func rename(_ id: QID, name: String) async -> Bool {
        let service = connection()
        do {
            try await service.rename(id: id, name: name.trimmed)
            try await apply(try await service.load())
            return true
        } catch {
            fail(error, fallback: "重命名失败。")
            return false
        }
    }

    // MARK: - Import / export

    /// 名称按 trim 后非空使用，否则自动命名。返回是否导入成功。
    @discardableResult
    public func importBank(source: String, name: String? = nil) async -> Bool {
        do {
            let imported = try await connection().importBank(source: source, name: normalizedName(name))
            study = imported
            banks = imported.banks
            emitToast("已将 \(imported.bank.size) 道题导入「\(imported.bank.name)」")
            return true
        } catch {
            fail(error, fallback: "导入失败，请检查文件是否可读。")
            return false
        }
    }

    /// 读取文件（处理安全作用域资源）并导入；读文件失败提示 `导入失败，请检查文件是否可读。`。
    @discardableResult
    public func importBank(fileURL: URL, name: String? = nil) async -> Bool {
        let source: String
        do {
            source = try await Task.detached(priority: .userInitiated) {
                try StudyStore.readText(at: fileURL)
            }.value
        } catch {
            failMessage("导入失败，请检查文件是否可读。")
            return false
        }
        return await importBank(source: source, name: name)
    }

    /// 准备导出内容但不弹提示；用于 SwiftUI `.fileExporter`，完成后调用 `exportSucceeded()` / `exportFailed()`。
    public func exportBank(id: QID) async -> ExportPayload? {
        do {
            let text = try await connection().exportBank(id: id)
            let name = banks.first(where: { $0.id == id })?.name ?? "题库"
            return ExportPayload(name: name, text: text)
        } catch {
            fail(error, fallback: "导出失败，请检查文件写入权限。")
            return nil
        }
    }

    /// 直接写入 URL：成功提示 `题库已导出`，失败提示 `导出失败，请检查文件写入权限。`。
    @discardableResult
    public func exportBank(id: QID, to url: URL) async -> Bool {
        guard let payload = await exportBank(id: id) else { return false }
        do {
            try await Task.detached(priority: .userInitiated) {
                try StudyStore.writeText(payload.text, to: url)
            }.value
            emitToast("题库已导出")
            return true
        } catch {
            failMessage("导出失败，请检查文件写入权限。")
            return false
        }
    }

    public func exportSucceeded() {
        emitToast("题库已导出")
    }

    public func exportFailed() {
        emitToast("导出失败，请检查文件写入权限。")
    }

    // MARK: - Study actions

    @discardableResult
    public func respond(_ choice: Int) async -> Bool {
        await updateProgress { study in
            var copy = study
            copy.answer = choice
            return copy
        }
    }

    /// 切换题目并清空作答；`focus(study.position)` 即“收起讲解”。
    @discardableResult
    public func focus(_ position: Int) async -> Bool {
        guard let current = study, current.items.indices.contains(position) else {
            failMessage("未能保存学习进度。")
            return false
        }
        return await updateProgress { $0.focus(position) }
    }

    @discardableResult
    public func toggleList(_ id: QID) async -> Bool {
        guard let current = study?.current else {
            failMessage("未能保存收藏。")
            return false
        }
        let service = connection()
        do {
            let updated = try await service.toggleList(id: id, item: current)
            try await apply(updated)
            return true
        } catch {
            fail(error, fallback: "未能保存收藏。")
            return false
        }
    }

    // MARK: - Search & toast

    /// 查询按 trim 后使用；空查询返回空数组。每页最多 `searchPageSize` 条，用上一条结果的 `cursor` 取下一页。
    public func search(query: String, after cursor: Int64 = 0) async -> [SearchHit] {
        let term = query.trimmed
        guard !term.isEmpty else { return [] }
        do {
            return try await connection().search(query: term, after: cursor)
        } catch {
            return []
        }
    }

    /// 展示下一条 toast；队列为空时清空当前提示。
    public func dismissToast() {
        toast = toastQueue.isEmpty ? nil : toastQueue.removeFirst()
    }

    // MARK: - Internal

    private func connection() -> LibraryService {
        if let service { return service }
        let created = LibraryService(path: path)
        service = created
        return created
    }

    private func apply(_ updated: Study?) async throws {
        if let updated {
            study = updated
            banks = updated.banks
        } else {
            study = nil
            banks = try await connection().banks()
        }
    }

    private func updateProgress(_ change: (Study) -> Study) async -> Bool {
        guard let current = study else {
            failMessage("未能保存学习进度。")
            return false
        }
        let next = change(current)
        do {
            try await connection().saveProgress(next)
            study = next
            return true
        } catch {
            fail(error, fallback: "未能保存学习进度。")
            return false
        }
    }

    private func normalizedName(_ name: String?) -> String? {
        guard let trimmed = name?.trimmed, !trimmed.isEmpty else { return nil }
        return trimmed
    }

    private func fail(_ error: Error, fallback: String) {
        let message = (error as? QuestionFileError)?.message ?? fallback
        failMessage(message)
    }

    private func failMessage(_ message: String) {
        if isLoaded {
            emitToast(message)
        } else {
            loadError = message
        }
    }

    private func emitToast(_ text: String) {
        let message = ToastMessage(text)
        if toast == nil {
            toast = message
        } else {
            toastQueue.append(message)
        }
    }

    nonisolated private static func readText(at url: URL) throws -> String {
        #if canImport(Darwin)
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        #endif
        let data = try Data(contentsOf: url)
        return String(decoding: data, as: UTF8.self)
    }

    nonisolated private static func writeText(_ text: String, to url: URL) throws {
        #if canImport(Darwin)
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        #endif
        try text.write(to: url, atomically: true, encoding: .utf8)
    }
}

private extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}
