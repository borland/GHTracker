//
//  AddCharacterViewController.swift
//  GHTracker
//
//  Created by Orion Edwards on 7/03/21.
//

import UIKit

class AddCharacterTableViewController : UITableViewController, UISearchControllerDelegate, UISearchBarDelegate, UISearchResultsUpdating {
    var monsterDb: MonsterDb! = nil // assigned in prepareForSegue by parent
    
    var searchController: UISearchController!
    
    private var resultsTableController: AddCharacterResultsTableController!
    
    private var availableMonsters: [String] = []
    private var availableBosses: [String] = []
    
    override func viewDidLoad() {
        super.viewDidLoad()
        
        resultsTableController = self.storyboard?.instantiateViewController(withIdentifier: "AddCharacterResultsTableController") as? AddCharacterResultsTableController
        
        searchController = UISearchController(searchResultsController: resultsTableController)
        searchController.delegate = self
        searchController.searchResultsUpdater = self
        searchController.searchBar.autocapitalizationType = .none
        searchController.obscuresBackgroundDuringPresentation = false
        searchController.searchBar.delegate = self
        
        navigationItem.searchController = searchController
        navigationItem.hidesSearchBarWhenScrolling = false
        
        definesPresentationContext = true
        
        availableMonsters = monsterDb.monsters.keys.sorted()
        availableBosses = monsterDb.bosses.keys.sorted()
    }
    
    // MARK: - UITableViewController
    
    override func numberOfSections(in tableView: UITableView) -> Int {
        2 // monsters and bosses
    }
    
    override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        switch section {
        case 0: return "Monsters"
        case 1: return "Bosses"
        default: fatalError("Only two sections")
        }
    }
    
    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        switch section {
        case 0: return availableMonsters.count
        case 1: return availableBosses.count
        default: fatalError("Only two sections")
        }
    }
    
    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        guard let cell = tableView.dequeueReusableCell(withIdentifier: "AddCharacterCell") as? AddCharacterCell else {
            fatalError("Wrong cell type")
        }
        
        let targetCharacter: String
        switch indexPath.section {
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
    
    // MARK: - UISearchBarDelegate
    
    func searchBarSearchButtonClicked(_ searchBar: UISearchBar) {
        searchBar.resignFirstResponder()
    }
    
    func searchBar(_ searchBar: UISearchBar, selectedScopeButtonIndexDidChange selectedScope: Int) {
        updateSearchResults(for: searchController)
    }
    
    // MARK: - UISearchResultsUpdating
    
    func updateSearchResults(for searchController: UISearchController) {
        
    }
    
    // MARK: - Navigation
    
    override func prepare(for segue: UIStoryboardSegue, sender: Any?) {
        if let senderCell = sender as? AddCharacterCell,
            let targetVc = segue.destination as? AddCharacterRankAndNumberViewController {
            
            targetVc.monsterDb = monsterDb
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

class AddCharacterRankAndNumberViewController : UITableViewController {
        
    // assigned by caller in prepareForSegue
    var monsterDb: MonsterDb!
    var characterType: CharacterType = .monster
    var characterName: String = ""
    
    var numbers: [Int] = [] // TODO we could avoid showing the numbers of things that already exist
    
    override func viewDidLoad() {
        navigationItem.title = "Add \(characterName)"
        
        switch characterType {
        case .monster:
            guard let n = monsterDb.monsters[characterName]?.count else { fatalError() }
            numbers = Array(1...n)
        case .boss:
            numbers = [1]
        }
    }
    
    @IBAction func addCharacters(_ sender: Any) {
        dismiss(animated: true, completion: nil)
    }
    
    override func numberOfSections(in tableView: UITableView) -> Int {
        1
    }
    
    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        numbers.count
    }
    
    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        guard let cell = tableView.dequeueReusableCell(withIdentifier: "AddCharacterRankAndNumberCell") as? AddCharacterRankAndNumberCell else {
            fatalError("Wrong cell type")
        }
        
        cell._characterNumberLabel.text = "\(numbers[indexPath.row])"
        
        return cell
    }
}

class AddCharacterRankAndNumberCell : UITableViewCell {
    @IBOutlet weak var _characterNumberLabel: UILabel!
    @IBOutlet weak var _characterRankSelector: UISegmentedControl!
}


