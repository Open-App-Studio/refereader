import SwiftUI

/// What the app is, what it does with papers and where its source is.
struct AboutView: View {
    private static let source = URL(string: "https://github.com/Open-App-Studio/refereader")!

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Refereader")
                            .font(.largeTitle.weight(.semibold))
                            .fontDesign(.serif)
                        Text("Free and open source, for everyone who reviews papers.")
                            .font(.title3)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 6)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 0, leading: 4, bottom: 0, trailing: 4))
                }
                Section("Privacy") {
                    Text("We collect nothing. Papers and reviews stay on this device until you copy or share them yourself.")
                    Text("There is no account, no analytics and no AI. PDFs are kept out of device backups.")
                    Link("Read the privacy policy", destination: Self.source.appending(path: "blob/main/PRIVACY.md"))
                }
                Section {
                    Link("See the source code", destination: Self.source)
                    Link("Report a problem", destination: Self.source.appending(path: "issues"))
                    Link("MIT License", destination: Self.source.appending(path: "blob/main/LICENSE"))
                } header: {
                    Text("Open source")
                } footer: {
                    Text("Links open in your browser. Reports are public, so leave out anything from a paper under review.")
                }
                Section {
                    LabeledContent("Version", value: version)
                }
            }
            .navigationTitle("About")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close", role: .close) { dismiss() } }
            }
        }
        .tint(.action)
    }

    private var version: String {
        let info = Bundle.main.infoDictionary
        let number = info?["CFBundleShortVersionString"] as? String ?? ""
        let build = info?["CFBundleVersion"] as? String ?? ""
        return "\(number) (\(build))"
    }
}
