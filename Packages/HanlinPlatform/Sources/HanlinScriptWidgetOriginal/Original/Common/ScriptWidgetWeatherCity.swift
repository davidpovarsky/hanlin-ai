import Foundation

struct ScriptWidgetWeatherCity: Identifiable {
    let name: String
    let latitude: Double
    let longitude: Double
    var id: String { "\(name):\(latitude):\(longitude)" }
}
