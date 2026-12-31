import SwiftUI

enum ModelCuratedSection: String, CaseIterable, Identifiable {
    case all, likelyFit, coding, reasoning, lightweight, largerModels

    var id: String { rawValue }

    var title: LocalizedStringKey {
        switch self {
        case .all: "All Models"
        case .likelyFit: "Likely fits"
        case .coding: "Best for Coding"
        case .reasoning: "Reasoning"
        case .lightweight: "Lightweight"
        case .largerModels: "Larger Models"
        }
    }
}

enum ModelCatalogSortOrder: String, CaseIterable, Identifiable {
    case downloads, likes, recent, smallest, largestContext

    var id: String { rawValue }

    var title: LocalizedStringKey {
        switch self {
        case .downloads: "Most downloads"
        case .likes: "Most likes"
        case .recent: "Recently updated"
        case .smallest: "Smallest download"
        case .largestContext: "Largest context"
        }
    }
}

/// Client-side filtering and ordering of catalog results.
struct ModelCatalogFilters: Equatable {
    var section: ModelCuratedSection = .all
    var quantization: ModelCenterCatalogPolicy.ModelQuantizationCategory = .all
    var sort: ModelCatalogSortOrder = .downloads
    var onlyFitsMemory = false
    /// Zero means any size.
    var maxSizeGB: Double = 0

    var isFiltering: Bool {
        section != .all || quantization != .all || onlyFitsMemory || maxSizeGB > 0
    }

    /// The quick filters under the search field: choosing the current collection clears it.
    mutating func toggle(_ section: ModelCuratedSection) {
        self.section = self.section == section ? .all : section
    }

    /// Recommendations and families show only while nothing narrows the catalog.
    func showsOverview(searchText: String, organization: String, kind: LocalModelKind) -> Bool {
        searchText.isEmpty && organization.isEmpty && kind == .text && !isFiltering
    }

    func apply(to models: [ModelCatalogEntry], physicalMemoryBytes: UInt64) -> [ModelCatalogEntry] {
        models
            .filter { matches($0, physicalMemoryBytes: physicalMemoryBytes) }
            .sorted(by: areInOrder)
    }

    private func matches(_ model: ModelCatalogEntry, physicalMemoryBytes: UInt64) -> Bool {
        let fit = ModelCenterCatalogPolicy.memoryFit(
            weightBytes: model.estimatedWeightBytes,
            kvCacheBytesPerToken: model.estimatedKVCacheBytesPerToken,
            physicalMemoryBytes: physicalMemoryBytes
        )
        let size = downloadSize(model)
        let fitsMemory = fit == .likelyFits || fit == .tight

        guard quantization.matches(label: model.quantizationLabel) else { return false }
        if onlyFitsMemory && !fitsMemory { return false }
        if maxSizeGB > 0 {
            guard let size, size <= Int64(maxSizeGB * 1_000_000_000) else { return false }
        }

        switch section {
        case .all:
            return true
        case .likelyFit:
            return fit == .likelyFits
        case .coding:
            return ModelCenterCatalogPolicy.isCodingModel(repositoryID: model.id, tags: model.tags)
        case .reasoning:
            return ModelCenterCatalogPolicy.isReasoningModel(repositoryID: model.id, tags: model.tags)
        case .lightweight:
            return ModelCenterCatalogPolicy.isLightweightModel(
                parameterCount: model.parameterCount,
                weightBytes: model.estimatedWeightBytes ?? model.estimatedSizeBytes
            )
        case .largerModels:
            return (size ?? 0) >= 7_500_000_000 && fitsMemory
        }
    }

    private func areInOrder(_ lhs: ModelCatalogEntry, _ rhs: ModelCatalogEntry) -> Bool {
        switch sort {
        case .downloads:
            (lhs.downloads ?? 0) > (rhs.downloads ?? 0)
        case .likes:
            (lhs.likes ?? 0) > (rhs.likes ?? 0)
        case .recent:
            (lhs.lastModified ?? .distantPast) > (rhs.lastModified ?? .distantPast)
        case .smallest:
            // Unknown sizes sort last.
            (downloadSize(lhs) ?? .max) < (downloadSize(rhs) ?? .max)
        case .largestContext:
            (ModelCenterCatalogPolicy.estimatedContextTokens(for: lhs) ?? 0)
                > (ModelCenterCatalogPolicy.estimatedContextTokens(for: rhs) ?? 0)
        }
    }

    private func downloadSize(_ model: ModelCatalogEntry) -> Int64? {
        ModelCenterCatalogPolicy.downloadSortSize(
            estimatedSizeBytes: model.estimatedSizeBytes,
            estimatedWeightBytes: model.estimatedWeightBytes
        )
    }
}
