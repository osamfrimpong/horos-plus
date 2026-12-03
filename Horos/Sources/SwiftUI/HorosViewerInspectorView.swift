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

// MARK: - Tool Palette Model

private struct HorosInspectorTool: Identifiable {
    let id: Int
    let title: String
    let symbol: String
    let tooltip: String
}

// MARK: - Observable State & Objective-C Bridge

@Observable
@MainActor
private final class HorosViewerInspectorState {
    var hasActiveViewer: Bool = false
    var patientName: String = "No Active Viewer"
    var seriesName: String = ""
    var modality: String = ""

    var sliceIndex: Double = 0
    var sliceCount: Int = 1
    var isPlayingCine: Bool = false

    var windowLevel: Double = 40
    var windowWidth: Double = 400
    var minWL: Double = -1024
    var maxWL: Double = 3071
    var maxWW: Double = 4096

    var selectedWLWWPreset: String = "Default WL & WW"
    var wlwwPresets: [String] = []

    var selectedCLUT: String = "No CLUT"
    var clutPresets: [String] = ["No CLUT"]

    var selectedOpacity: String = "Linear Table"
    var opacityPresets: [String] = ["Linear Table"]

    var activeToolTag: Int = 0
    var zoomPercent: Double = 100
    var rotationDegrees: Double = 0
    var isSyncingFromViewer: Bool = false

    var onSetSlice: ((Int) -> Void)?
    var onToggleCine: (() -> Void)?
    var onSetWLWW: ((Float, Float) -> Void)?
    var onSelectWLWWPreset: ((String) -> Void)?
    var onSelectCLUT: ((String) -> Void)?
    var onSelectOpacity: ((String) -> Void)?
    var onSelectTool: ((Int) -> Void)?
    var onFlipHorizontal: (() -> Void)?
    var onFlipVertical: (() -> Void)?
    var onRotate90: (() -> Void)?
    var onResetSeries: (() -> Void)?
    var onOpenAnnotations: (() -> Void)?
    var onOpenROIManager: (() -> Void)?
    var onOpenAISegmentation: (() -> Void)?
    var onApplyHangingProtocol: (() -> Void)?
}

@objc(HorosViewerInspectorBridge)
@MainActor
public final class HorosViewerInspectorBridge: NSObject {
    @objc public var onSetSlice: ((Int) -> Void)?
    @objc public var onToggleCine: (() -> Void)?
    @objc public var onSetWLWW: ((Float, Float) -> Void)?
    @objc public var onSelectWLWWPreset: ((String) -> Void)?
    @objc public var onSelectCLUT: ((String) -> Void)?
    @objc public var onSelectOpacity: ((String) -> Void)?
    @objc public var onSelectTool: ((Int) -> Void)?
    @objc public var onFlipHorizontal: (() -> Void)?
    @objc public var onFlipVertical: (() -> Void)?
    @objc public var onRotate90: (() -> Void)?
    @objc public var onResetSeries: (() -> Void)?
    @objc public var onOpenAnnotations: (() -> Void)?
    @objc public var onOpenROIManager: (() -> Void)?
    @objc public var onOpenAISegmentation: (() -> Void)?
    @objc public var onApplyHangingProtocol: (() -> Void)?

    private let state = HorosViewerInspectorState()
    private let hosting: NSHostingView<HorosViewerInspectorRootView>

    @objc public var view: NSView { hosting }

    @objc public override init() {
        self.hosting = NSHostingView(rootView: HorosViewerInspectorRootView(state: state))
        super.init()

        state.onSetSlice = { [weak self] idx in self?.onSetSlice?(idx) }
        state.onToggleCine = { [weak self] in self?.onToggleCine?() }
        state.onSetWLWW = { [weak self] wl, ww in self?.onSetWLWW?(wl, ww) }
        state.onSelectWLWWPreset = { [weak self] name in self?.onSelectWLWWPreset?(name) }
        state.onSelectCLUT = { [weak self] name in self?.onSelectCLUT?(name) }
        state.onSelectOpacity = { [weak self] name in self?.onSelectOpacity?(name) }
        state.onSelectTool = { [weak self] tag in self?.onSelectTool?(tag) }
        state.onFlipHorizontal = { [weak self] in self?.onFlipHorizontal?() }
        state.onFlipVertical = { [weak self] in self?.onFlipVertical?() }
        state.onRotate90 = { [weak self] in self?.onRotate90?() }
        state.onResetSeries = { [weak self] in self?.onResetSeries?() }
        state.onOpenAnnotations = { [weak self] in self?.onOpenAnnotations?() }
        state.onOpenROIManager = { [weak self] in self?.onOpenROIManager?() }
        state.onOpenAISegmentation = { [weak self] in self?.onOpenAISegmentation?() }
        state.onApplyHangingProtocol = { [weak self] in self?.onApplyHangingProtocol?() }
    }

    @objc public func setNoActiveViewer() {
        state.isSyncingFromViewer = true
        state.hasActiveViewer = false
        state.patientName = "No Active 2D Viewer"
        state.seriesName = ""
        state.modality = ""
        state.isSyncingFromViewer = false
    }

    @objc public func update(
        patientName: String,
        seriesName: String,
        modality: String,
        sliceIndex: Int,
        sliceCount: Int,
        isPlayingCine: Bool,
        wl: Float,
        ww: Float,
        wlwwPreset: String,
        wlwwPresets: [String],
        clut: String,
        clutPresets: [String],
        opacity: String,
        opacityPresets: [String],
        activeToolTag: Int,
        zoomPercent: Double,
        rotationDegrees: Double
    ) {
        state.isSyncingFromViewer = true
        state.hasActiveViewer = true
        state.patientName = patientName
        state.seriesName = seriesName
        state.modality = modality
        state.sliceCount = max(1, sliceCount)
        state.sliceIndex = Double(max(0, min(sliceIndex, max(0, sliceCount - 1))))
        state.isPlayingCine = isPlayingCine
        state.windowLevel = Double(wl)
        state.windowWidth = max(1, Double(ww))

        let isCT = modality.uppercased().contains("CT")
        state.minWL = isCT ? -1024 : min(-1000, Double(wl) - 2000)
        state.maxWL = isCT ? 3071 : max(3000, Double(wl) + 2000)
        state.maxWW = max(4096, Double(ww) * 2)

        state.wlwwPresets = wlwwPresets
        state.selectedWLWWPreset = wlwwPreset
        state.clutPresets = clutPresets
        state.selectedCLUT = clut
        state.opacityPresets = opacityPresets
        state.selectedOpacity = opacity
        state.activeToolTag = activeToolTag
        state.zoomPercent = zoomPercent
        state.rotationDegrees = rotationDegrees
        state.isSyncingFromViewer = false
    }
}

// MARK: - SwiftUI 2D Viewer Inspector View

private struct HorosViewerInspectorRootView: View {
    @Bindable var state: HorosViewerInspectorState

    // Matches ToolMode enum values in DCMView.h / ROI.h
    private let tools: [HorosInspectorTool] = [
        HorosInspectorTool(id: 0,  title: "WL/WW",    symbol: "circle.lefthalf.filled", tooltip: "Window Level / Width (⌥ + drag)"),
        HorosInspectorTool(id: 1,  title: "Pan",      symbol: "hand.draw",              tooltip: "Pan / Move (⌘ + drag)"),
        HorosInspectorTool(id: 2,  title: "Zoom",     symbol: "magnifyingglass",        tooltip: "Zoom (⇧ + drag)"),
        HorosInspectorTool(id: 3,  title: "Rotate",   symbol: "rotate.right",           tooltip: "Rotate (⌘ + ⌥ + drag)"),
        HorosInspectorTool(id: 4,  title: "Scroll",   symbol: "arrow.up.and.down",      tooltip: "Stack / Scroll Through Slices"),
        HorosInspectorTool(id: 5,  title: "Length",   symbol: "ruler",                  tooltip: "Length Measurement"),
        HorosInspectorTool(id: 9,  title: "Oval",     symbol: "oval",                   tooltip: "Oval ROI"),
        HorosInspectorTool(id: 11, title: "Polygon",  symbol: "pentagon",               tooltip: "Closed Polygon ROI"),
        HorosInspectorTool(id: 12, title: "Angle",    symbol: "angle",                  tooltip: "Angle Measurement"),
        HorosInspectorTool(id: 14, title: "Arrow",    symbol: "arrow.up.right",         tooltip: "Arrow Annotation"),
        HorosInspectorTool(id: 20, title: "Brush",    symbol: "paintbrush.pointed",     tooltip: "Brush ROI"),
        HorosInspectorTool(id: 13, title: "Text",     symbol: "textformat",             tooltip: "Text Annotation")
    ]

    private let quickCTPresets: [(title: String, wl: Float, ww: Float)] = [
        ("Soft Tissue", 40, 400),
        ("Lung", -600, 1500),
        ("Bone", 400, 1800),
        ("Brain", 40, 80)
    ]

    var body: some View {
        VStack(spacing: 0) {
            if !state.hasActiveViewer {
                ContentUnavailableView(
                    "No Active 2D Viewer",
                    systemImage: "sidebar.right",
                    description: Text("Open a DICOM series in a 2D viewer to control Window/Level, CLUT, stack playback, and tools.")
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                studyHeader
                Divider()
                Form {
                    stackSection
                    wlwwSection
                    displaySection
                    toolsSection
                    workstationSection
                }
                .formStyle(.grouped)
            }
        }
        .frame(minWidth: 300, minHeight: 460)
        .horosThemed()
    }

    private var studyHeader: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(state.patientName)
                        .font(.headline)
                        .lineLimit(1)
                    if !state.modality.isEmpty {
                        HorosBadge(state.modality, tint: horosModalityTint(state.modality))
                    }
                }
                if !state.seriesName.isEmpty {
                    Text(state.seriesName)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            Spacer()
            HorosBadge("\(Int(state.sliceIndex) + 1) / \(state.sliceCount)", tint: .secondary)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(.bar)
    }

    private var stackSection: some View {
        Section("Stack & Cine") {
            VStack(spacing: 8) {
                HStack(spacing: 8) {
                    Button {
                        let prev = max(0, Int(state.sliceIndex) - 1)
                        state.sliceIndex = Double(prev)
                        state.onSetSlice?(prev)
                    } label: {
                        Image(systemName: "chevron.left")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .disabled(state.sliceCount <= 1)
                    .help("Previous Slice")

                    Slider(
                        value: $state.sliceIndex,
                        in: 0...Double(max(1, state.sliceCount - 1)),
                        step: 1
                    )
                    .disabled(state.sliceCount <= 1)
                    .onChange(of: state.sliceIndex) { _, newValue in
                        if !state.isSyncingFromViewer {
                            state.onSetSlice?(Int(newValue.rounded()))
                        }
                    }

                    Button {
                        let next = min(state.sliceCount - 1, Int(state.sliceIndex) + 1)
                        state.sliceIndex = Double(next)
                        state.onSetSlice?(next)
                    } label: {
                        Image(systemName: "chevron.right")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .disabled(state.sliceCount <= 1)
                    .help("Next Slice")
                }

                HStack {
                    Button {
                        state.onToggleCine?()
                    } label: {
                        Label(
                            state.isPlayingCine ? "Pause Cine" : "Play Cine",
                            systemImage: state.isPlayingCine ? "pause.fill" : "play.fill"
                        )
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .disabled(state.sliceCount <= 1)

                    Spacer()

                    Text("Zoom \(Int(state.zoomPercent.rounded()))%  ·  \(Int(state.rotationDegrees.rounded()))°")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private var wlwwSection: some View {
        Section("Window / Level") {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Level (WL)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text("\(Int(state.windowLevel.rounded()))")
                        .font(.caption.monospacedDigit().weight(.medium))
                }
                Slider(value: $state.windowLevel, in: state.minWL...state.maxWL)
                    .onChange(of: state.windowLevel) { _, newWL in
                        if !state.isSyncingFromViewer {
                            state.onSetWLWW?(Float(newWL), Float(state.windowWidth))
                        }
                    }

                HStack {
                    Text("Width (WW)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text("\(Int(state.windowWidth.rounded()))")
                        .font(.caption.monospacedDigit().weight(.medium))
                }
                Slider(value: $state.windowWidth, in: 1...state.maxWW)
                    .onChange(of: state.windowWidth) { _, newWW in
                        if !state.isSyncingFromViewer {
                            state.onSetWLWW?(Float(state.windowLevel), Float(newWW))
                        }
                    }

                HStack(spacing: 5) {
                    ForEach(quickCTPresets, id: \.title) { preset in
                        Button(preset.title) {
                            state.windowLevel = Double(preset.wl)
                            state.windowWidth = Double(preset.ww)
                            state.onSetWLWW?(preset.wl, preset.ww)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.mini)
                    }
                }

                if !state.wlwwPresets.isEmpty {
                    Picker("Preset", selection: $state.selectedWLWWPreset) {
                        ForEach(state.wlwwPresets, id: \.self) { name in
                            Text(name).tag(name)
                        }
                    }
                    .onChange(of: state.selectedWLWWPreset) { _, newValue in
                        if !state.isSyncingFromViewer {
                            state.onSelectWLWWPreset?(newValue)
                        }
                    }
                }
            }
        }
    }

    private var displaySection: some View {
        Section("LUT & Orientation") {
            Picker("CLUT", selection: $state.selectedCLUT) {
                ForEach(state.clutPresets, id: \.self) { name in
                    Text(name).tag(name)
                }
            }
            .onChange(of: state.selectedCLUT) { _, newValue in
                if !state.isSyncingFromViewer {
                    state.onSelectCLUT?(newValue)
                }
            }

            Picker("Opacity", selection: $state.selectedOpacity) {
                ForEach(state.opacityPresets, id: \.self) { name in
                    Text(name).tag(name)
                }
            }
            .onChange(of: state.selectedOpacity) { _, newValue in
                if !state.isSyncingFromViewer {
                    state.onSelectOpacity?(newValue)
                }
            }

            HStack(spacing: 6) {
                Button {
                    state.onFlipHorizontal?()
                } label: {
                    Label("Flip H", systemImage: "arrow.left.and.right.righttriangle.left.righttriangle.right")
                }
                .help("Flip image horizontally")
                Button {
                    state.onFlipVertical?()
                } label: {
                    Label("Flip V", systemImage: "arrow.up.and.down.righttriangle.up.righttriangle.down")
                }
                .help("Flip image vertically")
                Button {
                    state.onRotate90?()
                } label: {
                    Label("90°", systemImage: "rotate.right")
                }
                .help("Rotate image 90° clockwise")
                Spacer()
                Button("Reset") {
                    state.onResetSeries?()
                }
                .help("Reset image to original view")
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
        }
    }

    private var toolsSection: some View {
        Section("Mouse Tools") {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 64), spacing: 6)], spacing: 6) {
                ForEach(tools) { tool in
                    let isSelected = (state.activeToolTag == tool.id)
                    Button {
                        state.activeToolTag = tool.id
                        state.onSelectTool?(tool.id)
                    } label: {
                        VStack(spacing: 3) {
                            Image(systemName: tool.symbol)
                                .font(.system(size: 13, weight: isSelected ? .semibold : .regular))
                            Text(tool.title)
                                .font(.caption2)
                                .lineLimit(1)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .background(
                            isSelected ? Color.accentColor.opacity(0.16) : Color.primary.opacity(0.04),
                            in: RoundedRectangle(cornerRadius: 7, style: .continuous)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .strokeBorder(isSelected ? Color.accentColor.opacity(0.45) : Color.clear, lineWidth: 1)
                        )
                        .foregroundStyle(isSelected ? Color.accentColor : Color.primary)
                    }
                    .buttonStyle(.plain)
                    .help(tool.tooltip)
                }
            }
        }
    }

    private var workstationSection: some View {
        Section("Clinical Tools") {
            HStack(spacing: 8) {
                Button {
                    state.onOpenAnnotations?()
                } label: {
                    Label("Annotations", systemImage: "list.bullet.rectangle")
                        .frame(maxWidth: .infinity)
                }
                Button {
                    state.onOpenROIManager?()
                } label: {
                    Label("ROI Manager", systemImage: "ruler")
                        .frame(maxWidth: .infinity)
                }
            }
            .buttonStyle(.bordered)
            .controlSize(.small)

            HStack(spacing: 8) {
                Button {
                    state.onOpenAISegmentation?()
                } label: {
                    Label("AI Segment", systemImage: "wand.and.stars")
                        .frame(maxWidth: .infinity)
                }
                Button {
                    state.onApplyHangingProtocol?()
                } label: {
                    Label("Hanging", systemImage: "rectangle.3.group")
                        .frame(maxWidth: .infinity)
                }
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
        }
    }
}
