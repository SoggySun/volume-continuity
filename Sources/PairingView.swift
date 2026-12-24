import SwiftUI

/// Shows this device's code and takes the one from the other device. Either is enough.
struct PairingView: View {
    let model: Model
    let pairing: Pairing
    @State private var entered = ""
    @State private var isUnpairing = false

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                Text("Pair a Device").font(.title3.weight(.semibold)).accessibilityAddTraits(.isHeader)
                Text("Choose Pair a Device on the other device too, then enter this code there.").modifier(Quiet())
                Text(pairing.code.prefix(4) + " " + pairing.code.suffix(4))
                    .font(.system(.largeTitle, design: .monospaced, weight: .semibold))
                    .lineLimit(1).minimumScaleFactor(0.5)
                    .accessibilityLabel("This device’s code")
                    .accessibilityValue(pairing.code.map(String.init).joined(separator: " "))
                Text("Or enter the other device’s code here.").modifier(Quiet())
                TextField("Code", text: $entered)
                    .textFieldStyle(.plain)
                    .font(.system(.title3, design: .monospaced)).multilineTextAlignment(.center)
                    .autocorrectionDisabled()
                    #if os(iOS)
                    .textInputAutocapitalization(.characters)
                    .keyboardType(.asciiCapable)
                    #endif
                    .padding(.vertical, 10)
                    .background(.fill.secondary, in: .capsule)
                    .disabled(pairing.progress == .joining)
                    .onSubmit { pairing.join(entered) }
                    .onChange(of: entered) { if Pairing.clean(entered).count == pairing.code.count { pairing.join(entered) } }
                if pairing.progress == .joining {
                    ProgressView().controlSize(.small)
                } else if pairing.progress == .failed {
                    Text("No device with that code was found. Check the code, and that both devices are on the same Wi-Fi.")
                        .font(.callout).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
                }
                HStack {
                    if model.isPaired {
                        Button(isUnpairing ? "Unpair from All Devices" : "Unpair…", role: .destructive) {
                            if isUnpairing { model.unpair() } else { isUnpairing = true }
                        }
                        .tint(.red)
                    }
                    Button("Cancel") { model.stopPairing() }.keyboardShortcut(.cancelAction)
                }
                .buttonStyle(.glass)
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: 320)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity)
        }
        .defaultScrollAnchor(.center, for: .alignment)
        .scrollBounceBehavior(.basedOnSize)
    }
}

private struct Quiet: ViewModifier {
    func body(content: Content) -> some View {
        content.font(.callout).foregroundStyle(.primary.opacity(0.7)).fixedSize(horizontal: false, vertical: true)
    }
}
