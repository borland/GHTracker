//
//  NewGameViewController.swift
//  GHTracker
//
//  Created by Orion Edwards on 10/03/21.
//

import UIKit

protocol NewGameDelegate : AnyObject {
    // tells the subscriber to reset the game state and create a new game at the given level with the given characters
    func onNewGame(gameLevel: Int, gamePlayerClasses: [String])
}

class NewGameViewController : UIViewController, UICollectionViewDataSource, UICollectionViewDelegate, SelectPlayerClassDelegate {
    weak var delegate: NewGameDelegate?
    var playerClasses: [PlayerClassDefinition] = []
    
    @IBOutlet weak var _playerCountControl: UISegmentedControl!
    @IBOutlet weak var _gameLevelControl: UISegmentedControl!
    @IBOutlet weak var _playerIconCollectionView: UICollectionView!
    
    struct NewGameSettings : Codable {
        let scenarioLevel: Int
        // numPlayers is derived as the count of this collection
        let playerCharacters: [String]
        
        static let `default` = NewGameSettings(scenarioLevel: 0, playerCharacters: ["player-brute"])
    }
    
    var targetFile: URL {
        let docsDir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        return docsDir.appendingPathComponent("newGameSettings.json", isDirectory: false)
    }
    
    // fixes up any issues that might occur with an invalid gameSettings (e.g. zero characters or out-of-range scenario level)
    func validateSettings(_ settings: NewGameSettings) -> NewGameSettings {
        if settings.playerCharacters.count > 0 && settings.playerCharacters.count < 5 &&
            settings.scenarioLevel > 0 && settings.scenarioLevel < 8 {
            return settings
        } else {
            return NewGameSettings.default
        }
    }
    
    
    func loadSettings() -> NewGameSettings? {
        let jf = targetFile
        do {
            let data = try Data(contentsOf: jf)
            return try JSONDecoder().decode(NewGameSettings.self, from: data)
        } catch let err {
            print(err)
            return nil
        }
    }
    
    func saveSettings(_ settings: NewGameSettings?) {
        let data: Data?
        if let s = settings {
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
    
    override func viewDidLoad() {
        super.viewDidLoad()
        
        let settings = validateSettings(loadSettings() ?? NewGameSettings.default)
        
        _playerCountControl.selectedSegmentIndex = settings.playerCharacters.count - 1
        _gameLevelControl.selectedSegmentIndex = settings.scenarioLevel
        playerClasses = settings.playerCharacters.compactMap { pc in
            PlayerClassDefinition.all.first { def in def.key == pc }
        }
        
        // init the view
        playerCountChanged(self)
    }
    
    @IBAction func didPressCancel(_ sender: Any) {
        dismiss(animated: true, completion: nil)
    }
    
    @IBAction func didPressStartGame(_ sender: Any) {
        let gameLevel = _gameLevelControl.selectedSegmentIndex // starts from 0
        
        // save for next time
        let playerClassKeys = playerClasses.map{ $0.key }
        let settings = NewGameSettings(scenarioLevel: gameLevel, playerCharacters: playerClassKeys)
        saveSettings(settings)
                
        delegate?.onNewGame(gameLevel: gameLevel, gamePlayerClasses: playerClassKeys)
        dismiss(animated: true)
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
