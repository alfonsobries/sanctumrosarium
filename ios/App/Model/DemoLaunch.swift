#if DEBUG
  import Foundation
  import RosaryKit

  /// Opens the app in one exact state, on data made for the occasion.
  ///
  ///     -demo pray -set sorrowful -step d3-hail-mary-4 -skin glass -appearance dark
  ///
  /// The first value is the screen: welcome, today, learn, journal, pray, begin... The rest
  /// are settings by their stored name (`-prayerLocale la`, `-litany true`), `-now` for the
  /// clock, and `-journal empty` for someone who has never prayed. `-store name` keeps the
  /// data between launches, to close the app midway and come back. `-watch 1,2` has the watch
  /// report those decades of the Rosary in hand after a moment.
  struct DemoLaunch {
    private let values: [String: String]

    init?(_ arguments: [String]) {
      var values: [String: String] = [:]
      for (index, argument) in arguments.enumerated() where argument.hasPrefix("-") {
        values[String(argument.dropFirst())] = index + 1 < arguments.count ? arguments[index + 1] : ""
      }
      guard values["demo"] != nil else {
        return nil
      }
      self.values = values
    }

    private var settings: Settings {
      var fields: [String: Any] = ["onboarded": values["demo"] != "welcome", "mode": "tap"]
      for (key, value) in values {
        fields[key] = Bool(value) ?? Double(value) ?? value as Any
      }
      let data = (try? JSONSerialization.data(withJSONObject: fields)) ?? Data()
      return (try? JSONDecoder().decode(Settings.self, from: data)) ?? Settings()
    }

    func model(_ content: RosaryContent) -> AppModel {
      let directory = URL.temporaryDirectory.appending(path: "demo-\(values["store"] ?? UUID().uuidString)")
      let start = values["now"].flatMap { try? Date($0, strategy: .iso8601) } ?? Date()
      let opened = Date()
      let clock = { start.addingTimeInterval(Date().timeIntervalSince(opened)) }
      let store = StateStore(directory: directory, legacy: nil)
      try? store.save(settings)
      let app = AppModel(
        content: content, store: store, journal: { try Journal(at: directory.appending(path: "journal.db")) },
        clock: clock)
      if values["journal"] != "empty" {
        for entry in Self.entries(until: LocalDate(start), locale: app.settings.prayerLocale) {
          app.record(entry)
        }
      }
      switch values["demo"] {
      case "learn": app.tab = .learn
      case "journal": app.tab = .journal
      case "lesson": app.showsLesson = true
      case "auxilium": app.showsAuxilium = true
      case "pray", "resume":
        let set = values["set"].flatMap(MysterySet.init) ?? app.todaySet
        app.prepareDemo(set, scope: values["decade"].flatMap(Int.init).map(Scope.decade) ?? .full, step: values["step"])
        app.isPraying = values["demo"] == "pray"
        if let watch = values["watch"] {
          Task {
            try? await Task.sleep(for: .seconds(4))
            await app.demoWatch(Set(watch.split(separator: ",").compactMap { Int($0) }))
          }
        }
      default: break
      }
      return app
    }

    /// A person who prays most days, some of them only a decade or two.
    private static func entries(until today: LocalDate, locale: PrayerLocale) -> [JournalEntry] {
      (1..<45).filter { $0 % 7 != 3 && $0 % 11 != 5 }.map { back in
        let day = today.adding(days: -back)
        let decades = back % 9 == 4 ? 1 : back % 13 == 6 ? 3 : 5
        let start = day.noon.addingTimeInterval(8 * 3600)
        return JournalEntry(
          id: "demo-\(back)", kind: decades == 1 ? .decade : .rosary, mysterySet: .of(day), locale: locale,
          prayedOn: day, startedAt: start, completedAt: decades == 3 ? nil : start.addingTimeInterval(1200),
          decades: decades, durationSeconds: decades * 236, readings: nil)
      }
    }
  }
#endif
