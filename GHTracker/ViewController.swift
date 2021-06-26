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
    let template: MonsterDb.CharacterTemplate
    
    var characters: [CharacterState] = []
    
    // creates a new group when the first character is added
    init(name: String, template: MonsterDb.CharacterTemplate) {
        self.name = name
        self.template = template
    }
}

protocol AddCharacterDelegate : AnyObject {
    func addCharacters(name: String, _ args: [AddCharacterInfo])
}

// helper
func rotateEffects(_ effectTypes: [MonsterDb.MonsterAttribute], inCollection: [CharacterEffect], stopOnInert: Bool = false) -> [CharacterEffect] {
    var newEffects = inCollection
    
    for effectType in effectTypes {
        if let targetIdx = newEffects.firstIndex(where: { $0.type == effectType }) { // we found it in the array; update or remove
            let target = newEffects[targetIdx]
                    
            var nextState = target.state.next(stopOnInert: stopOnInert)
            if (effectType == .poison || effectType == .wound) && stopOnInert {  // poison and wound don't go away on end of turn, only when you click them
                nextState = nextState.next(stopOnInert: stopOnInert)
            }
            
            if nextState == .inert {
                newEffects.remove(at: targetIdx)
            } else {
                newEffects[targetIdx] = CharacterEffect(type: effectType, state: nextState)
            }
        } else if !stopOnInert { // missing from the array, it must have been inert, moving to strong
            newEffects.append(CharacterEffect(type: effectType, state: .strong))
        }
    }
    return newEffects
}

class ViewController: UIViewController, UICollectionViewDataSource, UICollectionViewDelegate, UICollectionViewDelegateFlowLayout, UICollectionViewDragDelegate, UICollectionViewDropDelegate, AddCharacterDelegate, NewGameDelegate {
    
    let monsterDb = try! MonsterDb.load()
    
    @IBOutlet weak var _navigationBar: UINavigationBar!
    @IBOutlet weak var _collectionView: UICollectionView!
    @IBOutlet weak var _scenarioLevelHint: UIView!
    @IBOutlet weak var _scenarioLevelHintText: UILabel!
    @IBOutlet weak var _killCountLabel: UILabel!
    
    @IBOutlet weak var _elementAir: ElementImageView!
    @IBOutlet weak var _elementIce: ElementImageView!
    @IBOutlet weak var _elementFire: ElementImageView!
    @IBOutlet weak var _elementLight: ElementImageView!
    @IBOutlet weak var _elementDark: ElementImageView!
    @IBOutlet weak var _elementEarth: ElementImageView!
    
    @IBOutlet weak var _entityOrderCollectionView: UICollectionView!
    
    let ioQueue = DispatchQueue(label: "ioQueue")
    
    var gameState: GameState? = nil {
        didSet {
            let newState = gameState
            ioQueue.async {
                self.saveGameState(newState)
            }
            if let g = gameState {
                updateUi(gameState: g)
            } else {
                clearUi()
            }
        }
    }
    // all the monsters
    var activeGroups: [CharacterGroup] = []
    
    // the bottom toolbar with draggable order.
    // gameState feeds into this with  gs.environment.gamePlayerClasses.count + activeGroups.count
    var orderedEntities: [OrderedEntityInfo] = []
    
    override func viewDidLoad() {
        super.viewDidLoad()
        
        _elementAir.baseImageName = "air";
        _elementIce.baseImageName = "ice";
        _elementFire.baseImageName = "fire";
        _elementLight.baseImageName = "light";
        _elementDark.baseImageName = "dark";
        _elementEarth.baseImageName = "earth";
        
        _entityOrderCollectionView.dragInteractionEnabled = true
        _entityOrderCollectionView.dragDelegate = self
        _entityOrderCollectionView.dropDelegate = self
        
        _entityOrderCollectionView.gestureRecognizers?.forEach { (recognizer) in
            if let longPressRecognizer = recognizer as? UILongPressGestureRecognizer {
                longPressRecognizer.minimumPressDuration = 0.05
            }
        }
        
        let state: GameState?
        
        if let restoredState = ioQueue.sync(execute: { loadGameState(monsterDb: monsterDb) }) {
            let env = restoredState.environment
            _navigationBar.topItem?.title = "\(env.gamePlayerClasses.count) Players, Scenario Level \(env.gameLevel)"
            state = restoredState
        } else {
            state = nil
        }

        self.gameState = state
    }
    
    @IBAction func onElementTapped(_ sender: UITapGestureRecognizer) {
        guard let gs = gameState else { return }
        
        func rotateState(elementType: InfusedElementType) {
            let target = gs.elements.first(where: { $0.type == elementType })!
            gameState = gs.apply(.setElement(type: elementType, state: target.state.next()))
        }
        
        let point = sender.location(in: sender.view!)
        let tappedView = sender.view!.hitTest(point, with: nil)
        
        switch tappedView {
        case _elementAir:
            rotateState(elementType: .wind)
        case _elementIce:
            rotateState(elementType: .ice)
        case _elementFire:
            rotateState(elementType: .fire)
        case _elementLight:
            rotateState(elementType: .light)
        case _elementDark:
            rotateState(elementType: .dark)
        case _elementEarth:
            rotateState(elementType: .earth)
        default:
            break // clicked outside of one of our views, do nothing
        }
    }
    
    @IBAction func onElementEndTurn(_ sender: Any) {
        guard let gs = gameState else { return }
        
        var nextElementStates: [InfusedElement] = []
        
        for t in gs.elements {
            nextElementStates.append(InfusedElement(type: t.type, state: t.state.next(stopOnInert: true)))
        }
        
        gameState = gs.apply(.setElements(nextElementStates))
    }
    
    @IBAction func onUndo(_ sender: Any) {
        guard let gs = gameState else { return }
        var history = gs.history
        history.removeLast() // drop the last command
        
        if history.isEmpty { // we wound back to before the game started
            _navigationBar.topItem?.title = "GH Tracker"
            gameState = nil
        } else {
            // create a new gamestate from scratch, and replay every command EXCEPT the first one
            var nextGame = GameState(environment: gs.environment)
            for cmd in history {
                nextGame = nextGame.apply(cmd)
            }
            gameState = nextGame
        }
    }
    
    func onNewGame(gameLevel: Int, gamePlayerClasses: [String]) {
        // assigning gameState will save so there's no going back
        _navigationBar.topItem?.title = "\(gamePlayerClasses.count) Players, Scenario Level \(gameLevel)"
        activeGroups = []
        orderedEntities = []
        self.gameState = GameState(
            environment: GameEnvironment(monsterDb: monsterDb, gameLevel: gameLevel, gamePlayerClasses: gamePlayerClasses))
    }
    
    struct SerializedGameState : Codable {
        // can't serialize the monster DB reference
        let gameLevel: Int
        let gamePlayerClasses: [String]
        let history: [GameCommand]
    }
    
    var targetFile: URL {
        let docsDir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        return docsDir.appendingPathComponent("gameState.json", isDirectory: false)
    }
    
    // builds the environment as well
    func loadGameState(monsterDb: MonsterDb) -> GameState? {
        let jf = targetFile
        do {
            let data = try Data(contentsOf: jf)
            let s = try JSONDecoder().decode(SerializedGameState.self, from: data)
            
            let env = GameEnvironment(monsterDb: monsterDb, gameLevel: s.gameLevel, gamePlayerClasses: s.gamePlayerClasses)
            var gs = GameState(environment: env)
            for h in s.history {
                gs = gs.apply(h)
            }
            
            return gs
        } catch let err {
            print(err)
            return nil
        }
    }
    
    func saveGameState(_ gameState: GameState?) {
        let data: Data?
        
        if let gs = gameState {
            let s = SerializedGameState(
                gameLevel: gs.environment.gameLevel,
                gamePlayerClasses: gs.environment.gamePlayerClasses,
                history: gs.history)
            
            do {
                data = try JSONEncoder().encode(s)
            } catch let err {
                print(err)
                data = nil
            }
        } else {
            data = nil
        }
        
        do {
            let jf = targetFile
            if let d = data {
                try d.write(to: jf)
            } else { // nil means clear the data
                try FileManager.default.removeItem(at: jf)
            }
        } catch let err {
            print(err)
        }
    }
    
    func addCharacters(name: String, _ args: [AddCharacterInfo]) {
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
            if let s = groups.first(where: { $0.name == char.name }) {
                s.characters.append(char)
            } else {
                let s = CharacterGroup(name: char.name, template: monsterDb.find(name: char.name))
                s.characters.append(char)
                groups.append(s)
            }
        }
        
        groups.sort { (a, b) in a.name < b.name }
        
        activeGroups = groups
        
        _collectionView.reloadData()
        
        for es in gameState.elements {
            switch es.type {
            case .wind: _elementAir.setState(es.state)
            case .ice: _elementIce.setState(es.state)
            case .fire: _elementFire.setState(es.state)
            case .light: _elementLight.setState(es.state)
            case .dark: _elementDark.setState(es.state)
            case .earth: _elementEarth.setState(es.state)
            }
        }
        
        _killCountLabel.text = "Killed: \(gameState.killCount)"
        
        // bottom bar
        if orderedEntities.count == 0 {
            // must be first load, ram all the player icons in
            for p in gameState.environment.gamePlayerClasses {
                guard let def = PlayerClassDefinition.lookup[p] else { continue }
                orderedEntities.append(OrderedEntityInfo(imageName: def.key, color: def.color, kind: .player))
            }
//            _entityOrderCollectionView.insertItems(at: (0..<gameState.environment.gamePlayerClasses.count).map { i in IndexPath(row: i, section: 0)})
        }

        // add any new groups to orderedEntities
        for g in groups {
            if !orderedEntities.contains(where: { oie in oie.imageName == g.name }) {
                // we haven't seen this before
                orderedEntities.append(OrderedEntityInfo(imageName: g.name, color: .black, kind: .monster))
//                _entityOrderCollectionView.insertItems(at: [IndexPath(row: orderedEntities.count-1, section: 0)])
            }
        }
        // remove any monsters that may now be killed
        for e in orderedEntities.filter({ fe in fe.kind == .monster }) {
            if !groups.contains(where: {g in g.name == e.imageName}) {
                orderedEntities.removeAll(where: {ee in e.imageName == ee.imageName})
            }
        }
        _entityOrderCollectionView.reloadData()
        
        
        // if we have no monsters, show the scenario level hint
//        You are playing Scenario Level 2
//        Monsters are level 2
//        Each Coin gives you 2 Gold
//        Trap Damage is 4
//        Bonus Experience is 8
        if activeGroups.count == 0 {
            _scenarioLevelHint.isHidden = false
            
            let fontSize = _scenarioLevelHintText.font.pointSize
            let boldDescriptor = _scenarioLevelHintText.font.fontDescriptor.withSymbolicTraits(.traitBold)!
            let boldFont = UIFont(descriptor: boldDescriptor, size: fontSize)
            
            let txt = NSMutableAttributedString()
            txt.append(NSAttributedString(string: "\nYou are playing Scenario Level "))
            txt.append(NSAttributedString(string: "\(gameState.environment.gameLevel)", attributes: [.foregroundColor: UIColor(hex: 0x28373B), .font: boldFont]))
            
            txt.append(NSAttributedString(string: "\nMonsters are level "))
            txt.append(NSAttributedString(string: "\(gameState.environment.gameLevel)", attributes: [.foregroundColor: UIColor(hex: 0x28373B), .font: boldFont]))
            
            txt.append(NSAttributedString(string: "\nCoins are worth "))
            txt.append(NSAttributedString(string: "\(goldConversion(gameState.environment.gameLevel))", attributes: [.foregroundColor: UIColor(hex: 0xF3AF12), .font: boldFont]))
            txt.append(NSAttributedString(string: " gold"))
            
            txt.append(NSAttributedString(string: "\nTrap Damage is "))
            txt.append(NSAttributedString(string: "\(trapDamageConversion(gameState.environment.gameLevel))", attributes: [.foregroundColor: UIColor(hex: 0x502016), .font: boldFont]))
            
            txt.append(NSAttributedString(string: "\nBonus Experience is "))
            txt.append(NSAttributedString(string: "\(bonusExpConversion(gameState.environment.gameLevel))", attributes: [.foregroundColor: UIColor(hex: 0x2A7ABF), .font: boldFont]))
            
            _scenarioLevelHintText.attributedText = txt
        } else {
            _scenarioLevelHintText.attributedText = nil
            _scenarioLevelHint.isHidden = true
        }
    }
    
    func clearUi() {
        if activeGroups.isEmpty {
            return // double-clear
        }
        
        activeGroups = []
        orderedEntities = []
        _entityOrderCollectionView.reloadData()
        _collectionView.reloadData()
    }
    
    private func doEndOfTurn(characterSet: CharacterGroup) {
        guard let gs = gameState else { return }
        
        var modified = [(characterNumber: Int, health: Int, effects: [CharacterEffect])]()
        
        for cs in characterSet.characters {
            // poison and wound don't wear off at the end of the round, you need to heal for those
            let newEffects = rotateEffects([.stun, .disarm, .immobilize, .strengthen, .muddle, .invisibility], inCollection: cs.effects, stopOnInert: true)
            modified.append((characterNumber: cs.characterNumber, health: cs.health, effects: newEffects))
        }
        
        gameState = gs.apply(.modifyCharacters(name: characterSet.name, modified))
    }
        
    // MARK: - CollectionView processing

    func collectionView(_ collectionView: UICollectionView, viewForSupplementaryElementOfKind kind: String, at indexPath: IndexPath) -> UICollectionReusableView {
        if collectionView === _collectionView {
            guard let sectionHeader = collectionView.dequeueReusableSupplementaryView(ofKind: kind, withReuseIdentifier: "SectionHeader", for: indexPath) as? SectionHeader else {
                return UICollectionReusableView()
            }
            guard let environment = gameState?.environment else { fatalError("how are we rendering anything with no current gamestate?" ) }
            
            let cs = activeGroups[indexPath.section]
            sectionHeader.attach(characterSet: cs, environment: environment, subscriber: doEndOfTurn)
            return sectionHeader
        } else {
            return UICollectionReusableView()
        }
    }
    
    func numberOfSections(in collectionView: UICollectionView) -> Int {
        if collectionView === _collectionView {
            return activeGroups.count
        } else if collectionView === _entityOrderCollectionView {
            return 1
        }
        fatalError("unknown collectionView")
    }
    
    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        if collectionView === _collectionView {
            return activeGroups[section].characters.count
        } else if collectionView === _entityOrderCollectionView {
            return orderedEntities.count
       }
       fatalError("unknown collectionView")
    }
    
    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        if collectionView === _collectionView {
            guard let cell = collectionView.dequeueReusableCell(withReuseIdentifier: "CharacterCell", for: indexPath) as? CharacterCell else {
                fatalError("wrong type for CharacterCell")
            }
            
            let acs = activeGroups[indexPath.section]
            let c = acs.characters[indexPath.row]
            
            cell.attach(character: c) { command in
                guard let gs = self.gameState else { return }
                self.gameState = gs.apply(command)
            }
            
            return cell
        } else if collectionView === _entityOrderCollectionView {
            guard let cell = collectionView.dequeueReusableCell(withReuseIdentifier: "EntityOrderCell", for: indexPath) as? EntityOrderCell else {
                fatalError("wrong type for EntityOrderCell")
            }
            cell.setInfo(orderedEntities[indexPath.row])
            return cell
        }
        fatalError("unknown collectionView")
    }
    
    // MARK: - CollectionView layout
    
    func collectionView(_ collectionView: UICollectionView, layout collectionViewLayout: UICollectionViewLayout, sizeForItemAt indexPath: IndexPath) -> CGSize {
        if collectionView === _collectionView {
            return CGSize(width: 182, height: 330)
        } else if collectionView === _entityOrderCollectionView {
            return CGSize(width: 64, height: 64)
        }
        fatalError("unknown collectionView")
    }
    
    // MARK: - CollectionView drag drop (for ordered entities only)
    
    func collectionView(_ collectionView: UICollectionView, itemsForBeginning session: UIDragSession, at indexPath: IndexPath) -> [UIDragItem] {
        guard collectionView === _entityOrderCollectionView else { return [] }
        let item = orderedEntities[indexPath.row]
        let itemProvider = NSItemProvider(object: item.imageName as NSString)
        let dragItem = UIDragItem(itemProvider: itemProvider)
        dragItem.localObject = item
        return [dragItem]
    }
    
    func collectionView(_ collectionView: UICollectionView, dropSessionDidUpdate session: UIDropSession, withDestinationIndexPath destinationIndexPath: IndexPath?) -> UICollectionViewDropProposal {
        return UICollectionViewDropProposal(operation: .move, intent: .insertAtDestinationIndexPath)
    }
    
    func collectionView(_ collectionView: UICollectionView, performDropWith coordinator: UICollectionViewDropCoordinator) {
        let destinationIndexPath: IndexPath
        if let indexPath = coordinator.destinationIndexPath {
            destinationIndexPath = indexPath
        } else {
            let rowCount = collectionView.numberOfItems(inSection: 0)
            destinationIndexPath = IndexPath(item: rowCount - 1, section: 0)
        }
        
        if coordinator.proposal.operation == .move {
            if let item = coordinator.items.first, let sourceIndexPath = item.sourceIndexPath {
                collectionView.performBatchUpdates({
                    let x = orderedEntities.remove(at: sourceIndexPath.row)
                    orderedEntities.insert(x, at: min(orderedEntities.count, destinationIndexPath.row))
                    
                    collectionView.deleteItems(at: [sourceIndexPath])
                    collectionView.insertItems(at: [destinationIndexPath])
                }, completion: nil)
                coordinator.drop(item.dragItem, toItemAt: destinationIndexPath)
            }
        }
    }
    
    
    // MARK: - Navigation
    
    override func shouldPerformSegue(withIdentifier identifier: String, sender: Any?) -> Bool {
        if identifier == "AddCharacterSegue" {
            return gameState != nil // block this segue if we haven't got a game running
        }
        return true // we can always segue to new game
    }
    
    override func prepare(for segue: UIStoryboardSegue, sender: Any?) {
        if let targetNav = segue.destination as? UINavigationController, let target = targetNav.children.first as? AddCharacterTableViewController {
            target.gameState = self.gameState
            target.delegate = self
        }
        
        if let targetNav = segue.destination as? UINavigationController, let target = targetNav.children.first as? NewGameViewController {
            target.delegate = self
        }
    }
}

class SectionHeader: UICollectionReusableView {
    private var characterSet: CharacterGroup? = nil
    private let currentEndOfTurnSubscriber = SerialDisposable()
    private let endOfTurn = PublishSubject<CharacterGroup>()
    
    @IBOutlet weak var _attributeViews: UIStackView!
    @IBOutlet private weak var sectionHeaderlabel: UILabel!
    @IBAction private func doEndOfTurn(_ sender: Any) {
        if let cs = characterSet {
            endOfTurn.onNext(cs)
        }
    }
    
    @IBOutlet weak var _gapToTopConstraint: NSLayoutConstraint!
    
    private var _gradientLayer: CAGradientLayer?
    
    override func awakeFromNib() {
        super.awakeFromNib()
                
        NotificationCenter.default.addObserver(self, selector: #selector(didRotate), name: UIDevice.orientationDidChangeNotification, object: nil)
        didRotate()
    }
    
    @objc func didRotate() {
        _gradientLayer?.removeFromSuperlayer()
        DispatchQueue.main.async {
            self.setGradientBackground() // hack, but effective
        }
    }
    
    func setGradientBackground() {
        
        // setGradientBackground
        let colorTop =  UIColor(red: 235.0/255.0, green: 235.0/255.0, blue: 235.0/255.0, alpha: 1.0).cgColor
        let colorBottom = UIColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 1.0).cgColor
                    
        let gradientLayer = CAGradientLayer()
        gradientLayer.colors = [colorTop, colorBottom]
        gradientLayer.locations = [0.0, 1.0]
        gradientLayer.frame = self.bounds

        _gradientLayer = gradientLayer
        self.layer.insertSublayer(gradientLayer, at:0)
    }
    
    func attach(characterSet: CharacterGroup, environment: GameEnvironment, subscriber: @escaping (CharacterGroup) -> ()) {
        self.characterSet = characterSet
        currentEndOfTurnSubscriber.disposable = self.endOfTurn.subscribe(onNext: subscriber)
        self.sectionHeaderlabel.text = characterSet.name
        
        func addViewFor(_ value: Int, imageName: String, color: UIColor = .black) {
            if value > 0 {
                let sub = UIStackView()
                sub.translatesAutoresizingMaskIntoConstraints = false
                sub.axis = .vertical
                sub.spacing = 0
                
                let img = UIImageView(image: UIImage(named: imageName))
                img.translatesAutoresizingMaskIntoConstraints = false
                img.tintColor = color
                sub.addArrangedSubview(img)

                let lbl: UILabel?
                if value != 999 { // magic for "hide the label"
                    let l = UILabel()
                    l.translatesAutoresizingMaskIntoConstraints = false
                    l.text = "\(value)"
                    l.textColor = color
                    l.textAlignment = .center
                    sub.addArrangedSubview(l)
                    lbl = l
                } else {
                    lbl = nil
                }
                
                _attributeViews.addArrangedSubview(sub)
                
                // image should be square, but then let the stackview do the rest
                NSLayoutConstraint.activate([
                    NSLayoutConstraint(item: img, attribute: .height, relatedBy: .equal, toItem: nil, attribute: .height, multiplier: 1, constant: 30),
                    NSLayoutConstraint(item: img, attribute: .width, relatedBy: .equal, toItem: img, attribute: .height, multiplier: 1, constant: 0),
                ])
                
                if let lbl = lbl {
                    NSLayoutConstraint.activate([
                        NSLayoutConstraint(item: lbl, attribute: .width, relatedBy: .equal, toItem: img, attribute: .width, multiplier: 1, constant: 0),
                        NSLayoutConstraint(item: lbl, attribute: .height, relatedBy: .equal, toItem: nil, attribute: .height, multiplier: 1, constant: 20)
                    ])
                }
            }
        }
        
        for view in _attributeViews.subviews {
            view.removeFromSuperview()
        }
        
        func attributeSorter(_ a: MonsterDb.MonsterAttribute, _ b: MonsterDb.MonsterAttribute) -> Bool {
            return a.displaySortOrder < b.displaySortOrder
        }
        
        func addStats(_ stats: MonsterDb.CharacterTemplate.InitialStats, color: UIColor) {
            addViewFor(stats.attack, imageName: "attack", color: color)
            addViewFor(stats.move, imageName: "move", color: color)
            addViewFor(stats.range, imageName: "range", color: color)
            for attr in stats.attributes .sorted(by: attributeSorter) {
                switch attr {
                case .target(let n): addViewFor(n, imageName: "target", color: color)
                case .pierce(let n): addViewFor(n, imageName: "pierce", color: color)
                case .shield(let n): addViewFor(n, imageName: "shield", color: color)
                case .retaliate(let n, _): addViewFor(n, imageName: "retaliate", color: color)
                    
                case .disarm: addViewFor(999, imageName: "disarm-strong")
                case .immobilize: addViewFor(999, imageName: "immobilize-strong")
                default: break
                }
            }
            // TODO flying and attackers gain disadvantage don't have icons
        }
        
        // draw the info icons (move/range/etc)
        if let stats = characterSet.template.initialStats(rank: .normal, gameLevel: environment.gameLevel, gamePlayerCount: environment.gamePlayerClasses.count) {
            addStats(stats, color: .black)
        }
        if let stats = characterSet.template.initialStats(rank: .elite, gameLevel: environment.gameLevel, gamePlayerCount: environment.gamePlayerClasses.count) {
            addStats(stats, color: UIColor(named: "EliteColor")!)
        }
    }
}

class CharacterCell : UICollectionViewCell {
    private var _character: CharacterState? = nil
    private var _subscriber: ((GameCommand) -> ())? = nil
    
    @IBOutlet private weak var _borderView: RoundedCornerView!
    @IBOutlet private weak var _isSummonedLabel: UILabel!
    @IBOutlet private weak var _portraitView: UIImageView!
    @IBOutlet private weak var _characterNumberLabel: UILabel!
    @IBOutlet private weak var _characterNumberBackground: RoundedCornerView!
    @IBOutlet private weak var _healthLabel: UILabel!
    
    @IBOutlet weak var _attributesContainer: UIStackView!
    @IBOutlet weak var _stunImageView: ElementImageView!
    @IBOutlet weak var _disarmImageView: ElementImageView!
    @IBOutlet weak var _immobilizeImageView: ElementImageView!
    @IBOutlet weak var _poisonImageView: ElementImageView! // two-state
    @IBOutlet weak var _woundImageView: ElementImageView!
    @IBOutlet weak var _strengthenImageView: ElementImageView!
    @IBOutlet weak var _muddleImageView: ElementImageView!
    @IBOutlet weak var _invisibilityImageView: ElementImageView!
        
    override func awakeFromNib() {
        super.awakeFromNib()
        
        _stunImageView.baseImageName = "stun"
        _disarmImageView.baseImageName = "disarm"
        _immobilizeImageView.baseImageName = "immobilize"
        _poisonImageView.baseImageName = "poison"
        _woundImageView.baseImageName = "wound"
        _strengthenImageView.baseImageName = "strengthen"
        _muddleImageView.baseImageName = "muddle"
        _invisibilityImageView.baseImageName = "invisibility"
        
        let tap = UITapGestureRecognizer(target: self, action: #selector(onElementTapped(_:)))
        _attributesContainer.addGestureRecognizer(tap)
    }
    
    @IBAction private func minusHealth(_ sender: Any) {
        guard let character = _character else { return }
        let newHealth = max(0, character.health - 1)
        _subscriber?(.modifyCharacter(name: character.name, characterNumber: character.characterNumber, health: newHealth, effects: character.effects))
    }
    
    @IBAction private func plusHealth(_ sender: Any) {
        guard let character = _character else { return }
        let newHealth = min(character.maxHealth, character.health + 1)
        _subscriber?(.modifyCharacter(name: character.name, characterNumber: character.characterNumber, health: newHealth, effects: character.effects))
    }
        
    func rotateState(effectType: MonsterDb.MonsterAttribute) {
        guard let character = _character else { return }
        
        let newEffects = rotateEffects([effectType], inCollection: character.effects)
        
        _subscriber?(.modifyCharacter(name: character.name, characterNumber: character.characterNumber, health: character.health, effects: newEffects))
    }
    
    @objc func onElementTapped(_ sender: UITapGestureRecognizer) {
        let point = sender.location(in: sender.view!)
        let tappedView = sender.view!.hitTest(point, with: nil)
        
        switch tappedView {
        case _stunImageView: rotateState(effectType: .stun)
        case _disarmImageView: rotateState(effectType: .disarm)
        case _immobilizeImageView: rotateState(effectType: .immobilize)
        case _poisonImageView: rotateState(effectType: .poison)
        case _woundImageView: rotateState(effectType: .wound)
        case _strengthenImageView: rotateState(effectType: .strengthen)
        case _muddleImageView: rotateState(effectType: .muddle)
        case _invisibilityImageView: rotateState(effectType: .invisibility)
        default: break // tapped in the whitespace, do nothing
        }
    }
    
    // Note: Images in the asset catalog must match the monster name e.g. "Bandit Guard"
    func attach(character: CharacterState, subscriber: @escaping (GameCommand) -> ()) {
        _character = character
        _subscriber = subscriber
        
        _portraitView.image = UIImage(named: character.name)
        _characterNumberLabel.text = "\(character.characterNumber)"
        switch character.rank {
        case .normal:
            _borderView.backgroundColor = .white
            _characterNumberBackground.backgroundColor = .white
        case .elite:
            _borderView.backgroundColor = UIColor(named: "EliteColor")?.withAlphaComponent(0.5)
            _characterNumberBackground.backgroundColor = UIColor(named: "EliteColor")
        }
        
        _isSummonedLabel.isHidden = !character.isSummon
        
        _healthLabel.text = "\(character.health) / \(character.maxHealth)"
        
        var stun = BiState.inert
        var disarm = BiState.inert
        var immobilize = BiState.inert
        var poison = BiState.inert
        var wound = BiState.inert
        var strengthen = BiState.inert
        var muddle = BiState.inert
        var invisibility = BiState.inert
        
        for effect in character.effects {
            switch effect.type {
            case .stun: stun = effect.state
            case .disarm: disarm = effect.state
            case .immobilize: immobilize = effect.state
            case .poison: poison = effect.state
            case .wound: wound = effect.state
            case .strengthen: strengthen = effect.state
            case .muddle: muddle = effect.state
            case .invisibility: invisibility = effect.state
            default: break // should never happen
            }
        }
        
        _stunImageView.setState(stun)
        _disarmImageView.setState(disarm)
        _immobilizeImageView.setState(immobilize)
        _poisonImageView.setState(poison)
        _woundImageView.setState(wound)
        _strengthenImageView.setState(strengthen)
        _muddleImageView.setState(muddle)
        _invisibilityImageView.setState(invisibility)
    }
}

class ElementImageView : UIImageView {
    private var _originalImage: UIImage!
    private var _filteredImage: UIImage!
    
    var baseImageName: String = "";
    
    override func awakeFromNib() {
        super.awakeFromNib()
        
    }
    
    func setState(_ state: TriState) {
        switch state {
        case .inert:
            self.image = UIImage(named: "\(baseImageName)-inert")
        case .waning:
            self.image = UIImage(named: "\(baseImageName)-waning")
        case .strong:
            self.image = UIImage(named: "\(baseImageName)-strong")
        }
    }
    
    func setState(_ state: BiState) {
        switch state {
        case .inert:
            self.image = UIImage(named: "\(baseImageName)-inert")
        case .strong:
            self.image = UIImage(named: "\(baseImageName)-strong")
        }
    }
}

enum OrderedEntityKind {
    case player, monster
}

struct OrderedEntityInfo {
    let imageName: String
    let color: UIColor
    let kind: OrderedEntityKind
}

class EntityOrderCell : UICollectionViewCell {
    @IBOutlet private weak var _imageView: UIImageView!
    
    private(set) var info: OrderedEntityInfo?
    
    func setInfo(_ info: OrderedEntityInfo) {
        self.info = info
        _imageView.image = UIImage(named: info.imageName)
        _imageView.tintColor = info.color
    }
    
}

private func goldConversion(_ scenarioLevel: Int) -> Int {
    switch scenarioLevel {
    case 0, 1: return 2
    case 2, 3: return 3
    case 4, 5: return 4
    case 6: return 5
    case 7: return 6
    default: return 0
    }
}

private func trapDamageConversion(_ scenarioLevel: Int) -> Int {
    return scenarioLevel + 2
}

private func bonusExpConversion(_ scenarioLevel: Int) -> Int {
    return scenarioLevel * 2
}
