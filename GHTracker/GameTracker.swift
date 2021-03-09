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

enum CharacterRank {
    case normal, elite
}

enum ElementState {
    case inert, waning, strong
}

enum CharacterTemplate {
    case monster(MonsterDb.Monster)
    case boss(MonsterDb.Boss)
}

extension CharacterTemplate {
    static let hxcRegex = try! NSRegularExpression(pattern: "(\\d+)xC", options: [])
    
    struct InitialStats {
        let health: Int
        let move: Int
        let attack: Int
        let range: Int
        let attributes: [MonsterDb.MonsterAttribute]
        let immunities: [MonsterDb.MonsterAttribute]
    }
    
    func initialStats(rank: CharacterRank, gameLevel: Int, gamePlayerCount: Int) -> InitialStats {
        let health: Int
        let move: Int
        let attack: Int
        let range: Int
        let attributes: [MonsterDb.MonsterAttribute]
        let immunities: [MonsterDb.MonsterAttribute]
        
        switch self {
        case .boss(let boss):
            let data = boss.level.first(where: { stats in stats.level == gameLevel })!
            // bosses have things like "8xC" which means "8 x the number of players", so 32 for a 4-player game
        
            let str = data.health
            let matches = CharacterTemplate.hxcRegex.matches(in: str, range: NSRange(str.startIndex..., in: str))
            if matches.count == 1 , let range = Range(matches[0].range, in: str), let numInt = Int(str[range]) {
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
    let health: Int
    let move: Int
    let range: Int
    let attributes: [MonsterDb.MonsterAttribute]
    let immunities: [MonsterDb.MonsterAttribute]
    
    // game level is not saved, but used to calculate initial stats and attributes based on character template
    init(name: String, characterNumber: Int, rank: CharacterRank, environment: GameEnvironment) {
        self.name = name
        self.characterNumber = characterNumber
        self.rank = rank
        
        let template: CharacterTemplate
        // we can do this because monsters and bosses are guaranteed to have different names
        if let foundMonster = environment.monsterDb.monsters[name] {
            template = .monster(foundMonster)
        } else if let foundBoss = environment.monsterDb.bosses[name] {
            template = .boss(foundBoss)
        } else {
            fatalError("Can't find \(name)")
        }
        
        // TODO do we need to stash the template? maybe not?
        // self.template = template
        
        // set the initial health
        let stats = template.initialStats(rank: rank, gameLevel: environment.gameLevel, gamePlayerCount: environment.gamePlayerCount)
        
        health = stats.health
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
        move: Int,
        range: Int,
        attributes: [MonsterDb.MonsterAttribute],
        immunities: [MonsterDb.MonsterAttribute])
    {
        self.name = name
        self.characterNumber = characterNumber
        self.rank = rank
        self.health = health
        self.move = move
        self.range = range
        self.attributes = attributes
        self.immunities = immunities
    }
    
    func apply(addHealth: Int, addAttributes: [MonsterDb.MonsterAttribute], removeAttributes:[MonsterDb.MonsterAttribute]) -> CharacterState {
        var newAttributes = attributes
        for a in addAttributes {
            newAttributes.append(a)
        }
        for r in removeAttributes {
            newAttributes.removeAll(where: {$0 == r})
        }
        
        return .init(
            name: name,
            characterNumber: characterNumber,
            rank: rank,
            health: health + addHealth,
            move: move,
            range: range,
            attributes: newAttributes,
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

enum InfusedElementType : String, Equatable {
    case wind, ice, fire, light, dark, earth
}

struct InfusedElement {
    // names are not displayed in the UI, only icons; they must match directly to the name of a UIImage
    let type: InfusedElementType
    let state: ElementState
}

// instructions to partially update the CollectionView in response to an apply.
// you can always ignore these and reload the whole collectionview (e.g. when doing an Undo)
enum DisplayCommand {
    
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
    }
    
    // copy to make a new gamestate
    private init(environment: GameEnvironment, characters: [CharacterState], elements: [InfusedElement]) {
        self.environment = environment
        self.characters = characters
        self.elements = elements
    }
    
    let characters: [CharacterState]
    let elements: [InfusedElement]
    
    // creates a new gamestate by copying the current one. The UI layer can then diff the gamestates and redraw
    func apply(_ command: GameCommand) -> GameState {
        switch command {
        
        case .setElement(let type, let state):
            var elementsCopy = elements
            let targetIdx: Int = elementsCopy.firstIndex(where: { $0.type == type })!
            elementsCopy[targetIdx] = InfusedElement(type: type, state: state)
            return GameState(environment: environment, characters: characters, elements: elementsCopy)
            
            
        case .addCharacter(let name, let characterNumber, let rank):
            var charactersCopy = characters
            charactersCopy.append(CharacterState(name: name, characterNumber: characterNumber, rank: rank, environment: environment))
            return GameState(environment: environment, characters: charactersCopy, elements: elements)
            
        case .addCharacters(let name, let characterNumberAndRanks):
            var charactersCopy = characters
            for (num, rank) in characterNumberAndRanks {
                charactersCopy.append(CharacterState(name: name, characterNumber: num, rank: rank, environment: environment))
            }
            return GameState(environment: environment, characters: charactersCopy, elements: elements)
            
        case .modifyCharacter(let name, let characterNumber, let addHealth, let addAttributes, let removeAttributes):
            var charactersCopy = characters
            let targetIdx: Int = charactersCopy.firstIndex(where: { $0.characterNumber == characterNumber && $0.name == name })!
            
            charactersCopy[targetIdx] = charactersCopy[targetIdx].apply(addHealth: addHealth, addAttributes: addAttributes, removeAttributes: removeAttributes)
            return GameState(environment: environment, characters: charactersCopy, elements: elements)
            
            
        case .removeCharacter(let name, let characterNumber):
            var charactersCopy = characters
            let targetIdx = characters.firstIndex(where: { $0.characterNumber == characterNumber && $0.name == name })!
            charactersCopy.remove(at: targetIdx)
            return GameState(environment: environment, characters: charactersCopy, elements: elements)
        }
    }
}

enum GameCommand {
    // character mutations use name+characterNumber as the primary identifier
    case addCharacter(name: String, characterNumber: Int, rank: CharacterRank)
    case modifyCharacter(name: String, characterNumber: Int, addHealth: Int, addAttributes: [MonsterDb.MonsterAttribute], removeAttributes:[MonsterDb.MonsterAttribute])
    case removeCharacter(name: String, characterNumber: Int)
    
    // add multiple characters of the same type. Can't mutate in bulk though
    case addCharacters(name: String, [(characterNumber: Int, rank: CharacterRank)])
    
    // set the state of the given element
    case setElement(type: InfusedElementType, state: ElementState)
}

