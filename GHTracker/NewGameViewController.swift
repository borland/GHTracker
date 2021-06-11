//
//  NewGameViewController.swift
//  GHTracker
//
//  Created by Orion Edwards on 10/03/21.
//

import UIKit

protocol NewGameDelegate : AnyObject {
    func onNewGame(gameLevel: Int, gamePlayerClasses: [String])
}

class NewGameViewController : UIViewController, UICollectionViewDataSource, UICollectionViewDelegate, SelectPlayerClassDelegate {
    weak var delegate: NewGameDelegate?
    var playerClasses: [PlayerClassDefinition] = []
    
    @IBOutlet weak var _playerCountControl: UISegmentedControl!
    @IBOutlet weak var _gameLevelControl: UISegmentedControl!
    @IBOutlet weak var _playerIconCollectionView: UICollectionView!
    
    override func viewDidLoad() {
        super.viewDidLoad()
        // init the view
        playerCountChanged(self)
    }
    
    @IBAction func didPressCancel(_ sender: Any) {
        dismiss(animated: true, completion: nil)
    }
    
    @IBAction func didPressStartGame(_ sender: Any) {
        let gameLevel = _gameLevelControl.selectedSegmentIndex // starts from 0
        
        delegate?.onNewGame(gameLevel: gameLevel, gamePlayerClasses: playerClasses.map{ $0.key })
        dismiss(animated: true, completion: nil)
    }
    
    @IBAction func playerCountChanged(_ sender: Any) {
        let playerCount = _playerCountControl.selectedSegmentIndex + 1
        while playerClasses.count < playerCount {
            playerClasses.append(PlayerClassDefinition.all[playerClasses.count])
        }
        while playerClasses.count > playerCount {
            playerClasses.removeLast()
        }
        _playerIconCollectionView.reloadData()
    }
    
    // collection view
    
    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        return self.playerClasses.count
    }
    
    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        guard let cell = collectionView.dequeueReusableCell(withReuseIdentifier: "playerClassCell", for: indexPath) as? NewGamePlayerClassCell else {
            fatalError("invalid cell type")
        }
        cell.setPlayerClass(playerClasses[indexPath.row])
        return cell
    }
    
    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        guard let cell = collectionView.cellForItem(at: indexPath) else { return }
        performSegue(withIdentifier: "selectPlayerClass", sender: (indexPath: indexPath, cell: cell))
    }
    
    // nav
    
    override func prepare(for segue: UIStoryboardSegue, sender: Any?) {
        guard let args = sender as? (indexPath: IndexPath, cell: UICollectionViewCell) else { return }
        segue.destination.popoverPresentationController?.sourceView = args.cell

        if let d = segue.destination as? SelectPlayerClassTableViewController {
            d.playerIndexPath = args.indexPath
            d.delegate = self
        }
    }
    
    func setPlayerClass(indexPath: IndexPath, definition: PlayerClassDefinition) {
        // update
        playerClasses[indexPath.row] = definition
        _playerIconCollectionView.reloadItems(at: [indexPath])
    }
}

class NewGamePlayerClassCell : UICollectionViewCell {
    @IBOutlet private weak var _imageView: UIImageView!
    
    func setPlayerClass(_ playerClass: PlayerClassDefinition) {
        _imageView?.image = UIImage(named: playerClass.key)
        _imageView.tintColor = playerClass.color
    }
}
