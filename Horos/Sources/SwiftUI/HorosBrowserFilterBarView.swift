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

// MARK: - Browser Filter Bar State & Bridge

private struct HorosTimeIntervalOption: Identifiable, Hashable {
    let id: Int
    let title: String
}

@Observable
@MainActor
private final class HorosBrowserFilterBarState {
    var searchText: String = ""
    var selectedModality: String = "All"
    var selectedTimeInterval: Int = 0
    var statusSummary: String = ""
    var isSyncing: Bool = false

    let modalities: [String] = ["All", "CT", "MR", "DX", "CR", "US", "PT", "MG"]
    let timeIntervals: [HorosTimeIntervalOption] = [
        HorosTimeIntervalOption(id: 0, title: "All Dates"),
        HorosTimeIntervalOption(id: 4, title: "Today"),
        HorosTimeIntervalOption(id: 7, title: "Last 24h"),
        HorosTimeIntervalOption(id: 8, title: "Last 48h"),
        HorosTimeIntervalOption(id: 5, title: "Last 7 Days"),
        HorosTimeIntervalOption(id: 6, title: "Last 30 Days")
    ]

    var onSearchChanged: ((String) -> Void)?
    var onModalityChanged: ((String) -> Void)?
    var onTimeIntervalChanged: ((Int) -> Void)?
    var onQuickOpen: (() -> Void)?
    var onOpenDicomWeb: (() -> Void)?
    var onOpenSettings: (() -> Void)?

    var hasActiveFilters: Bool {
        !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
        selectedModality != "All" ||
        selectedTimeInterval != 0
    }
}

@objc(HorosBrowserFilterBarBridge)
@MainActor
public final class HorosBrowserFilterBarBridge: NSObject {
    @objc public var onSearchChanged: ((String) -> Void)?
    @objc public var onModalityChanged: ((String) -> Void)?
    @objc public var onTimeIntervalChanged: ((Int) -> Void)?
    @objc public var onQuickOpen: (() -> Void)?
    @objc public var onOpenDicomWeb: (() -> Void)?
    @objc public var onOpenSettings: (() -> Void)?

    private let state = HorosBrowserFilterBarState()
    private let hosting: NSHostingView<HorosBrowserFilterBarView>

    @objc public var view: NSView { hosting }

    @objc public override init() {
        self.hosting = NSHostingView(rootView: HorosBrowserFilterBarView(state: state))
        super.init()

        state.onSearchChanged = { [weak self] text in self?.onSearchChanged?(text) }
        state.onModalityChanged = { [weak self] mod in self?.onModalityChanged?(mod) }
        state.onTimeIntervalChanged = { [weak self] tag in self?.onTimeIntervalChanged?(tag) }
        state.onQuickOpen = { [weak self] in self?.onQuickOpen?() }
        state.onOpenDicomWeb = { [weak self] in self?.onOpenDicomWeb?() }
        state.onOpenSettings = { [weak self] in self?.onOpenSettings?() }
    }

    @objc public func sync(
        searchText: String,
        modality: String,
        timeIntervalType: Int,
        statusSummary: String
    ) {
        state.isSyncing = true
        if state.searchText != searchText {
            state.searchText = searchText
        }
        state.selectedModality = modality.isEmpty ? "All" : modality
        state.selectedTimeInterval = timeIntervalType
        state.statusSummary = statusSummary
        state.isSyncing = false
    }
}

// MARK: - SwiftUI Browser Quick-Filter Strip

private struct HorosBrowserFilterBarView: View {
    @Bindable var state: HorosBrowserFilterBarState

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                // Live search capsule
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    TextField("Search patients, IDs, studies…", text: $state.searchText)
                        .textFieldStyle(.plain)
                        .font(.subheadline)
                        .onChange(of: state.searchText) { _, newValue in
                            if !state.isSyncing {
                                state.onSearchChanged?(newValue)
                            }
                        }
                    if !state.searchText.isEmpty {
                        Button {
                            state.searchText = ""
                            state.onSearchChanged?("")
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                        .help("Clear Search")
                    }
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(.quaternary.opacity(0.65), in: Capsule())
                .frame(minWidth: 180, maxWidth: 250)

                // Modality filter pills
                HStack(spacing: 4) {
                    ForEach(state.modalities, id: \.self) { mod in
                        let selected = (state.selectedModality.caseInsensitiveCompare(mod) == .orderedSame)
                        let tint: Color = (mod == "All") ? .accentColor : horosModalityTint(mod)
                        Button {
                            state.selectedModality = mod
                            state.onModalityChanged?(mod)
                        } label: {
                            Text(mod)
                                .font(.caption.weight(selected ? .semibold : .regular))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3.5)
                                .background(
                                    selected ? tint.opacity(0.18) : Color.primary.opacity(0.05),
                                    in: Capsule()
                                )
                                .overlay(
                                    Capsule()
                                        .strokeBorder(selected ? tint.opacity(0.45) : .clear, lineWidth: 1)
                                )
                                .foregroundStyle(selected ? tint : .secondary)
                        }
                        .buttonStyle(.plain)
                        .help(mod == "All" ? "Show all modalities" : "Filter by \(mod) studies")
                    }
                }

                // Date range picker
                Picker("Date", selection: $state.selectedTimeInterval) {
                    ForEach(state.timeIntervals) { opt in
                        Text(opt.title).tag(opt.id)
                    }
                }
                .labelsHidden()
                .controlSize(.small)
                .frame(width: 112)
                .onChange(of: state.selectedTimeInterval) { _, newVal in
                    if !state.isSyncing {
                        state.onTimeIntervalChanged?(newVal)
                    }
                }

                if state.hasActiveFilters {
                    Button {
                        state.searchText = ""
                        state.selectedModality = "All"
                        state.selectedTimeInterval = 0
                        state.onSearchChanged?("")
                        state.onModalityChanged?("All")
                        state.onTimeIntervalChanged?(0)
                    } label: {
                        Text("Clear")
                            .font(.caption)
                    }
                    .buttonStyle(.borderless)
                    .foregroundStyle(.secondary)
                }

                Spacer(minLength: 8)

                // Quick workstation actions
                HStack(spacing: 6) {
                    Button {
                        state.onQuickOpen?()
                    } label: {
                        Label("Quick View", systemImage: "eye")
                    }
                    .help("View DICOM files without importing (⌥⌘O)")

                    Button {
                        state.onOpenDicomWeb?()
                    } label: {
                        Label("DICOMweb", systemImage: "network")
                    }
                    .help("Open DICOMweb QIDO-RS / WADO-RS / STOW-RS Browser")

                    Button {
                        state.onOpenSettings?()
                    } label: {
                        Image(systemName: "gearshape")
                    }
                    .help("Horos Settings")
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            Divider()
                .opacity(0.6)
        }
        .frame(height: 38)
        .background(.bar)
        .horosThemed()
    }
}
