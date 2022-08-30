//
//  SetupTurnViewController.swift
//  GHTracker
//
//  Created by Orion Edwards on 20/08/22.
//

import Foundation
import UIKit

protocol SetupTurnDelegate : AnyObject {
    func getEntityOrder() -> [OrderedEntityInfo]
    func setEntityOrder(_ entityOrder : [OrderedEntityInfo])
}

class SetupTurnViewController : UIViewController, UICollectionViewDataSource, UICollectionViewDelegate, UICollectionViewDelegateFlowLayout, UIPopoverPresentationControllerDelegate {
    weak var delegate: SetupTurnDelegate?
    
    @IBOutlet weak var _collectionView: UICollectionView!
    var _entities:[OrderedEntityInfo] = []
    
    @IBAction func donePressed(_ sender: Any) {
        reSortCollectionView()
        
        delegate?.setEntityOrder(_entities)
        dismiss(animated: true)
    }
    
    @IBAction func cancelPressed(_ sender: Any) {
        dismiss(animated: true)
    }
    
    override func viewDidLoad() {
        super.viewDidLoad()
        guard let del = delegate else { fatalError("Must assign SetupTurnDelegate before SetupTurnViewController.viewDidLoad") }
        
        _entities = del.getEntityOrder()
    }
    
    func numberOfSections(in collectionView: UICollectionView) -> Int {
        1
    }
    
    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        _entities.count
    }
    
    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        guard indexPath.section == 0 else { fatalError("this collectionView only has one section") }
        
        guard let cell = collectionView.dequeueReusableCell(withReuseIdentifier: "SetupTurnCharacterCell", for: indexPath) as? SetupTurnCharacterCell else {
            fatalError("wrong cell type")
        }
        
        cell.attach(to: _entities[indexPath.row] ) { [weak self] (cell, entity) in
            guard let this = self else { return }
                        
            guard let vc = this.storyboard?.instantiateViewController(withIdentifier: "FloatingKeypadViewController") as? FloatingKeypadViewController else {
                fatalError("storyboard mismatch")
            }
            
            vc.preferredContentSize = CGSize(width: 320, height: 360)
            vc.modalPresentationStyle = .popover
            vc.popoverPresentationController?.delegate = self
            vc.popoverPresentationController?.sourceView = cell
            vc.popoverPresentationController?.sourceRect = cell.bounds
            
            cell.owner = self
            vc.linkedCell = cell
            
            this.present(vc, animated: true, completion: nil)
            
        }
        return cell
    }
    
    
    func selectNextCharacterAfter(_ cell: SetupTurnCharacterCell?) {
        self.presentedViewController?.dismiss(animated: false)
        
        guard let cell = cell else { return }
        let entity = cell.entity
        
        if let idx = _entities.firstIndex(where: { oei in oei.kind == entity.kind && oei.imageName == entity.imageName }) {
            if idx < _entities.endIndex-1 {
                if let nextCell = _collectionView.cellForItem(at: IndexPath(row: idx+1, section: 0)) as? SetupTurnCharacterCell {
                    nextCell.activate()
                }
                
                // select idx + 1
            } else { // it's the last one
                reSortCollectionView()
                // nothing to be done here; just close the dialog
            }
        }
    }
    
    func reSortCollectionView() {
        // NOTE whole thing breaks if items aren't visible
        var newEntities: [OrderedEntityInfo] = []
        
        for i in _collectionView.indexPathsForVisibleItems {
            guard let cell = _collectionView.cellForItem(at: i) as? SetupTurnCharacterCell else {
                continue
            }
            
            newEntities.append(cell.entity)
        }
        newEntities.sort { l, r in
            l.initiative ?? -1 < r.initiative ?? 99
        }
        
        _entities = newEntities
        _collectionView.reloadData()
    }
    
    func adaptivePresentationStyle(for controller: UIPresentationController) -> UIModalPresentationStyle {
        return .none
    }
    
    
    func collectionView(_ collectionView: UICollectionView, layout collectionViewLayout: UICollectionViewLayout, sizeForItemAt indexPath: IndexPath) -> CGSize {        
        return CGSize(width: 150, height: 160)
    }
}

class SetupTurnCharacterCell : UICollectionViewCell {
    @IBOutlet weak var _characterImageView: UIImageView!
    @IBOutlet weak var _initiativeLabel: UILabel!
    @IBOutlet weak var _nameLabel: UILabel!
    
    weak var owner: SetupTurnViewController?
    
    var entity: OrderedEntityInfo = .init(imageName: "", color: .black, kind: .player, displayName: "unconfigured")
    private var _portraitTapped: ((_: SetupTurnCharacterCell, _: OrderedEntityInfo) -> ())?
    
    override func awakeFromNib() {
        super.awakeFromNib()
        
        _characterImageView.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(portraitTapped(_:))))
        _characterImageView.backgroundColor = UIColor(hex: 0x3f3f44)
                
        for lbl in [_nameLabel!, _initiativeLabel!] {
            lbl.textColor = UIColor.white
            lbl.layer.shadowColor = UIColor.black.cgColor
            lbl.layer.shadowOffset = CGSize(width: 0, height: 0)
            lbl.layer.shadowRadius = 3
            lbl.layer.shadowOpacity = 1.0
            lbl.layer.masksToBounds = false
        }
    }
    
    @objc private func portraitTapped(_ sender: UITapGestureRecognizer) {
        activate()
    }
    
    // programmatic version of clicking the cell
    func activate() {
        // we don't know how to do segues or present popovers or anything like that, so fire the callback and let the ViewController do it
        if let handler = _portraitTapped {
            handler(self, entity)
        }
    }
    
    func attach(to entity: OrderedEntityInfo, onTapped: @escaping (_: SetupTurnCharacterCell, _: OrderedEntityInfo) -> ()) {
        _portraitTapped = onTapped
        self.entity = entity
        
        if entity.kind == .monster {
            _characterImageView.contentMode = .scaleAspectFill
            _characterImageView.image = CharacterImage.forName(entity.imageName, resizedToFit: _characterImageView.frame.size)
        } else {
            // player images are icons so they don't get messed with
            _characterImageView.contentMode = .scaleAspectFit
            
            _characterImageView.image = UIImage(named: entity.imageName)
        }
        
        _characterImageView.tintColor = entity.color
        if let initiative = entity.initiative {
            _initiativeLabel.text = "\(initiative)"
            self.entity.initiative = initiative
        } else {
            _initiativeLabel.text = ""
            self.entity.initiative = nil
        }
        _nameLabel.text = entity.displayName
    }
}

class FloatingKeypadViewController : UIViewController {
    // this is super dodgy and would break if the keypad was long-lived and the collectionView scrolled,
    // as it would re-use a cell. However, in our niche short-lived scope, it works out alright
    var linkedCell : SetupTurnCharacterCell?
    
    private var _stringBuf = ""
    
    @IBAction func keyPressed(_ sender: Any) {
        guard let btn = sender as? UIButton else { return }
        let i = btn.tag
        
        if i >= 0 && i < 10 {
        
            _stringBuf = "\(_stringBuf)\(i)"
            if let intVal = Int(_stringBuf) {
                // it's a valid int, so far so good
                if intVal > 100 {
                    _stringBuf = "99"
                }
                
            } else { // something went wrong; just reset to the single character we just typed
                _stringBuf = "\(i)"
            }
        } else if i == 99 {
            // backspace
            _stringBuf = String(_stringBuf.dropLast())
        } else  if i == 101 {
            // next
            linkedCell?.owner?.selectNextCharacterAfter(linkedCell)
            return // stop it updating the text
        }
        
        linkedCell?.entity.initiative = Int(_stringBuf)
        linkedCell?._initiativeLabel.text = _stringBuf
    }
    
}
