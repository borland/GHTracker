//
//  NetworkService.swift
//  GHTracker
//
//  Created by Orion Edwards on 16/01/22.
//

import Foundation

enum NetworkMode {
    /// If we are playing the game on an iPad and the buttons work, etc
    case host(NetworkServer)
    
    /// If we are observing remote state changes
    case remoteDisplay(NetworkClient)
}


/// Encapsulates an HTTP server where clients can open connections to us and query our state
class NetworkServer {
    
}

/// Encapsulates an HTTP client that connects to a remote server and fetches commands from it
class NetworkClient {
    
}
