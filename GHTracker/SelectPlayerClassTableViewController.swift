//
//  SelectPlayerClassTableViewController.swift
//  GHTracker
//
//  Created by Orion Edwards on 11/06/21.
//

import Foundation
import UIKit

fileprivate let startingClasses = PlayerClassDefinition.all.filter { $0.type == .starting }.sorted { a, b in a.displayName < b.displayName }
fileprivate let unlockableClasses = PlayerClassDefinition.all.filter { $0.type == .unlockable }.sorted { a, b in a.displayName < b.displayName }

protocol SelectPlayerClassDelegate {
    func setPlayerClass(indexPath: IndexPath, definition: PlayerClassDefinition)
}

class SelectPlayerClassTableViewController : UITableViewController {
    
    // set in prepareForSegue by caller
    var playerIndexPath: IndexPath = IndexPath(row: 0, section: 0)
    var delegate: SelectPlayerClassDelegate? = nil
    
    override func numberOfSections(in tableView: UITableView) -> Int {
        2
    }
    
    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        switch section {
        case 0: return startingClasses.count
        case 1: return unlockableClasses.count
        default: fatalError("only 2 sections expected")
        }
    }
    
    override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        switch section {
        case 0: return "Starting"
        case 1: return "Unlockable"
        default: fatalError("only 2 sections expected")
        }
    }
    
    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        guard let cell = tableView.dequeueReusableCell(withIdentifier: "selectPlayerClassCell") as? SelectPlayerClassCell else { fatalError("bad cell type") }
        switch indexPath.section {
        case 0:
            cell.setPlayerClass(startingClasses[indexPath.row])
        case 1:
            cell.setPlayerClass(unlockableClasses[indexPath.row])
        default: fatalError("only 2 sections expected")
        }
        return cell
    }
    
    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        if let d = (tableView.cellForRow(at: indexPath) as? SelectPlayerClassCell)?.definition {
            delegate?.setPlayerClass(indexPath: playerIndexPath, definition: d)
        }
        dismiss(animated: true, completion: nil)
    }
}

class SelectPlayerClassCell : UITableViewCell {
    @IBOutlet private weak var _imageView: UIImageView!
    @IBOutlet private weak var _label: UILabel!
    
    private(set) var definition: PlayerClassDefinition?
    
    func setPlayerClass(_ definition: PlayerClassDefinition) {
        self.definition = definition
        
        _imageView.image = UIImage(named: definition.key)
        _imageView.tintColor = definition.color
        _label.text = definition.displayName
    }
}
