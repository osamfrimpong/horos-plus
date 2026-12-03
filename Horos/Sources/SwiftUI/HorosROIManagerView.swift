/*=========================================================================
 This file is part of the Horos Project (www.horosproject.org)

 Horos is free software: you can redistribute it and/or modify
 it under the terms of the GNU Lesser General Public License as published by
 the Free Software Foundation, version 3 of the License.

 Horos is distributed in the hope that it will be useful, but
 WITHOUT ANY WARRANTY EXPRESS OR IMPLIED, INCLUDING ANY WARRANTY OF
 MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE OR USE. See the
 GNU Lesser General Public License for more details.

 You should have received a copy of the GNU Lesser General Public License
 along with Horos. If not, see http://www.gnu.org/licenses/lgpl.html
 ============================================================================*/

import AppKit
import Observation
import SwiftUI

// MARK: - Objective-C DTO & Bridge

@objc(HorosROIManagerRowDTO)
public final class HorosROIManagerRowDTO: NSObject, Identifiable {
    @objc public let rowIndex: Int
    @objc public let displayIndex: Int
    @objc public let name: String
    @objc public let areaText: String
    @objc public let volumeText: String

    public var id: Int { rowIndex }

    @objc public init(
        rowIndex: Int,
        displayIndex: Int,
        name: String,
        areaText: String,
        volumeText: String
    ) {
        self.rowIndex = rowIndex
        self.displayIndex = displayIndex
        self.name = name
        self.areaText = areaText
        self.volumeText = volumeText
        super.init()
    }
}

@Observable
@MainActor
private final class HorosROIManagerState {
    var sliceTitle: String = "Current Slice ROIs"
    var rows: [HorosROIManagerRowDTO] = []
    var selection: Set<Int> = []
    var searchText: String = ""

    var renamingRow: HorosROIManagerRowDTO?
    var renameDraft: String = ""

    var onRenameRow: ((Int, String) -> Void)?
    var onDeleteRows: (([Int]) -> Void)?

    var filteredRows: [HorosROIManagerRowDTO] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return rows }
        return rows.filter {
            $0.name.localizedCaseInsensitiveContains(q) ||
            $0.areaText.localizedCaseInsensitiveContains(q) ||
            $0.volumeText.localizedCaseInsensitiveContains(q)
        }
    }
}

@objc(HorosROIManagerBridge)
@MainActor
public final class HorosROIManagerBridge: NSObject {
    @objc public var onRenameRow: ((Int, String) -> Void)?
    @objc public var onDeleteRows: (([NSNumber]) -> Void)?

    private let state = HorosROIManagerState()
    private let hosting: NSHostingView<HorosROIManagerRootView>

    @objc public var view: NSView { hosting }

    @objc public var selectedRowIndices: [NSNumber] {
        state.selection.sorted().map { NSNumber(value: $0) }
    }

    @objc public override init() {
        self.hosting = NSHostingView(rootView: HorosROIManagerRootView(state: state))
        super.init()

        state.onRenameRow = { [weak self] idx, newName in
            self?.onRenameRow?(idx, newName)
        }
        state.onDeleteRows = { [weak self] indices in
            self?.onDeleteRows?(indices.map { NSNumber(value: $0) })
        }
    }

    @objc public func update(sliceTitle: String, rows: [HorosROIManagerRowDTO]) {
        state.sliceTitle = sliceTitle
        state.rows = rows
        let validIDs = Set(rows.map(\.rowIndex))
        state.selection = state.selection.intersection(validIDs)
    }
}

// MARK: - SwiftUI ROI Manager View

private struct HorosROIManagerRootView: View {
    @Bindable var state: HorosROIManagerState

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider()
            contentArea
            Divider()
            footerBar
        }
        .frame(minWidth: 380, minHeight: 280)
        .sheet(item: $state.renamingRow) { row in
            renameSheet(for: row)
        }
        .horosThemed()
    }

    private var headerBar: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "ruler.fill")
                    .foregroundStyle(.secondary)
                Text(state.sliceTitle)
                    .font(.headline)
                    .lineLimit(1)
                Spacer()
                HorosBadge("\(state.rows.count) \(state.rows.count == 1 ? "ROI" : "ROIs")")
            }

            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                TextField("Filter ROIs…", text: $state.searchText)
                    .textFieldStyle(.plain)
                    .font(.subheadline)
                if !state.searchText.isEmpty {
                    Button {
                        state.searchText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .help("Clear Search")
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(.quaternary.opacity(0.6), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(.bar)
    }

    @ViewBuilder
    private var contentArea: some View {
        if state.filteredRows.isEmpty {
            ContentUnavailableView(
                state.rows.isEmpty ? "No ROIs on This Slice" : "No Matching ROIs",
                systemImage: state.rows.isEmpty ? "square.dashed" : "magnifyingglass",
                description: Text(state.rows.isEmpty
                    ? "Create a measurement or ROI in the 2D viewer to manage it here."
                    : "Try a different filter query.")
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            Table(state.filteredRows, selection: $state.selection) {
                TableColumn("#") { row in
                    Text("\(row.displayIndex)")
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                .width(min: 30, ideal: 38, max: 52)

                TableColumn("Name") { row in
                    Text(row.name.isEmpty ? "Unnamed ROI" : row.name)
                        .font(.subheadline.weight(.medium))
                        .lineLimit(1)
                }
                .width(min: 110, ideal: 160)

                TableColumn("Area (cm²)") { row in
                    Text(row.areaText)
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                .width(min: 80, ideal: 95)

                TableColumn("Volume (cm³)") { row in
                    Text(row.volumeText)
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                .width(min: 85, ideal: 100)
            }
            .tableStyle(.inset(alternatesRowBackgrounds: true))
            .onDeleteCommand {
                deleteSelected()
            }
        }
    }

    private var footerBar: some View {
        HStack(spacing: 8) {
            Button {
                if let firstID = state.selection.sorted().first,
                   let row = state.rows.first(where: { $0.rowIndex == firstID }) {
                    state.renameDraft = row.name
                    state.renamingRow = row
                }
            } label: {
                Label("Rename…", systemImage: "pencil")
            }
            .disabled(state.selection.count != 1)

            Spacer()

            Button(role: .destructive) {
                deleteSelected()
            } label: {
                Label("Delete Series ROI", systemImage: "trash")
            }
            .disabled(state.selection.isEmpty)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(.bar)
    }

    private func renameSheet(for row: HorosROIManagerRowDTO) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Rename ROI Across Series")
                .font(.headline)

            TextField("ROI Name", text: $state.renameDraft)
                .textFieldStyle(.roundedBorder)
                .onSubmit {
                    commitRename(for: row)
                }

            HStack {
                Spacer()
                Button("Cancel", role: .cancel) {
                    state.renamingRow = nil
                }
                Button("Rename") {
                    commitRename(for: row)
                }
                .buttonStyle(.borderedProminent)
                .disabled(state.renameDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(18)
        .frame(width: 320)
    }

    private func commitRename(for row: HorosROIManagerRowDTO) {
        let trimmed = state.renameDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        state.onRenameRow?(row.rowIndex, trimmed)
        state.renamingRow = nil
    }

    private func deleteSelected() {
        let indices = state.selection.sorted()
        guard !indices.isEmpty else { return }
        state.onDeleteRows?(indices)
    }
}
