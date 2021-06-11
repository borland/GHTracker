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

class SelectPlayerClassTableViewController : UITableViewController {
    
    override func numberOfSections(in tableView: UITableView) -> Int {
        2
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
        dismiss(animated: true, completion: nil)
    }
}

class SelectPlayerClassCell : UITableViewCell {
    @IBOutlet private weak var _imageView: UIImageView!
    @IBOutlet private weak var _label: UILabel!
    
    func setPlayerClass(_ definition: PlayerClassDefinition) {
        _imageView.image = UIImage(named: definition.key)
        _imageView.tintColor = definition.color
        _label.text = definition.displayName
    }
}
