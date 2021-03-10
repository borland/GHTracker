//
//  NewGameViewController.swift
//  GHTracker
//
//  Created by Orion Edwards on 10/03/21.
//

import UIKit

protocol NewGameDelegate : class {
    func onNewGame(gameLevel: Int, gamePlayerCount: Int)
}

class NewGameViewController : UIViewController {
    weak var delegate: NewGameDelegate?
    
    @IBOutlet weak var _playerCountControl: UISegmentedControl!
    @IBOutlet weak var _gameLevelControl: UISegmentedControl!
    
    @IBAction func didPressCancel(_ sender: Any) {
        dismiss(animated: true, completion: nil)
    }
    
    @IBAction func didPressStartGame(_ sender: Any) {
        let playerCount = _playerCountControl.selectedSegmentIndex + 1
        let gameLevel = _gameLevelControl.selectedSegmentIndex // starts from 0
        
        delegate?.onNewGame(gameLevel: gameLevel, gamePlayerCount: playerCount)
        dismiss(animated: true, completion: nil)
    }
}
