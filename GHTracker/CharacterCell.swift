import Foundation
import UIKit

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


class ReadOnlyCharacterCell : CharacterCell {
}
