//
//  ViewController.swift
//  GHTracker
//
//  Created by Orion Edwards on 20/02/21.
//

import UIKit
import MiniRxSwift

class ActiveCharacter {
    let name: String
    let characterNumber: Int
    let rank: CharacterRank
    let template: CharacterTemplate
    
    init(name: String, characterNumber: Int, rank: CharacterRank, template: CharacterTemplate) {
        self.name = name
        self.characterNumber = characterNumber
        self.rank = rank
        self.template = template
    }
        
//    let name: String
//    let level: Int
//    let baseHealth: Int
//    let move: Int
//    let attack: Int
//    let range: Int
//    let attributes: [MonsterDb.MonsterAttribute]
//
//    var currentHealth: Int
}

enum CharacterType {
    case monster, boss
}

enum CharacterRank {
    case normal, elite
}

enum CharacterTemplate {
    case monster(MonsterDb.Monster)
    case boss(MonsterDb.Boss)
}

// can be either a monster or a boss
class ActiveCharacterSet {
    let name: String
    let template: CharacterTemplate // when adding new characters to the set, we take stats and info from the template
    
    var characters: [ActiveCharacter] = []
    
    init(name: String, template: CharacterTemplate) {
        self.name = name
        self.template = template
    }
    
    func add(characterNumber: Int, rank: CharacterRank) {
        let insertionIndex = characters.map{ $0.characterNumber }.firstIndex(where: { $0 > characterNumber }) ?? characters.endIndex
        
        let newChar = ActiveCharacter(name: name, characterNumber: characterNumber, rank: rank, template: template)
        
        characters.insert(newChar, at: insertionIndex)
    }
}

class ViewController: UIViewController, UICollectionViewDataSource, UICollectionViewDelegate {
    
    let monsterDb = try! MonsterDb.load()
    
    @IBOutlet weak var _collectionView: UICollectionView!
    
    var activeCharacters: [ActiveCharacterSet] = []
    
    override func viewDidLoad() {
        super.viewDidLoad()
        
        if let flowLayout = _collectionView?.collectionViewLayout as? UICollectionViewFlowLayout {
            let sz = CGSize(width: 200, height: 300)
            flowLayout.estimatedItemSize = sz
            flowLayout.itemSize = sz
        }
        
        let lbSet = ActiveCharacterSet(name: "Living Bones", template: .monster(monsterDb.monsters["Living Bones"]!))
        lbSet.add(characterNumber: 2, rank: .normal)
        lbSet.add(characterNumber: 4, rank: .normal)
        lbSet.add(characterNumber: 5, rank: .elite)
        
        let bgSet = ActiveCharacterSet(name: "Bandit Guard", template: .monster(monsterDb.monsters["Bandit Guard"]!))
        bgSet.add(characterNumber: 1, rank: .elite)
        
        let baSet = ActiveCharacterSet(name: "Bandit Archer", template: .monster(monsterDb.monsters["Bandit Archer"]!))
        baSet.add(characterNumber: 1, rank: .normal)
        baSet.add(characterNumber: 2, rank: .normal)
        baSet.add(characterNumber: 3, rank: .elite)
        baSet.add(characterNumber: 4, rank: .elite)
        baSet.add(characterNumber: 5, rank: .elite)
        baSet.add(characterNumber: 6, rank: .elite)
        
        let isSet = ActiveCharacterSet(name: "Inox Shaman", template: .monster(monsterDb.monsters["Inox Shaman"]!))
        isSet.add(characterNumber: 4, rank: .elite)
        
        let igSet = ActiveCharacterSet(name: "Inox Guard", template: .monster(monsterDb.monsters["Inox Guard"]!))
        igSet.add(characterNumber: 1, rank: .normal)
        igSet.add(characterNumber: 2, rank: .normal)
        igSet.add(characterNumber: 3, rank: .normal)
        igSet.add(characterNumber: 4, rank: .normal)
        igSet.add(characterNumber: 5, rank: .normal)
        igSet.add(characterNumber: 6, rank: .normal)
        igSet.add(characterNumber: 7, rank: .normal)
        igSet.add(characterNumber: 8, rank: .normal)
        igSet.add(characterNumber: 9, rank: .normal)
        
        activeCharacters = [
            isSet, igSet, lbSet, bgSet, baSet
        ]
    }
    
    private func doEndOfTurn(characterSet: ActiveCharacterSet) {
        // TODO remove all the modifiers that wear off e.g. Immobilize
    }
    
    // MARK: - CollectionView processing
    
    func collectionView(_ collectionView: UICollectionView, viewForSupplementaryElementOfKind kind: String, at indexPath: IndexPath) -> UICollectionReusableView {
        guard let sectionHeader = collectionView.dequeueReusableSupplementaryView(ofKind: kind, withReuseIdentifier: "SectionHeader", for: indexPath) as? SectionHeader else {
            return UICollectionReusableView()
        }
        let acs = activeCharacters[indexPath.section]
        sectionHeader.attach(characterSet: acs, subscriber: doEndOfTurn)
        return sectionHeader
    }
    
    func numberOfSections(in collectionView: UICollectionView) -> Int {
        activeCharacters.count
    }
    
    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        activeCharacters[section].characters.count
    }
        
    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        guard let cell = collectionView.dequeueReusableCell(withReuseIdentifier: "CharacterCell", for: indexPath) as? CharacterCell else {
            fatalError("wrong type for CharacterCell")
        }
        
        let acs = activeCharacters[indexPath.section]
        let c = acs.characters[indexPath.row]
        
        cell.attach(character: c)
        
        return cell
    }
    
    // MARK: - Navigation
    
    override func prepare(for segue: UIStoryboardSegue, sender: Any?) {
        if let targetNav = segue.destination as? UINavigationController, let target = targetNav.children.first as? AddCharacterTableViewController {
            target.monsterDb = self.monsterDb
        }
    }
}

class SectionHeader: UICollectionReusableView {
    private var characterSet: ActiveCharacterSet? = nil
    private let currentEndOfTurnSubscriber = SerialDisposable()
    private let endOfTurn = PublishSubject<ActiveCharacterSet>()
    
    @IBOutlet private weak var sectionHeaderlabel: UILabel!
    @IBAction private func doEndOfTurn(_ sender: Any) {
        if let cs = characterSet {
            endOfTurn.onNext(cs)
        }
    }
    
    func attach(characterSet: ActiveCharacterSet, subscriber: @escaping (ActiveCharacterSet) -> ()) {
        self.characterSet = characterSet
        currentEndOfTurnSubscriber.disposable = self.endOfTurn.subscribe(onNext: subscriber)
        
        self.sectionHeaderlabel.text = characterSet.name
    }
}

class CharacterCell : UICollectionViewCell {
    @IBOutlet private weak var _portraitView: RoundedCornerImageView!
    @IBOutlet private weak var _characterNumberLabel: UILabel!
    @IBOutlet private weak var _healthLabel: UILabel!
    
    @IBAction private func minusHealth(_ sender: Any) {
    }
    
    @IBAction private func plusHealth(_ sender: Any) {
    }
    
    private var character: ActiveCharacter? = nil
    
    // Note: Images in the asset catalog must match the monster name e.g. "Bandit Guard"
    func attach(character: ActiveCharacter) {
        self.character = character
        
        _portraitView.image = UIImage(named: character.name)
        _characterNumberLabel.text = "\(character.characterNumber)"
    }
}

