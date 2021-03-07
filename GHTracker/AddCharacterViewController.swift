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
            
            targetVc.characterName = senderCell.name
            targetVc.characterType = senderCell.type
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
    var characterType: CharacterType? = nil
    var characterName: String? = nil
    
    override func viewDidLoad() {
        navigationItem.title = characterName
    }
}

class AddCharacterRankAndNumberCell : UITableViewCell {
    
}


