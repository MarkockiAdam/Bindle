import Foundation
import Testing
@testable import Bindle

/// The parser is the one piece of logic worth guarding: every phrase below must turn into the right filter.
@Test func plainEnglish() {
    let now = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 9, hour: 12))!
    let downloads = URL(fileURLWithPath: "/Users/me/Downloads")
    let places = [(name: "Downloads", url: downloads), (name: "iCloud Drive", url: URL(fileURLWithPath: "/icloud"))]
    func p(_ s: String) -> Query { Query.parse(s, now: now, places: places) }

    let q = p("PDFs from last week over 5 mb in downloads")
    #expect(q.words.isEmpty)
    #expect(q.types == ["com.adobe.pdf"])
    #expect(q.minSize == 5_000_000)
    #expect(q.folder == downloads)
    #expect(q.after == Calendar.current.date(byAdding: .day, value: -7, to: now))
    #expect(q.filters.map(\.label) == ["PDFs", "Last 7 days", "Over 5 MB", "In Downloads"])

    #expect(p("invoice").words == ["invoice"] && p("invoice").filters.isEmpty)
    #expect(p("tax screenshots in march").words == ["tax"])
    #expect(p("in march").filters.first?.label == "March 2026")
    #expect(p("from april").filters.first?.label == "April 2026")
    #expect(p("photos smaller than 200kb").maxSize == 200_000)
    #expect(p("budget xlsx yesterday").ext == "xlsx")
    #expect(p("notes on icloud drive").folder?.path == "/icloud")
    #expect(p("last 3 months").filters.first?.label == "Last 3 months")
    #expect(p("last thing").words == ["last", "thing"])
    #expect(p("big videos").minSize == 100_000_000)
    #expect(p("").isBare)
    #expect(p("screenshots today").types == [Query.screenCapture])
    // Found in review: a month with its year, filler before a place, and "folder" after one.
    let march = p("photos from march 2024")
    #expect(march.words.isEmpty)
    #expect(march.after == Calendar.current.date(from: DateComponents(year: 2024, month: 3)))
    let mine = p("pdfs in my downloads folder")
    #expect(mine.folder == downloads && mine.types == ["com.adobe.pdf"] && mine.words.isEmpty)
    #expect(Query.removing(.init(label: "Today", phrase: "today"), from: "todays-notes today") == "todays-notes")

    let text = "pdfs over 5 MB invoice"
    #expect(Query.removing(p(text).filters[1], from: text) == "pdfs invoice")
}

@Test func datesReadNaturally() {
    let cal = Calendar.current
    let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 9, hour: 12))!
    #expect(shortDate(cal.date(byAdding: .hour, value: -1, to: now)!, now: now).hasPrefix("Today "))
    #expect(shortDate(cal.date(byAdding: .day, value: -1, to: now)!, now: now).hasPrefix("Yesterday "))
    #expect(!shortDate(cal.date(from: DateComponents(year: 2025, month: 11, day: 23))!, now: now).contains(":"))
    #expect(shortDate(.distantPast, now: now) == "--")
}
