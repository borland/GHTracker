//
//  MonsterDatabase.swift
//  GHTracker
//
//  Created by Orion Edwards on 21/02/21.
//

import Foundation
import UIKit

// thanks!
// https://github.com/mwinckler/GloomhavenMonsterStats

// parse from monster_stats.json
class MonsterDb: Decodable {
    static func load() throws -> MonsterDb {
        guard let filePath = Bundle.main.path(forResource: "monster_stats", ofType: "json") else {
            throw FileNotFoundError()
        }
        return try JSONDecoder().decode(MonsterDb.self, from: Data(contentsOf: URL(fileURLWithPath: filePath)))
    }
    
    let monsters: [String: Monster]
    let bosses: [String: Boss]
    
    // we can do this because monsters and bosses are guaranteed to have different names
    func find(name: String) -> CharacterTemplate {
        if let foundMonster = monsters[name] {
            return .monster(foundMonster)
        } else if let foundBoss = bosses[name] {
            return .boss(foundBoss)
        } else {
            fatalError("Can't find \(name)") // we only ever add things that came from the database, so there's no generic finding of arbitrary strings
        }
    }

    // either a monster or a boss
    enum CharacterTemplate {
        case monster(Monster)
        case boss(Boss)
    }
        
    struct MonsterLevelStats : Decodable {
        let level: Int
        let normal: MonsterStats
        let elite: MonsterStats
    }

    struct MonsterStats : Decodable {
        let health: Int
        let move: Int
        let attack: AttackValue
        let range: Int
        let attributes: [MonsterAttribute] // e.g. Flying, Disarm, Shield 3
    }

    struct Monster : Decodable {
        let count: Int
        let level: [MonsterLevelStats]
    }
    
    // we encode this as part of a saved game state, which is a little odd, but I'm not too bothered for a pet fun project
    enum MonsterAttribute : Codable, Equatable {
        // normal monsters
        case muddle
        case wound
        case strengthen
        case invisibility
        case poison
        case flying
        case immobilize
        case disarm
        case curse
        case advantage
        case attackersGainDisadvantage
        case target(Int)
        case shield(Int)
        case pierce(Int)
        case retaliate(Int, range: Int)
        
        // boss immunities which have some overlap
        case stun
        
        case unknown(String)
        
        init(from decoder: Decoder) throws {
            let container = try decoder.singleValueContainer()
            let str = try container.decode(String.self)
            switch str {
            // this top lot are "effects" rather than attributes and should be a separate enum
            case "Muddle": self = .muddle
            case "Wound": self = .wound
            case "Poison": self = .poison
            case "Strengthen": self = .strengthen
            case "Invisibility": self = .invisibility
            case "Flying": self = .flying
            case "Immobilize": self = .immobilize
            case "Disarm": self = .disarm
            case "Curse": self = .curse
            case "Advantage": self = .advantage
            case "Attackers gain Disadvantage": self = .attackersGainDisadvantage
            case "Stun": self = .stun
            default:
                
                if str.starts(with: "Shield "), let iv = Int(str[str.index(str.startIndex, offsetBy: 7)...]) {
                    self = .shield(iv)
                } else if str.starts(with: "Pierce "), let iv = Int(str[str.index(str.startIndex, offsetBy: 7)...]) {
                    self = .pierce(iv)
                } else if str.starts(with: "Target "), let iv = Int(str[str.index(str.startIndex, offsetBy: 7)...]) {
                    self = .target(iv)
                } else if str.starts(with: "Retaliate ") {
                    if let withRangeRange = str.range(of: ", Range "),
                       let iv = Int(str[str.index(str.startIndex, offsetBy: 10)..<withRangeRange.lowerBound]),
                       let rv = Int(str[withRangeRange.upperBound...]) {
                        self = .retaliate(iv, range: rv)
                    }
                    else if let iv = Int(str[str.index(str.startIndex, offsetBy: 10)...]) {
                        self = .retaliate(iv, range: 1)
                    } else {
                        fatalError("Can't parse retaliate string of \(str)")
                    }
                } else {
                    fatalError("Can't parse monster attribute string of \(str)")
                }
            }
        }
        
        func encode(to encoder: Encoder) throws {
            var container = encoder.singleValueContainer()
            switch self {
            case .advantage: try container.encode("Advantage")
            case .attackersGainDisadvantage: try container.encode("Attackers gain Disadvantage")
            case .curse: try container.encode("Curse")
            case .disarm: try container.encode("Disarm")
            case .flying: try container.encode("Flying")
            case .immobilize: try container.encode("Immobilize")
            case .invisibility: try container.encode("Invisibility")
            case .muddle: try container.encode("Muddle")
            case .pierce(let n): try container.encode("Pierce \(n)")
            case .poison: try container.encode("Advantage")
            case .retaliate(let n, range: let r): try container.encode("Retaliate \(n), Range \(r)") // always serialize range even if it's 1
            case .shield(let n): try container.encode("Shield \(n)")
            case .strengthen: try container.encode("Strengthen")
            case .stun: try container.encode("Stun")
            case .target(let n): try container.encode("Target \(n)")
            case .wound: try container.encode("Wound")
            case .unknown(let str): try container.encode(str)
            }
        }
        
        var displaySortOrder: Int {
            switch self {
            // things we have template icons for go first
            case .target(_): return 0
            case .shield(_): return 1
            case .retaliate(_, range: _): return 2
            case .pierce(_): return 3
                
            case .advantage: return 1010
            case .attackersGainDisadvantage: return 1020
            case .curse: return 1030
            case .disarm: return 1040
            case .flying: return 1050
            case .immobilize: return 1060
            case .invisibility: return 1070
            case .muddle: return 1080
            case .poison: return 1090
            case .strengthen: return 1100
            case .stun: return 1110
            case .wound: return 1120
            case .unknown(_): return 9999
            }
        }
    }

    enum AttackValue : Decodable {
        case simple(Int)
        case complex(String)
        
        init(from decoder: Decoder) throws {
            let container = try decoder.singleValueContainer()
            do {
                self = try .simple(container.decode(Int.self))
            } catch DecodingError.typeMismatch {
                do {
                    self = try .complex(container.decode(String.self))
                } catch DecodingError.typeMismatch {
                    throw DecodingError.typeMismatch(AttackValue.self, DecodingError.Context(codingPath: decoder.codingPath, debugDescription: "Attack value must be int or string"))
                }
            }
        }
    }

    struct BossLevelStats : Decodable {
        let level: Int
        let health: String // The json file says things like "8xC" which means 8 x the number of player characters
        let move: Int
        let attack: AttackValue
        let range: Int
        let special1: [String]
        let special2: [String]
        let immunities: [MonsterAttribute] // e.g. "Stun", "Immobilize", "Curse"
        let notes: String
    }

    struct Boss : Decodable {
        let level: [BossLevelStats]
    }

    struct FileNotFoundError : Error {}
}

enum PlayerClassType {
    case starting, unlockable
}

struct PlayerClassDefinition {
    let key: String
    let displayName: String
    let type: PlayerClassType
    let color: UIColor
    
    static let all: [PlayerClassDefinition] = [
        .init(key: "player-scoundrel", displayName: "Human Scoundrel", type: .starting, color: UIColor(hex: 0xA5D167)),
        .init(key: "player-cragheart", displayName: "Savvas Cragheart", type: .starting, color: UIColor(hex: 0x899538)),
        .init(key: "player-spellweaver", displayName: "Orchid Spellweaver", type: .starting, color: UIColor(hex: 0xB578B3)),
        .init(key: "player-tinkerer", displayName: "Quatryl Tinkerer", type: .starting, color: UIColor(hex: 0xC5B58D)),
        .init(key: "player-mindthief", displayName: "Vermling Mindthief", type: .starting, color: UIColor(hex: 0x647C9D)),
        .init(key: "player-brute", displayName: "Inox Brute", type: .starting, color: UIColor(hex: 0x4E7EC1)),
        
        .init(key: "player-beast-tyrant", displayName: "Vermling Beast Tyrant", type: .unlockable, color: UIColor(hex: 0xAD745C)),
        .init(key: "player-doomstalker", displayName: "Orchid Doomstalker", type: .unlockable, color: UIColor(hex: 0x40C3F1)),
        .init(key: "player-elementalist", displayName: "Savvas Elementalist", type: .unlockable, color: UIColor(hex: 0x9F9F9F)),
        .init(key: "player-berserker", displayName: "Inox Berserker", type: .unlockable, color: UIColor(hex: 0xD14F4F)),
        .init(key: "player-nightshroud", displayName: "Aesther Nightshroud", type: .unlockable, color: UIColor(hex: 0x9F9FCF)),
        .init(key: "player-plagueherald", displayName: "Harrower Plagueherald", type: .unlockable, color: UIColor(hex: 0x74C7BB)),
        .init(key: "player-quartermaster", displayName: "Valrath Quartermaster", type: .unlockable, color: UIColor(hex: 0xD98926)),
        .init(key: "player-sawbones", displayName: "Human Sawbones", type: .unlockable, color: UIColor(hex: 0xDFDDCB)),
        .init(key: "player-soothsinger", displayName: "Quatryl Soothsinger", type: .unlockable, color: UIColor(hex: 0xDF7E7A)),
        .init(key: "player-summoner", displayName: "Aesther Summoner", type: .unlockable, color: UIColor(hex: 0xEB6EA3)),
        .init(key: "player-sunkeeper", displayName: "Valrath Sunkeeper", type: .unlockable, color: UIColor(hex: 0xF3C338)),
    ]
    
    static let lookup: [String: PlayerClassDefinition] = all.reduce(into: [:]) { dict, def in
        dict[def.key] = def
    }
}

extension UIColor {
    convenience init(hex: Int) {
        self.init(
            red: CGFloat((hex & 0xff0000) >> 16) / 255.0,
            green: CGFloat((hex & 0x00ff00) >> 8) / 255.0,
            blue: CGFloat((hex & 0x0000ff) >> 0) / 255.0,
            alpha: 1)
    }
}
