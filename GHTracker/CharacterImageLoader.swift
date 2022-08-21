//
//  CharacterImageLoader.swift
//  GHTracker
//
//  Created by Orion Edwards on 20/08/22.
//

import Foundation
import UIKit

struct CharacterImage {
    private static var _cachedCharacterImages: [String: UIImage] = [:]
    
    private static let focusPoints: [String: String] = [
        // "monster" : "focus/imagesize"
        "Ancient Artillery" : "101x148/214x300",
        "Bandit Archer" : "109x72/214x300",
        "Bandit Commander" : "101x45/214x300",
        "Bandit Guard" : "138x138/214x300",
        "Black Imp" : "129x132/214x300",
        "Captain of the Guard" : "116x73/214x300",
        "Cave Bear" : "146x102/214x300",
        "City Archer" : "99x93/214x300",
        "City Guard" : "112x81/214x300",
        "Cultist" : "94x63/214x300",
        "Dark Rider" : "147x99/214x300",
        "Deep Terror" : "99x98/214x300",
        "Earth Demon" : "110x85/214x300",
        "Elder Drake" : "163x129/214x300",
        "Flame Demon" : "148x116/214x300",
        "Forest Imp" : "97x136/214x300",
        "Frost Demon" : "57x110/214x300",
        "Giant Viper" : "133x94/214x300",
        "Harrower Infester" : "89x75/214x300",
        "Hound" : "57x130/214x300",
        "Inox Archer" : "144x85/214x300",
        "Inox Bodyguard" : "93x77/214x300",
        "Inox Guard" : "112x69/214x300",
        "Inox Shaman" : "95x74/214x300",
        "Jekserah" : "105x81/214x300",
        "Living Bones" : "78x59/214x300",
        "Living Corpse" : "114x81/214x300",
        "Living Spirit" : "130x66/214x300",
        "Lurker" : "100x82/214x300",
        "Merciless Overseer" : "108x116/214x300",
        "Night Demon" : "112x89/214x300",
        "Ooze" : "117x170/214x300",
        "Prime Demon" : "113x87/214x300",
        "Rending Drake" : "117x93/214x300",
        "Savvas Icestorm" : "105x63/214x300",
        "Savvas Lavaflow" : "103x90/214x300",
        "Spitting Drake" : "147x132/214x300",
        "Stone Golem" : "129x68/214x300",
        "Sun Demon" : "117x89/214x300",
        "The Betrayer" : "112x80/214x300",
        "The Colorless" : "106x85/214x300",
        "The Gloom" : "115x112/214x300",
        "The Sightless Eye" : "107x122/214x300",
        "Vermling Scout" : "94x128/214x300",
        "Vermling Shaman" : "121x123/214x300",
        "Vicious Drake" : "170x94/214x300",
        "Wind Demon" : "116x127/214x300",
        "Winged Horror" : "103x126/214x300",
    ]
    
    // returns the region to crop, to produce something with an aspect ratio matching the target size.
    // relies on the focusPoints dictionary being populated and accurate.
    private static func cropRegion(focusDefinition: String, targetSize: CGSize) -> CGRect {
        // "146x102/214x300" gets parsed into (146,102) and (214,300).
        
        let targetAspectRatio = targetSize.width / targetSize.height
        let ab = focusDefinition.components(separatedBy: "/")
        
        let focusXY = ab[0].components(separatedBy: "x")
        let focusPoint = CGPoint(x: Int(focusXY[0])!, y: Int(focusXY[1])!)
        
        let imgWH = ab[1].components(separatedBy: "x")
        let imgSize = CGSize(width: Int(imgWH[0])!, height: Int(imgWH[1])!)
                        
        // we always keep either the full width or height of the source image, and crop the longer dimension
        // In the case of GH portrait images, they're all portrait, so we can be lazy and write code that doesn't handle landscape sources
        let cropSize = CGSize(width: imgSize.width, height: imgSize.width / targetAspectRatio)
        
        // calculate the center point. lazy algorithm
        // 1. plonk the center point of cropSize on top of focusPoint
        // 2. If left/top is less than 0, add
        // 3. If right/bottom is greater than the image, subtract
        
        var left = (focusPoint.x - (cropSize.width / 2))
        var top = (focusPoint.y - (cropSize.height / 2))
        let right = (focusPoint.x + (cropSize.width / 2))
        let bottom = (focusPoint.y + (cropSize.height / 2))
        
        if left < 0 {
            left = 0
        }
        if top < 0 {
            top = 0
        }
        if right > imgSize.width {
            left -= (right - imgSize.width)
        }
        if bottom > imgSize.height {
            top -= (bottom - imgSize.height)
        }
        
        return CGRect(x: left, y: top, width: cropSize.width, height: cropSize.height)
    }
    
    static func forName(_ name: String, resizedToFit size: CGSize) -> UIImage {
        let cacheKey = "\(name)@\(size.width)x\(size.height)"
        if let cached = _cachedCharacterImages[cacheKey] {
            return cached
        }
        
        guard let srcImage = UIImage(named: name) else { fatalError("no resource image \(name)") }
        
        if let focus = focusPoints[name] {
            let cropRect = cropRegion(focusDefinition: focus, targetSize: size)
            
            guard let croppedCgImage = srcImage.cgImage?.cropping(to: cropRect) else {
                // crop failure; just return the original image and don't cache, this shouldn't happen
                return srcImage
            }
            let croppedImage = UIImage(cgImage: croppedCgImage)
            _cachedCharacterImages[cacheKey] = croppedImage
            return croppedImage
        } else {
            // default center
            _cachedCharacterImages[cacheKey] = srcImage
            return srcImage
        }
    }
}
