//
//  AddCharacterViewController.swift
//  GHTracker
//
//  Created by Orion Edwards on 7/03/21.
//

import UIKit
import MiniRxSwift

class AddCharacterTableViewController : UITableViewController {
    var gameState: GameState! = nil // assigned in prepareForSegue by parent
    weak var delegate: AddCharacterDelegate? = nil
    
    private var resultsTableController: AddCharacterResultsTableController!
    
    private var recentMonsters: [String] = []
    private var availableMonsters: [String] = []
    // no point having recentBosses because you only add one per level for the most part
    private var availableBosses: [String] = []
    
    override func viewDidLoad() {
        super.viewDidLoad()
        
        resultsTableController = self.storyboard?.instantiateViewController(withIdentifier: "AddCharacterResultsTableController") as? AddCharacterResultsTableController
        
        definesPresentationContext = true
        
        let monsterDb = gameState.environment.monsterDb
        
        availableMonsters = monsterDb.monsters.keys.sorted()
        availableBosses = monsterDb.bosses.keys.sorted()
        
        // run through the game history, and shift any monsters we've added out of availableMonsters into recentMonsters
        for cmd in gameState.history {
            switch cmd {
            case GameCommand.addCharacters(name: let charName, _) where availableMonsters.contains(charName):
                availableMonsters.removeAll { $0 == charName }
                recentMonsters.append(charName)
            default:
                break
            }
        }
        recentMonsters.sort()
    }
    
    // MARK: - UITableViewController
    
    override func numberOfSections(in tableView: UITableView) -> Int {
        (recentMonsters.count > 0 ? 1 : 0) // conditionally recent monsters if it's not empty
        + 2 // monsters and bosses
    }
    
    override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        let sectionOffset = (recentMonsters.count > 0 ? 1 : 0)
        
        switch section - sectionOffset {
        case -1: return "Recent"
        case 0: return "Monsters"
        case 1: return "Bosses"
        default: fatalError("Only 2 or 3 sections")
        }
    }
    
    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        let sectionOffset = (recentMonsters.count > 0 ? 1 : 0)
        
        switch section - sectionOffset {
        case -1: return recentMonsters.count
        case 0: return availableMonsters.count
        case 1: return availableBosses.count
        default: fatalError("Only two sections")
        }
    }
    
    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        guard let cell = tableView.dequeueReusableCell(withIdentifier: "AddCharacterCell") as? AddCharacterCell else {
            fatalError("Wrong cell type")
        }
        let sectionOffset = (recentMonsters.count > 0 ? 1 : 0)
        
        let targetCharacter: String
        switch indexPath.section - sectionOffset {
        case -1:
            cell.type = .monster
            targetCharacter = recentMonsters[indexPath.row]
        case 0:
            cell.type = .monster
            targetCharacter = availableMonsters[indexPath.row]
        case 1:
            cell.type = .boss
            targetCharacter = availableBosses[indexPath.row]
        default: fatalError("Only two sections")
        }
        
        cell.name = targetCharacter
        cell._label.text = targetCharacter
        cell._imageView.image = UIImage(named: targetCharacter)
        return cell
    }
    
    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        let sectionOffset = (recentMonsters.count > 0 ? 1 : 0)
        switch indexPath.section - sectionOffset {
        case -1, 0: // monsters, go and select how many
            let senderCell = tableView.cellForRow(at: indexPath)
            performSegue(withIdentifier: "SelectMonsterNumbersSegue", sender: senderCell)
        case 1: // boss: just add one
            let targetCharacter = availableBosses[indexPath.row]
            delegate?.addCharacters(name: targetCharacter, [AddCharacterInfo(characterNumber: 1, rank: .normal, isSummon: false)])
            dismiss(animated: true, completion: nil)
        default: fatalError("Only two sections")
        }
        
    }
    
    // MARK: - Navigation
    
    override func prepare(for segue: UIStoryboardSegue, sender: Any?) {
        if let senderCell = sender as? AddCharacterCell,
            let targetVc = segue.destination as? AddCharacterRankAndNumberViewController {
            
            targetVc.delegate = self.delegate
            targetVc.gameState = gameState
            targetVc.characterName = senderCell.name!
            targetVc.characterType = senderCell.type!
        }
    }
}

class AddCharacterCell : UITableViewCell {
    var name: String? = nil
    var type: CharacterType? = nil
    
    @IBOutlet weak var _imageView: RoundedCornerImageView!
    @IBOutlet weak var _label: UILabel!
}

// extra VC for search results
class AddCharacterResultsTableController : UITableViewController {
   
}

struct AddCharacterState {
    let characterNumber: Int
    let rank: CharacterRank?
}

class AddCharacterRankAndNumberViewController : UITableViewController {
    var _summonTypeCell : AddCharacterSummonTypeCell!
    
    // assigned by caller in prepareForSegue
    weak var delegate: AddCharacterDelegate? = nil
    var gameState: GameState!
    var characterType: CharacterType = .monster
    var characterName: String = ""
    
    var numbers: [AddCharacterState] = []
    
    override func viewDidLoad() {
        navigationItem.title = "Add \(characterName)"
            
        let existingNumbers = gameState.characters.filter { $0.name == characterName }.map { $0.characterNumber }
        
        switch characterType {
        case .monster:
            let monsterDb = gameState.environment.monsterDb
            guard let n = monsterDb.monsters[characterName]?.count else { fatalError() }
            
            numbers = Array(1...n)
                .filter { !existingNumbers.contains($0) }
                .map { AddCharacterState(characterNumber: $0, rank: nil) }
            
        case .boss:
            numbers = [1]
                .filter { !existingNumbers.contains($0) }
                .map { AddCharacterState(characterNumber: $0, rank: nil) }
        }
        
        _summonTypeCell = tableView.dequeueReusableCell(withIdentifier: "AddCharacterSummonTypeCell") as? AddCharacterSummonTypeCell
    }
    
    @IBAction func addCharacters(_ sender: Any) {
        let isSummon = _summonTypeCell.isSummoned
        
        let characters = numbers
            .filter{ $0.rank != nil }
            .map { AddCharacterInfo(characterNumber: $0.characterNumber, rank: $0.rank!, isSummon: isSummon) }
        
        delegate?.addCharacters(name: characterName, characters)
        
        dismiss(animated: true, completion: nil)
    }
    
    override func numberOfSections(in tableView: UITableView) -> Int {
        2
    }
    
    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        switch section {
        case 0:
            return numbers.count
        default:
            return 1
        }
    }
    
    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        switch indexPath.section {
        case 0:
            guard let cell = tableView.dequeueReusableCell(withIdentifier: "AddCharacterRankAndNumberCell") as? AddCharacterRankAndNumberCell else {
                fatalError("Wrong cell type")
            }
            
            let s = numbers[indexPath.row]
            cell.attach(characterNumber: s.characterNumber) { [weak self] (updated) in
                guard let this = self else { return }
                if let idx = this.numbers.firstIndex(where: { $0.characterNumber == updated.characterNumber }) {
                    this.numbers[idx] = updated // write to backing store
                }
            }
            
            return cell
        case 1:
            return _summonTypeCell
            
        default:
            fatalError("Only two sections")
        }
    }
}

class AddCharacterRankAndNumberCell : UITableViewCell {
    private var characterNumber: Int = 0
    private let currentChangeSubscriber = SerialDisposable()
    private let changed = PublishSubject<AddCharacterState>()
    
    @IBOutlet weak var _characterNumberLabel: UILabel!
    @IBOutlet weak var _characterRankSelector: UISegmentedControl!
    
    @IBAction func characterRankDidChange(_ sender: Any) {
        let rank: CharacterRank?
        switch _characterRankSelector.selectedSegmentIndex {
        case 0: rank = nil
        case 1: rank = .normal
        case 2: rank = .elite
        default: fatalError("more than 3 segments?")
        }
        
        changed.onNext(AddCharacterState(characterNumber: characterNumber, rank: rank))
    }
    
    func attach(characterNumber: Int, subscriber: @escaping (AddCharacterState) -> ()) {
        self.characterNumber = characterNumber
        currentChangeSubscriber.disposable = self.changed.subscribe(onNext: subscriber)
        
        self._characterNumberLabel.text = "\(characterNumber)"
    }
}

class AddCharacterSummonTypeCell : UITableViewCell {
    @IBOutlet weak var _isSummonedSwitch: UISwitch!
    
    var isSummoned: Bool {
        return _isSummonedSwitch.isOn
    }
}

