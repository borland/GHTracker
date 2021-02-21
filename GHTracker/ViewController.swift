//
//  ViewController.swift
//  GHTracker
//
//  Created by Orion Edwards on 20/02/21.
//

import UIKit

class Monster {
//    let name: String
//    let level: Int
//    let baseHealth: Int
//    let move: Int
//    let attack: Int
//    let range: Int
//    let attributes: [MonsterDb.MonsterAttribute]
//
//    var currentHealth: Int
}

class ViewController: UIViewController, UICollectionViewDataSource, UICollectionViewDelegate {
    
    let monsterDb = try! MonsterDb.load()
    
    @IBOutlet weak var _collectionView: UICollectionView!
    
    override func viewDidLoad() {
        super.viewDidLoad()
        
        if let flowLayout = _collectionView?.collectionViewLayout as? UICollectionViewFlowLayout {
            let sz = CGSize(width: 200, height: 300)
            flowLayout.estimatedItemSize = sz
            flowLayout.itemSize = sz
        }
    
        let livingBones = monsterDb.monsters["Living Bones"]
        print(livingBones?.level[0].level as Any)
    }
    
    func numberOfSections(in collectionView: UICollectionView) -> Int {
        1
    }
    
    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        6
    }
        
    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        guard let cell = collectionView.dequeueReusableCell(withReuseIdentifier: "CharacterCell", for: indexPath) as? CharacterCell else {
            fatalError("wrong type for CharacterCell")
        }
        
        return cell
    }

}

class CharacterCell : UICollectionViewCell {
    @IBOutlet weak var _portraitView: RoundedCornerImageView!
    @IBOutlet weak var _characterNameLabel: UILabel!
    @IBOutlet weak var _healthLabel: UILabel!
    
    @IBAction func minusHealth(_ sender: Any) {
    }
    
    @IBAction func _plusHealth(_ sender: Any) {
    }
}

