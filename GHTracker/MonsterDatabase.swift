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
        
    struct MonsterLevelStats : Decodable {
        let level: Int
        let normal: MonsterStats
        let elite: MonsterStats
    }

    struct MonsterStats : Decodable {
        let health: Int
        let move: Int
        let attack: Int
        let range: Int
        let attributes: [MonsterAttribute] // e.g. Flying, Disarm, Shield 3
    }

    struct Monster : Decodable {
        let count: Int
        let level: [MonsterLevelStats]
    }
    
    enum MonsterAttribute : Decodable, Equatable {
        // normal monsters
        case muddle
        case wound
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
            case "Muddle": self = .muddle
            case "Wound": self = .wound
            case "Poison": self = .poison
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
                    fatalError("Can't parse monstor attribute string of \(str)")
                }
            }
        }
    }

    enum BossAttack : Decodable {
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
                    throw DecodingError.typeMismatch(BossAttack.self, DecodingError.Context(codingPath: decoder.codingPath, debugDescription: "Attack value must be int or string"))
                }
            }
        }
    }

    struct BossLevelStats : Decodable {
        let level: Int
        let health: String // for some reason the json file says "8xC"
        let move: Int
        let attack: BossAttack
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
