import SwiftUI
import TributariesKit

/// Choosing the control plane, and the address this device is reached at.
public struct SettingsView: View {
    @Bindable var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var typedEndpoint = ""
    @State private var advertiseHost = ""

    public init(model: AppModel) {
        self.model = model
    }

    public var body: some View {
        NavigationStack {
            Form {
                Section {
                    if model.browser.found.isEmpty {
                        HStack(spacing: 8) {
                            ProgressView().controlSize(.small)
                            Text(model.browser.problem ?? "Searching the local network…")
                                .foregroundStyle(.secondary)
                        }
                    }
                    ForEach(model.browser.found) { plane in
                        Button {
                            model.settings.registry = .discovered(name: plane.name)
                        } label: {
                            FoundRow(
                                plane: plane, endpoint: model.resolved[plane.name],
                                chosen: model.settings.registry == .discovered(name: plane.name)
                            )
                        }
                        .buttonStyle(.plain)
                        .disabled(!plane.compatible)
                    }
                    HStack {
                        TextField("host:port", text: $typedEndpoint)
                            .autocorrectionDisabled()
                            #if os(iOS)
                            .textInputAutocapitalization(.never)
                            .keyboardType(.URL)
                            #endif
                            .onSubmit(useTyped)
                        Button("Use", action: useTyped)
                            .disabled(validEndpoint(typedEndpoint) == nil)
                        if case .typed = model.settings.registry {
                            Image(systemName: "checkmark").foregroundStyle(.tint)
                        }
                    }
                } header: {
                    Text("Control plane")
                } footer: {
                    Text("Control planes on this network appear here. Or type one's address, such as 192.168.1.20:5700.")
                }

                Section {
                    TextField("Automatic (\(primaryLANAddress() ?? "localhost"))", text: $advertiseHost)
                        .autocorrectionDisabled()
                        #if os(iOS)
                        .textInputAutocapitalization(.never)
                        .keyboardType(.URL)
                        #endif
                        .onSubmit(applyAdvertiseHost)
                } header: {
                    Text("This device's address")
                } footer: {
                    Text("The address the control plane and other components reach this device at. Leave it empty to use this device's LAN address.")
                }

                Section("Status") {
                    Text(status).textSelection(.enabled)
                }
            }
            .formStyle(.grouped)
            .navigationTitle("Settings")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        applyAdvertiseHost()
                        dismiss()
                    }
                }
            }
        }
        .frame(minWidth: 420, minHeight: 460)
        .onAppear {
            if case let .typed(endpoint) = model.settings.registry { typedEndpoint = endpoint }
            advertiseHost = model.settings.advertiseHost
        }
    }

    private func useTyped() {
        if let endpoint = validEndpoint(typedEndpoint) { model.settings.registry = .typed(endpoint: endpoint) }
    }

    private func applyAdvertiseHost() {
        let host = advertiseHost.trimmingCharacters(in: .whitespaces)
        if host != model.settings.advertiseHost { model.settings.advertiseHost = host }
    }

    private var status: String {
        switch model.host.status {
        case .stopped: "Not serving: no control plane chosen yet, or it hasn't been found."
        case let .starting(config): "Starting, to register with \(config.registry)…"
        case let .serving(config, endpoint): "Serving at \(endpoint), registering with \(config.registry)."
        case let .failed(config, message): "Couldn't serve for \(config.registry): \(message)"
        }
    }
}

private struct FoundRow: View {
    let plane: FoundControlPlane
    let endpoint: String?
    let chosen: Bool

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(plane.name)
                if let description = plane.description, !description.isEmpty {
                    Text(description).font(.callout).foregroundStyle(.secondary)
                }
                if !plane.compatible {
                    Text("Speaks \(plane.proto ?? "another protocol"), not tributaries.v1")
                        .font(.caption).foregroundStyle(.red)
                } else if let endpoint {
                    Text(endpoint).font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer()
            if chosen { Image(systemName: "checkmark").foregroundStyle(.tint) }
        }
        .contentShape(Rectangle())
    }
}
