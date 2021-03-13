//
//  GameTracker.swift
//  GHTracker
//
//  Created by Orion Edwards on 9/03/21.
//

import Foundation

// We could go two ways to support Undo
// 1) Retain the command buffer forever (serialize it?) and when we want to undo, we start with a blank slate and replay
//    every command except for the prior one.
//    Pros: GameState can be mutable, advancing is much easier
//    Cons: Undo has complexity of O(n) rather than O(1)
//
// 2) Not retain the command buffer, and instead retain the last N copies of the game state.
//    Pros: Undo has complexity of O(1) rather than O(n)
//    Cons: GameState needs to be immutable which means it consumes more memory, and is harder to write.
//
// It actually seems like a combination of both is best, so we:
// a) have an immutable GameState (this gives us trivial undo, but is mostly useful so we can have old/new gamestates to look at when updating the UI)
// b) retain the command buffer because it will be a whole lot smaller than retaining all the gamestates. We can regenerate old gamestates on the fly if need be

enum CharacterType {
    case monster, boss
}

enum CharacterRank: String, Codable {
    case normal, elite
}

enum TriState : String, Codable {
    case inert, waning, strong
    
    func next(stopOnInert: Bool = false) -> Self {
        switch self {
        case .inert: return stopOnInert ? .inert : .strong
        case .waning: return .inert
        case .strong: return .waning
        }
    }
}

fileprivate let hxcRegex = try! NSRegularExpression(pattern: "(\\d+)xC", options: [])

extension MonsterDb.CharacterTemplate {
    struct InitialStats {
        let health: Int
        let move: Int
        let attack: Int
        let range: Int
        let attributes: [MonsterDb.MonsterAttribute]
        let immunities: [MonsterDb.MonsterAttribute]
    }
    
    func initialStats(rank: CharacterRank, gameLevel: Int, gamePlayerCount: Int) -> InitialStats? {
        let health: Int
        let move: Int
        let attack: Int
        let range: Int
        let attributes: [MonsterDb.MonsterAttribute]
        let immunities: [MonsterDb.MonsterAttribute]
        
        switch self {
        case .boss(let boss):
            if rank == .elite {
                return nil // can't have elite bosses
            }
            
            let data = boss.level.first(where: { stats in stats.level == gameLevel })!
            // bosses have things like "8xC" which means "8 x the number of players", so 32 for a 4-player game
        
            let str = data.health
            let matches = hxcRegex.matches(in: str, range: NSRange(str.startIndex..., in: str))
            if matches.count == 1 , let range = Range(matches[0].range(at: 1), in: str), let numInt = Int(str[range]) {
                health = numInt * gamePlayerCount
            } else {
                fatalError("Unexpected boss health value string \"\(str)\"")
            }

            // some bosses have ordinary attack integers
            // others have strings like "3+X" where
            switch data.attack {
            case .simple(let i):
                attack = i
            case .complex(_):
                // TODO: This is only the Dark Rider, which has "3+X" where X is "hexes moved".
                // I'm not entirely sure what that means, but we won't play that level until like 2023 so can leave it for now
                attack = 999
            }
            
            move = data.move
            range = data.range
            attributes = [] // bosses don't have attributes
            immunities = data.immunities
            
        case .monster(let monster):
            let dataParent = monster.level.first(where: { stats in stats.level == gameLevel })!
            let data: MonsterDb.MonsterStats
            switch rank {
            case .normal:
                data = dataParent.normal
            case .elite:
                data = dataParent.elite
            }
            
            health = data.health
            move = data.move
            attack = data.attack
            range = data.range
            attributes = data.attributes
            immunities = [] // monsters don't have immunities
        }
        
        return InitialStats(health: health, move: move, attack: attack, range: range, attributes: attributes, immunities: immunities)
    }
}

// immutable. Class rather than Struct because we copy the whole gamestate above this a lot
class CharacterState {
    // things about the character
    let name: String
    let characterNumber: Int
    let rank: CharacterRank
    
    // current health. Changes over time
    let health: Int
    // current effects (e.g. is it poisoned)
    let effects: [CharacterEffect]
    
    let move: Int
    let range: Int
    
    // builtin max health
    let maxHealth: Int
    
    // builtin attributes that this monster has (e.g. Target 2)
    let attributes: [MonsterDb.MonsterAttribute]
    
    // builtin immunities that this monster has (e.g. Poison)
    let immunities: [MonsterDb.MonsterAttribute]
    
    // game level is not saved, but used to calculate initial stats and attributes based on character template
    init(name: String, characterNumber: Int, rank: CharacterRank, environment: GameEnvironment) {
        self.name = name
        self.characterNumber = characterNumber
        self.rank = rank
        
        let stats = environment.monsterDb
            .find(name: name)
            .initialStats(rank: rank, gameLevel: environment.gameLevel, gamePlayerCount: environment.gamePlayerCount)!
        
        health = stats.health
        effects = []
        
        maxHealth = stats.health
        move = stats.move
        range = stats.range
        attributes = stats.attributes
        immunities = stats.immunities
    }
    
    private init(
        name: String,
        characterNumber: Int,
        rank: CharacterRank,
        health: Int,
        effects: [CharacterEffect],
        maxHealth: Int,
        move: Int,
        range: Int,
        attributes: [MonsterDb.MonsterAttribute],
        immunities: [MonsterDb.MonsterAttribute])
    {
        self.name = name
        self.characterNumber = characterNumber
        self.rank = rank
        self.health = health
        self.effects = effects
        self.maxHealth = maxHealth
        self.move = move
        self.range = range
        self.attributes = attributes
        self.immunities = immunities
    }
    
    func apply(health: Int, effects: [CharacterEffect]) -> CharacterState {
        return .init(
            name: name,
            characterNumber: characterNumber,
            rank: rank,
            health: health,
            effects: effects,
            maxHealth: maxHealth,
            move: move,
            range: range,
            attributes: attributes,
            immunities: immunities)
    }
    
    
        

//    let baseHealth: Int
//    let move: Int
//    let attack: Int
//    let range: Int
//    let attributes: [MonsterDb.MonsterAttribute]
//
//    var currentHealth: Int
}

enum InfusedElementType : String, Equatable, Codable {
    case wind, ice, fire, light, dark, earth
}

struct InfusedElement : Codable {
    // names are not displayed in the UI, only icons; they must match directly to the name of a UIImage
    let type: InfusedElementType
    let state: TriState
}

struct CharacterEffect : Codable {
    let type: MonsterDb.MonsterAttribute
    let state: TriState
}

// things that never change for the duration of the game
class GameEnvironment {
    let monsterDb: MonsterDb
    let gameLevel: Int
    let gamePlayerCount: Int
    
    init(monsterDb: MonsterDb, gameLevel: Int, gamePlayerCount: Int) {
        self.monsterDb = monsterDb
        self.gameLevel = gameLevel
        self.gamePlayerCount = gamePlayerCount
    }
}

// represents the current state of the game. Immutable; we return a new copy of it after each apply.
struct GameState {
    let environment: GameEnvironment
    
    // default start from scratch
    init(environment: GameEnvironment) {
        self.environment = environment
        self.characters = []
        self.elements = [
            InfusedElement(type: .wind, state: .inert),
            InfusedElement(type: .ice, state: .inert),
            InfusedElement(type: .fire, state: .inert),
            InfusedElement(type: .light, state: .inert),
            InfusedElement(type: .dark, state: .inert),
            InfusedElement(type: .earth, state: .inert)
        ]
        self.killCount = 0
        self.history = []
    }
    
    // copy to make a new gamestate; used by Apply
    private init(environment: GameEnvironment, characters: [CharacterState], elements: [InfusedElement], killCount: Int, history: [GameCommand]) {
        self.environment = environment
        self.characters = characters
        self.elements = elements
        self.killCount = killCount
        self.history = history
    }
    
    let killCount: Int
    let characters: [CharacterState]
    let elements: [InfusedElement]
    
    // we store each command that has ever been applied, for serialization and for regenerating old states for undo
    var history: [GameCommand]
    
    // creates a new gamestate by copying the current one. The UI layer can then diff the gamestates and redraw
    func apply(_ command: GameCommand) -> GameState {
        switch command {
        
        case .setElement(let type, let state):
            var elementsCopy = elements
            let targetIdx: Int = elementsCopy.firstIndex(where: { $0.type == type })!
            elementsCopy[targetIdx] = InfusedElement(type: type, state: state)
            return GameState(environment: environment, characters: characters, elements: elementsCopy, killCount: killCount, history: history.appending(command))
        
        case .setElements(let newElements):
            var elementsCopy = elements
            for ne in newElements {
                let targetIdx: Int = elementsCopy.firstIndex(where: { $0.type == ne.type })!
                elementsCopy[targetIdx] = ne
            }
            return GameState(environment: environment, characters: characters, elements: elementsCopy, killCount: killCount, history: history.appending(command))
            
        case .addCharacter(let name, let characterNumber, let rank):
            var charactersCopy = characters
            if let insertionIndex = charactersCopy.firstIndex(where: { $0.characterNumber > characterNumber }) {
                charactersCopy.insert(CharacterState(name: name, characterNumber: characterNumber, rank: rank, environment: environment), at: insertionIndex)
            } else { // goes at the end
                charactersCopy.append(CharacterState(name: name, characterNumber: characterNumber, rank: rank, environment: environment))
            }
            return GameState(environment: environment, characters: charactersCopy, elements: elements,killCount: killCount, history: history.appending(command))
            
        case .addCharacters(let name, let characterNumberAndRanks):
            var charactersCopy = characters
            for (num, rank) in characterNumberAndRanks {
                if let insertionIndex = charactersCopy.firstIndex(where: { $0.characterNumber > num }) {
                    charactersCopy.insert(CharacterState(name: name, characterNumber: num, rank: rank, environment: environment), at: insertionIndex)
                } else { // goes at the end
                    charactersCopy.append(CharacterState(name: name, characterNumber: num, rank: rank, environment: environment))
                }
            }
            return GameState(environment: environment, characters: charactersCopy, elements: elements,killCount: killCount, history: history.appending(command))
            
        case .modifyCharacter(let name, let characterNumber, let health, let effects):
            var charactersCopy = characters
            var newKillCount = killCount
            guard let targetIdx: Int = charactersCopy.firstIndex(where: { $0.characterNumber == characterNumber && $0.name == name }) else {
                return self
            }
            
            if health == 0 { // dead; remove this character
                newKillCount = killCount + 1
                charactersCopy.remove(at: targetIdx)
            } else {
                charactersCopy[targetIdx] = charactersCopy[targetIdx].apply(health: health, effects: effects)
            }
            return GameState(environment: environment, characters: charactersCopy, elements: elements, killCount: newKillCount, history: history.appending(command))
            
        case .modifyCharacters(let name, let modifiedCharacters):
            var charactersCopy = characters
            var newKillCount = killCount
            
            for mod in modifiedCharacters {
                guard let targetIdx: Int = charactersCopy.firstIndex(where: { $0.characterNumber == mod.characterNumber && $0.name == name }) else {
                    return self
                }
                
                if mod.health == 0 { // dead; remove this character
                    newKillCount = killCount + 1
                    charactersCopy.remove(at: targetIdx)
                } else {
                    charactersCopy[targetIdx] = charactersCopy[targetIdx].apply(health: mod.health, effects: mod.effects)
                }
            }
            return GameState(environment: environment, characters: charactersCopy, elements: elements, killCount: newKillCount, history: history.appending(command))
            
        case .removeCharacter(let name, let characterNumber):
            var charactersCopy = characters
            let targetIdx = characters.firstIndex(where: { $0.characterNumber == characterNumber && $0.name == name })!
            charactersCopy.remove(at: targetIdx)
            return GameState(environment: environment, characters: charactersCopy, elements: elements, killCount: killCount - 1, history: history.appending(command))
        }
    }
}

enum GameCommand : Codable {
    // character mutations use name+characterNumber as the primary identifier
    case addCharacter(name: String, characterNumber: Int, rank: CharacterRank)
    case modifyCharacter(name: String, characterNumber: Int, health: Int, effects: [CharacterEffect])
    case removeCharacter(name: String, characterNumber: Int)
    
    // add multiple characters of the same type.
    case addCharacters(name: String, [(characterNumber: Int, rank: CharacterRank)])
    
    // modify multiple characters of the same type
    case modifyCharacters(name: String, [(characterNumber: Int, health: Int, effects: [CharacterEffect])])
    
    // set the state of the given element
    case setElement(type: InfusedElementType, state: TriState)
    
    // set the state of all the elements
    case setElements([InfusedElement])
    
    // MARK: - Codable
    enum CodingKeys: String, CodingKey {
        case type = "type"
        case name = "name"
        case characterNumber = "characterNumber"
        case rank = "rank"
        case health = "health"
        case effects = "effects"
        case characters = "characters"
        case elements = "elements"
        case elementType = "elementType"
        case elementState = "elementState"
    }
    
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let type = try container.decode(String.self, forKey: .type)
        switch type {
        case "addCharacter":
            self = .addCharacter(
                name: try container.decode(String.self, forKey: .name),
                characterNumber: try container.decode(Int.self, forKey: .characterNumber),
                rank: try container.decode(CharacterRank.self, forKey: .rank))
        case "modifyCharacter":
            self = .modifyCharacter(
                name: try container.decode(String.self, forKey: .name),
                characterNumber: try container.decode(Int.self, forKey: .characterNumber),
                health: try container.decode(Int.self, forKey: .health),
                effects: try container.decode([CharacterEffect].self, forKey: .effects))
        case "modifyCharacters":
            var ary = try container.nestedUnkeyedContainer(forKey: .characters)
            var characters = [(characterNumber: Int, health: Int, effects: [CharacterEffect])]()
            while !ary.isAtEnd {
                let el = try ary.nestedContainer(keyedBy: CodingKeys.self)
                characters.append((
                    characterNumber: try el.decode(Int.self, forKey: .characterNumber),
                    health: try el.decode(Int.self, forKey: .health),
                    effects: try el.decode([CharacterEffect].self, forKey: .effects)))
            }
            self = .modifyCharacters(name: try container.decode(String.self, forKey: .name), characters)
        case "removeCharacter":
            self = .removeCharacter(
                name: try container.decode(String.self, forKey: .name),
                characterNumber: try container.decode(Int.self, forKey: .characterNumber))
        case "addCharacters":
            var ary = try container.nestedUnkeyedContainer(forKey: .characters)
            var characters = [(characterNumber: Int, rank: CharacterRank)]()
            while !ary.isAtEnd {
                let el = try ary.nestedContainer(keyedBy: CodingKeys.self)
                characters.append((
                    characterNumber: try el.decode(Int.self, forKey: .characterNumber),
                    rank: try el.decode(CharacterRank.self, forKey: .rank)))
            }
            self = .addCharacters(name: try container.decode(String.self, forKey: .name), characters)
        case "setElement":
            self = .setElement(
                type: try container.decode(InfusedElementType.self, forKey: .elementType),
                state: try container.decode(TriState.self, forKey: .elementState))
            
        case "setElements":
            self = .setElements(
                try container.decode([InfusedElement].self, forKey: .elements))
            
        default: fatalError("Unexpected GameCommand type \(type)")
        }
    }
    
    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .addCharacter(let name, let characterNumber, let rank):
            try container.encode("addCharacter", forKey: .type)
            try container.encode(name, forKey: .name)
            try container.encode(characterNumber, forKey: .characterNumber)
            try container.encode(rank, forKey: .rank)
        
        case .modifyCharacter(let name, let characterNumber, let health, let effects):
            try container.encode("modifyCharacter", forKey: .type)
            try container.encode(name, forKey: .name)
            try container.encode(characterNumber, forKey: .characterNumber)
            try container.encode(health, forKey: .health)
            try container.encode(effects, forKey: .effects)
            
        case .modifyCharacters(let name, let characters):
            try container.encode("modifyCharacters", forKey: .type)
            try container.encode(name, forKey: .name)
            var ary = container.nestedUnkeyedContainer(forKey: .characters)
            for char in characters {
                var el = ary.nestedContainer(keyedBy: CodingKeys.self)
                try el.encode(char.characterNumber, forKey: .characterNumber)
                try el.encode(char.health, forKey: .health)
                try el.encode(char.effects, forKey: .effects)
            }
            
        case .removeCharacter(let name, let characterNumber):
            try container.encode("removeCharacter", forKey: .type)
            try container.encode(name, forKey: .name)
            try container.encode(characterNumber, forKey: .characterNumber)
            
        case .addCharacters(let name, let characters):
            try container.encode("addCharacters", forKey: .type)
            try container.encode(name, forKey: .name)
            var ary = container.nestedUnkeyedContainer(forKey: .characters)
            for char in characters {
                var el = ary.nestedContainer(keyedBy: CodingKeys.self)
                try el.encode(char.characterNumber, forKey: .characterNumber)
                try el.encode(char.rank, forKey: .rank)
            }
            
        case .setElement(let type, let state):
            try container.encode("setElement", forKey: .type)
            try container.encode(type, forKey: .elementType)
            try container.encode(state, forKey: .elementState)
            
        case .setElements(let elements):
            try container.encode("setElements", forKey: .type)
            try container.encode(elements, forKey: .elements)
        }
    }
}

extension Array {
    func appending(_ element: Element) -> Self {
        var copyOfSelf = self
        copyOfSelf.append(element)
        return copyOfSelf
    }
}
