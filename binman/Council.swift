import Foundation

struct CollectionDay: Codable, Identifiable {
    var date: Date
    var bins: String
    var id: Date { date }

    static var uk: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/London")!
        return calendar
    }

    var reminder: Date {
        let previous = Self.uk.date(byAdding: .day, value: -1, to: date)!
        return Self.uk.date(bySettingHour: 19, minute: 0, second: 0, of: previous)!
    }
}

enum Council {
    static let lookup = URL(string: "https://www.northyorks.gov.uk/bin-calendar/lookup")!
    static let ajax = URL(string: lookup.absoluteString + "?ajax_form=1&_wrapper_format=drupal_ajax")!

    struct Search {
        let postcode: String
        let build: String
        let addresses: [String: String]
    }

    struct Failure: LocalizedError {
        let errorDescription: String?
        init(_ message: String) { errorDescription = message }
    }

    static func fetch(_ url: URL, fields: String? = nil) async throws -> (Data, URL) {
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData)
        if let fields {
            request.httpMethod = "POST"
            request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
            request.httpBody = Data(("form_id=bin_calendar_lookup_form&" + fields).utf8)
        }
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let final = response.url, final.host == lookup.host, final.scheme == "https",
              (response as? HTTPURLResponse)?.statusCode == 200 else {
            throw Failure("The council website is unavailable. Please try again.")
        }
        return (data, final)
    }

    static func commands(_ data: Data) throws -> [[String: Any]] {
        try JSONSerialization.jsonObject(with: data) as? [[String: Any]] ?? []
    }

    static func search(_ input: String) async throws -> Search {
        let code = input.uppercased().filter { !$0.isWhitespace }
        guard code.wholeMatch(of: #/[A-Z]{1,2}[0-9][A-Z0-9]?[0-9][A-Z]{2}/#) != nil else {
            throw Failure("Enter a full UK postcode.")
        }
        let postcode = String(code.dropLast(3)) + " " + code.suffix(3)
        let page = try await fetch(lookup).0
        guard let token = String(decoding: page, as: UTF8.self).firstMatch(of: #/name="form_build_id" value="([\w-]+)"/#)?.1 else {
            throw Failure("Couldn't read the council lookup form.")
        }
        let fields = "postcode=\(postcode.replacingOccurrences(of: " ", with: "+"))&op=Find+address&form_build_id=\(token)&_triggering_element_name=op&_triggering_element_value=Find+address&_drupal_ajax=1"
        let reply = try commands(await fetch(ajax, fields: fields).0)
        let args = reply.first { $0["method"] as? String == "showResults" }?["args"] as? [Any]
        guard var addresses = args?.first as? [String: String] else {
            throw Failure("No addresses returned. Check your postcode or try again.")
        }
        addresses = addresses.filter { $0.key != "0" && $0.key.wholeMatch(of: #/[0-9]+/#) != nil }
        guard !addresses.isEmpty else { throw Failure("No addresses found for this postcode.") }
        return Search(postcode: postcode, build: reply.first?["new"] as? String ?? String(token), addresses: addresses)
    }

    static func resolve(_ search: Search, id: String) async throws -> URL {
        let fields = "postcode=\(search.postcode.replacingOccurrences(of: " ", with: "+"))&select_address=\(id)"
        let reply = try commands(await fetch(ajax, fields: fields + "&form_build_id=\(search.build)&_triggering_element_name=select_address&_drupal_ajax=1").0)
        let token = reply.first?["new"] as? String ?? search.build
        let url = try await fetch(lookup, fields: fields + "&selected_address=\(id)&form_build_id=\(token)&submit=Continue").1
        guard url.path.hasSuffix("/results/" + id) else { throw Failure("Please find your address again. The council lookup may have expired.") }
        return url
    }

    static func dates(_ url: URL) async throws -> [CollectionDay] {
        let reply = try commands(await fetch(url.appendingPathComponent("ajax")).0)
        let html = reply.compactMap { $0["data"] as? String }.joined()
        let days = parse(html).filter { $0.date >= CollectionDay.uk.startOfDay(for: .now) }
        guard !days.isEmpty else { throw Failure("No upcoming dates found. Check the council calendar.") }
        return days
    }

    static func parse(_ html: String) -> [CollectionDay] {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_GB")
        formatter.timeZone = CollectionDay.uk.timeZone
        formatter.dateFormat = "d MMMM yyyy"
        var result: [Date: [String]] = [:]
        for row in html.components(separatedBy: "</tr>") {
            let cells = row.matches(of: #/<td\b[^>]*>([\s\S]*?)<\/td>/#)
            guard cells.count == 3, let date = formatter.date(from: String(cells[0].1)) else { continue }
            let names = String(cells[2].1).replacing(#/<br\s*\/?>/#, with: "|")
                .replacing(#/<[^>]+>/#, with: " ").replacingOccurrences(of: "&amp;", with: "&")
            for part in names.split(separator: "|") {
                let name = part.split(whereSeparator: \.isWhitespace).joined(separator: " ")
                if !name.isEmpty && !(result[date]?.contains(name) ?? false) {
                    result[date, default: []].append(name)
                }
            }
        }
        return result.keys.sorted().map { CollectionDay(date: $0, bins: result[$0]!.joined(separator: ", ")) }
    }
}
