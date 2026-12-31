import SwiftUI

struct PagedResults<Item: Identifiable & Decodable & Sendable, Empty: View, Content: View>: View {
    let debounce: Bool
    let load: (Int) async throws -> SearchPage<Item>
    @ViewBuilder let empty: () -> Empty
    @ViewBuilder let content: ([Item]) -> Content
    @State private var results: [Item] = []
    @State private var page = 1
    @State private var loadedPage = 0
    @State private var more = false
    @State private var loading = false
    @State private var errorMessage: String?
    @State private var attempt = 0

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                if !results.isEmpty { content(results) }
                if loading {
                    ProgressView().padding()
                } else if let errorMessage {
                    FailureNotice(message: errorMessage) { attempt += 1 }
                } else if more {
                    Button("Load more") { page += 1 }.buttonStyle(.glass)
                } else if results.isEmpty && loadedPage > 0 {
                    empty()
                }
            }
            .padding(.bottom, 24)
        }
        .scrollDismissesKeyboard(.immediately)
        .task(id: [page, attempt]) {
            guard page != loadedPage else { return }
            errorMessage = nil
            do {
                if page == 1 && attempt == 0 && debounce {
                    try await Task.sleep(for: .milliseconds(500))
                }
                try Task.checkCancellation()
                loading = true
                let response = try await load(page)
                try Task.checkCancellation()
                var seen = Set(results.map(\.id))
                results += response.results.filter { seen.insert($0.id).inserted }
                loadedPage = page
                more = page < min(response.totalPages, 500)
            } catch {
                if !Task.isCancelled { errorMessage = error.localizedDescription }
            }
            if !Task.isCancelled { loading = false }
        }
    }
}
