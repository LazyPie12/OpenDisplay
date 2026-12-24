#if os(macOS) && !PUBLIC_API_ONLY
import DisplayDomain
import OpenDisplayDesignSystem
import SwiftUI

/// Keep write-only monitors usable even when the current input cannot be read.
struct InputSourceRow: View {
    @EnvironmentObject private var model: AppModel
    let display: DisplayObservation

    var body: some View {
        if display.isActive, [.external, .projector, .television, .unknown].contains(display.displayClass),
           model.ddcSupports(0x60, for: display) {
            let current = model.inputSource[display.recordID]
            ODRow(String(localized: "Input source")) {
                Menu {
                    ForEach(AppModel.standardInputs, id: \.code) { input in
                        Button {
                            model.setInputSource(input.code, for: display)
                        } label: {
                            if current == input.code {
                                Label(input.name, systemImage: "checkmark")
                            } else {
                                Text(input.name)
                            }
                        }
                    }
                } label: {
                    Text(current.map { model.inputName($0) } ?? String(localized: "Choose input…"))
                }
                .menuStyle(.borderlessButton).fixedSize()
                .disabled(model.busy)
                .help("Switching inputs may disconnect this Mac from the display.")
            }
            .task(id: display.recordID) { await model.refreshInputSource(for: display) }
        }
    }
}
#endif
