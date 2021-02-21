//
//  CharacterView.swift
//  GHTracker
//
//  Created by Orion Edwards on 20/02/21.
//

import Foundation
import UIKit

class CharacterView : UIView {
//    required init?(coder: NSCoder) {
//        super.init(coder: coder)
//        guard let contentView = Bundle.main.loadNibNamed("CharacterView", owner: self, options: nil)?.first as? CharacterView else {
//            fatalError("Missing nib")
//        }
//        self.addSubview(contentView)
//        contentView.tran
//    }
    
    @IBOutlet weak var _characterNumberContainer: RoundedCornerView!
    @IBOutlet weak var _characterNumber: UILabel!
}
