// Theme metrics, read from the same themes.json the web game imports
// (src/data/themes.json, written by tools/art/env.py and bundled as a resource).

import Foundation

let THEMES: [ThemeKey: ThemeDef] = {
  guard let url = Bundle.main.url(forResource: "themes", withExtension: "json"),
    let data = try? Data(contentsOf: url),
    let raw = try? JSONDecoder().decode([String: ThemeDef].self, from: data)
  else { fatalError("themes.json is missing from the app bundle or does not decode") }
  var themes: [ThemeKey: ThemeDef] = [:]
  for key in ThemeKey.allCases {
    guard let def = raw[key.rawValue] else { fatalError("themes.json has no theme \(key.rawValue)") }
    themes[key] = def
  }
  return themes
}()
