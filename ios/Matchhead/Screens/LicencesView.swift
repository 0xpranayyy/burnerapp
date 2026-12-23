import SwiftUI

/// Something the app is built with, and the terms it comes with. signer/licences.mjs writes the list.
struct Licence: Decodable, Hashable {
    let name: String
    let licence: String
    let text: String

    static let all: [Licence] = {
        guard let url = Bundle.main.url(forResource: "licences", withExtension: "json"),
              let list = try? JSONDecoder().decode([Licence].self, from: Data(contentsOf: url)) else { return [] }
        return list
    }()
}

struct LicencesView: View {
    var body: some View {
        List {
            Section {
                ForEach(Licence.all, id: \.self) { item in
                    NavigationLink { LicenceView(item: item) } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.name).font(.allo(.body, .semibold))
                            Text(item.licence).font(.allo(.footnote)).foregroundStyle(.quiet)
                        }
                    }
                    .onPanel()
                }
            } footer: {
                Text("Matchhead is built with these. Thank you to everyone who made them.").font(.allo(.footnote)).foregroundStyle(.quiet)
            }
        }
        .onPage()
        .navigationTitle("Licences")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct LicenceView: View {
    let item: Licence

    var body: some View {
        ScrollView {
            Text(item.text)
                .font(.allo(.footnote))
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, Metrics.page)
                .padding(.bottom, Metrics.section)
        }
        .onPage()
        .navigationTitle(item.name)
        .navigationBarTitleDisplayMode(.inline)
    }
}
