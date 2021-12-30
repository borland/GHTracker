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
    @IBOutlet weak var _gameMetaInfoLabel: UILabel! // trap damage, round count, kill count
    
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
        
        gameState = gs.apply(.incrementRoundCount(nextElementStates))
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
    
    enum DiffResult {
        case reloadAll
        case reloadCells([IndexPath])
    }
    
    // returns true if the group count, or character-within-group-count has changed
    // assumes groups are sorted already
    
    func diffCharacterGroups(_ a: [CharacterGroup], _ b: [CharacterGroup]) -> DiffResult {
        if a.count != b.count || (a.count + b.count == 0) { // if both a and b are zero this means "new game" and force reload
            return .reloadAll
        }
        var indexPaths: [IndexPath] = []
        
        for groupIdx in 0..<a.count {
            if a[groupIdx].name != b[groupIdx].name {
                return .reloadAll
            }
            let aChars = a[groupIdx].characters
            let bChars = b[groupIdx].characters
            if aChars.count != bChars.count {
                return .reloadAll
            }
            
            for charIdx in 0..<aChars.count {
                let aC = aChars[charIdx]
                let bC = bChars[charIdx]
                
                if aC.health != bC.health || aC.effects != bC.effects {
                    indexPaths.append(IndexPath(row: charIdx, section: groupIdx))
                }
            }
        }
        
        return .reloadCells(indexPaths)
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

        // only do reload if we've added or removed a monster. No need if attributes are just changing
        let diffResult = diffCharacterGroups(activeGroups, groups)
        
        activeGroups = groups
        
        switch diffResult {
        case .reloadAll:
            _collectionView.reloadData()
        case .reloadCells(let indexPaths):
            // these aren't reloads but rather in-place redraws of the content
            for ip in indexPaths {
                guard let cell = _collectionView.cellForItem(at: ip) as? CharacterCell else {
                    continue
                }
                let character = groups[ip.section].characters[ip.row]
                cell.reBind(character: character)
            }
        }
        
        for es in gameState.elements {
            switch es.type {
            case .wind: _elementAir.state = .triState(es.state)
            case .ice: _elementIce.state = .triState(es.state)
            case .fire: _elementFire.state = .triState(es.state)
            case .light: _elementLight.state = .triState(es.state)
            case .dark: _elementDark.state = .triState(es.state)
            case .earth: _elementEarth.state = .triState(es.state)
            }
        }
        
        let trapDamage = trapDamageConversion(gameState.environment.gameLevel)
        _gameMetaInfoLabel.text = "Round: \(gameState.roundCount + 1)\nTrap Damage: \(trapDamage)\nKilled: \(gameState.killCount)"
        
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
    
    private func doEndOfTurn(characterGroupName: String) {
        guard let gs = gameState else { return }
        guard let characterSet = activeGroups.first(where: {g in g.name == characterGroupName }) else { return }
        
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
    
    func collectionView(_ collectionView: UICollectionView, layout collectionViewLayout: UICollectionViewLayout, referenceSizeForHeaderInSection section: Int) -> CGSize {
        if collectionView === _collectionView {
            let cs = activeGroups[section]
            if case MonsterDb.CharacterTemplate.boss(_) = cs.template {
                return CGSize(width: collectionView.bounds.size.width, height: 33)
            } else {
                return CGSize(width: collectionView.bounds.size.width, height: 88)
            }
            
        } else { // it's the player re-ordering CV, it doesn't have headers anyway
            return CGSize(width: 0, height: 0)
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
            let cs = activeGroups[section]
            let characterCount = cs.characters.count
            if case MonsterDb.CharacterTemplate.boss(_) = cs.template {
                return characterCount == 0 ? 0 : characterCount + 1 // add the extra info card on the end
            } else {
                return characterCount
            }
        } else if collectionView === _entityOrderCollectionView {
            return orderedEntities.count
       }
       fatalError("unknown collectionView")
    }
    
    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        if collectionView === _collectionView {
            
            let cs = activeGroups[indexPath.section]
            if case let MonsterDb.CharacterTemplate.boss(bossTemplate) = cs.template, indexPath.row == cs.characters.count {
                // it's a boss character and this is the fake extra cell; show the info card
                guard let cell = collectionView.dequeueReusableCell(withReuseIdentifier: "BossInfoCell", for: indexPath) as? BossInfoCell else {
                    fatalError("wrong type for BossInfoCell")
                }
                guard let gs = gameState else {
                    return cell // this should never happen so a wonky looking cell is appropriate
                }
                
                let gameLevel = gs.environment.gameLevel
                let template = bossTemplate.level.first(where: { stats in stats.level == gameLevel })!
                guard let initialStats = cs.template.initialStats(rank: .normal, gameLevel: gameLevel, gamePlayerCount: gs.environment.gamePlayerClasses.count) else {
                    return cell
                }
                
                cell.attach(template: template, initialStats: initialStats)
                
                return cell
                
            } else {
                guard let cell = collectionView.dequeueReusableCell(withReuseIdentifier: "CharacterCell", for: indexPath) as? CharacterCell else {
                    fatalError("wrong type for CharacterCell")
                }
                let character = cs.characters[indexPath.row]
                
                cell.attach(character: character) { command in
                    guard let gs = self.gameState else { return }
                    self.gameState = gs.apply(command)
                }
                setAttributesWrapper: { characterCell in
                    self.performSegue(withIdentifier: "SetAttributesSegue", sender: characterCell)
                }
                return cell
            }
            
            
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
            let cs = activeGroups[indexPath.section]
            if case MonsterDb.CharacterTemplate.boss(_) = cs.template, indexPath.row == cs.characters.count {
                // it's a boss character and this is the extra info card
                return CGSize(width: 400, height: 208)
            } else {
                // normal monster cell
                return CGSize(width: 182, height: 208)
            }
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
        
        if let target = segue.destination as? SetAttributesViewController, let characterCell = sender as? CharacterCell {
            target.preferredContentSize = CGSize(width: 300, height: 220)
            let controller = target.popoverPresentationController
            controller?.sourceView = characterCell._healthLabel
            
            target.wrappedCell = characterCell
        }
    }
}

class SectionHeader: UICollectionReusableView {
    // the characterSet is used to fetch metadata (attack values etc), but the actual individual
    // character items move underneath it, so it is not safe to reference those externally
    private var characterSet: CharacterGroup? = nil
    private let currentEndOfTurnSubscriber = SerialDisposable()
    private let endOfTurn = PublishSubject<String>()
    
    @IBOutlet weak var _attributeViews: UIStackView!
    @IBOutlet private weak var sectionHeaderlabel: UILabel!
    @IBAction private func doEndOfTurn(_ sender: Any) {
        if let cs = characterSet {
            endOfTurn.onNext(cs.name)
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
    
    func attach(characterSet: CharacterGroup, environment: GameEnvironment, subscriber: @escaping (String) -> ()) {
        self.characterSet = characterSet
        currentEndOfTurnSubscriber.disposable = self.endOfTurn.subscribe(onNext: subscriber)
        self.sectionHeaderlabel.text = characterSet.name
        
        func addViewFor(_ value: String?, imageName: String, color: UIColor = .black) {
            guard let v = value else { return }
            let sub = UIStackView()
            sub.translatesAutoresizingMaskIntoConstraints = false
            sub.axis = .vertical
            sub.spacing = 0
            
            let img = UIImageView(image: UIImage(named: imageName))
            img.translatesAutoresizingMaskIntoConstraints = false
            img.tintColor = color
            sub.addArrangedSubview(img)

            let lbl: UILabel?
            if v != "" { // magic for "hide the label"
                let l = UILabel()
                l.translatesAutoresizingMaskIntoConstraints = false
                l.text = "\(v)"
                l.textColor = color
                l.textAlignment = .center
                l.lineBreakMode = .byWordWrapping
                l.adjustsFontSizeToFitWidth = false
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
        
        for view in _attributeViews.subviews {
            view.removeFromSuperview()
        }
        
        func attributeSorter(_ a: MonsterDb.MonsterAttribute, _ b: MonsterDb.MonsterAttribute) -> Bool {
            return a.displaySortOrder < b.displaySortOrder
        }
        
        func addStats(_ stats: MonsterDb.CharacterTemplate.InitialStats, color: UIColor) {
            switch stats.attack {
            case .simple(let i): addViewFor("\(i)", imageName: "attack", color: color)
            case .complex(let str): addViewFor(str, imageName: "attack", color: color)
            }
            
            addViewFor("\(stats.move)", imageName: "move", color: color)
            if stats.range > 1 {
                addViewFor("\(stats.range)", imageName: "range", color: color)
            }
            for attr in stats.attributes .sorted(by: attributeSorter) {
                switch attr {
                case .target(let n): addViewFor("\(n)", imageName: "target", color: color)
                case .pierce(let n): addViewFor("\(n)", imageName: "pierce", color: color)
                case .shield(let n): addViewFor("\(n)", imageName: "shield", color: color)
                case .retaliate(let n, let range):
                    let msg = range > 1 ?
                        "\(n) r\(range)" :
                        "\(n)"
                    addViewFor(msg, imageName: "retaliate", color: color)
                    
                case .disarm: addViewFor("", imageName: "disarm-strong")
                case .immobilize: addViewFor("", imageName: "immobilize-strong")
                case .flying: addViewFor("", imageName: "fly", color: color)
                case .attackersGainDisadvantage: addViewFor("", imageName: "muddle-strong", color: color)
                default: break
                }
            }
        }
        

        // if it's a boss, hide the attack/move icons as there will be a special boss-info card instead
        if case MonsterDb.CharacterTemplate.boss(_) = characterSet.template {
            _attributeViews.isHidden = true
        } else {
            _attributeViews.isHidden = false
            // draw the info icons (move/range/etc)
            if let stats = characterSet.template.initialStats(rank: .normal, gameLevel: environment.gameLevel, gamePlayerCount: environment.gamePlayerClasses.count) {
                addStats(stats, color: .black)
            }
            if let stats = characterSet.template.initialStats(rank: .elite, gameLevel: environment.gameLevel, gamePlayerCount: environment.gamePlayerClasses.count) {
                addStats(stats, color: UIColor(named: "EliteColor")!)
            }
            
        }
    }
}

class BossInfoCell : UICollectionViewCell {
    func attach(template: MonsterDb.BossLevelStats, initialStats: MonsterDb.CharacterTemplate.InitialStats) {
        let fontSize = _label.font.pointSize
        let boldDescriptor = _label.font.fontDescriptor.withSymbolicTraits(.traitBold)!
        let boldFont = UIFont(descriptor: boldDescriptor, size: fontSize)
        
        let titleAttrs: [NSAttributedString.Key : Any] = [.foregroundColor: UIColor(hex: 0x000000), .font: boldFont]
        
        let attackText = NSMutableAttributedString(string: "Attack ", attributes: [.foregroundColor: UIColor(hex: 0xB40007), .font: boldFont])
        switch initialStats.attack {
        case .simple(let i): attackText.append(NSAttributedString(string: "\(i)"))
        case .complex(let str): attackText.append(NSAttributedString(string: str, attributes: titleAttrs))
        }
        
        if(initialStats.range > 1) {
            attackText.append(NSAttributedString(string: ", "))
            attackText.append(NSAttributedString(string: "Range ", attributes: [.foregroundColor: UIColor(hex: 0xB40007), .font: boldFont]))
            attackText.append(NSAttributedString(string: "\(initialStats.range)"))
        }
        
        let moveText = NSMutableAttributedString(string: "Move ", attributes: [.foregroundColor: UIColor(hex: 0x945200), .font: boldFont])
        moveText.append(NSAttributedString(string: "\(initialStats.move)"))
        
        var lines = [NSAttributedString]()
        
        for attr in initialStats.attributes {
            switch attr {
            case .flying:
                attackText.append(NSAttributedString(string: ", "))
                attackText.append(NSAttributedString(string: "Flying ", attributes: [.foregroundColor: UIColor(hex: 0xFF9300), .font: boldFont]))
            case .attackersGainDisadvantage:
                lines.append(NSAttributedString(string: "Attackers Gain Disadvantage"))
            case .target(let targetNum):
                attackText.append(NSAttributedString(string: ", "))
                attackText.append(NSAttributedString(string: "Target ", attributes: [.foregroundColor: UIColor(hex: 0xB40007), .font: boldFont]))
                attackText.append(NSAttributedString(string: "\(targetNum)"))
            case .shield(let shieldNum):
                let shieldText = NSMutableAttributedString(string: "Shield ", attributes: titleAttrs)
                shieldText.append(NSAttributedString(string: "\(shieldNum)"))
                lines.append(shieldText)
            case .pierce(let pierceNum):
                attackText.append(NSAttributedString(string: ", "))
                attackText.append(NSAttributedString(string: "Pierce ", attributes: titleAttrs))
                attackText.append(NSAttributedString(string: "\(pierceNum)"))
                
            case .retaliate(let retaliateDamage, range: let retaliateRange):
                let retaliateText = NSMutableAttributedString(string: "Retaliate ", attributes: titleAttrs)
                retaliateText.append(NSAttributedString(string: "\(retaliateDamage)"))
                if(retaliateRange > 1) {
                    retaliateText.append(NSAttributedString(string: ", "))
                    retaliateText.append(NSAttributedString(string: "Range ", attributes: titleAttrs))
                    retaliateText.append(NSAttributedString(string: "\(retaliateRange)"))
                }
                lines.append(retaliateText)
            default:
                lines.append(NSAttributedString(string: "?:\(attr)"))
            }
        }
        
        lines.insert(attackText, at: 0)
        lines.insert(moveText, at: 1)
        
        // now immunities
        var immunities = [String]()
        for attr in initialStats.immunities {
            switch attr {
            case .wound: immunities.append("Wound")
            case .poison: immunities.append("Poison")
            case .immobilize: immunities.append("Immobilize")
            case .disarm: immunities.append("Disarm")
            case .curse: immunities.append("Curse")
            case .stun: immunities.append("Stun")
            case .muddle: immunities.append("Muddle")
            default: immunities.append("??\(attr)")
            }
        }
        if !immunities.isEmpty {
            let immuneText = NSMutableAttributedString(string: "Immune: ", attributes: [.foregroundColor: UIColor(hex: 0x942193), .font: boldFont])
            immuneText.append(NSAttributedString(string: immunities.joined(separator: ", ")))
            lines.append(immuneText)
        }
        if !template.special1.isEmpty {
            let specialText = NSMutableAttributedString(string: "Special 1: ", attributes: titleAttrs)
            specialText.append(NSAttributedString(string: template.special1.joined(separator: "; ")))
            lines.append(specialText)
        }
        if !template.special2.isEmpty {
            let specialText = NSMutableAttributedString(string: "Special 2: ", attributes: titleAttrs)
            specialText.append(NSAttributedString(string: template.special2.joined(separator: "; ")))
            lines.append(specialText)
        }
        
        if !template.notes.isEmpty {
            let notesText = NSMutableAttributedString(string: "Notes: ", attributes: titleAttrs)
            notesText.append(NSAttributedString(string: template.notes))
            lines.append(notesText)
        }
        
        let finalText = NSMutableAttributedString()
        var prependNewLine = false
        for line in lines {
            if prependNewLine {
                finalText.append(NSAttributedString(string: "\n"))
            } else {
                prependNewLine = true
            }
            finalText.append(line)
        }
        
        _label.attributedText = finalText
    }
    @IBOutlet private weak var _label: UILabel!
}

class CharacterCell : UICollectionViewCell {
    private var _character: CharacterState? = nil
    private var _subscriber: ((GameCommand) -> ())? = nil
    private var _setAttributesWrapper: ((CharacterCell) -> ())? = nil
    
    @IBOutlet private weak var _borderView: RoundedCornerView!
    @IBOutlet private weak var _isSummonedLabel: UILabel!
    @IBOutlet private weak var _portraitView: UIImageView!
    @IBOutlet private weak var _characterNumberLabel: UILabel!
    @IBOutlet private weak var _characterNumberBackground: RoundedCornerView!
    @IBOutlet weak var _healthLabel: UILabel!
    @IBOutlet weak var _healthContainer: UIView!
    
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
        
        _stunImageView.hideInert = true
        _disarmImageView.hideInert = true
        _immobilizeImageView.hideInert = true
        _poisonImageView.hideInert = true
        _woundImageView.hideInert = true
        _strengthenImageView.hideInert = true
        _muddleImageView.hideInert = true
        _invisibilityImageView.hideInert = true
        
        _portraitView.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(portraitTapped(_:))))
        _healthContainer.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(healthTapped(_:))))
        _attributesContainer.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(onElementTapped(_:))))
    }
    
    @objc private func portraitTapped(_ sender: UITapGestureRecognizer) {
        // we don't know how to do segues or present popovers or anything like that, so fire the callback and let the ViewController do it
        _setAttributesWrapper?(self)
    }
    
    @objc private func healthTapped(_ sender: UITapGestureRecognizer) {
        let location = sender.location(in: _healthContainer)
        let reference = _healthContainer.frame
        
        let increase = location.x > (reference.size.width / 2)
        if increase {
            plusHealth(sender)
        } else {
            minusHealth(sender)
        }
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
    
    @discardableResult
    func rotateState(effectType: MonsterDb.MonsterAttribute) -> [CharacterEffect] {
        guard let character = _character else { return [] }
        
        let newEffects = rotateEffects([effectType], inCollection: character.effects)
        
        _subscriber?(.modifyCharacter(name: character.name, characterNumber: character.characterNumber, health: character.health, effects: newEffects))
        return newEffects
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
        default:
            // tapped in the whitespace, pass through
            portraitTapped(sender)
        }
    }

    // updates UI for mutable items. Doesn't bother with things like portrait, character number, that can't change
    // NOTE: This happens after a state change has applied, and the incoming character won't be the same in-memory object as the previous one
    func reBind(character: CharacterState) {
        if let existing = _character, (existing.name != character.name || existing.characterNumber != character.characterNumber) {
            fatalError("redraw on the wrong character! IndexPath calculation went wrong")
        }
        _character = character
        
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
        
        _stunImageView.state = .biState(stun)
        _disarmImageView.state = .biState(disarm)
        _immobilizeImageView.state = .biState(immobilize)
        _poisonImageView.state = .biState(poison)
        _woundImageView.state = .biState(wound)
        _strengthenImageView.state = .biState(strengthen)
        _muddleImageView.state = .biState(muddle)
        _invisibilityImageView.state = .biState(invisibility)
    }
    
    // Note: Images in the asset catalog must match the monster name e.g. "Bandit Guard"
    func attach(character: CharacterState, subscriber: @escaping (GameCommand) -> (), setAttributesWrapper: @escaping (CharacterCell) -> ()) {
        _character = character
        _subscriber = subscriber
        _setAttributesWrapper = setAttributesWrapper
        
        _portraitView.image = CharacterImage.forName(character.name, resizedToFit: _portraitView.frame.size)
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
        reBind(character: character)
    }
}

struct CharacterImage {
    private static var _cachedCharacterImages: [String: UIImage] = [:]
    
    private static let focusPoints: [String: String] = [
        // "monster" : "focus/imagesize"
        "Ancient Artillery" : "101x148/214x300",
        "Bandit Archer" : "109x72/214x300",
        "Bandit Commander" : "101x45/214x300",
        "Bandit Guard" : "138x138/214x300",
        "Black Imp" : "129x132/214x300",
        "Captain of the Guard" : "116x73/214x300",
        "Cave Bear" : "146x102/214x300",
        "City Archer" : "99x93/214x300",
        "City Guard" : "112x81/214x300",
        "Cultist" : "94x63/214x300",
        "Dark Rider" : "147x99/214x300",
        "Deep Terror" : "99x98/214x300",
        "Earth Demon" : "110x85/214x300",
        "Elder Drake" : "163x129/214x300",
        "Flame Demon" : "148x116/214x300",
        "Forest Imp" : "97x136/214x300",
        "Frost Demon" : "57x110/214x300",
        "Giant Viper" : "133x94/214x300",
        "Harrower Infester" : "89x75/214x300",
        "Hound" : "57x130/214x300",
        "Inox Archer" : "144x85/214x300",
        "Inox Bodyguard" : "93x77/214x300",
        "Inox Guard" : "112x69/214x300",
        "Inox Shaman" : "95x74/214x300",
        "Jekserah" : "105x81/214x300",
        "Living Bones" : "78x59/214x300",
        "Living Corpse" : "114x81/214x300",
        "Living Spirit" : "130x66/214x300",
        "Lurker" : "100x82/214x300",
        "Merciless Overseer" : "108x116/214x300",
        "Night Demon" : "112x89/214x300",
        "Ooze" : "117x170/214x300",
        "Prime Demon" : "113x87/214x300",
        "Rending Drake" : "117x93/214x300",
        "Savvas Icestorm" : "105x63/214x300",
        "Savvas Lavaflow" : "103x90/214x300",
        "Spitting Drake" : "147x132/214x300",
        "Stone Golem" : "129x68/214x300",
        "Sun Demon" : "117x89/214x300",
        "The Betrayer" : "112x80/214x300",
        "The Colorless" : "106x85/214x300",
        "The Gloom" : "115x112/214x300",
        "The Sightless Eye" : "107x122/214x300",
        "Vermling Scout" : "94x128/214x300",
        "Vermling Shaman" : "121x123/214x300",
        "Vicious Drake" : "170x94/214x300",
        "Wind Demon" : "116x127/214x300",
        "Winged Horror" : "103x126/214x300",
    ]
    
    // returns the region to crop, to produce something with an aspect ratio matching the target size.
    // relies on the focusPoints dictionary being populated and accurate.
    private static func cropRegion(focusDefinition: String, targetSize: CGSize) -> CGRect {
        // "146x102/214x300" gets parsed into (146,102) and (214,300).
        
        let targetAspectRatio = targetSize.width / targetSize.height
        let ab = focusDefinition.components(separatedBy: "/")
        
        let focusXY = ab[0].components(separatedBy: "x")
        let focusPoint = CGPoint(x: Int(focusXY[0])!, y: Int(focusXY[1])!)
        
        let imgWH = ab[1].components(separatedBy: "x")
        let imgSize = CGSize(width: Int(imgWH[0])!, height: Int(imgWH[1])!)
                        
        // we always keep either the full width or height of the source image, and crop the longer dimension
        // In the case of GH portrait images, they're all portrait, so we can be lazy and write code that doesn't handle landscape sources
        let cropSize = CGSize(width: imgSize.width, height: imgSize.width / targetAspectRatio)
        
        // calculate the center point. lazy algorithm
        // 1. plonk the center point of cropSize on top of focusPoint
        // 2. If left/top is less than 0, add
        // 3. If right/bottom is greater than the image, subtract
        
        var left = (focusPoint.x - (cropSize.width / 2))
        var top = (focusPoint.y - (cropSize.height / 2))
        let right = (focusPoint.x + (cropSize.width / 2))
        let bottom = (focusPoint.y + (cropSize.height / 2))
        
        if left < 0 {
            left = 0
        }
        if top < 0 {
            top = 0
        }
        if right > imgSize.width {
            left -= (right - imgSize.width)
        }
        if bottom > imgSize.height {
            top -= (bottom - imgSize.height)
        }
        
        return CGRect(x: left, y: top, width: cropSize.width, height: cropSize.height)
    }
    
    static func forName(_ name: String, resizedToFit size: CGSize) -> UIImage {
        let cacheKey = "\(name)@\(size.width)x\(size.height)"
        if let cached = _cachedCharacterImages[cacheKey] {
            return cached
        }
        
        guard let srcImage = UIImage(named: name) else { fatalError("no resource image \(name)") }
        
        if let focus = focusPoints[name] {
            let cropRect = cropRegion(focusDefinition: focus, targetSize: size)
            
            guard let croppedCgImage = srcImage.cgImage?.cropping(to: cropRect) else {
                // crop failure; just return the original image and don't cache, this shouldn't happen
                return srcImage
            }
            let croppedImage = UIImage(cgImage: croppedCgImage)
            _cachedCharacterImages[cacheKey] = croppedImage
            return croppedImage
        } else {
            // default center
            _cachedCharacterImages[cacheKey] = srcImage
            return srcImage
        }
    }
}

class ElementImageView : UIImageView {
    var hideInert = false
    
    var state: MultiState? = nil {
        didSet {
            switch state {
            case .none:
                self.image = UIImage(named: "\(baseImageName)-inert")
                self.alpha = hideInert ? 0.0 : 1.0
            case .biState(let b):
                switch b {
                case .inert:
                    self.image = UIImage(named: "\(baseImageName)-inert")
                    self.alpha = hideInert ? 0.0 : 1.0
                    self.isUserInteractionEnabled = !hideInert
                case .strong:
                    self.image = UIImage(named: "\(baseImageName)-strong")
                    self.alpha = 1.0
                    self.isUserInteractionEnabled = true
                }
            case .triState(let t):
                switch t {
                case .inert:
                    self.image = UIImage(named: "\(baseImageName)-inert")
                    self.alpha = hideInert ? 0.0 : 1.0
                    self.isUserInteractionEnabled = !hideInert
                case .waning:
                    self.image = UIImage(named: "\(baseImageName)-waning")
                    self.alpha = 1.0
                    self.isUserInteractionEnabled = true
                case .strong:
                    self.image = UIImage(named: "\(baseImageName)-strong")
                    self.alpha = 1.0
                    self.isUserInteractionEnabled = true
                }
            }
        }
    }
    
    var baseImageName: String = "";
    
    override func awakeFromNib() {
        super.awakeFromNib()
        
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
        _imageView.image = CharacterImage.forName(info.imageName, resizedToFit: _imageView.frame.size)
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
    return (scenarioLevel + 2) * 2
}

class SetAttributesViewController : UIViewController {
    var wrappedCell: CharacterCell? = nil
    
    @IBOutlet weak var _stunImageView: ElementImageView!
    @IBOutlet weak var _disarmImageView: ElementImageView!
    @IBOutlet weak var _immobilizeImageView: ElementImageView!
    @IBOutlet weak var _poisonImageView: ElementImageView!
    @IBOutlet weak var _woundImageView: ElementImageView!
    @IBOutlet weak var _strengthenImageView: ElementImageView!
    @IBOutlet weak var _muddleImageView: ElementImageView!
    @IBOutlet weak var _invisibilityImageView: ElementImageView!
    
    override func viewDidLoad() {
        super.viewDidLoad()
        guard let wrapped = wrappedCell else { return }
        
        view.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(onElementTapped(_:))))
        
        _stunImageView.baseImageName = "stun"
        _disarmImageView.baseImageName = "disarm"
        _immobilizeImageView.baseImageName = "immobilize"
        _poisonImageView.baseImageName = "poison"
        _woundImageView.baseImageName = "wound"
        _strengthenImageView.baseImageName = "strengthen"
        _muddleImageView.baseImageName = "muddle"
        _invisibilityImageView.baseImageName = "invisibility"
        
        reBind(source: wrapped)
    }
    
    @IBAction func onDoneTapped(_ sender: Any) {
        dismiss(animated: true, completion: nil)
    }
    
    func reBind(source: CharacterCell) {
        _stunImageView.state = source._stunImageView.state
        _disarmImageView.state = source._disarmImageView.state
        _immobilizeImageView.state = source._immobilizeImageView.state
        _poisonImageView.state = source._poisonImageView.state
        _woundImageView.state = source._woundImageView.state
        _strengthenImageView.state = source._strengthenImageView.state
        _muddleImageView.state = source._muddleImageView.state
        _invisibilityImageView.state = source._invisibilityImageView.state
    }
    
    @objc func onElementTapped(_ sender: UITapGestureRecognizer) {
        let point = sender.location(in: sender.view!)
        let tappedView = sender.view!.hitTest(point, with: nil)
        guard let wrapped = wrappedCell else { return }
        
        func rotateWrappedItem(effectType: MonsterDb.MonsterAttribute) -> MultiState {
            let effects = wrapped.rotateState(effectType: effectType)
            let x = effects.first(where: { e in e.type == effectType })
            return .biState(x?.state ?? .inert)
        }
        
        switch tappedView {
        case _stunImageView:
            _stunImageView.state = rotateWrappedItem(effectType: .stun)
        case _disarmImageView:
            _disarmImageView.state = rotateWrappedItem(effectType: .disarm)
        case _immobilizeImageView:
            _immobilizeImageView.state = rotateWrappedItem(effectType: .immobilize)
        case _poisonImageView:
            _poisonImageView.state = rotateWrappedItem(effectType: .poison)
        case _woundImageView:
            _woundImageView.state = rotateWrappedItem(effectType: .wound)
        case _strengthenImageView:
            _strengthenImageView.state = rotateWrappedItem(effectType: .strengthen)
        case _muddleImageView:
            _muddleImageView.state = rotateWrappedItem(effectType: .muddle)
        case _invisibilityImageView:
            _invisibilityImageView.state = rotateWrappedItem(effectType: .invisibility)
        default: break // tapped in the whitespace, do nothing
        }
    }
    
}
