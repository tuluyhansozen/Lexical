import Foundation
import SwiftData

@Model
public final class InterestProfile {
    public var selectedTags: [String] = []
    public var categoryWeights: [String: Double] = [:]
    public var readArticleIDs: [UUID] = []
    public var lastUpdated: Date = Date()
    
    public init(selectedTags: [String] = [], categoryWeights: [String : Double] = [:]) {
        self.selectedTags = selectedTags
        self.categoryWeights = categoryWeights
        self.readArticleIDs = []
        self.lastUpdated = Date()
    }
    }
