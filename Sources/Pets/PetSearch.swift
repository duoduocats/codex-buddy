import Foundation
import Combine

struct PetSearchRequest: Hashable {
    var revision: Int
    var query: String
    var sourceID: String
    var byInstalls: Bool
    var favoritesOnly: Bool
    var tagRevision = ""
    var selectedTagIDs = [String]()
    var locale = Locale.autoupdatingCurrent.identifier
}
struct PetSearchSnapshot {
    var themes: [PetTheme]
    var favorites: [PetTheme]
    var popularity: [String:PetPopularity]
    var names: [String:String]
    var tags = PetTagLookup()
}

// The actor builds both orders once per data revision and bounds repeated query
// results. No catalog decoding, sorting or search runs from a SwiftUI body.
actor PetSearchEngine {
    private var revision = -1
    private var locale = ""
    private var tagRevision = ""
    private var named = [PetTheme](), popular = [PetTheme]()
    private var availableIDs = Set<String>()
    private var favoriteIDs = Set<String>()
    private var text = [String:String]()
    private var results = [PetSearchRequest:[PetTheme]]()
    func clear() { revision = -1;tagRevision = "";named = [];popular = [];availableIDs = [];favoriteIDs = [];text = [:];results = [:] }
    func query(_ original: PetSearchRequest,snapshot: PetSearchSnapshot) throws -> [PetTheme] {
        var request=original;request.selectedTagIDs=Array(Set(request.selectedTagIDs)).sorted()
        try Task.checkCancellation()
        if revision != request.revision || locale != request.locale || tagRevision != request.tagRevision {
            var all = snapshot.themes
            availableIDs = Set(all.map(\.id))
            all += snapshot.favorites.filter { !availableIDs.contains($0.id) }
            named = all.sorted {
                let order = $0.name.localizedStandardCompare($1.name)
                return order == .orderedSame ? $0.id < $1.id : order == .orderedAscending
            }
            // The stable sort keeps name/id ordering for ties and unknown counts.
            popular = snapshot.popularity.isEmpty ? named : named.sorted {
                (snapshot.popularity[$0.id]?.installs ?? -1) > (snapshot.popularity[$1.id]?.installs ?? -1)
            }
            favoriteIDs = Set(snapshot.favorites.map(\.id))
            text = [:]
            revision = request.revision;locale = request.locale;tagRevision = request.tagRevision;results = [:]
        }
        try Task.checkCancellation()
        if let result = results[request] { return result }
        let queryLocale = Locale(identifier:request.locale)
        let needle = request.query.folding(options:[.caseInsensitive,.diacriticInsensitive],locale:queryLocale)
        // Browsing the grid needs no full-text index. Publish only a complete index.
        if !needle.isEmpty && text.isEmpty {
            var index = [String:String](minimumCapacity:named.count)
            for theme in named {
                try Task.checkCancellation()
                let fields = [theme.name,theme.author,theme.summary,theme.category,snapshot.names[theme.sourceID] ?? theme.sourceID]
                let labels = snapshot.tags.tags(for:theme).map { $0.label.text }
                index[theme.id] = (fields+labels).joined(separator:"\n").folding(options:[.caseInsensitive,.diacriticInsensitive],locale:queryLocale)
            }
            text = index
        }
        let facets=Dictionary(grouping:request.selectedTagIDs) { String($0.split(separator:".").first ?? "") }
        let result = (request.byInstalls ? popular : named).filter { theme in
            (request.favoritesOnly ? favoriteIDs.contains(theme.id) : availableIDs.contains(theme.id)) &&
            (request.sourceID.isEmpty || theme.sourceID == request.sourceID) &&
            (needle.isEmpty || text[theme.id]?.contains(needle) == true) &&
            facets.values.allSatisfy { wanted in snapshot.tags.tags(for:theme).contains { wanted.contains($0.id) } }
        }
        try Task.checkCancellation()
        if results.count >= 12 { results = [:] }
        results[request] = result;return result
    }
}

@MainActor final class PetQueryModel: ObservableObject {
    @Published private(set) var themes = [PetTheme]()
    private var generation = 0
    private var previous: PetSearchRequest?
    private(set) var completed: PetSearchRequest?
    func load(_ request: PetSearchRequest,store: ThemeStoreModel) async {
        generation += 1;let ticket = generation
        let typing = previous?.query != request.query && !request.query.isEmpty
        previous = request
        guard completed != request else { return }
        do {
            if typing { try await Task.sleep(nanoseconds:120_000_000) }
            let result = try await store.search(request)
            guard !Task.isCancelled,ticket == generation else { return }
            completed = request
            themes = result
        } catch {}
    }
}
