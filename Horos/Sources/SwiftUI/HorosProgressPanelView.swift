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

// MARK: - Progress Panel State & Bridge (Wait & WaitRendering)

@Observable
@MainActor
private final class HorosProgressPanelState {
    var message: String = "Working…"
    var detailText: String = ""
    var secondaryDetailText: String = ""
    var isIndeterminate: Bool = true
    var value: Double = 0
    var maxValue: Double = 100
    var showsCancel: Bool = false

    var onCancel: (() -> Void)?
}

@objc(HorosProgressPanelBridge)
@MainActor
public final class HorosProgressPanelBridge: NSObject {
    @objc public var onCancel: (() -> Void)?

    private let state = HorosProgressPanelState()
    private let hosting: NSHostingView<HorosProgressPanelView>

    @objc public var view: NSView { hosting }

    @objc public init(message: String, indeterminate: Bool) {
        self.hosting = NSHostingView(rootView: HorosProgressPanelView(state: state))
        super.init()

        state.message = message
        state.isIndeterminate = indeterminate
        state.onCancel = { [weak self] in
            self?.onCancel?()
        }
    }

    @objc public func setMessage(_ message: String) {
        state.message = message
    }

    @objc public func setDetailText(_ detail: String) {
        state.detailText = detail
    }

    @objc public func setSecondaryDetailText(_ detail: String) {
        state.secondaryDetailText = detail
    }

    @objc public func setProgress(value: Double, maxValue: Double, indeterminate: Bool) {
        state.isIndeterminate = indeterminate
        state.maxValue = max(1, maxValue)
        state.value = max(0, min(value, state.maxValue))
    }

    @objc public func setShowsCancel(_ showsCancel: Bool) {
        state.showsCancel = showsCancel
    }
}

// MARK: - SwiftUI Progress Panel View

private struct HorosProgressPanelView: View {
    let state: HorosProgressPanelState

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 10) {
                if state.isIndeterminate {
                    ProgressView()
                        .controlSize(.small)
                } else {
                    Image(systemName: "waveform.path.ecg")
                        .font(.title3)
                        .foregroundStyle(Color.accentColor)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(state.message)
                        .font(.headline)
                        .lineLimit(2)

                    if !state.detailText.isEmpty {
                        Text(state.detailText)
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }
                }
                Spacer(minLength: 4)
            }

            if !state.isIndeterminate {
                ProgressView(value: state.value, total: state.maxValue)
                    .progressViewStyle(.linear)
            }

            if !state.secondaryDetailText.isEmpty || state.showsCancel {
                HStack(spacing: 10) {
                    if !state.secondaryDetailText.isEmpty {
                        Text(state.secondaryDetailText)
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.tertiary)
                            .lineLimit(2)
                    }
                    Spacer()
                    if state.showsCancel {
                        Button("Cancel", role: .cancel) {
                            state.onCancel?()
                        }
                        .controlSize(.small)
                    }
                }
            }
        }
        .padding(18)
        .frame(minWidth: 340, maxWidth: 420)
        .background(.regularMaterial)
        .horosThemed()
    }
}
