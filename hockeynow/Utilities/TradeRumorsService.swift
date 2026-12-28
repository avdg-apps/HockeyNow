import Foundation
import Combine

struct Rumor: Identifiable {
    let title, link, source: String
    let teams: [String]
    var id: String { link + title }
}

@MainActor
final class TradeRumorsService: ObservableObject {
    @Published private(set) var items: [Rumor] = []
    private let feeds = [("Pro Hockey Rumors", "https://www.prohockeyrumors.com/feed"),
                         ("The Hockey Writers", "https://thehockeywriters.com/feed/")]

    func load() async {
        var result: [Rumor] = []
        for (source, address) in feeds {
            guard let url = URL(string: address),
                  let (data, _) = try? await HockeyNowHTTP.data(from: url) else { continue }
            let reader = RSSReader()
            let parser = XMLParser(data: data)
            parser.delegate = reader
            parser.parse()
            result += reader.entries.prefix(20).map { entry in
                let teams = nhlAllTeams.filter { entry.title.localizedCaseInsensitiveContains($0.name.split(separator: " ").last.map(String.init) ?? $0.name) }
                return Rumor(title: entry.title, link: entry.link, source: source, teams: teams.map(\.abbreviation))
            }
        }
        items = result
    }
}

private final class RSSReader: NSObject, XMLParserDelegate {
    var entries: [(title: String, link: String)] = []
    private var inItem = false
    private var element = ""
    private var title = ""
    private var link = ""

    func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?, attributes: [String: String]) {
        element = name
        if name == "item" { inItem = true; title = ""; link = "" }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        guard inItem else { return }
        if element == "title" { title += string }
        if element == "link" { link += string }
    }

    func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
        if name == "item" {
            inItem = false
            entries.append((title.trimmingCharacters(in: .whitespacesAndNewlines), link.trimmingCharacters(in: .whitespacesAndNewlines)))
        }
        element = ""
    }
}
