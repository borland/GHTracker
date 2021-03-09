//
//  ViewController.swift
//  GHTracker
//
//  Created by Orion Edwards on 20/02/21.
//

import UIKit
import MiniRxSwift

// the game engine doesn't care about grouping things, but we group them in the UI because it looks nice
class CharacterGroup {
    let name: String
    
    var characters: [CharacterState] = []
    
    init(name: String) {
        self.name = name
    }
}

protocol AddCharacterDelegate : class {
    func addCharacters(name: String, _ args: [(characterNumber: Int, rank: CharacterRank)])
}

class ViewController: UIViewController, UICollectionViewDataSource, UICollectionViewDelegate, AddCharacterDelegate {
    
    let monsterDb = try! MonsterDb.load()
    
    @IBOutlet weak var _collectionView: UICollectionView!
    
    var gameState: GameState? = nil
    var activeGroups: [CharacterGroup] = []
    
    override func viewDidLoad() {
        super.viewDidLoad()
        
        if let flowLayout = _collectionView?.collectionViewLayout as? UICollectionViewFlowLayout {
            let sz = CGSize(width: 120, height: 300)
            flowLayout.estimatedItemSize = sz
            flowLayout.itemSize = sz
        }
        
        let env = GameEnvironment(monsterDb: monsterDb, gameLevel: 0, gamePlayerCount: 4)
        let state =
            GameState(environment: env)
            .apply(.addCharacters(name: "Living Bones", [(characterNumber: 2, rank: .normal), (characterNumber: 5, rank: .elite)]))
            
//            .apply(.addCharacter(name: "Bandit Guard", characterNumber: 1, rank: .elite))
//            
//            .apply(.addCharacters(name: "Bandit Archer", [
//                (characterNumber: 1, rank: .normal),
//                (characterNumber: 3, rank: .elite),
//                (characterNumber: 5, rank: .elite),
//                (characterNumber: 6, rank: .elite)
//            ]))
//            
            .apply(.addCharacter(name: "Inox Shaman", characterNumber: 4, rank: .elite))
        
        gameState = state
        updateUi(gameState: state)
    }
    
    func addCharacters(name: String, _ args: [(characterNumber: Int, rank: CharacterRank)]) {
        guard let prevState = gameState else { return }
        
        let state = prevState.apply(.addCharacters(name: name, args))
        updateUi(gameState: state)
        self.gameState = state
    }
    
    // diffs what we have in the UI against the gamestate, and adds/removes collection view cells as needed
    func updateUi(gameState: GameState) {
        // currently just crappily does reloadData
        var groups = [CharacterGroup]()
        
        for char in gameState.characters {
            let group: CharacterGroup
            if let s = groups.first(where: { $0.name == char.name }) {
                group = s
            } else {
                group = CharacterGroup(name: char.name)
                groups.append(group)
            }
            
            group.characters.append(char)
        }
        
        groups.sort { (a, b) in a.name < b.name }
        
        activeGroups = groups
        
        _collectionView.reloadData()
    }
    
    private func doEndOfTurn(characterSet: CharacterGroup) {
        // TODO remove all the modifiers that wear off e.g. Immobilize
    }
    
    // MARK: - CollectionView processing
    
    func collectionView(_ collectionView: UICollectionView, viewForSupplementaryElementOfKind kind: String, at indexPath: IndexPath) -> UICollectionReusableView {
        guard let sectionHeader = collectionView.dequeueReusableSupplementaryView(ofKind: kind, withReuseIdentifier: "SectionHeader", for: indexPath) as? SectionHeader else {
            return UICollectionReusableView()
        }
        let acs = activeGroups[indexPath.section]
        sectionHeader.attach(characterSet: acs, subscriber: doEndOfTurn)
        return sectionHeader
    }
    
    func numberOfSections(in collectionView: UICollectionView) -> Int {
        activeGroups.count
    }
    
    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        activeGroups[section].characters.count
    }
        
    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        guard let cell = collectionView.dequeueReusableCell(withReuseIdentifier: "CharacterCell", for: indexPath) as? CharacterCell else {
            fatalError("wrong type for CharacterCell")
        }
        
        let acs = activeGroups[indexPath.section]
        let c = acs.characters[indexPath.row]
        
        cell.attach(character: c)
        
        return cell
    }
    
    // MARK: - Navigation
    
    override func prepare(for segue: UIStoryboardSegue, sender: Any?) {
        if let targetNav = segue.destination as? UINavigationController, let target = targetNav.children.first as? AddCharacterTableViewController {
            target.monsterDb = self.monsterDb
            target.delegate = self
        }
    }
}

class SectionHeader: UICollectionReusableView {
    private var characterSet: CharacterGroup? = nil
    private let currentEndOfTurnSubscriber = SerialDisposable()
    private let endOfTurn = PublishSubject<CharacterGroup>()
    
    @IBOutlet private weak var sectionHeaderlabel: UILabel!
    @IBAction private func doEndOfTurn(_ sender: Any) {
        if let cs = characterSet {
            endOfTurn.onNext(cs)
        }
    }
    
    func attach(characterSet: CharacterGroup, subscriber: @escaping (CharacterGroup) -> ()) {
        self.characterSet = characterSet
        currentEndOfTurnSubscriber.disposable = self.endOfTurn.subscribe(onNext: subscriber)
        
        self.sectionHeaderlabel.text = characterSet.name
    }
}

class CharacterCell : UICollectionViewCell {
    @IBOutlet private weak var _portraitView: RoundedCornerImageView!
    @IBOutlet private weak var _characterNumberLabel: UILabel!
    @IBOutlet private weak var _characterNumberBackground: RoundedCornerView!
    @IBOutlet private weak var _healthLabel: UILabel!
    
    @IBAction private func minusHealth(_ sender: Any) {
    }
    
    @IBAction private func plusHealth(_ sender: Any) {
    }
    
    private var character: CharacterState? = nil
    
    // Note: Images in the asset catalog must match the monster name e.g. "Bandit Guard"
    func attach(character: CharacterState) {
        self.character = character
        
        _portraitView.image = UIImage(named: character.name)
        _characterNumberLabel.text = "\(character.characterNumber)"
        switch character.rank {
        case .normal:
            _characterNumberBackground.backgroundColor = .white
        case .elite:
            _characterNumberBackground.backgroundColor = UIColor(named: "EliteColor")
        }
    }
}

