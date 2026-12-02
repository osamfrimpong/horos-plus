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

// MARK: - Objective-C Bridge

@Observable
@MainActor
private final class HorosAISegmentationState {
    var apiURL: String = "http://127.0.0.1:8001"
    var apiKey: String = ""
    var selectedOrgan: String = "Liver"
    var isRunning: Bool = false
    var progress: Double = 0
    var statusMessage: String = "Ready. Requires a CT series in an open 2D viewer and DICOMweb/Orthanc."

    var minHU: String = "30"
    var maxHU: String = "150"

    let organs = ["Liver", "Spleen"]

    var onCheckHealth: ((String, String) -> Void)?
    var onRunAI: ((String, String, String) -> Void)?
    var onCancelJob: (() -> Void)?
    var onApplyThreshold: ((Float, Float) -> Void)?
    var onLoadLocalDICOMSEG: (() -> Void)?
}

@objc(HorosAISegmentationBridge)
@MainActor
public final class HorosAISegmentationBridge: NSObject {
    @objc public var onCheckHealth: ((String, String) -> Void)?
    @objc public var onRunAI: ((String, String, String) -> Void)?
    @objc public var onCancelJob: (() -> Void)?
    @objc public var onApplyThreshold: ((Float, Float) -> Void)?
    @objc public var onLoadLocalDICOMSEG: (() -> Void)?

    private let state = HorosAISegmentationState()
    private let hosting: NSHostingView<HorosAISegmentationView>

    @objc public var view: NSView { hosting }

    @objc public var apiURL: String { state.apiURL }
    @objc public var apiKey: String { state.apiKey }

    @objc public init(apiURL: String, apiKey: String) {
        self.hosting = NSHostingView(rootView: HorosAISegmentationView(state: state))
        super.init()

        state.apiURL = apiURL
        state.apiKey = apiKey

        state.onCheckHealth = { [weak self] url, key in
            self?.onCheckHealth?(url, key)
        }
        state.onRunAI = { [weak self] url, key, organ in
            self?.onRunAI?(url, key, organ)
        }
        state.onCancelJob = { [weak self] in
            self?.onCancelJob?()
        }
        state.onApplyThreshold = { [weak self] minV, maxV in
            self?.onApplyThreshold?(minV, maxV)
        }
        state.onLoadLocalDICOMSEG = { [weak self] in
            self?.onLoadLocalDICOMSEG?()
        }
    }

    @objc public func setStatus(_ text: String) {
        state.statusMessage = text
    }

    @objc public func setRunning(_ running: Bool, progress: Double) {
        state.isRunning = running
        state.progress = max(0, min(100, progress))
    }

    @objc public func setProgress(_ progress: Double) {
        state.progress = max(0, min(100, progress))
    }
}

// MARK: - SwiftUI AI & Threshold Segmentation View

private struct HorosHUPreset: Identifiable {
    let id: String
    let title: String
    let minHU: String
    let maxHU: String
}

private struct HorosAISegmentationView: View {
    @Bindable var state: HorosAISegmentationState

    private let presets: [HorosHUPreset] = [
        HorosHUPreset(id: "soft", title: "Soft Tissue", minHU: "30", maxHU: "150"),
        HorosHUPreset(id: "liver", title: "Liver", minHU: "40", maxHU: "120"),
        HorosHUPreset(id: "bone", title: "Bone", minHU: "300", maxHU: "2000"),
        HorosHUPreset(id: "lung", title: "Lung", minHU: "-950", maxHU: "-400")
    ]

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section("MONAI / DICOM-SEG Sidecar") {
                    LabeledContent("API URL") {
                        HStack(spacing: 6) {
                            TextField("http://127.0.0.1:8001", text: $state.apiURL)
                                .textFieldStyle(.roundedBorder)
                            Button("Check") {
                                state.onCheckHealth?(state.apiURL, state.apiKey)
                            }
                        }
                    }

                    LabeledContent("API Key") {
                        SecureField("Optional X-API-Key", text: $state.apiKey)
                            .textFieldStyle(.roundedBorder)
                    }

                    Picker("Target Organ", selection: $state.selectedOrgan) {
                        ForEach(state.organs, id: \.self) { organ in
                            Text(organ).tag(organ)
                        }
                    }

                    HStack(spacing: 8) {
                        Spacer()
                        if state.isRunning {
                            Button("Cancel", role: .cancel) {
                                state.onCancelJob?()
                            }
                        }
                        Button {
                            state.onRunAI?(state.apiURL, state.apiKey, state.selectedOrgan)
                        } label: {
                            Label("Run AI Segment", systemImage: "wand.and.stars")
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(state.isRunning)
                    }

                    if state.isRunning || state.progress > 0 {
                        VStack(alignment: .leading, spacing: 4) {
                            ProgressView(value: state.progress, total: 100)
                            Text("\(Int(state.progress.rounded()))%")
                                .font(.caption2.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                Section("Local HU Threshold (Current Slice)") {
                    HStack(spacing: 6) {
                        ForEach(presets) { preset in
                            Button(preset.title) {
                                state.minHU = preset.minHU
                                state.maxHU = preset.maxHU
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }
                    }

                    HStack(spacing: 12) {
                        LabeledContent("Min HU") {
                            TextField("30", text: $state.minHU)
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 78)
                        }
                        LabeledContent("Max HU") {
                            TextField("150", text: $state.maxHU)
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 78)
                        }
                        Spacer()
                        Button("Apply Threshold") {
                            let minV = Float(state.minHU) ?? 30
                            let maxV = Float(state.maxHU) ?? 150
                            state.onApplyThreshold?(minV, maxV)
                        }
                    }
                }

                Section("DICOM-SEG Overlay Import") {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Import Local Segmentation")
                                .font(.subheadline)
                            Text("Overlays are imported as editable Horos Brush ROIs.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button {
                            state.onLoadLocalDICOMSEG?()
                        } label: {
                            Label("Load DICOM-SEG…", systemImage: "doc.badge.plus")
                        }
                    }
                }
            }
            .formStyle(.grouped)

            Divider()

            HStack {
                HorosStatusBar(text: state.statusMessage, isBusy: state.isRunning, symbolName: "waveform.path.ecg")
                Spacer()
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .background(.bar)
        }
        .frame(minWidth: 460, minHeight: 450)
        .horosThemed()
    }
}
