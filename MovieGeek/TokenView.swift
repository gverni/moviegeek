import SwiftUI

struct TokenView: View {
    enum Mode { case setup, settings }
    let mode: Mode
    @Environment(Library.self) private var library
    @Environment(\.dismiss) private var dismiss
    @FocusState private var editing: Bool
    @State private var input = ""
    @State private var busy = false
    @State private var message: String?

    private var canSubmit: Bool {
        !busy && !input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 32) {
                    if mode == .setup {
                        VStack(spacing: 14) {
                            ReelMark().fill(Color.blurple, style: FillStyle(eoFill: true))
                                .frame(width: 72, height: 72)
                                .accessibilityHidden(true)
                            Text("Movie\(Text("Geek").foregroundStyle(Color.blurple))")
                                .font(.system(.largeTitle, design: .rounded, weight: .black))
                                .tracking(-1.3)
                        }
                        .padding(.top, 28)
                    }

                    VStack(spacing: 12) {
                        Text(mode == .setup ? "Connect to TMDB" : "Connected to TMDB")
                            .font(.title2.bold()).accessibilityAddTraits(.isHeader)
                        Text(mode == .setup
                             ? "Enter your API Read Access Token to start searching for movies."
                             : "Enter a new API Read Access Token to replace the one saved on this device.")
                            .foregroundStyle(.secondary)
                        Link(destination: URL(string: "https://www.themoviedb.org/settings/api")!) {
                            Label("Get a token from TMDB", systemImage: "arrow.up.right.square")
                                .font(.subheadline.weight(.semibold))
                        }
                    }

                    VStack(spacing: 14) {
                        HStack(spacing: 12) {
                            Image(systemName: "key").foregroundStyle(.secondary)
                            SecureField("API Read Access Token", text: $input)
                                .focused($editing)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .multilineTextAlignment(.leading)
                                .submitLabel(.go)
                                .onSubmit(connect)
                                .onChange(of: input) { message = nil }
                            if !input.isEmpty {
                                Button("Clear token", systemImage: "xmark.circle.fill") {
                                    input = ""
                                }
                                .labelStyle(.iconOnly).foregroundStyle(.secondary)
                            }
                        }
                        .disabled(busy)
                        .padding(.horizontal, 16)
                        .frame(minHeight: 56)
                        .background(.white.opacity(0.08), in: .rect(cornerRadius: 16))
                        .overlay {
                            RoundedRectangle(cornerRadius: 16)
                                .strokeBorder(editing ? Color.blurple : .white.opacity(0.12))
                        }
                        if let message {
                            Text(message).font(.subheadline).foregroundStyle(.red)
                                .accessibilityIdentifier("token-error")
                        }
                        Button(action: connect) {
                            HStack {
                                if busy { ProgressView() }
                                Text(busy ? "Checking token…" : mode == .setup ? "Continue" : "Replace token")
                                    .fontWeight(.semibold)
                            }
                            .frame(maxWidth: .infinity)
                        }
                        .controlSize(.large)
                        .buttonStyle(.glassProminent)
                        .disabled(!canSubmit)
                        .accessibilityIdentifier("validate-token")
                        Label("Saved in Keychain on this device", systemImage: "lock.fill")
                            .font(.footnote).foregroundStyle(.secondary)
                    }

                    VStack(spacing: 12) {
                        Link(destination: URL(string: "https://www.themoviedb.org")!) {
                            Image("TMDB").renderingMode(.original).resizable().scaledToFit()
                                .frame(width: 104).accessibilityLabel("The Movie Database")
                        }
                        Text("This product uses the TMDB API but is not endorsed or certified by TMDB.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    .padding(.top, 12)
                }
                .multilineTextAlignment(.center)
                .frame(maxWidth: 400)
                .padding(28)
                .frame(maxWidth: .infinity)
            }
            .defaultScrollAnchor(.center, for: .alignment)
            .scrollDismissesKeyboard(.interactively)
            .background {
                RadialGradient(colors: [Color.blurple.opacity(0.12), .clear],
                               center: .top, startRadius: 0, endRadius: 380)
                    .background(Color.cinema).ignoresSafeArea()
            }
            .navigationTitle(mode == .settings ? "Change API token" : "")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if mode == .settings {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel", systemImage: "xmark") { dismiss() }.disabled(busy)
                    }
                }
            }
        }
        .interactiveDismissDisabled(busy)
    }

    private func connect() {
        guard canSubmit else { return }
        editing = false
        busy = true
        message = nil
        Task {
            defer { busy = false }
            do {
                try await library.connect(input)
                if mode == .settings { dismiss() }
            } catch {
                message = error.localizedDescription
            }
        }
    }
}
