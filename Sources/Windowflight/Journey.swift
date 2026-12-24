import Foundation

enum Journey: String, CaseIterable, Identifiable, Codable {
    case plane, train, car, bike, ship, sleigh

    var id: Self { self }
    var title: String {
        switch self {
        case .plane: "Alpine Passage"
        case .train: "Alpine Rail"
        case .car: "Coast Road"
        case .bike: "Dolomite Ascent"
        case .ship: "North Atlantic"
        case .sleigh: "Aurora Crossing"
        }
    }
    var vehicle: String {
        switch self {
        case .plane: "Plane"
        case .train: "Train"
        case .car: "Car"
        case .bike: "Motorbike"
        case .ship: "Ship"
        case .sleigh: "Santa’s Sleigh"
        }
    }
    var seat: String {
        switch self {
        case .plane: "Airplane window seat"
        case .train: "Train window seat"
        case .car: "Front passenger seat"
        case .bike: "Pillion passenger · Open visor"
        case .ship: "Passenger lounge"
        case .sleigh: "Sleigh passenger bench"
        }
    }
    var panorama: String {
        switch self {
        case .plane: "Sunrise"
        case .train: "RailLake"
        case .car: "CarWorld"
        case .bike: "BikeWorld"
        case .ship: "ShipWorld"
        case .sleigh: "SleighWorld"
        }
    }
    var foreground: String {
        switch self {
        case .plane: "PassengerWindow"
        case .train: "TrainFrame"
        case .car: "CarFrame"
        case .bike: "BikeFrame"
        case .ship: "ShipFrame"
        case .sleigh: "SleighFrame"
        }
    }
    var shaderStyle: Float {
        switch self {
        case .plane: 0
        case .car: 1
        case .bike: 2
        case .ship: 3
        case .sleigh: 4
        case .train: 5
        }
    }
}

enum FlightLeg: String, CaseIterable, Identifiable {
    case taxi = "Taxi"
    case takeoff = "Takeoff"
    case climb = "Climb"
    case cruise = "Cruise"
    case descent = "Descent"
    case arrival = "Arrival"

    var id: Self { self }
    var duration: Double {
        switch self {
        case .taxi: 35
        case .takeoff: 30
        case .climb: 75
        case .cruise: 360
        case .descent: 80
        case .arrival: 55
        }
    }
    var panorama: String {
        switch self {
        case .taxi, .takeoff: "PlaneRunway"
        case .climb, .descent: "PlaneValley"
        case .cruise: "Sunrise"
        case .arrival: "PlaneArrival"
        }
    }
    var start: Double {
        Self.allCases.prefix(while: { $0 != self }).reduce(0) { $0 + $1.duration }
    }

    static var end: Double { arrival.start + arrival.duration }

    static func sample(_ time: Double) -> FlightFrame {
        let time = max(0, min(time, end))
        let leg = allCases.last(where: { $0.start <= time }) ?? .taxi
        let next = allCases.first(where: { $0.start > time })
        let transition = min(8, leg.duration * 0.23)
        let blend = next == nil ? 0 : max(0, (time - leg.start - leg.duration + transition) / transition)
        return FlightFrame(panorama: leg.panorama, nextPanorama: next?.panorama ?? leg.panorama,
                           blend: Float(blend), time: Float(time),
                           leg: leg, progress: Float((time - leg.start) / leg.duration))
    }
}

struct FlightFrame {
    let panorama: String
    let nextPanorama: String
    let blend: Float
    let time: Float
    let leg: FlightLeg?
    let progress: Float

    static func loop(_ theme: Theme, time: Double) -> FlightFrame {
        FlightFrame(panorama: theme.panorama, nextPanorama: theme.panorama,
                    blend: 0, time: Float(time), leg: nil, progress: 0)
    }
}

enum Theme: String, CaseIterable, Identifiable, Codable {
    case alpine, moonlitPeaks, pacificLight
    case alpineRail, cedarLine, duneExpress
    case coastRoad, redwoodRain, paintedDesert
    case dolomiteAscent, lakeRoad, highlandMist
    case northAtlantic, fjordLight, islandWaters
    case auroraCrossing, winterForest, frozenLake

    var id: Self { self }
    var journey: Journey {
        switch self {
        case .alpine, .moonlitPeaks, .pacificLight: .plane
        case .alpineRail, .cedarLine, .duneExpress: .train
        case .coastRoad, .redwoodRain, .paintedDesert: .car
        case .dolomiteAscent, .lakeRoad, .highlandMist: .bike
        case .northAtlantic, .fjordLight, .islandWaters: .ship
        case .auroraCrossing, .winterForest, .frozenLake: .sleigh
        }
    }
    var title: String {
        switch self {
        case .alpine, .alpineRail, .coastRoad, .dolomiteAscent, .northAtlantic, .auroraCrossing: journey.title
        case .cedarLine: "Cedar Line"
        case .duneExpress: "Dune Express"
        case .moonlitPeaks: "Moonlit Peaks"
        case .pacificLight: "Pacific Light"
        case .redwoodRain: "Redwood Rain"
        case .paintedDesert: "Painted Desert"
        case .lakeRoad: "Lake Garda"
        case .highlandMist: "Highland Mist"
        case .fjordLight: "Fjord Light"
        case .islandWaters: "Island Waters"
        case .winterForest: "Winter Forest"
        case .frozenLake: "Frozen Lake"
        }
    }
    var panorama: String {
        switch self {
        case .alpine, .alpineRail, .coastRoad, .dolomiteAscent, .northAtlantic, .auroraCrossing: journey.panorama
        case .cedarLine: "RailForest"
        case .duneExpress: "RailDunes"
        case .moonlitPeaks: "PlaneMoon"
        case .pacificLight: "PlanePacific"
        case .redwoodRain: "CarRedwood"
        case .paintedDesert: "CarDesert"
        case .lakeRoad: "BikeLake"
        case .highlandMist: "BikeMeadow"
        case .fjordLight: "ShipFjord"
        case .islandWaters: "ShipTropic"
        case .winterForest: "SleighForest"
        case .frozenLake: "SleighArctic"
        }
    }

    var roadside: Roadside? {
        switch self {
        case .coastRoad: Roadside("CoastPass", 0.87, 0.83)
        case .redwoodRain: Roadside("RedwoodPass", 0.86, 0.80, wet: true)
        case .paintedDesert: Roadside("DesertPass", 0.89, 0.79)
        case .dolomiteAscent: Roadside("DolomitePass", 0.76, 0.80)
        case .lakeRoad: Roadside("GardaPass", 0.74, 0.74)
        case .highlandMist: Roadside("HighlandPass", 0.78, 0.83)
        default: nil
        }
    }

    var motionLoop: Double? {
        if journey == .train { return 64 }
        if roadside != nil { return Roadside.loopDuration }
        return nil
    }
}

struct Roadside {
    static let loopDuration = 48.0

    let alternatePanorama: String
    let primaryRoadEdge: Float
    let alternateRoadEdge: Float
    let wet: Bool

    init(_ alternatePanorama: String, _ primaryRoadEdge: Float, _ alternateRoadEdge: Float, wet: Bool = false) {
        self.alternatePanorama = alternatePanorama
        self.primaryRoadEdge = primaryRoadEdge
        self.alternateRoadEdge = alternateRoadEdge
        self.wet = wet
    }
}
