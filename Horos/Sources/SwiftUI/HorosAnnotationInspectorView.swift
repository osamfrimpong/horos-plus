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

@objc(HorosAnnotationItemDTO)
public final class HorosAnnotationItemDTO: NSObject, Identifiable {
    @objc public let rowIndex: Int
    @objc public let sliceNumber: Int
    @objc public let name: String
    @objc public let typeLabel: String
    @objc public let measurement: String
    @objc public let isHidden: Bool

    public var id: Int { rowIndex }

    @objc public init(
        rowIndex: Int,
        sliceNumber: Int,
        name: String,
        typeLabel: String,
        measurement: String,
        isHidden: Bool
    ) {
        self.rowIndex = rowIndex
        self.sliceNumber = sliceNumber
        self.name = name
        self.typeLabel = typeLabel
        self.measurement = measurement
        self.isHidden = isHidden
        super.init()
    }
}

@Observable
@MainActor
private final class HorosAnnotationInspectorState {
    var studyTitle: String = "No active 2D viewer"
    var hasActiveViewer: Bool = false
    var items: [HorosAnnotationItemDTO] = []
    var selectedRowID: Int?
    var searchText: String = ""

    var onSelectRow: ((Int) -> Void)?
    var onToggleVisibility: ((Int) -> Void)?
    var onDeleteRow: ((Int) -> Void)?
    var onExportJSON: (() -> Void)?

    var filteredItems: [HorosAnnotationItemDTO] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return items }
        return items.filter {
            $0.name.localizedCaseInsensitiveContains(q) ||
            $0.typeLabel.localizedCaseInsensitiveContains(q) ||
            $0.measurement.localizedCaseInsensitiveContains(q) ||
            String($0.sliceNumber).contains(q)
        }
    }

    var selectedItem: HorosAnnotationItemDTO? {
        guard let id = selectedRowID else { return nil }
        return items.first { $0.rowIndex == id }
    }
}

@objc(HorosAnnotationInspectorBridge)
@MainActor
public final class HorosAnnotationInspectorBridge: NSObject {
    @objc public var onSelectRow: ((Int) -> Void)?
    @objc public var onToggleVisibility: ((Int) -> Void)?
    @objc public var onDeleteRow: ((Int) -> Void)?
    @objc public var onExportJSON: (() -> Void)?

    private let state = HorosAnnotationInspectorState()
    private let hosting: NSHostingView<HorosAnnotationInspectorView>

    @objc public var view: NSView { hosting }

    @objc public var selectedRowIndex: Int {
        state.selectedRowID ?? -1
    }

    @objc public override init() {
        self.hosting = NSHostingView(rootView: HorosAnnotationInspectorView(state: state))
        super.init()

        state.onSelectRow = { [weak self] row in
            self?.onSelectRow?(row)
        }
        state.onToggleVisibility = { [weak self] row in
            self?.onToggleVisibility?(row)
        }
        state.onDeleteRow = { [weak self] row in
            self?.onDeleteRow?(row)
        }
        state.onExportJSON = { [weak self] in
            self?.onExportJSON?()
        }
    }

    @objc public func update(
        studyTitle: String,
        hasActiveViewer: Bool,
        items: [HorosAnnotationItemDTO]
    ) {
        state.studyTitle = studyTitle
        state.hasActiveViewer = hasActiveViewer
        state.items = items
        if let sel = state.selectedRowID, !items.contains(where: { $0.rowIndex == sel }) {
            state.selectedRowID = nil
        }
    }
}

// MARK: - SwiftUI Inspector View

private struct HorosAnnotationInspectorView: View {
    @Bindable var state: HorosAnnotationInspectorState

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider()
            contentArea
            Divider()
            footerBar
        }
        .frame(minWidth: 340, minHeight: 320)
        .horosThemed()
    }

    private var headerBar: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "ruler")
                    .foregroundStyle(.secondary)
                Text(state.studyTitle)
                    .font(.headline)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer()
                HorosBadge("\(state.items.count) \(state.items.count == 1 ? "item" : "items")")
            }

            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                TextField("Filter annotations…", text: $state.searchText)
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
        if !state.hasActiveViewer {
            ContentUnavailableView(
                "No Active 2D Viewer",
                systemImage: "photo.on.rectangle.angled",
                description: Text("Open a DICOM series in a 2D viewer to inspect its ROIs and measurements.")
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if state.filteredItems.isEmpty {
            ContentUnavailableView(
                state.items.isEmpty ? "No Annotations" : "No Matching Annotations",
                systemImage: state.items.isEmpty ? "pencil.and.ruler" : "magnifyingglass",
                description: Text(state.items.isEmpty
                    ? "Draw a length, ROI, angle, or curve in the active viewer."
                    : "Try clearing the filter text.")
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            Table(state.filteredItems, selection: $state.selectedRowID) {
                TableColumn("#") { item in
                    Text("\(item.sliceNumber)")
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                .width(min: 30, ideal: 38, max: 50)

                TableColumn("Annotation") { item in
                    HStack(spacing: 6) {
                        Button {
                            state.onToggleVisibility?(item.rowIndex)
                        } label: {
                            Image(systemName: item.isHidden ? "eye.slash" : "eye")
                                .font(.caption)
                                .foregroundStyle(item.isHidden ? Color.secondary : Color.accentColor)
                        }
                        .buttonStyle(.plain)
                        .help(item.isHidden ? "Show Annotation" : "Hide Annotation")

                        VStack(alignment: .leading, spacing: 1) {
                            Text(item.name.isEmpty ? item.typeLabel : item.name)
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(item.isHidden ? .secondary : .primary)
                                .lineLimit(1)
                            if !item.name.isEmpty && item.name != item.typeLabel {
                                Text(item.typeLabel)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                .width(min: 110, ideal: 150)

                TableColumn("Measurement") { item in
                    Text(item.measurement.isEmpty ? item.typeLabel : item.measurement)
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(item.isHidden ? .secondary : .primary)
                        .lineLimit(1)
                }
                .width(min: 110, ideal: 165)
            }
            .tableStyle(.inset(alternatesRowBackgrounds: true))
            .onChange(of: state.selectedRowID) { _, newValue in
                if let row = newValue {
                    state.onSelectRow?(row)
                }
            }
        }
    }

    private var footerBar: some View {
        HStack(spacing: 8) {
            Button {
                if let row = state.selectedRowID {
                    state.onToggleVisibility?(row)
                }
            } label: {
                Label(
                    state.selectedItem?.isHidden == true ? "Show" : "Hide",
                    systemImage: state.selectedItem?.isHidden == true ? "eye" : "eye.slash"
                )
            }
            .disabled(state.selectedItem == nil)

            Button(role: .destructive) {
                if let row = state.selectedRowID {
                    state.onDeleteRow?(row)
                }
            } label: {
                Label("Delete", systemImage: "trash")
            }
            .disabled(state.selectedItem == nil)

            Spacer()

            Button {
                state.onExportJSON?()
            } label: {
                Label("Export JSON…", systemImage: "square.and.arrow.up")
            }
            .buttonStyle(.borderedProminent)
            .disabled(state.items.isEmpty)
        }
        .controlSize(.regular)
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(.bar)
    }
}
